-- Liên đoàn Karate Lâm Đồng — initial schema.
--
-- Access model:
--   * Anyone (anon): read tournaments + aggregated overview numbers.
--   * Club: signs in anonymously, then claims a club with the club's access
--     code (claim_club). From then on RLS lets that session read/write only
--     rows of its club, until the admin changes the code or it expires.
--   * Admin: a real Supabase Auth user listed in public.admins. Full access.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------- tables

create table public.admins (
  user_id uuid primary key references auth.users on delete cascade,
  created_at timestamptz not null default now()
);

create table public.clubs (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 120),
  access_code text check (access_code is null or length(access_code) between 6 and 64),
  code_expires_at timestamptz,
  code_updated_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index clubs_name_ci on public.clubs (lower(btrim(name)));
create unique index clubs_access_code_key on public.clubs (access_code) where access_code is not null;

-- One row per (anonymous) auth user that unlocked a club.
create table public.club_sessions (
  user_id uuid primary key references auth.users on delete cascade,
  club_id uuid not null references public.clubs on delete cascade,
  access_code text not null,
  created_at timestamptz not null default now()
);

-- Failed code attempts, used to throttle guessing.
create table public.club_login_attempts (
  id bigint generated always as identity primary key,
  user_id uuid not null,
  created_at timestamptz not null default now()
);
create index club_login_attempts_user on public.club_login_attempts (user_id, created_at);

create table public.athletes (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs on delete restrict,
  full_name text not null check (length(btrim(full_name)) between 1 and 120),
  birth_year int not null check (birth_year between 1900 and 2100),
  phone text check (phone is null or length(phone) <= 30),
  gender text check (gender is null or gender in ('Nam', 'Nữ')),
  belt_rank text check (belt_rank is null or length(belt_rank) <= 100),
  belt_certificate_no text check (belt_certificate_no is null or length(belt_certificate_no) <= 100),
  belt_certificate_date date,
  portrait_path text,
  certificate_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index athletes_club on public.athletes (club_id);

create table public.tournaments (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 200),
  start_date date not null,
  days int not null default 1 check (days between 1 and 365),
  categories text[] not null check (cardinality(categories) between 1 and 200),
  created_at timestamptz not null default now()
);

create table public.registrations (
  id uuid primary key default gen_random_uuid(),
  -- Kept (set null) when a tournament is deleted, shown as "Giải đấu đã xóa".
  tournament_id uuid references public.tournaments on delete set null,
  club_id uuid not null references public.clubs on delete restrict,
  athlete_id uuid references public.athletes on delete set null,
  full_name text not null check (length(btrim(full_name)) between 1 and 120),
  birth_year int not null check (birth_year between 1900 and 2100),
  gender text not null check (gender in ('Nam', 'Nữ')),
  category text not null check (length(btrim(category)) between 1 and 200),
  portrait_path text,
  created_at timestamptz not null default now()
);
create unique index registrations_unique_entry
  on public.registrations (tournament_id, club_id, lower(btrim(full_name)), birth_year, category);
create index registrations_club on public.registrations (club_id);
create index registrations_tournament on public.registrations (tournament_id);

-- ---------------------------------------------------------------- helpers

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

-- Club unlocked by the current session, or null when the code changed/expired.
create or replace function public.current_club_id()
returns uuid language sql stable security definer set search_path = public as $$
  select s.club_id
  from public.club_sessions s
  join public.clubs c on c.id = s.club_id
  where s.user_id = auth.uid()
    and c.access_code = s.access_code
    and c.code_expires_at > now();
$$;

-- Text -> uuid without raising (storage folder names are user-supplied).
create or replace function public.try_uuid(p text)
returns uuid language plpgsql immutable set search_path = public as $$
begin
  return p::uuid;
exception when others then
  return null;
end $$;

create or replace function public.can_access_club(p_club uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin() or (p_club is not null and p_club = public.current_club_id());
$$;

create or replace function public.touch_updated_at()
returns trigger language plpgsql set search_path = public as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger athletes_touch before update on public.athletes
  for each row execute function public.touch_updated_at();

-- A registration must point to an existing tournament/category, and a linked
-- athlete must belong to the same club.
create or replace function public.validate_registration()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  t public.tournaments;
begin
  if tg_op = 'INSERT' or new.tournament_id is distinct from old.tournament_id or new.category is distinct from old.category then
    select * into t from public.tournaments where id = new.tournament_id;
    if not found then
      raise exception 'tournament_not_found' using errcode = 'P0001';
    end if;
    if not (new.category = any (t.categories)) then
      raise exception 'category_not_in_tournament' using errcode = 'P0001';
    end if;
  end if;
  if new.athlete_id is not null and not exists (
    select 1 from public.athletes a where a.id = new.athlete_id and a.club_id = new.club_id
  ) then
    raise exception 'athlete_not_in_club' using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger registrations_validate before insert or update on public.registrations
  for each row execute function public.validate_registration();

-- ---------------------------------------------------------------- RPCs

-- Unlock a club for the current (usually anonymous) session.
create or replace function public.claim_club(p_code text)
returns table (id uuid, name text, code_expires_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare
  c public.clubs;
  recent int;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select count(*) into recent from public.club_login_attempts a
  where a.user_id = auth.uid() and a.created_at > now() - interval '15 minutes';
  if recent >= 10 then
    raise exception 'too_many_attempts' using errcode = 'P0001';
  end if;

  select * into c from public.clubs cl
  where cl.access_code = btrim(p_code) and cl.code_expires_at > now();
  if not found then
    insert into public.club_login_attempts (user_id) values (auth.uid());
    raise exception 'invalid_code' using errcode = 'P0001';
  end if;

  insert into public.club_sessions (user_id, club_id, access_code)
  values (auth.uid(), c.id, c.access_code)
  on conflict (user_id) do update
    set club_id = excluded.club_id, access_code = excluded.access_code, created_at = now();

  return query select c.id, c.name, c.code_expires_at;
end $$;

-- Club currently unlocked by this session (empty when none / revoked).
create or replace function public.my_club()
returns table (id uuid, name text, code_expires_at timestamptz)
language sql stable security definer set search_path = public as $$
  select c.id, c.name, c.code_expires_at
  from public.clubs c
  where c.id = public.current_club_id();
$$;

create or replace function public.release_club()
returns void language sql security definer set search_path = public as $$
  delete from public.club_sessions where user_id = auth.uid();
$$;

-- Public numbers for the "Tổng quan" page.
create or replace function public.overview_stats()
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'athletes', (select count(*) from public.athletes),
    'clubs', (select count(distinct club_id) from public.athletes),
    'certified', (select count(*) from public.athletes
                  where certificate_path is not null
                     or nullif(btrim(coalesce(belt_certificate_no, '')), '') is not null)
  );
$$;

-- Per-tournament numbers; an athlete registered for several categories counts once.
create or replace function public.tournament_stats(p_tournament uuid)
returns json language sql stable security definer set search_path = public as $$
  with people as (
    select distinct club_id, lower(btrim(full_name)) as name_key, birth_year, gender
    from public.registrations
    where tournament_id = p_tournament
  )
  select json_build_object(
    'clubs', (select count(distinct club_id) from people),
    'male', (select count(*) from people where gender = 'Nam'),
    'female', (select count(*) from people where gender = 'Nữ')
  );
$$;

revoke all on function public.claim_club(text) from public, anon;
revoke all on function public.release_club() from public, anon;
revoke all on function public.my_club() from public, anon;
grant execute on function public.claim_club(text) to authenticated;
grant execute on function public.release_club() to authenticated;
grant execute on function public.my_club() to authenticated;
grant execute on function public.overview_stats() to anon, authenticated;
grant execute on function public.tournament_stats(uuid) to anon, authenticated;

-- ---------------------------------------------------------------- RLS

alter table public.admins enable row level security;
alter table public.clubs enable row level security;
alter table public.club_sessions enable row level security;
alter table public.club_login_attempts enable row level security;
alter table public.athletes enable row level security;
alter table public.tournaments enable row level security;
alter table public.registrations enable row level security;

-- admins: a user may only see whether they are an admin.
create policy admins_self_read on public.admins
  for select to authenticated using (user_id = auth.uid());

-- clubs: admin manages everything; a club session sees only its own club.
create policy clubs_read on public.clubs
  for select to authenticated using (public.can_access_club(id));
create policy clubs_admin_insert on public.clubs
  for insert to authenticated with check (public.is_admin());
create policy clubs_admin_update on public.clubs
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy clubs_admin_delete on public.clubs
  for delete to authenticated using (public.is_admin());

-- club_sessions / club_login_attempts: only through the RPCs above (no policies).

-- athletes
create policy athletes_read on public.athletes
  for select to authenticated using (public.can_access_club(club_id));
create policy athletes_insert on public.athletes
  for insert to authenticated with check (public.can_access_club(club_id));
create policy athletes_update on public.athletes
  for update to authenticated using (public.can_access_club(club_id)) with check (public.can_access_club(club_id));
create policy athletes_delete on public.athletes
  for delete to authenticated using (public.can_access_club(club_id));

-- tournaments: public read, admin write.
create policy tournaments_read on public.tournaments
  for select to anon, authenticated using (true);
create policy tournaments_admin_insert on public.tournaments
  for insert to authenticated with check (public.is_admin());
create policy tournaments_admin_update on public.tournaments
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy tournaments_admin_delete on public.tournaments
  for delete to authenticated using (public.is_admin());

-- registrations
create policy registrations_read on public.registrations
  for select to authenticated using (public.can_access_club(club_id));
create policy registrations_insert on public.registrations
  for insert to authenticated with check (public.can_access_club(club_id));
create policy registrations_update on public.registrations
  for update to authenticated using (public.can_access_club(club_id)) with check (public.can_access_club(club_id));
create policy registrations_delete on public.registrations
  for delete to authenticated using (public.can_access_club(club_id));

-- ---------------------------------------------------------------- storage
-- Private bucket; objects live under "<club_id>/<file>".

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('athlete-files', 'athlete-files', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp', 'image/gif'])
on conflict (id) do nothing;

create policy athlete_files_read on storage.objects
  for select to authenticated
  using (bucket_id = 'athlete-files'
         and public.can_access_club(public.try_uuid((storage.foldername(name))[1])));
create policy athlete_files_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'athlete-files'
              and public.can_access_club(public.try_uuid((storage.foldername(name))[1])));
create policy athlete_files_update on storage.objects
  for update to authenticated
  using (bucket_id = 'athlete-files'
         and public.can_access_club(public.try_uuid((storage.foldername(name))[1])));
create policy athlete_files_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'athlete-files'
         and public.can_access_club(public.try_uuid((storage.foldername(name))[1])));
