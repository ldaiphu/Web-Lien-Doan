-- Federation update from "Cải thiện và chỉnh sửa trang web liên đoàn" (part 1):
-- staff roles (2 masters + BCH, kế toán, truyền thông, thư ký giải, tổng thư ký),
-- club account positions and tournament-only codes, member positions,
-- up to 3 certificate images, tournament category ages / files / coach registrations.

-- ================================================================ staff roles

-- The legacy role column keeps master / viewer; a non-master's federation duty
-- (BCH, kế toán, truyền thông, thư ký giải, tổng thư ký) lives in duty.
alter table public.admins
  add column duty text check (duty in ('bch', 'ke_toan', 'truyen_thong', 'thu_ky_giai', 'tong_thu_ky')),
  add column master_slot smallint unique check (master_slot in (1, 2));

-- Masters take the free slot (Master 1 / Master 2); a third master is refused.
create or replace function public.assign_master_slot()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.role = 'master' then
    if new.master_slot is null then
      select s into new.master_slot from generate_series(1, 2) s
       where not exists (select 1 from public.admins a where a.master_slot = s and a.user_id <> new.user_id)
       order by s limit 1;
      if new.master_slot is null then
        raise exception 'max_masters' using errcode = 'P0001';
      end if;
    end if;
  else
    new.master_slot := null;
    new.duty := coalesce(new.duty, 'tong_thu_ky');
  end if;
  return new;
end $$;
create trigger admins_master_slot before insert or update on public.admins
  for each row execute function public.assign_master_slot();

-- Effective staff role: master, or the duty of a lower account.
create or replace function public.staff_role()
returns text language sql stable security definer set search_path = public as $$
  select case when a.role = 'master' then 'master' else coalesce(a.duty, 'tong_thu_ky') end
  from public.admins a where a.user_id = auth.uid();
$$;

-- Master: everything. Other roles: the capabilities listed in the Word file.
create or replace function public.has_cap(p_cap text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(r = 'master' or case p_cap
      when 'tournaments' then r in ('ke_toan', 'thu_ky_giai')
      when 'exams' then r = 'ke_toan'
      when 'news' then r = 'truyen_thong'
      when 'achievements' then r = 'thu_ky_giai'
      when 'export' then r in ('ke_toan', 'tong_thu_ky')
      when 'view_profiles' then r in ('bch', 'tong_thu_ky', 'ke_toan', 'thu_ky_giai')
      when 'view_tournaments' then r in ('ke_toan', 'thu_ky_giai', 'tong_thu_ky')
      when 'view_exams' then r in ('ke_toan', 'tong_thu_ky')
      when 'view_documents' then r = 'tong_thu_ky'
      else false
    end, false)
  from (select public.staff_role() as r) x;
$$;

-- "admin" now means a master (supreme rights); kept for the policies that use it.
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid() and role = 'master');
$$;

-- Staff list with master slots (replaces list_staff for the app).
create or replace function public.list_staff_accounts()
returns table (user_id uuid, email text, role text, master_slot smallint, created_at timestamptz, last_sign_in_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_master() then
    raise exception 'not_master' using errcode = 'P0001';
  end if;
  return query
    select a.user_id, u.email::text,
           case when a.role = 'master' then 'master' else coalesce(a.duty, 'tong_thu_ky') end,
           a.master_slot, a.created_at, u.last_sign_in_at
    from public.admins a join auth.users u on u.id = a.user_id
    order by a.master_slot nulls last,
             array_position(array['bch', 'tong_thu_ky', 'ke_toan', 'thu_ky_giai', 'truyen_thong'], a.duty),
             u.email;
end $$;

-- ================================================================ club accounts & codes

alter table public.clubs
  add column tournament_code text check (tournament_code is null or length(tournament_code) between 6 and 64),
  add column tournament_code_expires_at timestamptz;
create unique index clubs_tournament_code_key on public.clubs (tournament_code) where tournament_code is not null;

-- A code opens exactly one club and one scope.
create or replace function public.guard_club_codes()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.access_code is not null and new.access_code = new.tournament_code then
    raise exception 'code_taken' using errcode = 'P0001';
  end if;
  if new.access_code is not null and exists (
       select 1 from public.clubs c where c.tournament_code = new.access_code and c.id <> new.id) then
    raise exception 'code_taken' using errcode = 'P0001';
  end if;
  if new.tournament_code is not null and exists (
       select 1 from public.clubs c where c.access_code = new.tournament_code and c.id <> new.id) then
    raise exception 'code_taken' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger clubs_guard_codes before insert or update on public.clubs
  for each row execute function public.guard_club_codes();

-- Club accounts: position (one trưởng CLB, one HLV, one trợ giảng per club code) or a
-- tournament-only account.
alter table public.club_members
  add column scope text not null default 'full' check (scope in ('full', 'tournament')),
  add column position text default 'hlv' check (position in ('truong_clb', 'hlv', 'tro_giang'));
alter table public.club_members add constraint club_members_position_required check (scope = 'tournament' or position is not null);
create unique index club_members_one_per_position on public.club_members (club_id, position)
  where active and scope = 'full';

create or replace function public.current_club_id()
returns uuid language sql stable security definer set search_path = public as $$
  select coalesce(
    (select m.club_id from public.club_members m where m.user_id = auth.uid() and m.active),
    (select s.club_id
       from public.club_sessions s
       join public.clubs c on c.id = s.club_id
      where s.user_id = auth.uid()
        and ((c.access_code = s.access_code and c.code_expires_at > now())
          or (c.tournament_code = s.access_code and c.tournament_code_expires_at > now())))
  );
$$;

-- 'full' (profiles, exams, documents, tournaments) or 'tournament' (tournament page only).
create or replace function public.current_club_scope()
returns text language sql stable security definer set search_path = public as $$
  select coalesce(
    (select m.scope from public.club_members m where m.user_id = auth.uid() and m.active),
    (select case when c.access_code = s.access_code and c.code_expires_at > now() then 'full' else 'tournament' end
       from public.club_sessions s
       join public.clubs c on c.id = s.club_id
      where s.user_id = auth.uid()
        and ((c.access_code = s.access_code and c.code_expires_at > now())
          or (c.tournament_code = s.access_code and c.tournament_code_expires_at > now())))
  );
$$;

create or replace function public.my_scope()
returns text language sql stable security definer set search_path = public as $$
  select public.current_club_scope();
$$;

-- Change club data: master, or the club itself with a full-scope account.
create or replace function public.can_access_club(p_club uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_master()
      or (p_club is not null and p_club = public.current_club_id() and public.current_club_scope() = 'full');
$$;

-- Read club data: staff allowed to see profiles, or the club itself (any scope).
create or replace function public.can_read_club(p_club uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.has_cap('view_profiles') or (p_club is not null and p_club = public.current_club_id());
$$;

-- Phone numbers of members / board members: coach accounts and staff only.
create or replace function public.can_see_phones()
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_staff() or coalesce(public.current_club_scope() = 'full', false);
$$;

create or replace function public.claim_club(p_code text)
returns table (id uuid, name text, code_expires_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare
  c public.clubs;
  recent int;
  v_code text := btrim(p_code);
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
  where (cl.access_code = v_code and cl.code_expires_at > now())
     or (cl.tournament_code = v_code and cl.tournament_code_expires_at > now());
  if not found then
    insert into public.club_login_attempts (user_id) values (auth.uid());
    return;
  end if;

  insert into public.club_sessions (user_id, club_id, access_code)
  values (auth.uid(), c.id, v_code)
  on conflict (user_id) do update
    set club_id = excluded.club_id, access_code = excluded.access_code, created_at = now();

  return query select c.id, c.name,
    case when c.access_code = v_code then c.code_expires_at else c.tournament_code_expires_at end;
end $$;

-- The signed-in club account (replaces my_coach for the app).
create or replace function public.my_member()
returns json language sql stable security definer set search_path = public as $$
  select json_build_object('club_id', m.club_id, 'club_name', c.name, 'full_name', m.full_name, 'phone', m.phone,
                           'active', m.active, 'position', m.position, 'scope', m.scope)
  from public.club_members m join public.clubs c on c.id = m.club_id
  where m.user_id = auth.uid();
$$;

-- Club accounts for the master (replaces list_coaches for the app).
create or replace function public.list_club_accounts()
returns table (user_id uuid, email text, full_name text, phone text, club_id uuid, active boolean,
               member_position text, scope text, created_at timestamptz, last_sign_in_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_master() then
    raise exception 'not_master' using errcode = 'P0001';
  end if;
  return query
    select m.user_id, u.email::text, m.full_name, m.phone, m.club_id, m.active, m.position, m.scope,
           m.created_at, u.last_sign_in_at
    from public.club_members m join auth.users u on u.id = m.user_id
    order by m.full_name;
end $$;

alter policy club_members_read on public.club_members using (user_id = auth.uid() or public.is_master());

-- ================================================================ members (athletes)

alter table public.athletes
  add column position text not null default 'vo_sinh'
    check (position in ('truong_clb', 'hlv', 'tro_giang', 'vo_sinh', 'khac')),
  add column position_other text check (position_other is null or length(position_other) <= 80),
  add column certificate_paths text[] not null default '{}' check (cardinality(certificate_paths) <= 3);

create index athletes_portrait on public.athletes (portrait_path) where portrait_path is not null;

create or replace function public.overview_stats()
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'athletes', (select count(*) from public.athletes),
    'clubs', (select count(distinct club_id) from public.athletes),
    'certified', (select count(*) from public.athletes
                  where cardinality(certificate_paths) > 0 or certificate_path is not null
                     or nullif(btrim(coalesce(belt_certificate_no, '')), '') is not null)
  );
$$;

-- Achievements: only thư ký giải and masters add / change / remove them.
alter policy achievements_insert on public.achievements with check (public.has_cap('achievements'));
alter policy achievements_update on public.achievements
  using (public.has_cap('achievements')) with check (public.has_cap('achievements'));
alter policy achievements_delete on public.achievements using (public.has_cap('achievements'));

create or replace function public.prepare_achievement()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- Only federation staff (policies above) or federation RPCs write achievements now.
  select a.club_id into new.club_id from public.athletes a where a.id = new.athlete_id;
  new.verified := true;
  return new;
end $$;

-- ================================================================ tournaments

alter table public.tournaments
  add column category_ages jsonb not null default '{}'::jsonb check (jsonb_typeof(category_ages) = 'object'),
  add column regulation_path text,
  add column regulation_name text check (regulation_name is null or length(regulation_name) <= 200),
  add column athlete_card_path text,
  add column coach_card_path text,
  add column results_published_at timestamptz;

alter table public.registrations
  add column kind text not null default 'athlete' check (kind in ('athlete', 'coach'));

create or replace function public.validate_registration()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  t public.tournaments;
begin
  if tg_op = 'INSERT' or new.tournament_id is distinct from old.tournament_id
     or new.category is distinct from old.category or new.kind is distinct from old.kind then
    select * into t from public.tournaments where id = new.tournament_id;
    if not found then
      raise exception 'tournament_not_found' using errcode = 'P0001';
    end if;
    if new.kind = 'athlete' and not (new.category = any (t.categories)) then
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

alter policy tournaments_admin_insert on public.tournaments with check (public.has_cap('tournaments'));
alter policy tournaments_admin_update on public.tournaments
  using (public.has_cap('tournaments')) with check (public.has_cap('tournaments'));
alter policy tournaments_admin_delete on public.tournaments using (public.has_cap('tournaments'));

alter policy registrations_read on public.registrations
  using (public.has_cap('view_tournaments') or club_id = public.current_club_id());
alter policy registrations_insert on public.registrations with check (
  public.has_cap('tournaments') or (club_id = public.current_club_id() and public.tournament_open(tournament_id)));
alter policy registrations_update on public.registrations
  using (public.has_cap('tournaments') or (club_id = public.current_club_id() and public.tournament_open(tournament_id)))
  with check (public.has_cap('tournaments') or (club_id = public.current_club_id() and public.tournament_open(tournament_id)));
alter policy registrations_delete on public.registrations using (
  public.has_cap('tournaments') or (club_id = public.current_club_id() and public.tournament_open(tournament_id)));

revoke execute on function public.has_cap(text) from public, anon;
revoke execute on function public.staff_role() from public, anon;
revoke execute on function public.current_club_scope() from public, anon;
revoke execute on function public.can_read_club(uuid) from public, anon;
revoke execute on function public.can_see_phones() from public, anon;
revoke execute on function public.list_staff_accounts() from public, anon;
revoke execute on function public.list_club_accounts() from public, anon;
revoke execute on function public.my_member() from public, anon;
revoke execute on function public.my_scope() from public, anon;
grant execute on function public.has_cap(text) to authenticated;
grant execute on function public.staff_role() to authenticated;
grant execute on function public.is_master() to authenticated;
grant execute on function public.is_staff() to authenticated;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.current_club_scope() to authenticated;
grant execute on function public.can_read_club(uuid) to authenticated;
grant execute on function public.can_see_phones() to authenticated;
grant execute on function public.list_staff_accounts() to authenticated;
grant execute on function public.list_club_accounts() to authenticated;
grant execute on function public.my_member() to authenticated;
grant execute on function public.my_scope() to authenticated;
