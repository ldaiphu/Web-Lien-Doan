-- 2026-12-23, the user's three requests:
--   1. late registrations: only what a master enters after the deadline is not late;
--   2. belt exam fee (50 000 VND per candidate) and the bank accounts behind the payment QR codes;
--   3. income and expense book of the federation office, for its quarterly report.

-- ================================================================ 1. late registrations

-- The live body of 2026-12-23 (20261211210000) with one change, marked "masters".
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
    -- masters: what they enter after the deadline is not late (no late fee, no notice); the thư ký
    -- giải and edit grantees still make late entries
    new.is_late := v_found and t.registration_deadline is not null and now() > t.registration_deadline
      and not coalesce(public.is_master(), false);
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

-- ================================================================ 2. belt exam fee, bank accounts

alter table public.belt_exams
  add column if not exists entry_fee int not null default 50000
    constraint belt_exams_entry_fee_valid check (entry_fee between 0 and 100000000);
comment on column public.belt_exams.entry_fee is 'Fee per candidate in VND; changed only with the exam_fees cap.';

create or replace function public.guard_exam_entry_fee()
returns trigger language plpgsql security invoker set search_path = public as $$
begin
  if not coalesce(public.has_cap('exam_fees'), false) then
    new.entry_fee := case when tg_op = 'INSERT' then 50000 else old.entry_fee end;
  end if;
  return new;
end $$;
revoke execute on function public.guard_exam_entry_fee() from public, anon, authenticated;

create trigger belt_exams_entry_fee_guard
  before insert or update of entry_fee on public.belt_exams
  for each row execute function public.guard_exam_entry_fee();

-- Where clubs transfer their fees. tournament_id null: the office's account for belt exams (one row).
create table public.payment_accounts (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid references public.tournaments (id) on delete cascade,
  bank_bin text not null check (bank_bin ~ '^[0-9]{6}$'),
  account_no text not null check (account_no ~ '^[A-Za-z0-9]{4,19}$'),
  account_name text not null check (length(btrim(account_name)) between 2 and 100),
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now(),
  constraint payment_accounts_one_each unique nulls not distinct (tournament_id)
);
alter table public.payment_accounts enable row level security;

create or replace function public.can_edit_payment_account(p_tournament uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(case when p_tournament is null then public.has_cap('exam_fees')
                       else public.tournament_owner(p_tournament) end, false);
$$;
revoke execute on function public.can_edit_payment_account(uuid) from public, anon;
grant execute on function public.can_edit_payment_account(uuid) to authenticated, service_role;

create policy payment_accounts_read on public.payment_accounts for select to authenticated using (true);
create policy payment_accounts_insert on public.payment_accounts for insert to authenticated
  with check (public.can_edit_payment_account(tournament_id));
create policy payment_accounts_update on public.payment_accounts for update to authenticated
  using (public.can_edit_payment_account(tournament_id)) with check (public.can_edit_payment_account(tournament_id));
create policy payment_accounts_delete on public.payment_accounts for delete to authenticated
  using (public.can_edit_payment_account(tournament_id));
grant select, insert, update, delete on public.payment_accounts to authenticated;
grant all on public.payment_accounts to service_role;

create or replace function public.stamp_payment_account()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.updated_by := auth.uid();
  new.updated_at := now();
  return new;
end $$;
revoke execute on function public.stamp_payment_account() from public, anon, authenticated;
create trigger payment_accounts_stamp before insert or update on public.payment_accounts
  for each row execute function public.stamp_payment_account();

-- ================================================================ 3. income and expenses

-- What the office types in. Belt exam fees are not here: the report reads them from fee_confirmations.
create table public.finance_entries (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('income', 'expense')),
  entry_date date not null,
  category text not null check (length(btrim(category)) between 1 and 80),
  description text not null check (length(btrim(description)) between 1 and 300),
  party text check (length(party) <= 150),
  amount bigint not null check (amount between 1 and 100000000000),
  note text check (length(note) <= 500),
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now()
);
create index finance_entries_date on public.finance_entries (entry_date);
alter table public.finance_entries enable row level security;

-- The kế toán and masters keep the book; the chủ tịch reads it.
create or replace function public.can_view_finance()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.has_cap('exam_fees'), false) or coalesce(public.staff_role() = 'chu_tich', false);
$$;
revoke execute on function public.can_view_finance() from public, anon;
grant execute on function public.can_view_finance() to authenticated, service_role;

create policy finance_entries_read on public.finance_entries for select to authenticated using (public.can_view_finance());
create policy finance_entries_insert on public.finance_entries for insert to authenticated with check (public.has_cap('exam_fees'));
create policy finance_entries_update on public.finance_entries for update to authenticated
  using (public.has_cap('exam_fees')) with check (public.has_cap('exam_fees'));
create policy finance_entries_delete on public.finance_entries for delete to authenticated using (public.has_cap('exam_fees'));
grant select, insert, update, delete on public.finance_entries to authenticated;
grant all on public.finance_entries to service_role;

create or replace function public.stamp_finance_entry()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
    new.created_at := now();
  else
    new.created_by := old.created_by;
    new.created_at := old.created_at;
  end if;
  new.updated_by := auth.uid();
  new.updated_at := now();
  return new;
end $$;
revoke execute on function public.stamp_finance_entry() from public, anon, authenticated;
create trigger finance_entries_stamp before insert or update on public.finance_entries
  for each row execute function public.stamp_finance_entry();
