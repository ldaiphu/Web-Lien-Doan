-- "Link cho tổ cân" (the user, 2027-01-02): the weigh-in team works on tablets without an account.
-- Those who manage a tournament open one link for it, valid 1 to 3 days; whoever holds it sees the
-- individual Kumite entries of that tournament (as on their cards) and may only write weights and take
-- the units' signatures. Moving or cancelling an entry, and taking a signature back, stay with the
-- thư ký giải. A new link replaces the old one.

create table public.weigh_links (
  tournament_id uuid primary key references public.tournaments (id) on delete cascade,
  token text not null unique default replace(gen_random_uuid()::text, '-', ''),
  expires_at timestamptz not null,
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.weigh_links enable row level security;
create policy weigh_links_read on public.weigh_links for select to authenticated
  using (public.can_manage_tournament(tournament_id));
create policy weigh_links_delete on public.weigh_links for delete to authenticated
  using (public.can_manage_tournament(tournament_id));
revoke all on public.weigh_links from anon, authenticated;
grant select, delete on public.weigh_links to authenticated;
grant all on public.weigh_links to service_role;

-- Opens a new link until the end of the day (Vietnam), [p_days] days counting today.
create function public.open_weigh_link(p_tournament uuid, p_days int)
returns public.weigh_links language plpgsql security definer set search_path = public as $$
declare
  w public.weigh_links;
begin
  if not coalesce(public.can_manage_tournament(p_tournament), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_days is null or p_days not between 1 and 3 then
    raise exception 'weigh_link_days' using errcode = '22023';
  end if;
  delete from public.weigh_links where tournament_id = p_tournament;
  insert into public.weigh_links (tournament_id, expires_at)
  values (p_tournament,
          (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + make_interval(days => p_days)) at time zone 'Asia/Ho_Chi_Minh')
  returning * into w;
  return w;
end $$;

-- The tournament a link opens; null once it is closed, replaced or past its time.
create function public.weigh_link_tournament(p_token text)
returns uuid language sql stable security definer set search_path = public as $$
  select w.tournament_id from public.weigh_links w
   where length(coalesce(p_token, '')) = 32 and w.token = p_token and w.expires_at > now();
$$;

-- The signer's position, when their card was scanned at the scales (null: the name was typed).
alter table public.weigh_in_confirmations add column signer_role text check (signer_role in ('Trưởng đoàn', 'Huấn luyện viên'));

-- Every card code of the person of an entry in that tournament: one person may have several entries.
create function public.entry_card_codes(r public.registrations)
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(x.card_code), '[]'::json) from public.registrations x
   where x.tournament_id = r.tournament_id and x.club_id = r.club_id and x.kind = r.kind and x.card_code is not null
     and lower(btrim(x.full_name)) = lower(btrim(r.full_name)) and x.birth_year = r.birth_year;
$$;

-- Individual Kumite: the entries a scale is for (the app keeps those with a weight class).
create function public.is_weighed_entry(r public.registrations)
returns boolean language sql stable security definer set search_path = public as $$
  select r.kind is distinct from 'coach' and r.team_no is null and r.category ~* '(kumite|đối\s+kháng)';
$$;

create function public.weigh_station(p_token text)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  t public.tournaments;
  v_id uuid := public.weigh_link_tournament(p_token);
begin
  if v_id is null then
    return null;
  end if;
  select * into t from public.tournaments where id = v_id;
  return json_build_object(
    'expires_at', (select w.expires_at from public.weigh_links w where w.tournament_id = v_id),
    'tournament', json_build_object(
      'id', t.id, 'name', t.name, 'start_date', t.start_date, 'days', t.days, 'categories', t.categories,
      'category_ages', t.category_ages, 'category_kinds', t.category_kinds, 'category_genders', t.category_genders,
      'weigh_tolerance', t.weigh_tolerance, 'weigh_tolerance_female', t.weigh_tolerance_female),
    'entries', coalesce((select json_agg(json_build_object(
        'id', r.id, 'tournament_id', r.tournament_id, 'club_id', r.club_id, 'full_name', r.full_name,
        'birth_year', r.birth_year, 'gender', r.gender, 'category', r.category, 'card_codes', public.entry_card_codes(r),
        'portrait_path', coalesce(r.portrait_path, a.portrait_path)))
      from public.registrations r left join public.athletes a on a.id = r.athlete_id
     where r.tournament_id = v_id and public.is_weighed_entry(r)), '[]'::json),
    'units', coalesce((select json_object_agg(u.club_id, public.tournament_unit_name(v_id, u.club_id))
      from (select distinct r.club_id from public.registrations r where r.tournament_id = v_id) u), '{}'::json),
    'officials', coalesce((select json_agg(json_build_object('club_id', r.club_id, 'full_name', r.full_name, 'role', r.category,
        'card_codes', public.entry_card_codes(r), 'portrait_path', coalesce(r.portrait_path, a.portrait_path)))
      from public.registrations r left join public.athletes a on a.id = r.athlete_id where r.tournament_id = v_id and r.kind = 'coach'), '[]'::json),
    'weigh_ins', coalesce((select json_agg(json_build_object(
        'registration_id', w.registration_id, 'tournament_id', w.tournament_id, 'category', w.category,
        'result', w.result, 'weight_kg', w.weight_kg, 'weighed_at', w.weighed_at))
      from public.weigh_ins w where w.tournament_id = v_id), '[]'::json),
    'confirmations', coalesce((select json_agg(json_build_object(
        'club_id', c.club_id, 'signer_name', c.signer_name, 'signer_role', c.signer_role, 'confirmed_at', c.confirmed_at))
      from public.weigh_in_confirmations c where c.tournament_id = v_id), '[]'::json));
end $$;

-- Writes one weight with its verdict; a null verdict clears it. [p_category] is the class on the
-- screen: an entry the thư ký giải has moved meanwhile is refused.
create function public.weigh_station_save(p_token text, p_registration uuid, p_category text, p_weight numeric, p_result text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_id uuid := public.weigh_link_tournament(p_token);
  r public.registrations;
begin
  if v_id is null then
    raise exception 'weigh_link_closed' using errcode = 'P0001';
  end if;
  select * into r from public.registrations where id = p_registration and tournament_id = v_id for share;
  if r.id is null or not public.is_weighed_entry(r) or r.category is distinct from p_category then
    raise exception 'weigh_entry_changed' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.weigh_in_confirmations c where c.tournament_id = v_id and c.club_id = r.club_id) then
    raise exception 'weigh_unit_confirmed' using errcode = 'P0001';
  end if;
  if p_result is null then
    delete from public.weigh_ins where registration_id = r.id;
    return;
  end if;
  if p_weight is null or p_weight < 10 or p_weight > 250 or p_result not in ('ok', 'over', 'under') then
    raise exception 'weigh_weight_invalid' using errcode = '22023';
  end if;
  insert into public.weigh_ins (registration_id, tournament_id, category, result, weight_kg)
  values (r.id, v_id, r.category, p_result, p_weight)
  on conflict (registration_id) do update
    set category = excluded.category, result = excluded.result, weight_kg = excluded.weight_kg,
        weighed_at = now(), weighed_by = null;
end $$;

-- A unit's trưởng đoàn signs on the tablet; its weights are locked from then on. With [p_card], the
-- code of a scanned card, the signer must be that unit's trưởng đoàn or HLV and the name comes from the entry.
create function public.weigh_station_confirm(p_token text, p_club uuid, p_signer text, p_signature text, p_card text default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_id uuid := public.weigh_link_tournament(p_token);
  v_signer text := btrim(p_signer);
  v_role text;
begin
  if v_id is null then
    raise exception 'weigh_link_closed' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.registrations r where r.tournament_id = v_id and r.club_id = p_club and public.is_weighed_entry(r)) then
    raise exception 'weigh_entry_changed' using errcode = 'P0001';
  end if;
  if p_card is not null then
    select x.full_name, x.category into v_signer, v_role
      from public.registrations c
      join public.registrations x on x.tournament_id = c.tournament_id and x.club_id = c.club_id and x.kind = c.kind
       and lower(btrim(x.full_name)) = lower(btrim(c.full_name)) and x.birth_year = c.birth_year
     where c.card_code = upper(btrim(p_card)) and c.tournament_id = v_id and c.club_id = p_club and c.kind = 'coach'
       and x.category in ('Trưởng đoàn', 'Huấn luyện viên')
     order by x.category = 'Trưởng đoàn' desc
     limit 1;
    if v_role is null then
      raise exception 'weigh_signer_card' using errcode = 'P0001';
    end if;
  end if;
  insert into public.weigh_in_confirmations (tournament_id, club_id, signer_name, signature_png, signer_role)
  values (v_id, p_club, v_signer, p_signature, v_role)
  on conflict (tournament_id, club_id) do nothing;
  if not found then
    raise exception 'weigh_unit_confirmed' using errcode = 'P0001';
  end if;
end $$;

revoke all on function public.open_weigh_link(uuid, int) from public, anon;
revoke all on function public.weigh_link_tournament(text) from public, anon, authenticated;
revoke all on function public.entry_card_codes(public.registrations) from public, anon, authenticated;
revoke all on function public.is_weighed_entry(public.registrations) from public, anon, authenticated;
revoke all on function public.weigh_station(text) from public;
revoke all on function public.weigh_station_save(text, uuid, text, numeric, text) from public;
revoke all on function public.weigh_station_confirm(text, uuid, text, text, text) from public;
grant execute on function public.open_weigh_link(uuid, int) to authenticated, service_role;
grant execute on function public.weigh_station(text) to anon, authenticated, service_role;
grant execute on function public.weigh_station_save(text, uuid, text, numeric, text) to anon, authenticated, service_role;
grant execute on function public.weigh_station_confirm(text, uuid, text, text, text) to anon, authenticated, service_role;
