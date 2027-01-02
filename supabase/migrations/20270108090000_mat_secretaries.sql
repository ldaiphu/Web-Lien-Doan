-- "Thư ký sàn" (the user, 2027-01-01): the thư ký giải makes one account per mat of the schedule;
-- it signs in to the brackets of the categories "Lịch thi đấu" puts on its mat, opens the
-- scoreboard and records their bouts. Nothing else: no entries, fees, draws or publishing.
-- * Accounts are made by the Edge Function `mat-accounts` (service role), asked by someone who
--   manages the tournament. They work until the day after the tournament's last day, and are
--   locked for writing once its results are written into profiles ("Cập nhật thành tích vào hồ
--   sơ", results_published_at): after that only the tournament's managers change a bout.
-- * A category moved to another mat in the schedule moves with its rights.
-- * The medals of a bracket whose final is decided are written by sync_bracket_podium, which any
--   scorer of the category may call, so a mat's final fills "Kết quả & trao huy chương". Results
--   entered by hand (from_bracket = false, every row before this migration) are never replaced
--   unless a manager confirms it (p_force); the call says which places it kept.

-- ------------------------------------------------------------------ mat accounts

create table public.tournament_mat_accounts (
  user_id uuid primary key references auth.users (id) on delete cascade,
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  mat smallint not null check (mat between 1 and 12),
  login text not null check (length(login) between 3 and 80),
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (tournament_id, mat)
);
comment on table public.tournament_mat_accounts is
  'Thư ký sàn: one account per mat of a tournament; written by the Edge Function mat-accounts only.';

alter table public.tournament_mat_accounts enable row level security;

create policy tournament_mat_accounts_read on public.tournament_mat_accounts
  for select to authenticated
  using (user_id = (select auth.uid()) or coalesce(public.can_manage_tournament(tournament_id), false));

revoke all on table public.tournament_mat_accounts from anon, authenticated;
grant select on table public.tournament_mat_accounts to authenticated;
grant all on table public.tournament_mat_accounts to service_role;

-- The caller's mat account, while it works (through the day after the tournament's last day).
create or replace function public.my_mat_account()
returns table (tournament_id uuid, mat int)
language sql stable security definer set search_path = public as $$
  select m.tournament_id, m.mat::int
    from public.tournament_mat_accounts m
    join public.tournaments t on t.id = m.tournament_id
   where m.user_id = auth.uid()
     and (t.start_date is null or current_date <= t.start_date + greatest(coalesce(t.days, 1), 1));
$$;

-- The categories on the caller's mat, as the schedule places them now.
create or replace function public.my_mat_categories()
returns table (tournament_id uuid, category text)
language sql stable security definer set search_path = public as $$
  select a.tournament_id, s ->> 'category'
    from public.my_mat_account() a
    join public.tournament_schedules sc on sc.tournament_id = a.tournament_id
    cross join lateral jsonb_array_elements(sc.slots) s
   where (s ->> 'mat') ~ '^[0-9]+$' and (s ->> 'mat')::int = a.mat;
$$;

-- May the caller record bouts of [p_category]? Its managers always; its mat's account until the
-- results are written into profiles. Never NULL.
create or replace function public.can_score_bracket(p_tournament uuid, p_category text)
returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.can_manage_tournament(p_tournament), false)
      or coalesce((
        select t.results_published_at is null
               and exists (select 1 from public.my_mat_categories() c where c.tournament_id = p_tournament and c.category = p_category)
          from public.tournaments t where t.id = p_tournament), false);
$$;

revoke all on function public.my_mat_account() from public, anon;
revoke all on function public.my_mat_categories() from public, anon;
revoke all on function public.can_score_bracket(uuid, text) from public, anon;
grant execute on function public.my_mat_account() to authenticated;
grant execute on function public.my_mat_categories() to authenticated;
grant execute on function public.can_score_bracket(uuid, text) to authenticated;

-- ------------------------------------------------------------------ reads

-- A mat account reads the brackets of its mat's categories (evaluated once, not per row).
alter policy tournament_brackets_read on public.tournament_brackets
  using (
    coalesce(public.can_view_tournament(tournament_id), false)
    or (published_at is not null and exists (
      select 1 from public.registrations r
      where r.tournament_id = tournament_brackets.tournament_id and r.club_id = (select public.current_club_id())))
    or (tournament_id, category) in (select c.tournament_id, c.category from public.my_mat_categories() c));

-- and its tournament's schedule, published or not, for the order of its categories
alter policy tournament_schedules_read on public.tournament_schedules
  using (
    published_at is not null
    or coalesce(public.can_view_tournament(tournament_id), false)
    or tournament_id in (select a.tournament_id from public.my_mat_account() a));

-- ------------------------------------------------------------------ bouts

-- Same as the live body (20261229100000), except the right: can_score_bracket instead of
-- can_manage_tournament.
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
  if not public.can_score_bracket(b.tournament_id, b.category) then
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

-- ------------------------------------------------------------------ medals

alter table public.tournament_results add column from_bracket boolean not null default false;
comment on column public.tournament_results.from_bracket is
  'Written by sync_bracket_podium from a decided bracket; false = entered by hand (never replaced without a manager''s confirmation).';

-- Writes the podium of [p_bracket] into its category's results: p_places = {"1": entrant index,
-- "2": …, "3": …, "4": …}, as the app works it out from the bouts; a place left out is cleared
-- (the final undone). Rows entered by hand stay unless p_force, which only a manager may use.
-- Returns the places kept because they were entered by hand.
create or replace function public.sync_bracket_podium(p_bracket uuid, p_places jsonb, p_force boolean default false)
returns int[] language plpgsql security definer set search_path = public as $$
declare
  b public.tournament_brackets;
  v_force boolean;
  v_kept int[] := '{}';
  v_place int;
  v_index int;
  e jsonb;
  v_reg uuid;
  r public.tournament_results;
begin
  select * into b from public.tournament_brackets where id = p_bracket;
  if not found then
    raise exception 'bracket_not_found' using errcode = 'P0001';
  end if;
  if not public.can_score_bracket(b.tournament_id, b.category) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if p_places is null or jsonb_typeof(p_places) <> 'object' then
    raise exception 'invalid_bracket_bout' using errcode = 'P0001';
  end if;
  v_force := coalesce(p_force, false) and coalesce(public.can_manage_tournament(b.tournament_id), false);
  for v_place in 1..4 loop
    select * into r from public.tournament_results
     where tournament_id = b.tournament_id and category = b.category and place = v_place
     order by updated_at desc limit 1;
    if not (p_places ? v_place::text) then
      if r.id is not null and (r.from_bracket or v_force) then
        delete from public.tournament_results where id = r.id;
      end if;
      continue;
    end if;
    v_index := (p_places ->> v_place::text)::int;
    if v_index is null or v_index < 0 or v_index >= jsonb_array_length(b.entrants) then
      raise exception 'invalid_bracket_bout' using errcode = 'P0001';
    end if;
    e := b.entrants -> v_index;
    -- the registration the medal is linked to: the entrant's, or a team member's, still there
    select x.id into v_reg from public.registrations x
     where x.tournament_id = b.tournament_id
       and x.id::text in (select e ->> 'reg' union all select jsonb_array_elements_text(coalesce(e -> 'regs', '[]'::jsonb)))
     limit 1;
    if r.id is not null and not r.from_bracket and not v_force then
      if r.registration_id is distinct from v_reg then
        v_kept := v_kept || v_place;
      end if;
      continue;
    end if;
    if r.id is not null then
      update public.tournament_results
         set registration_id = v_reg, club_id = nullif(e ->> 'club', '')::uuid, full_name = e ->> 'name', from_bracket = true
       where id = r.id;
    else
      insert into public.tournament_results (tournament_id, category, place, registration_id, club_id, full_name, from_bracket)
      values (b.tournament_id, b.category, v_place, v_reg, nullif(e ->> 'club', '')::uuid, e ->> 'name', true);
    end if;
  end loop;
  return v_kept;
end $$;

revoke all on function public.sync_bracket_podium(uuid, jsonb, boolean) from public, anon;
grant execute on function public.sync_bracket_podium(uuid, jsonb, boolean) to authenticated;
