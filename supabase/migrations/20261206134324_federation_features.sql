-- Coach accounts, federation news, tournament details + registration deadline,
-- belt promotion exams, documents exchanged between clubs and the federation,
-- and athlete achievements.

-- ------------------------------------------------------------ coaches (HLV)
-- A coach is a real account bound to one club. Accounts are created by the
-- register-coach Edge Function after checking the club's access code.
create table public.club_members (
  user_id uuid primary key references auth.users on delete cascade,
  club_id uuid not null references public.clubs on delete cascade,
  full_name text not null check (length(btrim(full_name)) between 1 and 120),
  phone text check (phone is null or length(phone) <= 30),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create index club_members_club on public.club_members (club_id);
alter table public.club_members enable row level security;
create policy club_members_read on public.club_members
  for select to authenticated using (user_id = auth.uid() or public.is_staff());
create policy club_members_admin_update on public.club_members
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy club_members_admin_delete on public.club_members
  for delete to authenticated using (public.is_admin());
grant select, update, delete on public.club_members to authenticated;

-- Club of the signed-in coach, or of an access-code session.
create or replace function public.current_club_id()
returns uuid language sql stable security definer set search_path = public as $$
  select coalesce(
    (select m.club_id from public.club_members m where m.user_id = auth.uid() and m.active),
    (select s.club_id
       from public.club_sessions s
       join public.clubs c on c.id = s.club_id
      where s.user_id = auth.uid()
        and c.access_code = s.access_code
        and c.code_expires_at > now())
  );
$$;

-- The signed-in coach (empty for everyone else).
create or replace function public.my_coach()
returns table (club_id uuid, club_name text, full_name text, phone text, active boolean)
language sql stable security definer set search_path = public as $$
  select m.club_id, c.name, m.full_name, m.phone, m.active
  from public.club_members m join public.clubs c on c.id = m.club_id
  where m.user_id = auth.uid();
$$;
revoke all on function public.my_coach() from public, anon;
grant execute on function public.my_coach() to authenticated;

-- Coaches with their login email, for staff.
create or replace function public.list_coaches()
returns table (user_id uuid, email text, full_name text, phone text, club_id uuid, active boolean,
               created_at timestamptz, last_sign_in_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_staff() then
    raise exception 'not_staff' using errcode = 'P0001';
  end if;
  return query
    select m.user_id, u.email::text, m.full_name, m.phone, m.club_id, m.active, m.created_at, u.last_sign_in_at
    from public.club_members m join auth.users u on u.id = m.user_id
    order by m.full_name;
end $$;
revoke all on function public.list_coaches() from public, anon;
grant execute on function public.list_coaches() to authenticated;

-- ------------------------------------------------------------ news (trang chủ)
create table public.posts (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 1 and 200),
  summary text check (summary is null or length(summary) <= 600),
  body text check (body is null or length(body) <= 20000),
  category text not null default 'thong_bao'
    check (category in ('thong_bao', 'su_kien', 'thi_dai', 'giai_dau')),
  event_date date,
  cover_path text,
  pinned boolean not null default false,
  published boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index posts_feed on public.posts (published, pinned desc, created_at desc);
alter table public.posts enable row level security;
create policy posts_read on public.posts
  for select to anon, authenticated using (published or public.is_admin());
create policy posts_admin_insert on public.posts
  for insert to authenticated with check (public.is_admin());
create policy posts_admin_update on public.posts
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy posts_admin_delete on public.posts
  for delete to authenticated using (public.is_admin());
grant select on public.posts to anon;
grant select, insert, update, delete on public.posts to authenticated;
create trigger posts_touch before update on public.posts
  for each row execute function public.touch_updated_at();

-- Public bucket for news covers (readable by anyone through its public URL).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('public-media', 'public-media', true, 5242880,
        array['image/jpeg', 'image/png', 'image/webp', 'image/gif'])
on conflict (id) do nothing;
create policy public_media_admin_insert on storage.objects
  for insert to authenticated with check (bucket_id = 'public-media' and public.is_admin());
create policy public_media_admin_update on storage.objects
  for update to authenticated using (bucket_id = 'public-media' and public.is_admin());
create policy public_media_admin_delete on storage.objects
  for delete to authenticated using (bucket_id = 'public-media' and public.is_admin());

-- ------------------------------------------------------------ tournaments
alter table public.tournaments
  add column location text check (location is null or length(location) <= 200),
  add column decision_no text check (decision_no is null or length(decision_no) <= 100),
  add column registration_deadline timestamptz,
  add column description text check (description is null or length(description) <= 4000);

-- True while clubs may still change their registrations (no deadline = open).
create or replace function public.tournament_open(p_tournament uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select t.registration_deadline is null or now() <= t.registration_deadline
                   from public.tournaments t where t.id = p_tournament), false);
$$;
revoke all on function public.tournament_open(uuid) from public, anon;
grant execute on function public.tournament_open(uuid) to authenticated;

-- After the deadline only the federation can change registrations.
alter policy registrations_insert on public.registrations
  with check (public.is_admin()
              or (public.can_access_club(club_id) and public.tournament_open(tournament_id)));
alter policy registrations_update on public.registrations
  using (public.is_admin()
         or (public.can_access_club(club_id) and public.tournament_open(tournament_id)))
  with check (public.is_admin()
              or (public.can_access_club(club_id) and public.tournament_open(tournament_id)));
alter policy registrations_delete on public.registrations
  using (public.is_admin()
         or (public.can_access_club(club_id) and public.tournament_open(tournament_id)));

-- ------------------------------------------------------------ belt exams (thi thăng đai)
create table public.belt_exams (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 200),
  exam_date date not null,
  location text check (location is null or length(location) <= 200),
  decision_no text check (decision_no is null or length(decision_no) <= 100),
  registration_deadline timestamptz,
  note text check (note is null or length(note) <= 4000),
  created_at timestamptz not null default now()
);
alter table public.belt_exams enable row level security;
create policy belt_exams_read on public.belt_exams
  for select to anon, authenticated using (true);
create policy belt_exams_admin_insert on public.belt_exams
  for insert to authenticated with check (public.is_admin());
create policy belt_exams_admin_update on public.belt_exams
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy belt_exams_admin_delete on public.belt_exams
  for delete to authenticated using (public.is_admin());
grant select on public.belt_exams to anon;
grant select, insert, update, delete on public.belt_exams to authenticated;

create or replace function public.belt_exam_open(p_exam uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select e.registration_deadline is null or now() <= e.registration_deadline
                   from public.belt_exams e where e.id = p_exam), false);
$$;
revoke all on function public.belt_exam_open(uuid) from public, anon;
grant execute on function public.belt_exam_open(uuid) to authenticated;

create table public.belt_exam_entries (
  id uuid primary key default gen_random_uuid(),
  exam_id uuid not null references public.belt_exams on delete cascade,
  club_id uuid not null references public.clubs on delete restrict,
  athlete_id uuid references public.athletes on delete set null,
  full_name text not null check (length(btrim(full_name)) between 1 and 120),
  birth_year int not null check (birth_year between 1900 and 2100),
  gender text check (gender is null or gender in ('Nam', 'Nữ')),
  current_belt text check (current_belt is null or length(current_belt) <= 100),
  target_belt text not null check (length(btrim(target_belt)) between 1 and 100),
  result text not null default 'pending' check (result in ('pending', 'passed', 'failed')),
  created_at timestamptz not null default now()
);
create unique index belt_exam_entries_unique
  on public.belt_exam_entries (exam_id, club_id, lower(btrim(full_name)), birth_year);
create index belt_exam_entries_club on public.belt_exam_entries (club_id);
create index belt_exam_entries_exam on public.belt_exam_entries (exam_id);
alter table public.belt_exam_entries enable row level security;
create policy belt_exam_entries_read on public.belt_exam_entries
  for select to authenticated using (public.can_read_club(club_id));
create policy belt_exam_entries_insert on public.belt_exam_entries
  for insert to authenticated
  with check (public.is_admin() or (public.can_access_club(club_id) and public.belt_exam_open(exam_id)));
create policy belt_exam_entries_update on public.belt_exam_entries
  for update to authenticated
  using (public.is_admin() or (public.can_access_club(club_id) and public.belt_exam_open(exam_id)))
  with check (public.is_admin() or (public.can_access_club(club_id) and public.belt_exam_open(exam_id)));
create policy belt_exam_entries_delete on public.belt_exam_entries
  for delete to authenticated
  using (public.is_admin() or (public.can_access_club(club_id) and public.belt_exam_open(exam_id)));
grant select, insert, update, delete on public.belt_exam_entries to authenticated;

-- Only the federation sets exam results; a linked athlete must be in the same club.
-- SECURITY INVOKER on purpose: current_user is the API role of the caller.
create or replace function public.guard_exam_entry()
returns trigger language plpgsql set search_path = public as $$
begin
  if current_user = 'authenticated' and not public.is_admin()
     and ((tg_op = 'INSERT' and new.result <> 'pending')
          or (tg_op = 'UPDATE' and new.result is distinct from old.result)) then
    raise exception 'result_admin_only' using errcode = 'P0001';
  end if;
  if new.athlete_id is not null and not exists (
    select 1 from public.athletes a where a.id = new.athlete_id and a.club_id = new.club_id
  ) then
    raise exception 'athlete_not_in_club' using errcode = 'P0001';
  end if;
  return new;
end $$;
revoke all on function public.guard_exam_entry() from public, anon;
grant execute on function public.guard_exam_entry() to authenticated;
create trigger belt_exam_entries_guard before insert or update on public.belt_exam_entries
  for each row execute function public.guard_exam_entry();

-- ------------------------------------------------------------ achievements (thành tích)
create table public.achievements (
  id uuid primary key default gen_random_uuid(),
  athlete_id uuid not null references public.athletes on delete cascade,
  club_id uuid not null references public.clubs on delete cascade,
  tournament_id uuid references public.tournaments on delete set null,
  event_name text not null check (length(btrim(event_name)) between 1 and 200),
  category text check (category is null or length(category) <= 200),
  medal text not null check (medal in ('gold', 'silver', 'bronze', 'merit', 'participation')),
  achieved_on date,
  verified boolean not null default false,
  created_at timestamptz not null default now()
);
create index achievements_athlete on public.achievements (athlete_id);
create index achievements_club on public.achievements (club_id);
alter table public.achievements enable row level security;
create policy achievements_read on public.achievements
  for select to authenticated using (public.can_read_club(club_id));
create policy achievements_insert on public.achievements
  for insert to authenticated with check (public.can_access_club(club_id));
create policy achievements_update on public.achievements
  for update to authenticated using (public.can_access_club(club_id)) with check (public.can_access_club(club_id));
create policy achievements_delete on public.achievements
  for delete to authenticated using (public.can_access_club(club_id));
grant select, insert, update, delete on public.achievements to authenticated;

-- club_id always follows the athlete; only the federation marks results verified
-- (federation entries are verified by default, coach entries are not).
create or replace function public.prepare_achievement()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  admin boolean := public.is_admin();
begin
  select a.club_id into new.club_id from public.athletes a where a.id = new.athlete_id;
  if tg_op = 'INSERT' then
    new.verified := admin;
  elsif not admin then
    new.verified := old.verified;
  end if;
  return new;
end $$;
revoke all on function public.prepare_achievement() from public, anon;
grant execute on function public.prepare_achievement() to authenticated;
create trigger achievements_prepare before insert or update on public.achievements
  for each row execute function public.prepare_achievement();

-- ------------------------------------------------------------ documents (văn bản)
-- Club → federation: signed exam applications / tournament lists.
-- Federation → club (club_id null = every club): exam decisions and other notices.
create table public.documents (
  id uuid primary key default gen_random_uuid(),
  club_id uuid references public.clubs on delete cascade,
  direction text not null check (direction in ('to_federation', 'to_club')),
  kind text not null check (kind in ('exam_application', 'exam_decision', 'tournament_list', 'other')),
  exam_id uuid references public.belt_exams on delete set null,
  tournament_id uuid references public.tournaments on delete set null,
  title text not null check (length(btrim(title)) between 1 and 200),
  file_path text not null,
  file_name text not null check (length(file_name) <= 200),
  mime_type text,
  size_bytes int,
  uploaded_by uuid default auth.uid() references auth.users on delete set null,
  created_at timestamptz not null default now(),
  check (direction = 'to_club' or club_id is not null)
);
create index documents_club on public.documents (club_id, created_at desc);
alter table public.documents enable row level security;
create policy documents_read on public.documents
  for select to authenticated
  using (public.is_staff()
         or (club_id is not null and club_id = public.current_club_id())
         or (club_id is null and direction = 'to_club' and public.current_club_id() is not null));
create policy documents_insert on public.documents
  for insert to authenticated
  with check (public.is_admin()
              or (direction = 'to_federation' and club_id = public.current_club_id()));
create policy documents_delete on public.documents
  for delete to authenticated
  using (public.is_admin() or (direction = 'to_federation' and uploaded_by = auth.uid()));
grant select, insert, delete on public.documents to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('documents', 'documents', false, 10485760,
        array['application/pdf', 'image/jpeg', 'image/png', 'image/webp',
              'application/msword',
              'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
              'application/vnd.ms-excel',
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'])
on conflict (id) do nothing;
-- Objects live under "<club_id>/..." or "federation/..." (sent to every club).
create policy documents_files_read on storage.objects
  for select to authenticated
  using (bucket_id = 'documents'
         and (public.is_staff()
              or (storage.foldername(name))[1] = public.current_club_id()::text
              or ((storage.foldername(name))[1] = 'federation' and public.current_club_id() is not null)));
create policy documents_files_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'documents'
              and (public.is_admin() or (storage.foldername(name))[1] = public.current_club_id()::text));
create policy documents_files_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'documents' and (public.is_admin() or owner_id = auth.uid()::text));
