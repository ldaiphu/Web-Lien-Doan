-- A Trưởng CLB sends the club together with the profile, so the office checks both at once.
-- request_head_club also takes an account whose profile still waits; review_head_club approves a
-- club only once that profile is verified.
-- The application and the founding decision may be reported lost (account_profiles.lost_papers):
-- save_my_profile and request_head_club then go without that file. The rest of the bodies is unchanged.

alter table public.account_profiles
  add column lost_papers text[] not null default '{}'
    constraint account_profiles_lost_papers_valid check (lost_papers <@ array['application', 'decision']);
comment on column public.account_profiles.lost_papers is
  'Papers a Trưởng CLB reports lost instead of sending: application, decision';

create or replace function public.request_head_club(p_name text, p_decision_path text)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_name text := regexp_replace(btrim(coalesce(p_name, '')), '\s+', ' ', 'g');
  v_id uuid;
begin
  if not public.is_club_head() then
    raise exception 'not_club_head' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.account_profiles a
                  where a.user_id = auth.uid() and a.status in ('approved', 'pending')) then
    raise exception 'profile_not_approved' using errcode = 'P0001';
  end if;
  if length(v_name) not between 2 and 120 then
    raise exception 'invalid_club_name' using errcode = 'P0001';
  end if;
  -- without a file only when the profile reports the founding decision lost
  if p_decision_path is null then
    if not exists (select 1 from public.account_profiles a
                    where a.user_id = auth.uid() and 'decision' = any (a.lost_papers)) then
      raise exception 'invalid_decision_file' using errcode = 'P0001';
    end if;
  elsif not public.head_file_ok(p_decision_path) then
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
end $function$;

create or replace function public.review_head_club(p_link uuid, p_approve boolean, p_club uuid default null::uuid, p_name text default null::text, p_note text default null::text)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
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
  if not exists (select 1 from public.account_profiles a where a.user_id = l.user_id and a.status = 'approved') then
    raise exception 'head_profile_first' using errcode = 'P0001';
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
end $function$;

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
  v_lost text[];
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
  -- the application and the founding decision may be reported lost instead of sent
  v_lost := case when v_head then array(
    select x from unnest(array['application', 'decision']) x
     where coalesce(p->'lost_papers', '[]') ? x
       and case x when 'application' then v_app is null else v_dec is null end) else '{}' end;
  if v_head and (v_front is null or v_back is null
                 or (v_app is null and not ('application' = any (v_lost)))
                 or (v_dec is null and not ('decision' = any (v_lost)))) then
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
    decision_path, lost_papers, status, updated_at)
  values (
    auth.uid(), v_name, v_year, nullif(btrim(coalesce(p->>'phone', '')), ''), v_portrait,
    nullif(btrim(coalesce(p->>'residence', '')), ''), nullif(btrim(coalesce(p->>'hometown', '')), ''),
    nullif(btrim(coalesce(p->>'ethnicity', '')), ''), nullif(btrim(coalesce(p->>'religion', '')), ''),
    nullif(btrim(coalesce(p->>'education', '')), ''), nullif(btrim(coalesce(p->>'occupation', '')), ''),
    nullif(btrim(coalesce(p->>'workplace', '')), ''), nullif(btrim(coalesce(p->>'qualification', '')), ''),
    v_quals, v_front, v_back, v_app, v_dec, v_lost, v_status, now())
  on conflict (user_id) do update set
    full_name = excluded.full_name, birth_year = excluded.birth_year, phone = excluded.phone,
    portrait_path = excluded.portrait_path, residence = excluded.residence, hometown = excluded.hometown,
    ethnicity = excluded.ethnicity, religion = excluded.religion, education = excluded.education,
    occupation = excluded.occupation, workplace = excluded.workplace, qualification = excluded.qualification,
    qualification_paths = excluded.qualification_paths, id_front_path = excluded.id_front_path,
    id_back_path = excluded.id_back_path, application_path = excluded.application_path,
    decision_path = excluded.decision_path, lost_papers = excluded.lost_papers, status = excluded.status,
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
