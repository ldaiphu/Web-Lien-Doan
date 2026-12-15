-- Trưởng CLB records instead of personal codes (request of 2026-12-14). The federation (masters and
-- the kế toán: cap club_heads) adds each Trưởng CLB with name and phone, and the person's papers when
-- it has them: CCCD front and back, the application and the founding decision, plus a note. The
-- person then signs up by typing the same name and phone (register-coach v8): no code to send.
-- The user's choices: name + phone are enough (an account that is not verified can do nothing, and
-- the kế toán compares the papers), and records no longer expire.
--
-- The record is the account's "Bản liên đoàn lưu": once linked, its papers show next to the ones the
-- person sends with the profile. Nothing moves: head_paper_copies() reads the linked record for an
-- account that has one, club_head_id_cards for the others, and save_head_paper_copy() writes to the
-- same place. A record saved for a Trưởng CLB who already has an account with that name and phone
-- (and no copy of its own) is linked to it at once. If the account is removed ("Gỡ" deletes its
-- club_members row) or deleted, the record is free again with its papers, so the right person can
-- sign up when someone else took the name and phone.
--
-- head_invites keeps its name and its codes: a code sent before still works (signup_code_info,
-- register-coach), now without an end date; new records get a code too, never shown. A record is
-- free while used_by is null (deleting the account sets it null). Matching ignores case, accents,
-- spaces and punctuation in the name (name_key) and reads the phone by its digits, +84 counting as
-- 0 (phone_key). head_invites_list, create_head_invite and renew_head_invite stay for clients
-- still open on the old version; the app no longer calls them.

-- ================================================================ 1. papers on the record

alter table public.head_invites
  add column id_front_path text
    constraint head_invites_id_front_path_check check (id_front_path is null or id_front_path like 'head-records/%'),
  add column id_back_path text
    constraint head_invites_id_back_path_check check (id_back_path is null or id_back_path like 'head-records/%'),
  add column application_path text
    constraint head_invites_application_path_check check (application_path is null or application_path like 'head-records/%'),
  add column decision_path text
    constraint head_invites_decision_path_check check (decision_path is null or decision_path like 'head-records/%'),
  add column note text
    constraint head_invites_note_check check (note is null or length(note) <= 500),
  add column updated_at timestamptz;

alter table public.head_invites alter column expires_at drop not null;

-- ================================================================ 2. matching

-- The digits of a phone number, with +84 / 84 read as a leading 0 and a missing leading 0 added.
create or replace function public.phone_key(p text)
returns text language sql immutable set search_path = public as $$
  select case
           when d ~ '^84[1-9][0-9]{8}$' then '0' || substr(d, 3)
           when d ~ '^[1-9][0-9]{8}$' then '0' || d
           else d
         end
    from (select regexp_replace(coalesce(p, ''), '[^0-9]', '', 'g') as d) x;
$$;

-- The free record with this name and phone (null: none).
create or replace function public.find_head_invite(p_name text, p_phone text)
returns uuid language sql stable security definer set search_path = public as $$
  select i.id
    from public.head_invites i
   where i.used_by is null
     and length(public.name_key(p_name)) >= 2
     and length(public.phone_key(p_phone)) between 8 and 12
     and public.name_key(i.full_name) = public.name_key(p_name)
     and public.phone_key(i.phone) = public.phone_key(p_phone)
   order by i.created_at
   limit 1;
$$;

-- Step 1 of the sign-up: is this Trưởng CLB in the federation's list? Gives back the name as the
-- federation wrote it. Nothing else of the record (papers, note) ever reaches the person.
create or replace function public.head_signup_match(p_name text, p_phone text)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v_id uuid := public.find_head_invite(p_name, p_phone);
  i public.head_invites;
begin
  if v_id is not null then
    select * into i from public.head_invites h where h.id = v_id;
    return json_build_object('kind', 'head', 'full_name', i.full_name, 'phone', i.phone);
  end if;
  if length(public.phone_key(p_phone)) between 8 and 12 and exists (
       select 1 from public.head_invites h
        where h.used_by is not null
          and public.name_key(h.full_name) = public.name_key(p_name)
          and public.phone_key(h.phone) = public.phone_key(p_phone)) then
    raise exception 'head_already_registered' using errcode = 'P0001';
  end if;
  raise exception 'head_not_found' using errcode = 'P0001';
end $$;

-- ================================================================ 3. the federation's list

create or replace function public.head_records_list()
returns table (id uuid, full_name text, phone text, code text, created_at timestamptz, updated_at timestamptz,
               id_front_path text, id_back_path text, application_path text, decision_path text, note text,
               used_by uuid, used_at timestamptz, used_email text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.has_cap('club_heads') or public.has_cap('view_accounts'), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  return query
    select i.id, i.full_name, i.phone, i.code, i.created_at, i.updated_at,
           i.id_front_path, i.id_back_path, i.application_path, i.decision_path, i.note,
           i.used_by, case when i.used_by is not null then i.used_at end, u.email::text
      from public.head_invites i left join auth.users u on u.id = i.used_by
     order by i.created_at desc;
end $$;

-- Adds (p_id null) or changes a free record. Returns its id, the files it no longer uses (for the
-- app to delete) and, when it was linked at once to a Trưởng CLB account that already had this name
-- and phone, that account's login.
create or replace function public.save_head_invite(p_id uuid, p_name text, p_phone text, p_id_front text, p_id_back text,
                                                   p_application text, p_decision text, p_note text)
returns json language plpgsql security definer set search_path = public as $$
declare
  v_name text := regexp_replace(btrim(coalesce(p_name, '')), '\s+', ' ', 'g');
  v_phone text := nullif(btrim(coalesce(p_phone, '')), '');
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_paths text[] := array[nullif(btrim(coalesce(p_id_front, '')), ''), nullif(btrim(coalesce(p_id_back, '')), ''),
                          nullif(btrim(coalesce(p_application, '')), ''), nullif(btrim(coalesce(p_decision, '')), '')];
  v_old text[] := '{}';
  v_users uuid[];
  v_login text;
  r public.head_invites;
begin
  if not coalesce(public.has_cap('club_heads'), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if length(v_name) not between 2 and 120 or coalesce(length(v_note), 0) > 500 then
    raise exception 'invalid_invite' using errcode = 'P0001';
  end if;
  if v_phone is null or length(v_phone) > 30 or length(public.phone_key(v_phone)) not between 8 and 12 then
    raise exception 'invalid_phone' using errcode = 'P0001';
  end if;
  if p_id is not null then
    select * into r from public.head_invites h where h.id = p_id for update;
    if not found then
      raise exception 'invite_not_found' using errcode = 'P0001';
    end if;
    if r.used_by is not null then
      raise exception 'invite_used' using errcode = 'P0001';
    end if;
    v_old := array[r.id_front_path, r.id_back_path, r.application_path, r.decision_path];
  end if;
  -- one free record per person: sign-up must find exactly one
  if exists (select 1 from public.head_invites h
              where h.used_by is null and h.id is distinct from p_id
                and public.name_key(h.full_name) = public.name_key(v_name)
                and public.phone_key(h.phone) = public.phone_key(v_phone)) then
    raise exception 'head_record_exists' using errcode = 'P0001';
  end if;

  if p_id is null then
    insert into public.head_invites (full_name, phone, code, expires_at, created_by,
                                     id_front_path, id_back_path, application_path, decision_path, note, updated_at)
    values (v_name, v_phone, public.new_head_code(), null, auth.uid(),
            v_paths[1], v_paths[2], v_paths[3], v_paths[4], v_note, now())
    returning * into r;
  else
    update public.head_invites
       set full_name = v_name, phone = v_phone, id_front_path = v_paths[1], id_back_path = v_paths[2],
           application_path = v_paths[3], decision_path = v_paths[4], note = v_note, updated_at = now()
     where id = p_id
    returning * into r;
  end if;

  -- A Trưởng CLB account that already has this name and phone (on the account or in its profile),
  -- with no record and no copy of its own: the record becomes its copy now. Only when exactly one.
  select array_agg(distinct m.user_id) into v_users
    from public.club_members m
    left join public.account_profiles p on p.user_id = m.user_id
   where m.position = 'truong_clb'
     and (public.name_key(m.full_name) = public.name_key(v_name) or public.name_key(p.full_name) = public.name_key(v_name))
     and (public.phone_key(m.phone) = public.phone_key(v_phone) or public.phone_key(p.phone) = public.phone_key(v_phone))
     and not exists (select 1 from public.head_invites h where h.used_by = m.user_id)
     and not exists (select 1 from public.club_head_id_cards k where k.user_id = m.user_id);
  if cardinality(v_users) = 1 then
    update public.head_invites set used_by = v_users[1], used_at = now() where id = r.id;
    select u.email::text into v_login from auth.users u where u.id = v_users[1];
  end if;

  return json_build_object(
    'id', r.id,
    'unused', array(select distinct o from unnest(v_old) o where o is not null and o <> all (array_remove(v_paths, null))),
    'linked_email', v_login);
end $$;

-- ================================================================ 4. "Bản liên đoàn lưu"

-- The federation's copy of each Trưởng CLB's papers: the linked record for an account that has one,
-- else the account's row in club_head_id_cards (masters, chủ tịch, kế toán, tổng thư ký).
create or replace function public.head_paper_copies()
returns table (user_id uuid, id_front_path text, id_back_path text, application_path text, decision_path text,
               note text, updated_at timestamptz, record_id uuid)
language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.has_cap('view_head_records'), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  return query
    select i.used_by, i.id_front_path, i.id_back_path, i.application_path, i.decision_path, i.note,
           coalesce(i.updated_at, i.created_at), i.id
      from public.head_invites i
     where i.used_by is not null
    union all
    select k.user_id, k.id_front_path, k.id_back_path, k.application_path, k.decision_path, k.note, k.updated_at, null
      from public.club_head_id_cards k
     where not exists (select 1 from public.head_invites i where i.used_by = k.user_id);
end $$;

-- Saves the copy of p_user's papers where head_paper_copies() reads it; an empty copy of an account
-- without a record is removed. Returns the files no longer used, for the app to delete.
create or replace function public.save_head_paper_copy(p_user uuid, p_id_front text, p_id_back text,
                                                       p_application text, p_decision text, p_note text)
returns text[] language plpgsql security definer set search_path = public as $$
declare
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_paths text[] := array[nullif(btrim(coalesce(p_id_front, '')), ''), nullif(btrim(coalesce(p_id_back, '')), ''),
                          nullif(btrim(coalesce(p_application, '')), ''), nullif(btrim(coalesce(p_decision, '')), '')];
  v_old text[] := '{}';
  i public.head_invites;
begin
  if not coalesce(public.has_cap('head_records'), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if coalesce(length(v_note), 0) > 500 then
    raise exception 'invalid_invite' using errcode = 'P0001';
  end if;
  select * into i from public.head_invites h where h.used_by = p_user order by h.created_at limit 1 for update;
  if found then
    v_old := array[i.id_front_path, i.id_back_path, i.application_path, i.decision_path];
    update public.head_invites
       set id_front_path = v_paths[1], id_back_path = v_paths[2], application_path = v_paths[3],
           decision_path = v_paths[4], note = v_note, updated_at = now()
     where id = i.id;
  else
    v_old := coalesce((select array[k.id_front_path, k.id_back_path, k.application_path, k.decision_path]
                         from public.club_head_id_cards k where k.user_id = p_user), '{}');
    if array_remove(v_paths, null) = '{}' and v_note is null then
      delete from public.club_head_id_cards k where k.user_id = p_user;
    else
      insert into public.club_head_id_cards (user_id, id_front_path, id_back_path, application_path, decision_path, note)
      values (p_user, v_paths[1], v_paths[2], v_paths[3], v_paths[4], v_note)
      on conflict (user_id) do update
        set id_front_path = excluded.id_front_path, id_back_path = excluded.id_back_path,
            application_path = excluded.application_path, decision_path = excluded.decision_path, note = excluded.note;
    end if;
  end if;
  return array(select distinct o from unnest(v_old) o where o is not null and o <> all (array_remove(v_paths, null)));
end $$;

-- ================================================================ 5. sign-up and removal

-- A personal code sent before keeps working, now without an end date; the rest is unchanged.
create or replace function public.signup_code_info(p_code text)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v_code text := btrim(coalesce(p_code, ''));
  i public.head_invites;
  v_club text;
  v_until timestamptz;
begin
  if length(v_code) not between 6 and 64 then
    raise exception 'invalid_code' using errcode = 'P0001';
  end if;

  select * into i from public.head_invites h where h.code = upper(v_code);
  if found then
    if i.used_by is not null then
      raise exception 'invite_used' using errcode = 'P0001';
    end if;
    return json_build_object('kind', 'head', 'full_name', i.full_name, 'phone', i.phone);
  end if;

  select c.name, c.tournament_code_expires_at into v_club, v_until
    from public.clubs c
   where c.tournament_code = v_code and c.tournament_code_expires_at > now();
  if found then
    return json_build_object('kind', 'tournament', 'club_name', v_club, 'expires_at', v_until);
  end if;

  if exists (select 1 from public.clubs c where c.access_code = v_code) then
    raise exception 'club_code_retired' using errcode = 'P0001';
  end if;
  raise exception 'invalid_code' using errcode = 'P0001';
end $$;

-- An account removed from its club ("Gỡ", or deleted with its login) frees its record, papers kept.
create or replace function public.club_members_free_head_invite()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.head_invites set used_by = null, used_at = null where used_by = old.user_id;
  return old;
end $$;

create trigger club_members_free_head_invite after delete on public.club_members
  for each row execute function public.club_members_free_head_invite();

-- ================================================================ grants

revoke all on function public.phone_key(text) from public, anon, authenticated;
grant execute on function public.phone_key(text) to service_role;
revoke all on function public.find_head_invite(text, text) from public, anon, authenticated;
grant execute on function public.find_head_invite(text, text) to service_role;
revoke all on function public.head_signup_match(text, text) from public;
grant execute on function public.head_signup_match(text, text) to anon, authenticated, service_role;
revoke all on function public.head_records_list() from public, anon;
grant execute on function public.head_records_list() to authenticated, service_role;
revoke all on function public.save_head_invite(uuid, text, text, text, text, text, text, text) from public, anon;
grant execute on function public.save_head_invite(uuid, text, text, text, text, text, text, text) to authenticated, service_role;
revoke all on function public.head_paper_copies() from public, anon;
grant execute on function public.head_paper_copies() to authenticated, service_role;
revoke all on function public.save_head_paper_copy(uuid, text, text, text, text, text) from public, anon;
grant execute on function public.save_head_paper_copy(uuid, text, text, text, text, text) to authenticated, service_role;
revoke all on function public.club_members_free_head_invite() from public, anon, authenticated;
