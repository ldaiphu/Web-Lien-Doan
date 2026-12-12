-- Club heads, second version: request of 2026-12-12 for "CLB & tài khoản", with the user's
-- answers of 2026-12-13.
--   * Club codes no longer make accounts (register-coach refuses them, claim_club ignores them).
--     The federation adds a Trưởng CLB by name and gives that person a personal code (head_invites).
--   * With the code the person creates a Trưởng CLB account that has no club yet
--     (club_members.club_id null). After signing in, the account must fill its own profile
--     (account_profiles: the board's fields, plus CCCD front and back, the application and the
--     founding decision). A master or the kế toán verifies it.
--   * Only then does the Trưởng CLB add clubs. Each founding decision is checked
--     (club_head_links.decision_confirmed_at); the first approved club becomes the account's club.
--   * A Trưởng CLB creates one HLV and one trợ giảng account per club (Edge Function club-staff,
--     which asks can_manage_club_staff* as the caller). They fill the same profile, without papers
--     or verification.
--   * Existing accounts are kept; the app asks them for the profile at their next sign-in, and
--     their clubs keep working meanwhile.
-- The federation's own papers per club (club_head_records, club_head_id_cards, empty on
-- 2026-12-13) are no longer used by the app; their tables stay.

-- ================================================================ 1. accounts without a club yet

alter table public.club_members alter column club_id drop not null;
alter table public.club_members add constraint club_members_club_required
  check (club_id is not null or (scope = 'full' and position = 'truong_clb'));

-- Live body of 2026-12-13, with a left join (no club yet: club_id and club_name null).
create or replace function public.my_member()
returns json language sql stable security definer set search_path = public as $$
  select json_build_object('club_id', m.club_id, 'club_name', c.name, 'full_name', m.full_name, 'phone', m.phone,
                           'active', m.active, 'position', m.position, 'scope', m.scope)
  from public.club_members m left join public.clubs c on c.id = m.club_id
  where m.user_id = auth.uid();
$$;

-- Live body of 2026-12-13; an account without a club says so instead of a null text.
create or replace function public.notify_club_member()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.notify('clubs', null, 'Tài khoản câu lạc bộ mới: ' || new.full_name,
    coalesce((select c.name || case when c.guest then ' (đơn vị ngoài liên đoàn)' else '' end from public.clubs c where c.id = new.club_id),
             'Chưa có câu lạc bộ')
      || ' · ' || case
      when new.scope = 'tournament' then 'chỉ giải đấu'
        || coalesce(' – ' || (select t.name from public.tournaments t where t.id = new.tournament_id), '')
      when new.position = 'truong_clb' then 'Trưởng CLB'
      when new.position = 'tro_giang' then 'Trợ giảng'
      else 'Huấn luyện viên' end,
    'admin');
  return new;
end $$;

-- Club codes no longer open a club: only tournament codes are claimed (live body of 2026-12-13
-- without the access_code branch).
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
  where cl.tournament_code = v_code and cl.tournament_code_expires_at > now();
  if not found then
    insert into public.club_login_attempts (user_id) values (auth.uid());
    return;
  end if;

  insert into public.club_sessions (user_id, club_id, access_code)
  values (auth.uid(), c.id, v_code)
  on conflict (user_id) do update
    set club_id = excluded.club_id, access_code = excluded.access_code, created_at = now();

  return query select c.id, c.name, c.tournament_code_expires_at;
end $$;

-- ================================================================ 2. personal Trưởng CLB codes

create table public.head_invites (
  id uuid primary key default gen_random_uuid(),
  full_name text not null constraint head_invites_name_valid check (length(btrim(full_name)) between 2 and 120),
  phone text constraint head_invites_phone_valid check (phone is null or length(phone) <= 30),
  code text not null constraint head_invites_code_valid check (code ~ '^[A-Z0-9]{8,32}$'),
  expires_at timestamptz not null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  used_by uuid references auth.users (id) on delete set null,
  used_at timestamptz
);
create unique index head_invites_code on public.head_invites (code);
alter table public.head_invites enable row level security;
-- No policy: read and written only by the functions below and register-coach (service role).
revoke all on table public.head_invites from anon, authenticated;
grant all on table public.head_invites to service_role;

-- "TR" + 8 letters or digits without look-alikes, unused by any code.
create or replace function public.new_head_code()
returns text language plpgsql volatile security definer set search_path = public as $$
declare
  chars constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  b bytea;
  v text;
begin
  loop
    b := extensions.gen_random_bytes(8);
    v := 'TR';
    for i in 0..7 loop
      v := v || substr(chars, 1 + get_byte(b, i) % 32, 1);
    end loop;
    exit when not exists (select 1 from public.head_invites h where h.code = v)
      and not exists (select 1 from public.clubs c where c.access_code = v or c.tournament_code = v);
  end loop;
  return v;
end $$;

-- Masters and the kế toán issue codes; the chủ tịch views them.
create or replace function public.head_invites_list()
returns table (id uuid, full_name text, phone text, code text, expires_at timestamptz, created_at timestamptz,
               used_by uuid, used_at timestamptz, used_email text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.has_cap('club_heads') or public.has_cap('view_accounts'), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  return query
    select i.id, i.full_name, i.phone, i.code, i.expires_at, i.created_at, i.used_by, i.used_at, u.email::text
      from public.head_invites i left join auth.users u on u.id = i.used_by
     order by i.created_at desc;
end $$;

create or replace function public.create_head_invite(p_name text, p_phone text, p_days int)
returns json language plpgsql security definer set search_path = public as $$
declare
  v_name text := regexp_replace(btrim(coalesce(p_name, '')), '\s+', ' ', 'g');
  v_phone text := nullif(btrim(coalesce(p_phone, '')), '');
  r public.head_invites;
begin
  if not public.has_cap('club_heads') then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if length(v_name) not between 2 and 120 or coalesce(length(v_phone), 0) > 30 or coalesce(p_days, 0) not between 1 and 90 then
    raise exception 'invalid_invite' using errcode = 'P0001';
  end if;
  insert into public.head_invites (full_name, phone, code, expires_at, created_by)
  values (v_name, v_phone, public.new_head_code(), now() + make_interval(days => p_days), auth.uid())
  returning * into r;
  return row_to_json(r);
end $$;

create or replace function public.renew_head_invite(p_id uuid, p_days int)
returns void language plpgsql security definer set search_path = public as $$
declare
  r public.head_invites;
begin
  if not public.has_cap('club_heads') then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if coalesce(p_days, 0) not between 1 and 90 then
    raise exception 'invalid_invite' using errcode = 'P0001';
  end if;
  select * into r from public.head_invites i where i.id = p_id for update;
  if not found then
    raise exception 'invite_not_found' using errcode = 'P0001';
  end if;
  if r.used_at is not null then
    raise exception 'invite_used' using errcode = 'P0001';
  end if;
  update public.head_invites set expires_at = now() + make_interval(days => p_days) where id = p_id;
end $$;

create or replace function public.delete_head_invite(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_cap('club_heads') then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  delete from public.head_invites where id = p_id;
  if not found then
    raise exception 'invite_not_found' using errcode = 'P0001';
  end if;
end $$;

-- ================================================================ 3. the club accounts' own profiles

create table public.account_profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null,
  birth_year int,
  phone text,
  portrait_path text,
  residence text,
  hometown text,
  ethnicity text,
  religion text,
  education text,
  occupation text,
  workplace text,
  qualification text,
  qualification_paths text[] not null default '{}',
  -- Trưởng CLB only
  id_front_path text,
  id_back_path text,
  application_path text,
  decision_path text,
  status text constraint account_profiles_status_valid check (status is null or status in ('pending', 'approved', 'rejected')),
  review_note text,
  reviewed_by uuid references auth.users (id) on delete set null,
  reviewed_at timestamptz,
  updated_at timestamptz not null default now(),
  constraint account_profiles_fields_valid check (
    length(btrim(full_name)) between 1 and 120
    and (birth_year is null or birth_year between 1900 and 2100)
    and coalesce(length(phone), 0) <= 30
    and coalesce(length(residence), 0) <= 120 and coalesce(length(hometown), 0) <= 120
    and coalesce(length(ethnicity), 0) <= 60 and coalesce(length(religion), 0) <= 60
    and coalesce(length(education), 0) <= 120 and coalesce(length(occupation), 0) <= 160
    and coalesce(length(workplace), 0) <= 200 and coalesce(length(qualification), 0) <= 500
    and coalesce(length(review_note), 0) <= 500
    and cardinality(qualification_paths) <= 5)
);
alter table public.account_profiles enable row level security;

-- The account itself, the federation's viewers (masters, kế toán, tổng thư ký, chủ tịch), and the
-- Trưởng CLB of the club an HLV / trợ giảng account works for.
create or replace function public.can_read_account_profile(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(
    p_user = auth.uid()
    or public.has_cap('club_heads') or public.has_cap('view_head_records') or public.has_cap('view_accounts')
    or exists (select 1 from public.club_members m
                 join public.club_head_links l on l.club_id = m.club_id and l.status = 'approved'
                where m.user_id = p_user and m.scope = 'full' and m.position in ('hlv', 'tro_giang')
                  and l.user_id = auth.uid()),
    false);
$$;

create policy account_profiles_read on public.account_profiles for select to authenticated
  using (public.can_read_account_profile(user_id));
-- Written only by save_my_profile and review_account_profile.
revoke all on table public.account_profiles from anon, authenticated;
grant select on table public.account_profiles to authenticated;
grant all on table public.account_profiles to service_role;

-- A file of the signed-in account's own folder (null: no file).
create or replace function public.profile_path_ok(p_path text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_path is null
      or (p_path like 'profiles/' || auth.uid()::text || '/%' and position('..' in p_path) = 0 and length(p_path) <= 300);
$$;

-- Saves the own profile. A Trưởng CLB needs the four papers; its profile goes (back) to the
-- federation unless it was verified and the name, birth year and papers stayed the same.
-- Returns the files of the old profile no longer used (the app deletes them).
create or replace function public.save_my_profile(p_profile jsonb)
returns text[] language plpgsql security definer set search_path = public as $$
declare
  m public.club_members;
  old public.account_profiles;
  p jsonb := coalesce(p_profile, '{}');
  v_head boolean;
  v_name text := regexp_replace(btrim(coalesce(p->>'full_name', '')), '\s+', ' ', 'g');
  v_year int;
  v_quals text[] := array(select x from jsonb_array_elements_text(coalesce(p->'qualification_paths', '[]')) x where x <> '');
  v_front text := nullif(p->>'id_front_path', '');
  v_back text := nullif(p->>'id_back_path', '');
  v_app text := nullif(p->>'application_path', '');
  v_dec text := nullif(p->>'decision_path', '');
  v_portrait text := nullif(p->>'portrait_path', '');
  v_status text;
  v_new text[];
  v_old text[];
begin
  select * into m from public.club_members x where x.user_id = auth.uid() and x.active and x.scope = 'full';
  if not found then
    raise exception 'not_club_account' using errcode = 'P0001';
  end if;
  v_head := m.position = 'truong_clb';
  begin
    v_year := nullif(p->>'birth_year', '')::int;
  exception when others then
    raise exception 'invalid_profile' using errcode = 'P0001';
  end;
  if length(v_name) not between 1 and 120 or (v_year is not null and v_year not between 1900 and extract(year from now())::int) then
    raise exception 'invalid_profile' using errcode = 'P0001';
  end if;
  if not v_head then
    -- the papers belong to a Trưởng CLB's profile only
    v_front := null; v_back := null; v_app := null; v_dec := null;
  end if;
  if not (public.profile_path_ok(v_portrait) and public.profile_path_ok(v_front) and public.profile_path_ok(v_back)
          and public.profile_path_ok(v_app) and public.profile_path_ok(v_dec))
     or exists (select 1 from unnest(v_quals) q where not public.profile_path_ok(q)) then
    raise exception 'invalid_profile_file' using errcode = 'P0001';
  end if;
  if v_head and (v_front is null or v_back is null or v_app is null or v_dec is null) then
    raise exception 'profile_incomplete' using errcode = 'P0001';
  end if;

  select * into old from public.account_profiles a where a.user_id = auth.uid() for update;
  v_status := case
    when not v_head then null
    when old.status = 'approved'
         and lower(btrim(old.full_name)) = lower(v_name) and old.birth_year is not distinct from v_year
         and old.id_front_path is not distinct from v_front and old.id_back_path is not distinct from v_back
         and old.application_path is not distinct from v_app and old.decision_path is not distinct from v_dec
      then 'approved'
    else 'pending' end;

  insert into public.account_profiles as a (
    user_id, full_name, birth_year, phone, portrait_path, residence, hometown, ethnicity, religion, education,
    occupation, workplace, qualification, qualification_paths, id_front_path, id_back_path, application_path,
    decision_path, status, updated_at)
  values (
    auth.uid(), v_name, v_year, nullif(btrim(coalesce(p->>'phone', '')), ''), v_portrait,
    nullif(btrim(coalesce(p->>'residence', '')), ''), nullif(btrim(coalesce(p->>'hometown', '')), ''),
    nullif(btrim(coalesce(p->>'ethnicity', '')), ''), nullif(btrim(coalesce(p->>'religion', '')), ''),
    nullif(btrim(coalesce(p->>'education', '')), ''), nullif(btrim(coalesce(p->>'occupation', '')), ''),
    nullif(btrim(coalesce(p->>'workplace', '')), ''), nullif(btrim(coalesce(p->>'qualification', '')), ''),
    v_quals, v_front, v_back, v_app, v_dec, v_status, now())
  on conflict (user_id) do update set
    full_name = excluded.full_name, birth_year = excluded.birth_year, phone = excluded.phone,
    portrait_path = excluded.portrait_path, residence = excluded.residence, hometown = excluded.hometown,
    ethnicity = excluded.ethnicity, religion = excluded.religion, education = excluded.education,
    occupation = excluded.occupation, workplace = excluded.workplace, qualification = excluded.qualification,
    qualification_paths = excluded.qualification_paths, id_front_path = excluded.id_front_path,
    id_back_path = excluded.id_back_path, application_path = excluded.application_path,
    decision_path = excluded.decision_path, status = excluded.status,
    review_note = case when excluded.status = 'approved' then a.review_note end,
    reviewed_by = case when excluded.status = 'approved' then a.reviewed_by end,
    reviewed_at = case when excluded.status = 'approved' then a.reviewed_at end,
    updated_at = now();

  -- the account's name and phone follow the profile
  update public.club_members
     set full_name = v_name, phone = coalesce(nullif(btrim(coalesce(p->>'phone', '')), ''), phone)
   where user_id = auth.uid();

  if v_status = 'pending' and old.status is distinct from 'pending' then
    perform public.notify('club_heads', null, 'Hồ sơ Trưởng CLB chờ xác thực',
                          v_name || coalesce(' · ' || (select c.name from public.clubs c where c.id = m.club_id), ''), 'admin');
  end if;

  -- without nulls: "f = any (…)" would be null, never true, for a file that is gone
  v_new := array_remove(array[v_portrait, v_front, v_back, v_app, v_dec] || v_quals, null);
  v_old := array[old.portrait_path, old.id_front_path, old.id_back_path, old.application_path, old.decision_path]
           || coalesce(old.qualification_paths, '{}');
  -- a founding decision a club was sent with stays
  return array(select distinct f from unnest(v_old) f
                where f is not null and not (f = any (v_new))
                  and not exists (select 1 from public.club_head_links l where l.user_id = auth.uid() and l.decision_path = f));
end $$;

-- Masters and the kế toán verify a Trưởng CLB profile, or turn it down with a note.
create or replace function public.review_account_profile(p_user uuid, p_approve boolean, p_note text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_note text := left(nullif(btrim(coalesce(p_note, '')), ''), 500);
  v_club uuid;
  v_name text;
begin
  if not public.has_cap('club_heads') then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  update public.account_profiles
     set status = case when p_approve then 'approved' else 'rejected' end,
         review_note = v_note, reviewed_by = auth.uid(), reviewed_at = now()
   where user_id = p_user and status is not null
   returning full_name into v_name;
  if not found then
    raise exception 'profile_not_found' using errcode = 'P0001';
  end if;
  select m.club_id into v_club from public.club_members m where m.user_id = p_user;
  if v_club is not null then
    perform public.notify(null, v_club,
      case when p_approve then 'Hồ sơ Trưởng CLB đã được xác thực' else 'Hồ sơ Trưởng CLB chưa được xác thực' end,
      coalesce(v_note, v_name), 'athletes');
  end if;
end $$;

-- Every club account with its profile, for the view of club heads and their clubs.
create or replace function public.club_people()
returns table (user_id uuid, email text, full_name text, phone text, club_id uuid, active boolean, member_position text,
               scope text, created_at timestamptz, last_sign_in_at timestamptz, profile jsonb)
language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.has_cap('club_heads') or public.has_cap('view_head_records') or public.has_cap('view_accounts'), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  return query
    select m.user_id, u.email::text, m.full_name, m.phone, m.club_id, m.active, m.position, m.scope, m.created_at,
           u.last_sign_in_at, (select to_jsonb(a) - 'user_id' from public.account_profiles a where a.user_id = m.user_id)
      from public.club_members m join auth.users u on u.id = m.user_id
     where m.scope = 'full'
     order by m.full_name;
end $$;

-- ================================================================ 4. HLV and trợ giảng accounts of a Trưởng CLB

-- The signed-in Trưởng CLB heads [p_club] (an approved link). club-staff asks it as the caller.
create or replace function public.can_manage_club_staff(p_club uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.is_club_head()
    and exists (select 1 from public.club_head_links l
                 where l.user_id = auth.uid() and l.club_id = p_club and l.status = 'approved'), false);
$$;

-- [p_user] is the HLV or trợ giảng account of a club the signed-in Trưởng CLB heads.
create or replace function public.can_manage_club_staff_account(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select m.scope = 'full' and m.position in ('hlv', 'tro_giang') and public.can_manage_club_staff(m.club_id)
                     from public.club_members m where m.user_id = p_user), false);
$$;

-- HLV and trợ giảng accounts of the signed-in Trưởng CLB's clubs, with their profiles.
create or replace function public.my_club_staff()
returns table (user_id uuid, email text, full_name text, phone text, club_id uuid, active boolean, member_position text,
               scope text, created_at timestamptz, last_sign_in_at timestamptz, profile jsonb)
language sql stable security definer set search_path = public as $$
  select m.user_id, u.email::text, m.full_name, m.phone, m.club_id, m.active, m.position, m.scope, m.created_at,
         u.last_sign_in_at, (select to_jsonb(a) - 'user_id' from public.account_profiles a where a.user_id = m.user_id)
    from public.club_members m join auth.users u on u.id = m.user_id
   where public.is_club_head() and m.scope = 'full' and m.position in ('hlv', 'tro_giang')
     and m.club_id in (select l.club_id from public.club_head_links l where l.user_id = auth.uid() and l.status = 'approved')
   order by m.full_name;
$$;

-- ================================================================ 5. founding decisions of the clubs

alter table public.club_head_links
  add column decision_confirmed_at timestamptz,
  add column decision_confirmed_by uuid references auth.users (id) on delete set null;

-- Decision files may also be the PDF / photo files of the profile folder (documents bucket).
create or replace function public.head_file_ok(p_path text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_path is not null
     and (p_path like 'heads/' || auth.uid()::text || '/%' or p_path like 'profiles/' || auth.uid()::text || '/%')
     and position('..' in p_path) = 0 and length(p_path) <= 300;
$$;

-- Live body of 2026-12-13, plus: the profile must be verified first.
create or replace function public.request_head_club(p_name text, p_decision_path text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_name text := regexp_replace(btrim(coalesce(p_name, '')), '\s+', ' ', 'g');
  v_id uuid;
begin
  if not public.is_club_head() then
    raise exception 'not_club_head' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.account_profiles a where a.user_id = auth.uid() and a.status = 'approved') then
    raise exception 'profile_not_approved' using errcode = 'P0001';
  end if;
  if length(v_name) not between 2 and 120 then
    raise exception 'invalid_club_name' using errcode = 'P0001';
  end if;
  if not public.head_file_ok(p_decision_path) then
    raise exception 'invalid_decision_file' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.club_head_links l left join public.clubs c on c.id = l.club_id
              where l.user_id = auth.uid() and l.status = 'approved'
                and lower(coalesce(c.name, l.club_name)) = lower(v_name)) then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.club_head_links l
              where l.user_id = auth.uid() and l.status = 'pending' and lower(btrim(l.club_name)) = lower(v_name)) then
    raise exception 'already_requested' using errcode = 'P0001';
  end if;
  if (select count(*) from public.club_head_links l where l.user_id = auth.uid() and l.status = 'pending') >= 10 then
    raise exception 'too_many_requests' using errcode = 'P0001';
  end if;
  insert into public.club_head_links (user_id, club_name, decision_path, status)
  values (auth.uid(), v_name, p_decision_path, 'pending')
  returning id into v_id;
  return v_id;
end $$;

-- Live body of 2026-12-13, plus: approving confirms the decision it came with, and the first
-- approved club becomes the club of an account that had none.
create or replace function public.review_head_club(p_link uuid, p_approve boolean, p_club uuid default null,
                                                   p_name text default null, p_note text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  l public.club_head_links;
  v_club uuid := p_club;
  v_name text;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if not public.has_cap('club_heads') then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  select * into l from public.club_head_links x where x.id = p_link for update;
  if not found then
    raise exception 'head_link_not_found' using errcode = 'P0001';
  end if;
  if l.status <> 'pending' then
    raise exception 'already_reviewed' using errcode = 'P0001';
  end if;
  if not p_approve then
    update public.club_head_links
       set status = 'rejected', review_note = left(v_note, 500), reviewed_by = auth.uid(), reviewed_at = now()
     where id = p_link;
    return null;
  end if;

  if v_club is null then
    v_name := regexp_replace(btrim(coalesce(nullif(btrim(p_name), ''), l.club_name)), '\s+', ' ', 'g');
    if length(v_name) not between 2 and 120 then
      raise exception 'invalid_club_name' using errcode = 'P0001';
    end if;
    -- clubs_name_ci rejects a name that is already taken: link that club instead.
    insert into public.clubs (name) values (v_name) returning id into v_club;
  else
    select c.name into v_name from public.clubs c where c.id = v_club and not c.guest;
    if not found then
      raise exception 'club_not_found' using errcode = 'P0001';
    end if;
  end if;

  if exists (select 1 from public.club_head_links x where x.user_id = l.user_id and x.club_id = v_club) then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.club_head_links x where x.club_id = v_club and x.status = 'approved')
     or exists (select 1 from public.club_members m
                 where m.club_id = v_club and m.active and m.scope = 'full' and m.position = 'truong_clb'
                   and m.user_id <> l.user_id) then
    raise exception 'club_has_head' using errcode = 'P0001';
  end if;

  update public.club_head_links
     set club_id = v_club, club_name = v_name, status = 'approved', review_note = left(v_note, 500),
         reviewed_by = auth.uid(), reviewed_at = now(),
         decision_confirmed_at = case when l.decision_path is not null then now() end,
         decision_confirmed_by = case when l.decision_path is not null then auth.uid() end
   where id = p_link;

  -- the account's first club
  if exists (select 1 from public.club_members m where m.user_id = l.user_id and m.club_id is null) then
    perform set_config('app.head_switch', 'on', true);
    update public.club_members set club_id = v_club where user_id = l.user_id and club_id is null;
    perform set_config('app.head_switch', '', true);
  end if;
  return v_club;
end $$;

-- Live body of 2026-12-13, plus: a new file waits for a new confirmation.
create or replace function public.set_head_club_decision(p_link uuid, p_decision_path text)
returns text language plpgsql security definer set search_path = public as $$
declare
  v_old text;
  v_name text;
begin
  if not public.is_club_head() then
    raise exception 'not_club_head' using errcode = 'P0001';
  end if;
  if not public.head_file_ok(p_decision_path) then
    raise exception 'invalid_decision_file' using errcode = 'P0001';
  end if;
  select l.decision_path, l.club_name into v_old, v_name
    from public.club_head_links l where l.id = p_link and l.user_id = auth.uid() for update;
  if not found then
    raise exception 'head_link_not_found' using errcode = 'P0001';
  end if;
  update public.club_head_links
     set decision_path = p_decision_path, decision_confirmed_at = null, decision_confirmed_by = null
   where id = p_link;
  perform public.notify('club_heads', null, 'Quyết định thành lập CLB chờ xác nhận', v_name, 'admin');
  -- the profile's decision file stays
  if exists (select 1 from public.account_profiles a where a.user_id = auth.uid() and a.decision_path = v_old) then
    return null;
  end if;
  return v_old;
end $$;

-- Live body of 2026-12-13, plus: a decision file the profile still uses is kept.
create or replace function public.remove_head_club(p_link uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  l public.club_head_links;
begin
  select * into l from public.club_head_links x where x.id = p_link and x.user_id = auth.uid();
  if not found then
    raise exception 'head_link_not_found' using errcode = 'P0001';
  end if;
  if l.club_id is not null and l.club_id = (select m.club_id from public.club_members m where m.user_id = auth.uid()) then
    raise exception 'head_current_club' using errcode = 'P0001';
  end if;
  delete from public.club_head_links where id = p_link;
  if exists (select 1 from public.account_profiles a where a.user_id = auth.uid() and a.decision_path = l.decision_path)
     or exists (select 1 from public.club_head_links x where x.user_id = auth.uid() and x.decision_path = l.decision_path) then
    return null;
  end if;
  return l.decision_path;
end $$;

-- Masters and the kế toán confirm a club's founding decision, or turn it down with a note.
create or replace function public.confirm_head_decision(p_link uuid, p_confirm boolean, p_note text)
returns void language plpgsql security definer set search_path = public as $$
declare
  l public.club_head_links;
  v_note text := left(nullif(btrim(coalesce(p_note, '')), ''), 500);
begin
  if not public.has_cap('club_heads') then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  select * into l from public.club_head_links x where x.id = p_link for update;
  if not found then
    raise exception 'head_link_not_found' using errcode = 'P0001';
  end if;
  if l.decision_path is null then
    raise exception 'decision_missing' using errcode = 'P0001';
  end if;
  update public.club_head_links
     set decision_confirmed_at = case when p_confirm then now() end,
         decision_confirmed_by = case when p_confirm then auth.uid() end,
         review_note = case when p_confirm then review_note else v_note end
   where id = p_link;
  if not p_confirm and l.status = 'approved' and l.club_id is not null then
    perform public.notify(null, l.club_id, 'Quyết định thành lập ' || l.club_name || ' chưa được xác nhận',
                          coalesce(v_note, 'Hãy tải lại quyết định thành lập ở mục "Câu lạc bộ của tôi".'), 'athletes');
  end if;
end $$;

-- Live bodies of 2026-12-13 plus decision_confirmed_at (a new column needs the functions dropped).
-- The reviewers' list is also read by the tổng thư ký (view_head_records).
drop function public.list_head_clubs();
create function public.list_head_clubs()
returns table (id uuid, user_id uuid, email text, full_name text, phone text, current_club_id uuid, club_id uuid,
               club_name text, decision_path text, status text, review_note text, reviewed_at timestamptz,
               created_at timestamptz, decision_confirmed_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.has_cap('club_heads') or public.has_cap('view_accounts') or public.has_cap('view_head_records'), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  return query
    select l.id, l.user_id, u.email::text, m.full_name, m.phone, m.club_id, l.club_id,
           coalesce(c.name, l.club_name), l.decision_path, l.status, l.review_note, l.reviewed_at, l.created_at,
           l.decision_confirmed_at
      from public.club_head_links l
      join public.club_members m on m.user_id = l.user_id
      join auth.users u on u.id = l.user_id
      left join public.clubs c on c.id = l.club_id
     order by m.full_name, l.created_at;
end $$;

drop function public.my_head_clubs();
create function public.my_head_clubs()
returns table (id uuid, club_id uuid, club_name text, decision_path text, status text, review_note text,
               is_current boolean, reviewed_at timestamptz, created_at timestamptz, decision_confirmed_at timestamptz)
language sql stable security definer set search_path = public as $$
  select l.id, l.club_id, coalesce(c.name, l.club_name), l.decision_path, l.status, l.review_note,
         coalesce(l.club_id = m.club_id, false), l.reviewed_at, l.created_at, l.decision_confirmed_at
    from public.club_head_links l
    left join public.clubs c on c.id = l.club_id
    left join public.club_members m on m.user_id = l.user_id
   where l.user_id = auth.uid()
   order by coalesce(l.club_id = m.club_id, false) desc, l.created_at;
$$;

-- ================================================================ 6. profile files (documents bucket)

-- documents/profiles/<user id>/: read like the profile, written by the account itself; the SELECT
-- policy also lets the storage API delete (DELETE … RETURNING).
create policy documents_profiles_read on storage.objects for select to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'profiles'
         and coalesce(public.can_read_account_profile(public.try_uuid((storage.foldername(name))[2])), false));
create policy documents_profiles_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'documents' and (storage.foldername(name))[1] = 'profiles'
              and (storage.foldername(name))[2] = auth.uid()::text
              and exists (select 1 from public.club_members m where m.user_id = auth.uid() and m.active and m.scope = 'full'));
create policy documents_profiles_delete on storage.objects for delete to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'profiles'
         and ((storage.foldername(name))[2] = auth.uid()::text or public.is_master()));

-- ================================================================ privileges

revoke execute on function public.new_head_code() from public, anon, authenticated;
revoke execute on function public.profile_path_ok(text) from public, anon, authenticated;
do $$
declare
  f text;
begin
  foreach f in array array[
    'public.head_invites_list()', 'public.create_head_invite(text, text, int)', 'public.renew_head_invite(uuid, int)',
    'public.delete_head_invite(uuid)', 'public.can_read_account_profile(uuid)', 'public.save_my_profile(jsonb)',
    'public.review_account_profile(uuid, boolean, text)', 'public.club_people()', 'public.can_manage_club_staff(uuid)',
    'public.can_manage_club_staff_account(uuid)', 'public.my_club_staff()', 'public.confirm_head_decision(uuid, boolean, text)',
    'public.list_head_clubs()', 'public.my_head_clubs()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
