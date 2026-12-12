-- Brief "điều chỉnh lần 5": items 4, 5 and the accounts of item 6, with the user's answers of 2026-12-10.
--   4. A club gives one unit name per tournament ("tên đơn vị tham gia", empty = the club's name). It prints
--      on cards, lists, results, certificates and the podium screen of that tournament.
--   5. Club officials (every position but võ sinh) get the board's personal fields; they are read and
--      written like the rest of the member profile.
--   6. Tournament-only accounts are listed per tournament in the admin tab "Giải đấu": its owners
--      (masters, its thư ký giải) lock, unlock and remove them, and reset their passwords (manage-staff).

-- ================================================================ 4. unit name per tournament

create table public.tournament_units (
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  club_id uuid not null references public.clubs (id) on delete cascade,
  unit_name text not null constraint tournament_units_name_valid check (length(btrim(unit_name)) between 2 and 120),
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users (id) on delete set null,
  primary key (tournament_id, club_id)
);
alter table public.tournament_units enable row level security;

-- The club itself and whoever sees the tournament's registrations; written only by the RPC below.
create policy tournament_units_read on public.tournament_units for select to authenticated
  using (coalesce(club_id = public.current_club_id(), false) or coalesce(public.can_view_tournament(tournament_id), false));

revoke all on table public.tournament_units from anon, authenticated;
grant select on table public.tournament_units to authenticated;
grant all on table public.tournament_units to service_role;

-- The name a club competes under in a tournament.
create or replace function public.tournament_unit_name(p_tournament uuid, p_club uuid)
returns text language sql stable security definer set search_path = public as $$
  select coalesce((select u.unit_name from public.tournament_units u
                    where u.tournament_id = p_tournament and u.club_id = p_club),
                  (select c.name from public.clubs c where c.id = p_club));
$$;

-- The club while its registrations are open, or staff who manage the tournament at any time.
-- An empty name, or the club's own name, goes back to the default. Returns the name now in use.
create or replace function public.set_tournament_unit_name(p_tournament uuid, p_club uuid, p_name text)
returns text language plpgsql security definer set search_path = public as $$
declare
  v_name text := nullif(btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g')), '');
  v_club text;
begin
  if not coalesce(public.can_manage_tournament(p_tournament), false)
     and not coalesce(p_club = public.current_club_id() and public.tournament_open(p_tournament), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.tournaments t where t.id = p_tournament) then
    raise exception 'tournament_not_found' using errcode = 'P0001';
  end if;
  select c.name into v_club from public.clubs c where c.id = p_club;
  if not found then
    raise exception 'club_not_found' using errcode = 'P0001';
  end if;
  if v_name is not null and length(v_name) not between 2 and 120 then
    raise exception 'invalid_unit_name' using errcode = 'P0001';
  end if;
  if v_name is null or lower(v_name) = lower(btrim(v_club)) then
    delete from public.tournament_units where tournament_id = p_tournament and club_id = p_club;
  else
    insert into public.tournament_units (tournament_id, club_id, unit_name, updated_by)
    values (p_tournament, p_club, v_name, auth.uid())
    on conflict (tournament_id, club_id)
      do update set unit_name = excluded.unit_name, updated_at = now(), updated_by = excluded.updated_by;
  end if;
  -- results (the trigger refills their names) and the certificates issued from them follow
  update public.tournament_results set updated_at = now() where tournament_id = p_tournament and club_id = p_club;
  update public.certificates ce set club_name = r.club_name
    from public.tournament_results r
   where ce.kind = 'tournament' and ce.source_id = r.id and r.tournament_id = p_tournament and r.club_id = p_club;
  return public.tournament_unit_name(p_tournament, p_club);
end $$;

-- Live body of 2026-12-12 with the unit name in place of the club's name.
create or replace function public.fill_tournament_result()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  r public.registrations;
begin
  if new.registration_id is not null then
    select * into r from public.registrations where id = new.registration_id;
    if found then
      new.club_id := r.club_id;
      new.gender := r.gender;
      if r.team_no is not null then
        new.full_name := left('Đồng đội ' || coalesce(public.tournament_unit_name(new.tournament_id, r.club_id), '')
                              || case when r.team_no > 1 then ' (đội ' || r.team_no || ')' else '' end, 120);
        new.athlete_id := null;
        new.portrait_path := null;
        new.birth_year := null;
      else
        new.full_name := r.full_name;
        new.athlete_id := r.athlete_id;
        new.portrait_path := coalesce(r.portrait_path, (select a.portrait_path from public.athletes a where a.id = r.athlete_id));
        new.birth_year := r.birth_year;
      end if;
    end if;
  end if;
  if new.club_id is not null then
    new.club_name := public.tournament_unit_name(new.tournament_id, new.club_id);
  end if;
  new.updated_at := now();
  return new;
end $$;

-- Live body of 2026-12-12 with the unit name in place of the club's name.
create or replace function public.verify_card(p_code text)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  r public.registrations;
  t public.tournaments;
begin
  select * into r from public.registrations where card_code = upper(btrim(coalesce(p_code, '')));
  if not found then
    return null;
  end if;
  select * into t from public.tournaments where id = r.tournament_id;
  return json_build_object(
    'code', r.card_code,
    'full_name', r.full_name,
    'birth_year', r.birth_year,
    'gender', r.gender,
    'club_name', public.tournament_unit_name(r.tournament_id, r.club_id),
    'portrait_path', coalesce(r.portrait_path, (select a.portrait_path from public.athletes a where a.id = r.athlete_id)),
    'official', r.kind = 'coach',
    'categories', (select json_agg(x.category order by x.created_at) from public.registrations x
                    where x.tournament_id = r.tournament_id and x.club_id = r.club_id and x.kind = r.kind
                      and lower(btrim(x.full_name)) = lower(btrim(r.full_name)) and x.birth_year = r.birth_year),
    'tournament_name', t.name,
    'start_date', t.start_date,
    'days', t.days,
    'location', t.location,
    'fee_confirmed', exists (select 1 from public.fee_confirmations f
                              where f.kind = 'tournament' and f.event_id = r.tournament_id and f.club_id = r.club_id));
end $$;

-- ================================================================ 5. club officials' profile

alter table public.athletes
  add column residence text,
  add column hometown text,
  add column ethnicity text,
  add column religion text,
  add column education text,
  add column occupation text,
  add column workplace text,
  add column qualification text,
  add column qualification_paths text[] not null default '{}',
  add constraint athletes_official_fields_valid check (
    coalesce(length(residence), 0) <= 120 and coalesce(length(hometown), 0) <= 120
    and coalesce(length(ethnicity), 0) <= 60 and coalesce(length(religion), 0) <= 60
    and coalesce(length(education), 0) <= 120 and coalesce(length(occupation), 0) <= 160
    and coalesce(length(workplace), 0) <= 200 and coalesce(length(qualification), 0) <= 500
    and cardinality(qualification_paths) <= 5);

-- Qualification files: documents/officials/<club_id>/<file>, read like the profile, written by
-- whoever edits it. The SELECT policy also lets the storage API delete (DELETE … RETURNING).
create policy documents_officials_read on storage.objects for select to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'officials'
         and coalesce(public.can_read_club(public.try_uuid((storage.foldername(name))[2])), false));
create policy documents_officials_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'documents' and (storage.foldername(name))[1] = 'officials'
              and public.can_access_club(public.try_uuid((storage.foldername(name))[2])));
create policy documents_officials_delete on storage.objects for delete to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'officials'
         and public.can_access_club(public.try_uuid((storage.foldername(name))[2])));

-- ================================================================ 6. tournament accounts

-- Masters for every tournament-only account; the thư ký giải for those bound to their tournament.
create or replace function public.can_manage_tournament_account(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select m.scope = 'tournament'
                          and (public.is_master()
                               or (m.tournament_id is not null and public.tournament_owner(m.tournament_id)))
                     from public.club_members m where m.user_id = p_user), false);
$$;

create or replace function public.tournament_accounts(p_tournament uuid)
returns table (user_id uuid, email text, full_name text, phone text, club_id uuid, active boolean, scope text,
               contact_email text, created_at timestamptz, last_sign_in_at timestamptz, tournament_id uuid)
language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.tournament_owner(p_tournament) or public.has_cap('view_accounts'), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  return query
    select m.user_id, u.email::text, m.full_name, m.phone, m.club_id, m.active, m.scope, m.contact_email,
           m.created_at, u.last_sign_in_at, m.tournament_id
      from public.club_members m join auth.users u on u.id = m.user_id
     where m.scope = 'tournament' and m.tournament_id = p_tournament
     order by m.full_name;
end $$;

create or replace function public.set_tournament_account_active(p_user uuid, p_active boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.can_manage_tournament_account(p_user) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  update public.club_members set active = coalesce(p_active, true) where user_id = p_user;
end $$;

-- Like "Gỡ" in "CLB & tài khoản": the account loses its unit; its registrations stay.
create or replace function public.remove_tournament_account(p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.can_manage_tournament_account(p_user) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  delete from public.club_members where user_id = p_user and scope = 'tournament';
end $$;

-- "CLB & tài khoản" leaves the accounts bound to a tournament to the tab "Giải đấu".
-- Live body of 2026-12-12 plus tournament_id (a new column needs the function dropped).
drop function public.list_member_accounts();
create function public.list_member_accounts()
returns table (user_id uuid, email text, full_name text, phone text, club_id uuid, active boolean, member_position text,
               scope text, contact_email text, created_at timestamptz, last_sign_in_at timestamptz, tournament_id uuid)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (public.is_master() or public.has_cap('view_accounts')) then
    raise exception 'not_master' using errcode = 'P0001';
  end if;
  return query
    select m.user_id, u.email::text, m.full_name, m.phone, m.club_id, m.active, m.position, m.scope, m.contact_email,
           m.created_at, u.last_sign_in_at, m.tournament_id
    from public.club_members m join auth.users u on u.id = m.user_id
    order by m.full_name;
end $$;

-- ================================================================ privileges

revoke execute on function public.tournament_unit_name(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.set_tournament_unit_name(uuid, uuid, text) from public, anon;
grant execute on function public.set_tournament_unit_name(uuid, uuid, text) to authenticated;
-- manage-staff asks this as the caller before resetting a password
revoke execute on function public.can_manage_tournament_account(uuid) from public, anon;
grant execute on function public.can_manage_tournament_account(uuid) to authenticated;
revoke execute on function public.tournament_accounts(uuid) from public, anon;
grant execute on function public.tournament_accounts(uuid) to authenticated;
revoke execute on function public.set_tournament_account_active(uuid, boolean) from public, anon;
grant execute on function public.set_tournament_account_active(uuid, boolean) to authenticated;
revoke execute on function public.remove_tournament_account(uuid) from public, anon;
grant execute on function public.remove_tournament_account(uuid) to authenticated;
revoke execute on function public.list_member_accounts() from public, anon;
grant execute on function public.list_member_accounts() to authenticated;
