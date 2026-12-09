-- Athlete loans (request of 2026-12-09, "cho mượn có kiểm soát"): a club (B) may enter an athlete of
-- another club (A) in one tournament once A agrees. The user's decisions:
--   * the home club decides (its full accounts); the tournament's owners (masters, its thư ký giải)
--     may decide too;
--   * a loan covers one tournament: there the athlete competes only for B, and A can no longer enter
--     them;
--   * a person typed in by hand whose name and birth year match another club's profile is refused
--     unless a loan is approved. Staff who manage the tournament can still enter them (namesakes).

-- Letters and digits of a name, without diacritics, case or spaces; NFC first, so a name typed with
-- combining marks gives the same key.
create or replace function public.name_key(p text)
returns text
language sql
immutable
set search_path = public
as $$
  select regexp_replace(public.fold_vi(normalize(coalesce(p, ''), NFC)), '[^a-z0-9]', '', 'g');
$$;

create index if not exists athletes_name_key on public.athletes (birth_year, public.name_key(full_name));

create table public.athlete_loans (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  athlete_id uuid not null references public.athletes (id) on delete cascade,
  -- the athlete's club when the loan was asked for
  from_club_id uuid not null references public.clubs (id) on delete cascade,
  to_club_id uuid not null references public.clubs (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  note text check (note is null or length(note) <= 300),
  requested_by uuid default auth.uid(),
  decided_by uuid,
  decided_at timestamptz,
  created_at timestamptz not null default now(),
  check (from_club_id <> to_club_id)
);
alter table public.athlete_loans enable row level security;

-- one loan at a time per athlete and tournament (a rejected one can be asked for again)
create unique index athlete_loans_one_active on public.athlete_loans (tournament_id, athlete_id) where status <> 'rejected';
create index athlete_loans_to on public.athlete_loans (to_club_id);
create index athlete_loans_from on public.athlete_loans (from_club_id);

-- Read: both clubs, the tournament's staff and staff who view every profile. Written only by the
-- RPCs below (no insert / update / delete policy).
create policy athlete_loans_read on public.athlete_loans for select using (
  from_club_id = public.current_club_id()
  or to_club_id = public.current_club_id()
  or coalesce(public.can_view_tournament(tournament_id), false)
  or public.has_cap('view_profiles')
);

-- The borrowing club asks; staff who manage the tournament may ask for any club.
create or replace function public.request_athlete_loan(p_tournament uuid, p_athlete uuid, p_to_club uuid default null,
                                                       p_note text default null)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_staff boolean := coalesce(public.can_manage_tournament(p_tournament), false);
  v_to uuid := case when v_staff then coalesce(p_to_club, public.current_club_id()) else public.current_club_id() end;
  v_from uuid;
  v_id uuid;
begin
  if v_to is null then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.tournaments where id = p_tournament) then
    raise exception 'tournament_not_found' using errcode = 'P0001';
  end if;
  if not v_staff and not public.tournament_open(p_tournament) then
    raise exception 'tournament_closed' using errcode = 'P0001';
  end if;
  select a.club_id into v_from from public.athletes a where a.id = p_athlete;
  if v_from is null then
    raise exception 'athlete_not_found' using errcode = 'P0001';
  end if;
  if v_from = v_to then
    raise exception 'athlete_in_own_club' using errcode = 'P0001';
  end if;
  -- the home club (or anyone else) already entered the athlete in this tournament
  if exists (select 1 from public.registrations r
              where r.tournament_id = p_tournament and r.athlete_id = p_athlete and r.club_id <> v_to) then
    raise exception 'athlete_already_registered' using errcode = 'P0001';
  end if;
  insert into public.athlete_loans (tournament_id, athlete_id, from_club_id, to_club_id, note)
  values (p_tournament, p_athlete, v_from, v_to, nullif(btrim(coalesce(p_note, '')), ''))
  returning id into v_id;
  perform public.notify(null, v_from,
    (select name from public.clubs where id = v_to) || ' xin mượn VĐV ' || (select full_name from public.athletes where id = p_athlete),
    (select name from public.tournaments where id = p_tournament) || ': vào Giải đấu → Mượn VĐV để đồng ý hoặc từ chối.',
    'tournaments');
  return v_id;
end $$;

-- The home club (full accounts) or the tournament's owners agree or refuse.
create or replace function public.decide_athlete_loan(p_loan uuid, p_approve boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  l public.athlete_loans;
begin
  select * into l from public.athlete_loans where id = p_loan for update;
  if not found then
    raise exception 'loan_not_found' using errcode = 'P0001';
  end if;
  if not ((l.from_club_id = public.current_club_id() and public.current_club_scope() = 'full')
          or coalesce(public.tournament_owner(l.tournament_id), false)) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if l.status <> 'pending' then
    raise exception 'loan_decided' using errcode = 'P0001';
  end if;
  if p_approve and exists (select 1 from public.registrations r
                            where r.tournament_id = l.tournament_id and r.athlete_id = l.athlete_id
                              and r.club_id <> l.to_club_id) then
    raise exception 'athlete_already_registered' using errcode = 'P0001';
  end if;
  update public.athlete_loans
     set status = case when p_approve then 'approved' else 'rejected' end, decided_by = auth.uid(), decided_at = now()
   where id = p_loan;
  perform public.notify(null, l.to_club_id,
    (select name from public.clubs where id = l.from_club_id)
      || case when p_approve then ' đồng ý cho mượn VĐV ' else ' không cho mượn VĐV ' end
      || (select full_name from public.athletes where id = l.athlete_id),
    (select name from public.tournaments where id = l.tournament_id), 'tournaments');
end $$;

-- Either club or the tournament's owners withdraw a loan, as long as the borrower has not entered
-- the athlete yet.
create or replace function public.cancel_athlete_loan(p_loan uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  l public.athlete_loans;
  v_club uuid := public.current_club_id();
begin
  select * into l from public.athlete_loans where id = p_loan for update;
  if not found then
    raise exception 'loan_not_found' using errcode = 'P0001';
  end if;
  if not (l.to_club_id = v_club or (l.from_club_id = v_club and public.current_club_scope() = 'full')
          or coalesce(public.tournament_owner(l.tournament_id), false)) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if exists (select 1 from public.registrations r
              where r.tournament_id = l.tournament_id and r.athlete_id = l.athlete_id and r.club_id = l.to_club_id) then
    raise exception 'loan_in_use' using errcode = 'P0001';
  end if;
  delete from public.athlete_loans where id = p_loan;
  if l.status <> 'rejected' then
    perform public.notify(null, case when v_club = l.to_club_id then l.from_club_id else l.to_club_id end,
      'Đã hủy phiếu mượn VĐV ' || (select full_name from public.athletes where id = l.athlete_id),
      (select name from public.tournaments where id = l.tournament_id), 'tournaments');
  end if;
end $$;

-- Loans the caller may see, with the athlete's details (the borrower cannot read the home club's
-- profiles) and both club names; [p_tournament] null = every tournament.
create or replace function public.athlete_loans_list(p_tournament uuid default null)
returns json
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(json_agg(x order by x.created_at desc), '[]'::json) from (
    select l.id, l.tournament_id, l.athlete_id, l.from_club_id, l.to_club_id, l.status, l.note, l.created_at, l.decided_at,
           a.full_name, a.birth_year, a.gender, a.portrait_path, a.belt_rank,
           fc.name as from_club_name, tc.name as to_club_name
      from public.athlete_loans l
      join public.athletes a on a.id = l.athlete_id
      join public.clubs fc on fc.id = l.from_club_id
      join public.clubs tc on tc.id = l.to_club_id
     where (p_tournament is null or l.tournament_id = p_tournament)
       and (l.from_club_id = public.current_club_id()
            or l.to_club_id = public.current_club_id()
            or coalesce(public.can_view_tournament(l.tournament_id), false)
            or public.has_cap('view_profiles'))
  ) x;
$$;

-- validate_registration(): the body live on 2026-12-09 plus the loan rules (marked "loans").
create or replace function public.validate_registration()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  t public.tournaments;
  v_found boolean;
  v_kind text;
  v_max int;
  v_other text;
begin
  -- A deleted tournament sets tournament_id to null: keep the row as it is.
  if tg_op = 'UPDATE' and new.tournament_id is null and old.tournament_id is not null then
    return new;
  end if;
  select * into t from public.tournaments where id = new.tournament_id;
  v_found := found;
  if tg_op = 'INSERT' or new.tournament_id is distinct from old.tournament_id
     or new.category is distinct from old.category or new.kind is distinct from old.kind then
    if not v_found then
      raise exception 'tournament_not_found' using errcode = 'P0001';
    end if;
    if new.kind = 'athlete' and not (new.category = any (t.categories)) then
      raise exception 'category_not_in_tournament' using errcode = 'P0001';
    end if;
  end if;
  if tg_op = 'INSERT' or new.tournament_id is distinct from old.tournament_id then
    new.is_late := v_found and t.registration_deadline is not null and now() > t.registration_deadline;
  else
    new.is_late := old.is_late;
  end if;
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
  else
    new.created_by := old.created_by;
  end if;
  v_kind := case when v_found then t.category_kinds ->> new.category end;
  if new.kind = 'athlete' and v_kind in ('team4', 'team7') then
    new.team_no := coalesce(new.team_no, 1);
    v_max := case v_kind when 'team4' then 4 else 7 end;
    if (select count(*) from public.registrations r
         where r.tournament_id = new.tournament_id and r.club_id = new.club_id and r.category = new.category
           and r.kind = 'athlete' and r.team_no = new.team_no and r.id <> new.id) >= v_max then
      raise exception 'team_full' using errcode = 'P0001';
    end if;
  else
    new.team_no := null;
  end if;
  -- loans: a profile of another club is allowed once that club lent the athlete for this tournament
  if new.athlete_id is not null and not exists (
    select 1 from public.athletes a where a.id = new.athlete_id and a.club_id = new.club_id
  ) and not exists (
    select 1 from public.athlete_loans l
     where l.tournament_id = new.tournament_id and l.athlete_id = new.athlete_id
       and l.to_club_id = new.club_id and l.status = 'approved'
  ) then
    raise exception 'athlete_not_in_club' using errcode = 'P0001';
  end if;
  -- loans: a lent athlete competes only for the borrowing club in this tournament
  if new.kind = 'athlete' and new.athlete_id is not null and exists (
    select 1 from public.athlete_loans l
     where l.tournament_id = new.tournament_id and l.athlete_id = new.athlete_id
       and l.to_club_id <> new.club_id and l.status = 'approved'
  ) then
    raise exception 'athlete_on_loan' using errcode = 'P0001';
  end if;
  -- loans: a person typed in by hand may not be another club's member (same name and birth year)
  -- without a loan; staff who manage the tournament still can (namesakes)
  if new.kind = 'athlete' and new.athlete_id is null
     and (tg_op = 'INSERT' or new.full_name is distinct from old.full_name
          or new.birth_year is distinct from old.birth_year or new.club_id is distinct from old.club_id)
     and not coalesce(public.can_manage_tournament(new.tournament_id), false) then
    if exists (
      select 1 from public.athlete_loans l join public.athletes a on a.id = l.athlete_id
       where l.tournament_id = new.tournament_id and l.status = 'approved' and l.to_club_id <> new.club_id
         and a.birth_year = new.birth_year and public.name_key(a.full_name) = public.name_key(new.full_name)
    ) then
      raise exception 'athlete_on_loan' using errcode = 'P0001';
    end if;
    select c.name into v_other
      from public.athletes a
      join public.clubs c on c.id = a.club_id
     where a.club_id <> new.club_id and a.birth_year = new.birth_year
       and public.name_key(a.full_name) = public.name_key(new.full_name)
       and not exists (select 1 from public.athlete_loans l
                        where l.tournament_id = new.tournament_id and l.athlete_id = a.id
                          and l.to_club_id = new.club_id and l.status = 'approved')
       -- the club has a profile of that person too (a namesake, or someone who changed clubs)
       and not exists (select 1 from public.athletes o
                        where o.club_id = new.club_id and o.birth_year = new.birth_year
                          and public.name_key(o.full_name) = public.name_key(new.full_name))
     limit 1;
    if v_other is not null then
      raise exception 'athlete_of_other_club' using errcode = 'P0001', detail = v_other;
    end if;
  end if;
  return new;
end $function$;
