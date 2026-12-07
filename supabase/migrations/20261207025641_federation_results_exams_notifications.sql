-- Federation update (part 2): tournament results and podium data, club-proposed belt
-- exams with a results window, QR certificates, board (BCH) profiles, public member
-- search, documents for exam results, news links, storage rules, in-app notifications.

-- Renaming a category keeps registrations, results and achievements attached to it.
create or replace function public.rename_tournament_category(p_tournament uuid, p_old text, p_new text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_cap('tournaments') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.tournaments t where t.id = p_tournament and btrim(p_new) = any (t.categories)) then
    raise exception 'category_not_in_tournament' using errcode = 'P0001';
  end if;
  update public.registrations set category = btrim(p_new)
   where tournament_id = p_tournament and kind = 'athlete' and category = p_old;
  update public.tournament_results set category = btrim(p_new)
   where tournament_id = p_tournament and category = p_old;
  update public.achievements set category = btrim(p_new)
   where tournament_id = p_tournament and category = p_old;
end $$;

-- Results: 4 rows per category (1 vàng, 2 bạc, 3 and 4 đồng).
create table public.tournament_results (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  category text not null check (length(btrim(category)) between 1 and 200),
  place smallint not null check (place between 1 and 4),
  registration_id uuid references public.registrations (id) on delete set null,
  athlete_id uuid references public.athletes (id) on delete set null,
  club_id uuid references public.clubs (id) on delete set null,
  full_name text not null check (length(btrim(full_name)) between 1 and 120),
  club_name text check (club_name is null or length(club_name) <= 120),
  portrait_path text,
  gender text check (gender is null or gender in ('Nam', 'Nữ')),
  birth_year int check (birth_year is null or birth_year between 1900 and 2100),
  updated_at timestamptz not null default now(),
  unique (tournament_id, category, place)
);
alter table public.tournament_results enable row level security;
create index tournament_results_tournament on public.tournament_results (tournament_id);

create or replace function public.fill_tournament_result()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  r public.registrations;
begin
  if new.registration_id is not null then
    select * into r from public.registrations where id = new.registration_id;
    if found then
      new.full_name := r.full_name;
      new.club_id := r.club_id;
      new.athlete_id := r.athlete_id;
      new.portrait_path := coalesce(r.portrait_path, (select a.portrait_path from public.athletes a where a.id = r.athlete_id));
      new.gender := r.gender;
      new.birth_year := r.birth_year;
    end if;
  end if;
  if new.club_id is not null then
    select c.name into new.club_name from public.clubs c where c.id = new.club_id;
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger tournament_results_fill before insert or update on public.tournament_results
  for each row execute function public.fill_tournament_result();

create policy tournament_results_read on public.tournament_results for select to anon, authenticated using (true);
create policy tournament_results_insert on public.tournament_results for insert to authenticated
  with check (public.has_cap('tournaments'));
create policy tournament_results_update on public.tournament_results for update to authenticated
  using (public.has_cap('tournaments')) with check (public.has_cap('tournaments'));
create policy tournament_results_delete on public.tournament_results for delete to authenticated
  using (public.has_cap('tournaments'));
grant select on public.tournament_results to anon;
grant select, insert, update, delete on public.tournament_results to authenticated;

-- Achievements written from results are tied to the result row.
alter table public.achievements add column result_id uuid references public.tournament_results (id) on delete cascade;
create unique index achievements_result on public.achievements (result_id) where result_id is not null;

create or replace function public.tournament_stats(p_tournament uuid)
returns json language sql stable security definer set search_path = public as $$
  with people as (
    select distinct club_id, lower(btrim(full_name)) as name_key, birth_year, gender
    from public.registrations
    where tournament_id = p_tournament and kind = 'athlete'
  ), coaches as (
    select distinct club_id, lower(btrim(full_name)) as name_key
    from public.registrations
    where tournament_id = p_tournament and kind = 'coach'
  )
  select json_build_object(
    'clubs', (select count(distinct club_id) from public.registrations where tournament_id = p_tournament),
    'male', (select count(*) from people where gender = 'Nam'),
    'female', (select count(*) from people where gender = 'Nữ'),
    'coaches', (select count(*) from coaches),
    'entries', (select count(*) from public.registrations where tournament_id = p_tournament and kind = 'athlete'),
    'by_category', coalesce((select json_object_agg(category, n) from (
        select category, count(*) as n from public.registrations
        where tournament_id = p_tournament and kind = 'athlete' group by category) x), '{}'::json)
  );
$$;

-- ================================================================ belt exams

alter table public.belt_exams
  add column club_id uuid references public.clubs (id) on delete cascade,
  add column status text not null default 'confirmed' check (status in ('proposed', 'confirmed', 'rejected', 'completed')),
  add column results_due timestamptz,
  add column confirmed_at timestamptz,
  add column admin_note text check (admin_note is null or length(admin_note) <= 1000);
create index belt_exams_club on public.belt_exams (club_id);

-- Clubs propose and edit their own exams; only exam managers confirm, set the results
-- window or reject.
create or replace function public.guard_belt_exam()
returns trigger language plpgsql set search_path = public as $$
begin
  if current_user = 'authenticated' and not public.has_cap('exams') then
    if tg_op = 'INSERT' then
      new.club_id := public.current_club_id();
      new.status := 'proposed';
      new.results_due := null;
      new.admin_note := null;
      new.decision_no := null;
    else
      new.club_id := old.club_id;
      new.status := old.status;
      new.results_due := old.results_due;
      new.admin_note := old.admin_note;
      new.decision_no := old.decision_no;
    end if;
  end if;
  if new.status = 'confirmed' and (tg_op = 'INSERT' or old.status is distinct from 'confirmed') then
    new.confirmed_at := now();
  end if;
  return new;
end $$;
create trigger belt_exams_guard before insert or update on public.belt_exams
  for each row execute function public.guard_belt_exam();

alter policy belt_exams_read on public.belt_exams to anon using (status in ('confirmed', 'completed'));
create policy belt_exams_read_signed_in on public.belt_exams for select to authenticated using (
  status in ('confirmed', 'completed') or club_id = public.current_club_id() or public.has_cap('view_exams'));
alter policy belt_exams_admin_insert on public.belt_exams with check (
  public.has_cap('exams')
  or (club_id = public.current_club_id() and public.current_club_scope() = 'full' and status = 'proposed'));
alter policy belt_exams_admin_update on public.belt_exams
  using (public.has_cap('exams')
         or (club_id = public.current_club_id() and public.current_club_scope() = 'full' and status = 'proposed'))
  with check (public.has_cap('exams')
         or (club_id = public.current_club_id() and public.current_club_scope() = 'full' and status = 'proposed'));
alter policy belt_exams_admin_delete on public.belt_exams using (
  public.has_cap('exams')
  or (club_id = public.current_club_id() and public.current_club_scope() = 'full' and status = 'proposed'));

-- Club entries can change while the club's own exam is still a proposal, or while a
-- federation exam is open.
create or replace function public.belt_exam_open(p_exam uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((
    select case
      when e.club_id is not null then e.status = 'proposed' and e.club_id = public.current_club_id()
      else e.status = 'confirmed' and (e.registration_deadline is null or now() <= e.registration_deadline)
    end
    from public.belt_exams e where e.id = p_exam), false);
$$;

alter policy belt_exam_entries_read on public.belt_exam_entries
  using (public.has_cap('view_exams') or club_id = public.current_club_id());
alter policy belt_exam_entries_insert on public.belt_exam_entries with check (
  public.has_cap('exams') or (public.can_access_club(club_id) and public.belt_exam_open(exam_id)));
alter policy belt_exam_entries_update on public.belt_exam_entries
  using (public.has_cap('exams') or (public.can_access_club(club_id) and public.belt_exam_open(exam_id)))
  with check (public.has_cap('exams') or (public.can_access_club(club_id) and public.belt_exam_open(exam_id)));
alter policy belt_exam_entries_delete on public.belt_exam_entries using (
  public.has_cap('exams') or (public.can_access_club(club_id) and public.belt_exam_open(exam_id)));

create or replace function public.guard_exam_entry()
returns trigger language plpgsql set search_path = public as $$
begin
  if current_user = 'authenticated' and not public.has_cap('exams')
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

create or replace function public.exam_stats(p_exam uuid)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'clubs', count(distinct club_id),
    'entries', count(*),
    'male', count(*) filter (where gender = 'Nam'),
    'female', count(*) filter (where gender = 'Nữ'),
    'passed', count(*) filter (where result = 'passed'),
    'failed', count(*) filter (where result = 'failed'),
    'by_belt', coalesce((select json_object_agg(target_belt, n) from (
        select target_belt, count(*) as n from public.belt_exam_entries
        where exam_id = p_exam group by target_belt) x), '{}'::json)
  )
  from public.belt_exam_entries where exam_id = p_exam;
$$;

-- ================================================================ certificates (QR)

create table public.certificates (
  id uuid primary key default gen_random_uuid(),
  code text not null unique default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12)),
  kind text not null check (kind in ('tournament', 'belt')),
  source_id uuid not null,
  athlete_id uuid references public.athletes (id) on delete set null,
  club_id uuid references public.clubs (id) on delete set null,
  full_name text not null,
  gender text,
  birth_year int,
  club_name text,
  portrait_path text,
  event_name text not null,
  event_date date,
  detail text not null,
  issuer text not null default 'Liên đoàn Karate tỉnh Lâm Đồng',
  issued_on date not null default current_date,
  signer_name text,
  signer_title text,
  revoked boolean not null default false,
  created_at timestamptz not null default now(),
  unique (kind, source_id)
);
alter table public.certificates enable row level security;
create index certificates_club on public.certificates (club_id);
create policy certificates_read on public.certificates for select to authenticated using (
  public.has_cap('view_profiles') or public.has_cap('view_tournaments') or public.has_cap('view_exams')
  or club_id = public.current_club_id());
grant select on public.certificates to authenticated;

alter table public.federation_info
  add column zalo text check (zalo is null or length(zalo) <= 300),
  add column signer_name text check (signer_name is null or length(signer_name) <= 120),
  add column signer_title text check (signer_title is null or length(signer_title) <= 120);

-- Public page behind the QR code.
create or replace function public.verify_certificate(p_code text)
returns table (code text, kind text, full_name text, gender text, birth_year int, club_name text,
               portrait_path text, event_name text, event_date date, detail text, issuer text,
               issued_on date, signer_name text, signer_title text, revoked boolean)
language sql stable security definer set search_path = public as $$
  select c.code, c.kind, c.full_name, c.gender, c.birth_year, c.club_name, c.portrait_path, c.event_name,
         c.event_date, c.detail, c.issuer, c.issued_on,
         coalesce(c.signer_name, f.signer_name), coalesce(c.signer_title, f.signer_title), c.revoked
  from public.certificates c
  left join public.federation_info f on f.id = 1
  where c.code = upper(btrim(p_code));
$$;

-- Writes medals into member profiles and issues one certificate per result row.
create or replace function public.publish_tournament_results(p_tournament uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  t public.tournaments;
  f public.federation_info;
  r public.tournament_results;
  v_medal text;
  n int := 0;
begin
  if not public.has_cap('tournaments') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select * into t from public.tournaments where id = p_tournament;
  if not found then
    raise exception 'tournament_not_found' using errcode = 'P0001';
  end if;
  select * into f from public.federation_info where id = 1;

  for r in select * from public.tournament_results where tournament_id = p_tournament loop
    v_medal := case r.place when 1 then 'gold' when 2 then 'silver' else 'bronze' end;
    if r.athlete_id is not null then
      insert into public.achievements (athlete_id, club_id, tournament_id, event_name, category, medal, achieved_on, verified, result_id)
      values (r.athlete_id, r.club_id, p_tournament, t.name, r.category, v_medal, t.start_date, true, r.id)
      on conflict (result_id) where result_id is not null do update
        set athlete_id = excluded.athlete_id, event_name = excluded.event_name, category = excluded.category,
            medal = excluded.medal, achieved_on = excluded.achieved_on, verified = true;
    end if;
    insert into public.certificates (kind, source_id, athlete_id, club_id, full_name, gender, birth_year, club_name,
                                     portrait_path, event_name, event_date, detail, signer_name, signer_title)
    values ('tournament', r.id, r.athlete_id, r.club_id, r.full_name, r.gender, r.birth_year, r.club_name,
            r.portrait_path, t.name, t.start_date,
            (case r.place when 1 then 'Huy chương Vàng' when 2 then 'Huy chương Bạc' else 'Huy chương Đồng' end)
              || ' – ' || r.category,
            f.signer_name, f.signer_title)
    on conflict (kind, source_id) do update
      set athlete_id = excluded.athlete_id, club_id = excluded.club_id, full_name = excluded.full_name,
          gender = excluded.gender, birth_year = excluded.birth_year, club_name = excluded.club_name,
          portrait_path = excluded.portrait_path, event_name = excluded.event_name, event_date = excluded.event_date,
          detail = excluded.detail, signer_name = excluded.signer_name, signer_title = excluded.signer_title,
          revoked = false;
    n := n + 1;
  end loop;

  update public.tournaments set results_published_at = now() where id = p_tournament;
  insert into public.notifications (club_id, title, body, page)
  select distinct r2.club_id, 'Kết quả giải đã cập nhật vào hồ sơ thành viên', t.name, 'tournaments'
  from public.tournament_results r2 where r2.tournament_id = p_tournament and r2.club_id is not null;
  return n;
end $$;

-- Writes the new belt of every passed member and issues one certificate per pass.
create or replace function public.publish_exam_results(p_exam uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  e public.belt_exams;
  f public.federation_info;
  r record;
  n int := 0;
begin
  if not public.has_cap('exams') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select * into e from public.belt_exams where id = p_exam;
  if not found then
    raise exception 'exam_not_found' using errcode = 'P0001';
  end if;
  select * into f from public.federation_info where id = 1;

  for r in
    select en.*, a.portrait_path, c.name as club_name
    from public.belt_exam_entries en
    left join public.athletes a on a.id = en.athlete_id
    left join public.clubs c on c.id = en.club_id
    where en.exam_id = p_exam and en.result = 'passed'
  loop
    if r.athlete_id is not null then
      update public.athletes set belt_rank = r.target_belt
       where id = r.athlete_id and belt_rank is distinct from r.target_belt;
    end if;
    insert into public.certificates (kind, source_id, athlete_id, club_id, full_name, gender, birth_year, club_name,
                                     portrait_path, event_name, event_date, detail, signer_name, signer_title)
    values ('belt', r.id, r.athlete_id, r.club_id, r.full_name, r.gender, r.birth_year, r.club_name,
            r.portrait_path, e.name, e.exam_date, 'Đạt ' || r.target_belt, f.signer_name, f.signer_title)
    on conflict (kind, source_id) do update
      set athlete_id = excluded.athlete_id, club_id = excluded.club_id, full_name = excluded.full_name,
          gender = excluded.gender, birth_year = excluded.birth_year, club_name = excluded.club_name,
          portrait_path = excluded.portrait_path, event_name = excluded.event_name, event_date = excluded.event_date,
          detail = excluded.detail, signer_name = excluded.signer_name, signer_title = excluded.signer_title,
          revoked = false;
    n := n + 1;
  end loop;

  update public.certificates c set revoked = true
   where c.kind = 'belt'
     and c.source_id in (select id from public.belt_exam_entries where exam_id = p_exam and result <> 'passed');
  update public.belt_exams set status = 'completed' where id = p_exam;
  return n;
end $$;

-- A deleted result / exam entry revokes its certificate (the QR page then says so).
create or replace function public.drop_certificate()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.certificates set revoked = true
   where source_id = old.id and kind = case tg_table_name when 'tournament_results' then 'tournament' else 'belt' end;
  return old;
end $$;
create trigger tournament_results_drop_certificate after delete on public.tournament_results
  for each row execute function public.drop_certificate();
create trigger belt_exam_entries_drop_certificate after delete on public.belt_exam_entries
  for each row execute function public.drop_certificate();

-- ================================================================ board (BCH) members

create table public.board_members (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (length(btrim(full_name)) between 1 and 120),
  title text check (title is null or length(title) <= 120),
  workplace text check (workplace is null or length(workplace) <= 200),
  phone text check (phone is null or length(phone) <= 30),
  photo_path text,
  sort_order int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.board_members enable row level security;
create trigger board_members_touch before update on public.board_members
  for each row execute function public.touch_updated_at();
create policy board_members_master_read on public.board_members for select to authenticated using (public.is_master());
create policy board_members_master_insert on public.board_members for insert to authenticated with check (public.is_master());
create policy board_members_master_update on public.board_members for update to authenticated
  using (public.is_master()) with check (public.is_master());
create policy board_members_master_delete on public.board_members for delete to authenticated using (public.is_master());
grant select, insert, update, delete on public.board_members to authenticated;

-- Public list; phone numbers only for coach accounts and staff.
create or replace function public.board_list()
returns table (id uuid, full_name text, title text, workplace text, phone text, photo_path text, sort_order int)
language sql stable security definer set search_path = public as $$
  select b.id, b.full_name, b.title, b.workplace,
         case when public.can_see_phones() then b.phone end,
         b.photo_path, b.sort_order
  from public.board_members b
  order by b.sort_order, b.full_name;
$$;

-- ================================================================ member search (public)

create or replace function public.fold_vi(p text)
returns text language sql immutable as $$
  select translate(lower(coalesce(p, '')),
    'áÁàÀảẢãÃạẠăĂắẮằẰẳẲẵẴặẶâÂấẤầẦẩẨẫẪậẬéÉèÈẻẺẽẼẹẸêÊếẾềỀểỂễỄệỆíÍìÌỉỈĩĨịỊóÓòÒỏỎõÕọỌôÔốỐồỒổỔỗỖộỘơƠớỚờỜởỞỡỠợỢúÚùÙủỦũŨụỤưƯứỨừỪửỬữỮựỰýÝỳỲỷỶỹỸỵỴđĐ',
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaeeeeeeeeeeeeeeeeeeeeeeiiiiiiiiiioooooooooooooooooooooooooooooooooouuuuuuuuuuuuuuuuuuuuuuyyyyyyyyyydd');
$$;

create or replace function public.search_members(p_query text)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  q text := public.fold_vi(btrim(coalesce(p_query, '')));
  phones boolean := public.can_see_phones();
begin
  if length(q) < 2 then
    return '[]'::json;
  end if;
  q := replace(replace(replace(q, '\', '\\'), '%', '\%'), '_', '\_');
  return coalesce((
    select json_agg(x) from (
      select a.id, a.full_name, a.position, a.position_other, a.birth_year, a.gender, c.name as club_name,
             a.belt_rank, a.portrait_path,
             case when phones then a.phone end as phone,
             coalesce((select json_agg(json_build_object('event_name', h.event_name, 'category', h.category,
                                                         'medal', h.medal, 'achieved_on', h.achieved_on)
                                       order by h.achieved_on desc nulls last)
                       from public.achievements h where h.athlete_id = a.id), '[]'::json) as achievements
      from public.athletes a
      join public.clubs c on c.id = a.club_id
      where public.fold_vi(a.full_name) like '%' || q || '%'
         or public.fold_vi(c.name) like '%' || q || '%'
      order by array_position(array['truong_clb', 'hlv', 'tro_giang', 'vo_sinh', 'khac'], a.position), a.full_name
      limit 40
    ) x), '[]'::json);
end $$;

-- Portraits shown on public pages (search, certificate check, podium) may be signed by anyone.
create or replace function public.is_public_portrait(p_name text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.athletes where portrait_path = p_name)
      or exists (select 1 from public.certificates where portrait_path = p_name)
      or exists (select 1 from public.tournament_results where portrait_path = p_name);
$$;

-- ================================================================ documents

-- Exam result files sent by a club (kind 'other' + this flag + the exam).
alter table public.documents add column is_exam_result boolean not null default false;
alter table public.documents add constraint documents_exam_result_check
  check (not is_exam_result or (exam_id is not null and direction = 'to_federation'));

create or replace function public.can_staff_document(p_kind text, p_write boolean)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_master()
      or (not p_write and public.has_cap('view_documents'))
      or (p_kind in ('exam_application', 'exam_decision', 'exam_result')
          and public.has_cap(case when p_write then 'exams' else 'view_exams' end))
      or (p_kind = 'tournament_list'
          and public.has_cap(case when p_write then 'tournaments' else 'view_tournaments' end));
$$;

alter policy documents_read on public.documents using (
  public.can_staff_document(case when is_exam_result then 'exam_result' else kind end, false)
  or (club_id is not null and club_id = public.current_club_id())
  or (club_id is null and direction = 'to_club' and public.current_club_id() is not null));
alter policy documents_insert on public.documents with check (
  public.can_staff_document(case when is_exam_result then 'exam_result' else kind end, true)
  or (direction = 'to_federation' and club_id = public.current_club_id()));
alter policy documents_delete on public.documents using (
  public.can_staff_document(case when is_exam_result then 'exam_result' else kind end, true)
  or (direction = 'to_federation' and uploaded_by = auth.uid()));

-- Clubs send exam results only inside the window set when the exam was confirmed;
-- tournament-only accounts send tournament lists only.
create or replace function public.guard_document()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  e public.belt_exams;
begin
  if public.is_staff() or new.direction <> 'to_federation' then
    return new;
  end if;
  if public.current_club_scope() = 'tournament' and (new.kind <> 'tournament_list' or new.is_exam_result) then
    raise exception 'tournament_scope_only' using errcode = '42501';
  end if;
  if new.is_exam_result then
    select * into e from public.belt_exams where id = new.exam_id;
    if not found or e.status <> 'confirmed' or e.results_due is null or now() > e.results_due then
      raise exception 'exam_results_closed' using errcode = 'P0001';
    end if;
  end if;
  return new;
end $$;
create trigger documents_guard before insert on public.documents
  for each row execute function public.guard_document();

create or replace function public.can_read_document_file(p_name text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_master()
      or (storage.foldername(p_name))[1] = public.current_club_id()::text
      or ((storage.foldername(p_name))[1] = 'federation' and public.current_club_id() is not null)
      or exists (select 1 from public.documents d
                 where d.file_path = p_name
                   and public.can_staff_document(case when d.is_exam_result then 'exam_result' else d.kind end, false));
$$;

-- ================================================================ news

alter table public.posts add column link_url text
  check (link_url is null or (link_url ~* '^https?://' and length(link_url) <= 500));
alter policy posts_admin_insert on public.posts with check (public.has_cap('news'));
alter policy posts_admin_update on public.posts using (public.has_cap('news')) with check (public.has_cap('news'));
alter policy posts_admin_delete on public.posts using (public.has_cap('news'));
alter policy posts_read on public.posts using (published or public.has_cap('news'));

-- ================================================================ storage

alter policy athlete_files_read on storage.objects using (
  bucket_id = 'athlete-files'
  and (public.can_read_club(public.try_uuid((storage.foldername(name))[1]))
       or public.has_cap('view_tournaments') or public.has_cap('view_exams')));
create policy athlete_files_public_portraits on storage.objects for select to anon, authenticated
  using (bucket_id = 'athlete-files' and public.is_public_portrait(name));
alter policy athlete_files_insert on storage.objects with check (
  bucket_id = 'athlete-files'
  and (public.is_master() or public.has_cap('tournaments')
       or public.try_uuid((storage.foldername(name))[1]) = public.current_club_id()));
alter policy athlete_files_update on storage.objects using (
  bucket_id = 'athlete-files'
  and (public.is_master() or public.has_cap('tournaments')
       or public.try_uuid((storage.foldername(name))[1]) = public.current_club_id()));
alter policy athlete_files_delete on storage.objects using (
  bucket_id = 'athlete-files'
  and (public.is_master() or public.has_cap('tournaments')
       or public.try_uuid((storage.foldername(name))[1]) = public.current_club_id()));

alter policy documents_files_read on storage.objects using (
  bucket_id = 'documents' and public.can_read_document_file(name));
alter policy documents_files_insert on storage.objects with check (
  bucket_id = 'documents'
  and (public.is_master() or public.has_cap('exams') or public.has_cap('tournaments')
       or (storage.foldername(name))[1] = public.current_club_id()::text));

-- Public media also holds board photos, card templates and tournament regulations.
alter policy public_media_admin_insert on storage.objects with check (
  bucket_id = 'public-media' and (public.has_cap('news') or public.has_cap('tournaments')));
alter policy public_media_admin_update on storage.objects using (
  bucket_id = 'public-media' and (public.has_cap('news') or public.has_cap('tournaments')));
alter policy public_media_admin_delete on storage.objects using (
  bucket_id = 'public-media' and (public.has_cap('news') or public.has_cap('tournaments')));

-- ================================================================ notifications

create table public.notifications (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  cap text,
  club_id uuid references public.clubs (id) on delete cascade,
  broadcast boolean not null default false,
  title text not null check (length(title) <= 200),
  body text check (body is null or length(body) <= 500),
  page text check (page is null or length(page) <= 40),
  check (cap is not null or club_id is not null or broadcast)
);
alter table public.notifications enable row level security;
create index notifications_recent on public.notifications (created_at desc);
create policy notifications_read on public.notifications for select to authenticated using (
  (cap is not null and public.has_cap(cap))
  or (club_id is not null and club_id = public.current_club_id())
  or (broadcast and public.current_club_id() is not null));
grant select on public.notifications to authenticated;

create table public.notification_reads (
  notification_id bigint not null references public.notifications (id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (notification_id, user_id)
);
alter table public.notification_reads enable row level security;
create policy notification_reads_own_read on public.notification_reads for select to authenticated using (user_id = auth.uid());
create policy notification_reads_own_insert on public.notification_reads for insert to authenticated with check (user_id = auth.uid());
grant select, insert on public.notification_reads to authenticated;

create or replace function public.notify(p_cap text, p_club uuid, p_title text, p_body text, p_page text,
                                         p_broadcast boolean default false)
returns void language sql security definer set search_path = public as $$
  insert into public.notifications (cap, club_id, broadcast, title, body, page)
  values (p_cap, p_club, p_broadcast, left(p_title, 200), left(p_body, 500), p_page);
$$;

create or replace function public.notify_belt_exam()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_club text;
begin
  if new.club_id is null then
    return new;
  end if;
  select name into v_club from public.clubs where id = new.club_id;
  if tg_op = 'INSERT' then
    perform public.notify('exams', null, coalesce(v_club, 'Câu lạc bộ') || ' đề nghị tổ chức kỳ thi thăng đai',
                          new.name || ' · ngày ' || to_char(new.exam_date, 'DD/MM/YYYY'), 'exams');
  elsif new.status is distinct from old.status then
    if new.status = 'confirmed' then
      perform public.notify(null, new.club_id, 'Kỳ thi thăng đai đã được xác nhận',
        new.name || coalesce(' · hạn gửi kết quả ' || to_char(new.results_due at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY'), ''),
        'exams');
    elsif new.status = 'rejected' then
      perform public.notify(null, new.club_id, 'Kỳ thi thăng đai chưa được duyệt',
                            new.name || coalesce(' · ' || new.admin_note, ''), 'exams');
    elsif new.status = 'completed' then
      perform public.notify(null, new.club_id, 'Kết quả thi thăng đai đã cập nhật vào hồ sơ thành viên', new.name, 'exams');
    end if;
  elsif new.status = 'confirmed' and new.results_due is distinct from old.results_due then
    perform public.notify(null, new.club_id, 'Hạn gửi kết quả thi thăng đai đã thay đổi',
      new.name || coalesce(' · đến ' || to_char(new.results_due at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY'), ''), 'exams');
  end if;
  return new;
end $$;
create trigger belt_exams_notify after insert or update on public.belt_exams
  for each row execute function public.notify_belt_exam();

create or replace function public.notify_document()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_club text;
  v_cap text;
  v_kind text := case when new.is_exam_result then 'exam_result' else new.kind end;
begin
  if new.direction = 'to_federation' then
    select name into v_club from public.clubs where id = new.club_id;
    v_cap := case
      when v_kind in ('exam_application', 'exam_decision', 'exam_result') then 'exams'
      when v_kind = 'tournament_list' then 'tournaments'
      else 'view_documents' end;
    perform public.notify(v_cap, null,
      coalesce(v_club, 'Câu lạc bộ') || ' gửi ' || case v_kind
        when 'exam_application' then 'đơn đăng ký thi thăng đai'
        when 'exam_result' then 'file kết quả thi thăng đai'
        when 'tournament_list' then 'danh sách thi đấu có chữ ký'
        else 'văn bản mới' end,
      new.title,
      case v_cap when 'exams' then 'exams' when 'tournaments' then 'tournaments' else 'documents' end);
  else
    perform public.notify(null, new.club_id, 'Liên đoàn gửi văn bản mới', new.title, 'documents', new.club_id is null);
  end if;
  return new;
end $$;
create trigger documents_notify after insert on public.documents
  for each row execute function public.notify_document();

create or replace function public.notify_club_member()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.notify('clubs', null, 'Tài khoản câu lạc bộ mới: ' || new.full_name,
    (select name from public.clubs where id = new.club_id) || ' · ' || case
      when new.scope = 'tournament' then 'chỉ giải đấu'
      when new.position = 'truong_clb' then 'Trưởng CLB'
      when new.position = 'tro_giang' then 'Trợ giảng'
      else 'Huấn luyện viên' end,
    'admin');
  return new;
end $$;
create trigger club_members_notify after insert on public.club_members
  for each row execute function public.notify_club_member();

create or replace function public.notify_registration()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.registrations r
                 where r.tournament_id = new.tournament_id and r.club_id = new.club_id and r.id <> new.id) then
    perform public.notify('tournaments', null,
      (select name from public.clubs where id = new.club_id) || ' bắt đầu đăng ký thi đấu',
      (select name from public.tournaments where id = new.tournament_id), 'tournaments');
  end if;
  return new;
end $$;
create trigger registrations_notify after insert on public.registrations
  for each row execute function public.notify_registration();

-- ================================================================ privileges

revoke execute on function public.can_staff_document(text, boolean) from public, anon;
revoke execute on function public.can_read_document_file(text) from public, anon;
revoke execute on function public.rename_tournament_category(uuid, text, text) from public, anon;
revoke execute on function public.publish_tournament_results(uuid) from public, anon;
revoke execute on function public.publish_exam_results(uuid) from public, anon;
grant execute on function public.can_staff_document(text, boolean) to authenticated;
grant execute on function public.can_read_document_file(text) to authenticated;
grant execute on function public.rename_tournament_category(uuid, text, text) to authenticated;
grant execute on function public.publish_tournament_results(uuid) to authenticated;
grant execute on function public.publish_exam_results(uuid) to authenticated;

-- Only triggers and RPCs call this.
revoke execute on function public.notify(text, uuid, text, text, text, boolean) from public, anon, authenticated;

-- Public RPCs.
grant execute on function public.board_list() to anon, authenticated;
grant execute on function public.search_members(text) to anon, authenticated;
grant execute on function public.verify_certificate(text) to anon, authenticated;
grant execute on function public.exam_stats(uuid) to anon, authenticated;
grant execute on function public.is_public_portrait(text) to anon, authenticated;
grant execute on function public.fold_vi(text) to anon, authenticated;
