-- "Lệ phí thi đai" in "Quản lý" of a VIP club: what the club collects from each of its own belt exam
-- candidates (the user, 2027-01-02: "trong phần vip của clb có thêm phần lệ phí thi đai giống của voduongso").
-- Apart from belt_exams.entry_fee, which is what a club pays the federation for each candidate.
-- Read and written only by those who keep the club's tuition: masters and the VIP Trưởng CLB.

-- The club's fee for one exam.
create table public.club_exam_fees (
  club_id uuid not null references public.clubs (id) on delete cascade,
  exam_id uuid not null references public.belt_exams (id) on delete cascade,
  amount integer not null check (amount between 0 and 100000000),
  updated_at timestamptz not null default now(),
  primary key (club_id, exam_id)
);
create index club_exam_fees_exam on public.club_exam_fees (exam_id);

-- A candidate who owes another amount than that (reduced, 0: free) or has paid (amount: what was received).
create table public.club_exam_payments (
  entry_id uuid primary key references public.belt_exam_entries (id) on delete cascade,
  club_id uuid not null references public.clubs (id) on delete cascade,
  amount integer not null check (amount between 0 and 100000000),
  paid_on date,
  updated_at timestamptz not null default now()
);
create index club_exam_payments_club on public.club_exam_payments (club_id);

alter table public.club_exam_fees enable row level security;
alter table public.club_exam_payments enable row level security;

-- can_manage_tuition asked once per query, for the club the account works on, not once per row.
create policy club_exam_fees_keepers on public.club_exam_fees for all to authenticated
  using ((select public.is_master())
      or (club_id = (select public.current_club_id()) and (select public.can_manage_tuition(public.current_club_id()))));
create policy club_exam_payments_keepers on public.club_exam_payments for all to authenticated
  using ((select public.is_master())
      or (club_id = (select public.current_club_id()) and (select public.can_manage_tuition(public.current_club_id()))))
  with check (
    ((select public.is_master())
      or (club_id = (select public.current_club_id()) and (select public.can_manage_tuition(public.current_club_id()))))
    and exists (select 1 from public.belt_exam_entries e
                 where e.id = club_exam_payments.entry_id and e.club_id = club_exam_payments.club_id));

revoke all on public.club_exam_fees, public.club_exam_payments from anon;
grant select, insert, update, delete on public.club_exam_fees, public.club_exam_payments to authenticated;
grant all on public.club_exam_fees, public.club_exam_payments to service_role;
