-- The bank account a VIP club receives tuition on, for the payment QR codes of "Quản lý" → "Học phí".
-- Read and written only by those who keep the club's tuition (masters, the VIP Trưởng CLB).

create table public.club_payment_accounts (
  club_id uuid primary key references public.clubs (id) on delete cascade,
  bank_bin text not null check (bank_bin ~ '^[0-9]{6}$'),
  account_no text not null check (account_no ~ '^[A-Za-z0-9]{4,19}$'),
  account_name text not null check (length(btrim(account_name)) between 2 and 100),
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now()
);
alter table public.club_payment_accounts enable row level security;

create policy club_payment_accounts_read on public.club_payment_accounts for select to authenticated
  using (public.can_manage_tuition(club_id));
create policy club_payment_accounts_insert on public.club_payment_accounts for insert to authenticated
  with check (public.can_manage_tuition(club_id));
create policy club_payment_accounts_update on public.club_payment_accounts for update to authenticated
  using (public.can_manage_tuition(club_id)) with check (public.can_manage_tuition(club_id));

revoke all on public.club_payment_accounts from anon;
grant select, insert, update on public.club_payment_accounts to authenticated;
grant all on public.club_payment_accounts to service_role;

-- Same stamp as payment_accounts: who changed it, and when.
create trigger club_payment_accounts_stamp before insert or update on public.club_payment_accounts
  for each row execute function public.stamp_payment_account();
