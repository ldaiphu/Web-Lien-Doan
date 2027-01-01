-- Draws and elimination brackets ("bốc thăm & sơ đồ thi đấu"), one per tournament category,
-- for kumite and kata alike.
--
-- The server takes the entrants from the registrations and picks the random seed; the app
-- places them from the seed (data/lib/src/bracket.dart, drawPositions), keeping a club's
-- entrants apart. Only a master may arrange the positions by hand (slots); the tournament's
-- thư ký giải and edit grantees draw and record bouts but cannot choose the arrangement, so they
-- may draw again only while no bout is recorded and only when the entrants changed.
-- Bouts are kept as { "<bout key>": { "w": winner, "l": loser, "s": score } } with entrant
-- indexes; the app writes the medals of a category into tournament_results once its final
-- has a winner (RLS there already requires can_manage_tournament).
-- Who reads them (the user, 2026-12-29: "chỉ ban tổ chức và các đơn vị dự giải"): those who view the
-- tournament (masters, its thư ký giải, grantees) always; a club account of a unit with entries in
-- the tournament once the brackets are published (published_at). Visitors never.

-- Whether a tournament draws in SET (licensed) and takes SET's file over, or draws on the site
-- (the user, 2026-12-30: "khi tạo giải có thể chọn giải có SET bản quyền hoặc dùng của web").
-- Chosen in the tournament form; the app shows the matching tools. On by default.
alter table public.tournaments
  add column if not exists draws_in_set boolean not null default true;

create table public.tournament_brackets (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  category text not null check (length(btrim(category)) between 1 and 200),
  mode text not null default 'bronze_pair' check (mode in ('bronze_pair', 'repechage')),
  entrants jsonb not null check (jsonb_typeof(entrants) = 'array' and jsonb_array_length(entrants) between 1 and 512),
  seed int not null check (seed between 1 and 2147483646),
  slots jsonb check (slots is null or jsonb_typeof(slots) = 'array'),
  results jsonb not null default '{}'::jsonb check (jsonb_typeof(results) = 'object'),
  draw_no int not null default 1 check (draw_no >= 1),
  drawn_by uuid references auth.users (id) on delete set null,
  drawn_at timestamptz not null default now(),
  arranged_by uuid references auth.users (id) on delete set null,
  arranged_at timestamptz,
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now(),
  published_at timestamptz,
  -- 'set': the first round was taken over from SET's draw (slots), not drawn here
  drawn_in text not null default 'web' check (drawn_in in ('web', 'set')),
  unique (tournament_id, category)
);
alter table public.tournament_brackets enable row level security;

-- Every write goes through the functions below.
create policy tournament_brackets_read on public.tournament_brackets
  for select to authenticated using (
    coalesce(public.can_view_tournament(tournament_id), false)
    or (published_at is not null and exists (
      select 1 from public.registrations r
      where r.tournament_id = tournament_brackets.tournament_id and r.club_id = (select public.current_club_id()))));

revoke all on table public.tournament_brackets from anon, authenticated;
-- the *_by columns (staff accounts) stay out of the public columns
grant select (id, tournament_id, category, mode, entrants, seed, slots, results, draw_no, drawn_at, arranged_at, updated_at, published_at, drawn_in)
  on table public.tournament_brackets to authenticated;
grant all on table public.tournament_brackets to service_role;

-- Entrants of a category, oldest registration first, each with the seed a master gave it in this
-- category ("Gắn số seed", entry_seeds; a team takes its members' seed). Seeds go on fixed lines
-- of the draw, as SET places them, and print as (*n) on the sheets, so the units see them there.
-- One per athlete, or one per team of a club
-- in a team category. "regs" lists every registration of the entrant.
create or replace function public.bracket_entrants(p_tournament uuid, p_category text)
returns jsonb language sql stable security definer set search_path = public as $$
  with kind as (
    select coalesce(t.category_kinds ->> p_category, 'individual') as k
      from public.tournaments t where t.id = p_tournament
  ),
  regs as (
    select r.* from public.registrations r
     where r.tournament_id = p_tournament and r.category = p_category and r.kind = 'athlete'
  ),
  entrants as (
    select jsonb_build_object(
             'reg', r.id, 'regs', jsonb_build_array(r.id), 'club', r.club_id, 'name', r.full_name,
             'unit', public.tournament_unit_name(p_tournament, r.club_id),
             'seed', (select s.seed from public.entry_seeds s where s.registration_id = r.id and s.category = p_category)) as e,
           r.created_at as at, r.id::text as tie
      from regs r
     where (select k from kind) = 'individual'
    union all
    select jsonb_build_object(
             'reg', (array_agg(r.id order by r.created_at, r.id))[1],
             'regs', jsonb_agg(r.id order by r.created_at, r.id),
             'club', r.club_id,
             'name', left('Đồng đội ' || coalesce(public.tournament_unit_name(p_tournament, r.club_id), '')
                          || case when coalesce(r.team_no, 1) > 1 then ' (đội ' || coalesce(r.team_no, 1) || ')' else '' end, 120),
             'unit', public.tournament_unit_name(p_tournament, r.club_id),
             'team', coalesce(r.team_no, 1),
             'members', jsonb_agg(r.full_name order by r.created_at, r.id),
             'seed', min((select s.seed from public.entry_seeds s where s.registration_id = r.id and s.category = p_category))) as e,
           min(r.created_at) as at, r.club_id::text || '|' || coalesce(r.team_no, 1) as tie
      from regs r
     where (select k from kind) <> 'individual'
     group by r.club_id, coalesce(r.team_no, 1)
  )
  select coalesce(jsonb_agg(e order by at, tie), '[]'::jsonb) from entrants;
$$;

-- Every registration id of a set of entrants, sorted: equal when nobody entered or left.
create or replace function public.bracket_signature(p_entrants jsonb)
returns text[] language sql immutable set search_path = public as $$
  select coalesce(array_agg(v order by v), '{}')
    from jsonb_array_elements(p_entrants) x,
         jsonb_array_elements_text(coalesce(x -> 'regs', jsonb_build_array(x -> 'reg'))) v;
$$;

-- Draws a category (again). Whoever manages the tournament draws; drawing again resets the
-- bracket, which only a master may do once bouts are recorded or when the entrants are unchanged.
create or replace function public.draw_bracket(p_tournament uuid, p_category text, p_mode text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_entrants jsonb;
  v_old public.tournament_brackets;
  v_id uuid;
  v_seed int := 1 + floor(random() * 2147483646)::int;
begin
  if not coalesce(public.can_manage_tournament(p_tournament), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if p_mode is null or p_mode not in ('bronze_pair', 'repechage') then
    raise exception 'invalid_bracket_mode' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.tournaments t where t.id = p_tournament) then
    raise exception 'tournament_not_found' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.tournaments t where t.id = p_tournament and p_category = any (t.categories)) then
    raise exception 'category_not_in_tournament' using errcode = 'P0001';
  end if;
  v_entrants := public.bracket_entrants(p_tournament, p_category);
  if jsonb_array_length(v_entrants) = 0 then
    raise exception 'bracket_no_entrants' using errcode = 'P0001';
  end if;
  if jsonb_array_length(v_entrants) > 512 then
    raise exception 'bracket_too_large' using errcode = 'P0001';
  end if;
  select * into v_old from public.tournament_brackets
   where tournament_id = p_tournament and category = p_category for update;
  if found then
    if not coalesce(public.is_master(), false) then
      if v_old.results <> '{}'::jsonb then
        raise exception 'bracket_has_results' using errcode = 'P0001';
      end if;
      if public.bracket_signature(v_old.entrants) = public.bracket_signature(v_entrants) then
        raise exception 'bracket_unchanged' using errcode = 'P0001';
      end if;
    end if;
    update public.tournament_brackets
       set mode = p_mode, entrants = v_entrants, seed = v_seed, slots = null, results = '{}'::jsonb,
           draw_no = v_old.draw_no + 1, drawn_by = auth.uid(), drawn_at = now(),
           arranged_by = null, arranged_at = null, updated_by = auth.uid(), updated_at = now(), drawn_in = 'web'
     where id = v_old.id;
    return v_old.id;
  end if;
  insert into public.tournament_brackets (tournament_id, category, mode, entrants, seed, drawn_by, updated_by)
  values (p_tournament, p_category, p_mode, v_entrants, v_seed, auth.uid(), auth.uid())
  returning id into v_id;
  return v_id;
end $$;

-- A master's own arrangement of the first round: an array of entrant indexes, null for a bye,
-- as long as the bracket (the next power of two), every entrant once, never two byes in a bout.
-- Null goes back to the draw. Recorded bouts stay; those whose two entrants changed no longer count.
create or replace function public.arrange_bracket(p_bracket uuid, p_slots jsonb)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  b public.tournament_brackets;
  n int;
  v_size int := 1;
  v_seen int[] := '{}';
  v jsonb;
  v_i int;
  v_at timestamptz;
begin
  if not coalesce(public.is_master(), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  select * into b from public.tournament_brackets where id = p_bracket for update;
  if not found then
    raise exception 'bracket_not_found' using errcode = 'P0001';
  end if;
  if p_slots is not null and jsonb_typeof(p_slots) <> 'null' then
    n := jsonb_array_length(b.entrants);
    while v_size < n loop
      v_size := v_size * 2;
    end loop;
    if jsonb_typeof(p_slots) <> 'array' or jsonb_array_length(p_slots) <> v_size then
      raise exception 'invalid_bracket_slots' using errcode = 'P0001';
    end if;
    for v_i in 0 .. v_size - 1 loop
      v := p_slots -> v_i;
      continue when jsonb_typeof(v) = 'null';
      if jsonb_typeof(v) <> 'number' or v::text !~ '^[0-9]{1,3}$' then
        raise exception 'invalid_bracket_slots' using errcode = 'P0001';
      end if;
      if v::text::int >= n or v::text::int = any (v_seen) then
        raise exception 'invalid_bracket_slots' using errcode = 'P0001';
      end if;
      v_seen := v_seen || v::text::int;
    end loop;
    if cardinality(v_seen) <> n then
      raise exception 'invalid_bracket_slots' using errcode = 'P0001';
    end if;
    for v_i in 0 .. v_size / 2 - 1 loop
      if jsonb_typeof(p_slots -> (2 * v_i)) = 'null' and jsonb_typeof(p_slots -> (2 * v_i + 1)) = 'null' then
        raise exception 'invalid_bracket_slots' using errcode = 'P0001';
      end if;
    end loop;
    update public.tournament_brackets
       set slots = p_slots, arranged_by = auth.uid(), arranged_at = now(), updated_by = auth.uid(), updated_at = now()
     where id = p_bracket
    returning updated_at into v_at;
  else
    update public.tournament_brackets
       set slots = null, arranged_by = null, arranged_at = null, updated_by = auth.uid(), updated_at = now()
     where id = p_bracket
    returning updated_at into v_at;
  end if;
  return v_at;
end $$;

-- Records one bout (p_winner null clears it). Keys: m<round>-<index> in the main bracket,
-- r<half>-<step> in the repechage. Whether the two fit the bout is checked by the app, which
-- ignores results that no longer fit.
create or replace function public.set_bracket_bout(p_bracket uuid, p_bout text, p_winner int, p_loser int, p_score text)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  b public.tournament_brackets;
  n int;
  v_score text := nullif(btrim(coalesce(p_score, '')), '');
  v_at timestamptz;
begin
  select * into b from public.tournament_brackets where id = p_bracket for update;
  if not found then
    raise exception 'bracket_not_found' using errcode = 'P0001';
  end if;
  if not coalesce(public.can_manage_tournament(b.tournament_id), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if p_bout is null or p_bout !~ '^(m[1-9][0-9]?-[0-9]{1,3}|r[01]-[1-9][0-9]?)$' then
    raise exception 'invalid_bracket_bout' using errcode = 'P0001';
  end if;
  n := jsonb_array_length(b.entrants);
  if p_winner is null then
    update public.tournament_brackets
       set results = results - p_bout, updated_by = auth.uid(), updated_at = now()
     where id = p_bracket
    returning updated_at into v_at;
    return v_at;
  end if;
  if p_loser is null or p_winner = p_loser or p_winner not between 0 and n - 1 or p_loser not between 0 and n - 1 then
    raise exception 'invalid_bracket_bout' using errcode = 'P0001';
  end if;
  if length(v_score) > 40 then
    raise exception 'invalid_bracket_score' using errcode = 'P0001';
  end if;
  update public.tournament_brackets
     set results = jsonb_set(results, array[p_bout], jsonb_strip_nulls(jsonb_build_object('w', p_winner, 'l', p_loser, 's', v_score))),
         updated_by = auth.uid(), updated_at = now()
   where id = p_bracket
  returning updated_at into v_at;
  return v_at;
end $$;

-- Shared third place or repechage; the draw stays as it is.
create or replace function public.set_bracket_mode(p_bracket uuid, p_mode text)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  v_tournament uuid;
  v_at timestamptz;
begin
  select tournament_id into v_tournament from public.tournament_brackets where id = p_bracket for update;
  if not found then
    raise exception 'bracket_not_found' using errcode = 'P0001';
  end if;
  if not coalesce(public.can_manage_tournament(v_tournament), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if p_mode is null or p_mode not in ('bronze_pair', 'repechage') then
    raise exception 'invalid_bracket_mode' using errcode = 'P0001';
  end if;
  update public.tournament_brackets
     set mode = p_mode, updated_by = auth.uid(), updated_at = now()
   where id = p_bracket
  returning updated_at into v_at;
  return v_at;
end $$;

-- Masters only: deleting and drawing again would choose the arrangement.
create or replace function public.delete_bracket(p_bracket uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(public.is_master(), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  delete from public.tournament_brackets where id = p_bracket;
end $$;

-- "Công bố sơ đồ" / "Ẩn sơ đồ": every bracket of the tournament at once, for those who manage it.
create or replace function public.set_brackets_published(p_tournament uuid, p_published boolean)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  n int;
begin
  if not coalesce(public.can_manage_tournament(p_tournament), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  update public.tournament_brackets
     set published_at = case when p_published then coalesce(published_at, now()) else null end
   where tournament_id = p_tournament;
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Takes over a category drawn in SET (the user, 2026-12-29: SET draws, the site shows it): p_regs
-- holds, per first-round line, a registration of the entrant on it (any member's for a team) or
-- null for a bye, as long as the bracket. Every entrant of the site must be on it once: SET's draw
-- and the site's registrations must match. Those who draw here may take it over, under the
-- same rule as drawing again (no recorded bout unless a master). The bracket is reset to it.
create or replace function public.import_set_bracket(p_tournament uuid, p_category text, p_regs jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_entrants jsonb;
  v_old public.tournament_brackets;
  v_id uuid;
  n int;
  v_size int := 1;
  v_slots jsonb := '[]'::jsonb;
  v_seen int[] := '{}';
  v_i int;
  v_reg text;
  v_at int;
begin
  if not coalesce(public.can_manage_tournament(p_tournament), false) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.tournaments t where t.id = p_tournament and p_category = any (t.categories)) then
    raise exception 'category_not_in_tournament' using errcode = 'P0001';
  end if;
  v_entrants := public.bracket_entrants(p_tournament, p_category);
  n := jsonb_array_length(v_entrants);
  if n = 0 then
    raise exception 'bracket_no_entrants' using errcode = 'P0001';
  end if;
  if n > 512 then
    raise exception 'bracket_too_large' using errcode = 'P0001';
  end if;
  while v_size < n loop
    v_size := v_size * 2;
  end loop;
  if p_regs is null or jsonb_typeof(p_regs) <> 'array' or jsonb_array_length(p_regs) <> v_size then
    raise exception 'set_draw_mismatch' using errcode = 'P0001';
  end if;
  for v_i in 0 .. v_size - 1 loop
    if jsonb_typeof(p_regs -> v_i) = 'null' then
      v_slots := v_slots || 'null'::jsonb;
      continue;
    end if;
    v_reg := p_regs ->> v_i;
    select (x.o - 1)::int into v_at
      from jsonb_array_elements(v_entrants) with ordinality x (e, o)
     where coalesce(x.e -> 'regs', jsonb_build_array(x.e -> 'reg')) ? v_reg
     limit 1;
    if v_at is null or v_at = any (v_seen) then
      raise exception 'set_draw_mismatch' using errcode = 'P0001';
    end if;
    v_seen := v_seen || v_at;
    v_slots := v_slots || to_jsonb(v_at);
  end loop;
  if cardinality(v_seen) <> n then
    raise exception 'set_draw_mismatch' using errcode = 'P0001';
  end if;
  for v_i in 0 .. v_size / 2 - 1 loop
    if jsonb_typeof(v_slots -> (2 * v_i)) = 'null' and jsonb_typeof(v_slots -> (2 * v_i + 1)) = 'null' then
      raise exception 'set_draw_mismatch' using errcode = 'P0001';
    end if;
  end loop;
  select * into v_old from public.tournament_brackets
   where tournament_id = p_tournament and category = p_category for update;
  if found then
    if v_old.results <> '{}'::jsonb and not coalesce(public.is_master(), false) then
      raise exception 'bracket_has_results' using errcode = 'P0001';
    end if;
    update public.tournament_brackets
       set entrants = v_entrants, seed = 1 + floor(random() * 2147483646)::int, slots = v_slots, results = '{}'::jsonb,
           draw_no = v_old.draw_no + 1, drawn_by = auth.uid(), drawn_at = now(),
           arranged_by = null, arranged_at = null, updated_by = auth.uid(), updated_at = now(), drawn_in = 'set'
     where id = v_old.id;
    return v_old.id;
  end if;
  insert into public.tournament_brackets (tournament_id, category, entrants, seed, slots, drawn_by, updated_by, drawn_in)
  values (p_tournament, p_category, v_entrants, 1 + floor(random() * 2147483646)::int, v_slots, auth.uid(), auth.uid(), 'set')
  returning id into v_id;
  return v_id;
end $$;

revoke all on function public.import_set_bracket(uuid, text, jsonb) from public, anon;
grant execute on function public.import_set_bracket(uuid, text, jsonb) to authenticated;
revoke all on function public.bracket_entrants(uuid, text) from public, anon, authenticated;
revoke all on function public.bracket_signature(jsonb) from public, anon, authenticated;
revoke all on function public.draw_bracket(uuid, text, text) from public, anon;
revoke all on function public.arrange_bracket(uuid, jsonb) from public, anon;
revoke all on function public.set_bracket_bout(uuid, text, int, int, text) from public, anon;
revoke all on function public.set_bracket_mode(uuid, text) from public, anon;
revoke all on function public.delete_bracket(uuid) from public, anon;
revoke all on function public.set_brackets_published(uuid, boolean) from public, anon;
grant execute on function public.draw_bracket(uuid, text, text) to authenticated;
grant execute on function public.arrange_bracket(uuid, jsonb) to authenticated;
grant execute on function public.set_bracket_bout(uuid, text, int, int, text) to authenticated;
grant execute on function public.set_brackets_published(uuid, boolean) to authenticated;
grant execute on function public.set_bracket_mode(uuid, text) to authenticated;
grant execute on function public.delete_bracket(uuid) to authenticated;
