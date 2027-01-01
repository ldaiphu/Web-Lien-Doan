-- "VIP & phí web" (the user, 2027-01-01): a club picks a VIP plan or runs its tournament on the website,
-- pays by the QR code of the account the masters gave, and sends the bill; a master confirms, which
-- starts the VIP. Plans sold directly by a master are kept here too, so the table is the sales book.
-- Runs after 20270104090000_vip_plans.sql and 20270105090000_tournament_request_web.sql.
--   * the prices are here (web_price) and in the app (VipPlan, kTournamentWebFee): change both;
--   * apart from the office's book ("Thu chi");
--   * bills: web-bills/<club>/<id>.<ext>, read by their sender and the masters only.

create table public.web_payment_account (
  id boolean primary key default true check (id),
  bank_bin text not null check (bank_bin ~ '^[0-9]{6}$'),
  account_no text not null check (account_no ~ '^[A-Za-z0-9]{4,19}$'),
  account_name text not null check (length(btrim(account_name)) between 2 and 100),
  updated_by uuid default auth.uid(),
  updated_at timestamptz not null default now()
);
alter table public.web_payment_account enable row level security;
create policy web_payment_account_read on public.web_payment_account for select to authenticated using (true);
create policy web_payment_account_insert on public.web_payment_account for insert to authenticated
  with check ((select public.is_master()));
create policy web_payment_account_update on public.web_payment_account for update to authenticated
  using ((select public.is_master())) with check ((select public.is_master()));
grant select, insert, update on public.web_payment_account to authenticated;
grant all on public.web_payment_account to service_role;
create trigger web_payment_account_stamp before insert or update on public.web_payment_account
  for each row execute function public.stamp_payment_account();

-- Names are copied: the book outlives the club, the account and the request.
create table public.web_payments (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('vip', 'tournament')),
  club_id uuid references public.clubs (id) on delete set null,
  club_name text not null,
  user_id uuid references auth.users (id) on delete set null,
  payer_name text,
  plan smallint check (plan in (1, 2)),
  months smallint check (months between 1 and 12),
  request_id uuid references public.tournament_requests (id) on delete set null,
  label text not null,
  amount integer not null check (amount between 0 and 100000000),
  bill_path text unique,
  note text check (char_length(note) <= 500),
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'rejected')),
  reject_reason text check (char_length(reject_reason) <= 500),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  decided_by uuid,
  decided_at timestamptz,
  check (kind <> 'vip' or (plan is not null and months is not null))
);
create index web_payments_club on public.web_payments (club_id);
-- one open or paid fee per tournament, one waiting bill per VIP account
create unique index web_payments_one_request on public.web_payments (request_id) where status <> 'rejected';
create unique index web_payments_one_vip on public.web_payments (user_id) where kind = 'vip' and status = 'pending';
alter table public.web_payments enable row level security;
create policy web_payments_read on public.web_payments for select to authenticated
  using ((select public.is_master())
         or club_id = (select public.current_club_id())
         or (kind = 'tournament' and ((select public.has_cap('exams')) or (select public.has_cap('view_exams'))
                                      or (select public.has_cap('tournaments')))));
grant select on public.web_payments to authenticated;
grant all on public.web_payments to service_role;

create function public.web_price(p_kind text, p_plan int default null, p_months int default null)
returns integer language sql immutable set search_path = public as $$
  select case when p_kind = 'tournament' then 200000
              when p_kind = 'vip' then case p_plan * 100 + p_months
                when 101 then 119000 when 106 then 654000 when 112 then 1188000
                when 201 then 139000 when 206 then 774000 when 212 then 1428000 end
         end;
$$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('web-bills', 'web-bills', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy web_bills_read on storage.objects for select to authenticated
  using (bucket_id = 'web-bills' and ((select public.is_master()) or owner_id = (select auth.uid())::text));
create policy web_bills_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'web-bills'
              and public.can_request_tournament(public.try_uuid((storage.foldername(name))[1])));
-- a sender takes back only a picture that no payment uses
create policy web_bills_delete on storage.objects for delete to authenticated
  using (bucket_id = 'web-bills'
         and ((select public.is_master())
              or (owner_id = (select auth.uid())::text
                  and not exists (select 1 from public.web_payments p where p.bill_path = storage.objects.name))));

-- A club sends the bill of a plan (its Trưởng CLB) or of a tournament's website fee.
create function public.send_web_payment(p_kind text, p_bill text, p_plan int default null, p_months int default null,
                                        p_request uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_club uuid := public.current_club_id();
  v_club_name text;
  v_name text;
  v_position text;
  v_amount integer := public.web_price(p_kind, p_plan, p_months);
  v_label text;
  v_id uuid;
begin
  if not public.can_request_tournament(v_club) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if v_amount is null then
    raise exception 'invalid_vip_plan' using errcode = '22023';
  end if;
  if p_bill is null or not exists (
      select 1 from storage.objects o
       where o.bucket_id = 'web-bills' and o.name = p_bill and o.owner_id = auth.uid()::text
         and (storage.foldername(o.name))[1] = v_club::text) then
    raise exception 'web_bill_missing' using errcode = '22023';
  end if;
  select c.name into v_club_name from public.clubs c where c.id = v_club;
  select m.full_name, m.position into v_name, v_position from public.club_members m where m.user_id = auth.uid();
  if p_kind = 'vip' then
    if v_position is distinct from 'truong_clb' then
      raise exception 'vip_not_head' using errcode = 'P0001';
    end if;
    if exists (select 1 from public.web_payments w where w.user_id = auth.uid() and w.kind = 'vip' and w.status = 'pending') then
      raise exception 'web_payment_exists' using errcode = 'P0001';
    end if;
    -- a new plan holds for the time left too, so a change halfway is settled with a master
    if exists (select 1 from public.club_vip v where v.user_id = auth.uid() and v.expires_at > now() and v.plan <> p_plan) then
      raise exception 'web_plan_change' using errcode = 'P0001';
    end if;
    v_label := 'VIP Gói ' || p_plan || ' · ' || p_months || ' tháng';
  else
    select r.name into v_label from public.tournament_requests r
     where r.id = p_request and r.club_id = v_club and r.use_web and r.status <> 'rejected';
    if v_label is null then
      raise exception 'web_payment_request' using errcode = 'P0001';
    end if;
    if exists (select 1 from public.web_payments w where w.request_id = p_request and w.status <> 'rejected') then
      raise exception 'web_payment_exists' using errcode = 'P0001';
    end if;
  end if;
  insert into public.web_payments (kind, club_id, club_name, user_id, payer_name, plan, months, request_id, label, amount, bill_path)
  values (p_kind, v_club, v_club_name, auth.uid(), v_name,
          case when p_kind = 'vip' then p_plan end, case when p_kind = 'vip' then p_months end,
          case when p_kind = 'tournament' then p_request end, v_label, v_amount, p_bill)
  returning id into v_id;
  perform public.notify('master', null, 'Bill chuyển khoản mới',
    v_club_name || ' · ' || v_label || ' · ' || replace(to_char(v_amount, 'FM999,999,999'), ',', '.') || ' đ', 'admin');
  return v_id;
end $$;

-- A master sells directly (transfer shown on Zalo, cash, a gift at 0 đ): kept as confirmed at once.
create function public.record_web_payment(p_kind text, p_amount int, p_user uuid default null, p_plan int default null,
                                          p_months int default null, p_request uuid default null, p_note text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_club uuid;
  v_club_name text;
  v_name text;
  v_label text;
  v_id uuid;
begin
  if not coalesce(public.is_master(), false) then
    raise exception 'not_master' using errcode = '42501';
  end if;
  if p_amount is null or p_amount < 0 or p_amount > 100000000 then
    raise exception 'invalid_web_amount' using errcode = '22023';
  end if;
  if p_kind = 'vip' then
    if public.web_price('vip', p_plan, p_months) is null then
      raise exception 'invalid_vip_plan' using errcode = '22023';
    end if;
    if exists (select 1 from public.web_payments w where w.user_id = p_user and w.kind = 'vip' and w.status = 'pending') then
      raise exception 'web_payment_waiting' using errcode = 'P0001';
    end if;
    perform public.set_club_vip(p_user, p_months, p_plan);
    select m.club_id, m.full_name into v_club, v_name from public.club_members m where m.user_id = p_user;
    v_label := 'VIP Gói ' || p_plan || ' · ' || p_months || ' tháng';
  elsif p_kind = 'tournament' then
    select r.club_id, r.name into v_club, v_label from public.tournament_requests r
     where r.id = p_request and r.use_web and r.status <> 'rejected';
    if v_label is null then
      raise exception 'web_payment_request' using errcode = 'P0001';
    end if;
    if exists (select 1 from public.web_payments w where w.request_id = p_request and w.status <> 'rejected') then
      raise exception 'web_payment_waiting' using errcode = 'P0001';
    end if;
  else
    raise exception 'invalid_vip_plan' using errcode = '22023';
  end if;
  select c.name into v_club_name from public.clubs c where c.id = v_club;
  insert into public.web_payments (kind, club_id, club_name, user_id, payer_name, plan, months, request_id, label, amount, note,
                                   status, decided_by, decided_at)
  values (p_kind, v_club, v_club_name, p_user, v_name,
          case when p_kind = 'vip' then p_plan end, case when p_kind = 'vip' then p_months end,
          case when p_kind = 'tournament' then p_request end, v_label, p_amount, nullif(btrim(p_note), ''),
          'confirmed', auth.uid(), now())
  returning id into v_id;
  perform public.write_audit(auth.uid(), 'Ghi nhận thu phí web', v_club_name, v_label || ' · ' || p_amount || ' đ');
  return v_id;
end $$;

-- A master confirms a waiting bill (a VIP starts at once) or refuses it. Refusing one already
-- confirmed takes it out of the book; the VIP is ended apart ("Hủy VIP").
create function public.decide_web_payment(p_id uuid, p_confirm boolean, p_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  w public.web_payments;
begin
  if not coalesce(public.is_master(), false) then
    raise exception 'not_master' using errcode = '42501';
  end if;
  select * into w from public.web_payments where id = p_id for update;
  if w.id is null or p_confirm is null or w.status = 'rejected' or (p_confirm and w.status <> 'pending') then
    raise exception 'web_payment_decided' using errcode = 'P0001';
  end if;
  if p_confirm then
    if w.kind = 'vip' then
      perform public.set_club_vip(w.user_id, w.months, w.plan);
    end if;
    update public.web_payments set status = 'confirmed', decided_by = auth.uid(), decided_at = now() where id = p_id;
    if w.kind = 'tournament' and w.club_id is not null then
      perform public.notify(null, w.club_id, 'Đã nhận phí sử dụng web', w.label || '.', 'tournaments');
    end if;
  else
    if nullif(btrim(p_reason), '') is null then
      raise exception 'web_payment_reason' using errcode = '22023';
    end if;
    update public.web_payments
       set status = 'rejected', reject_reason = left(btrim(p_reason), 500), decided_by = auth.uid(), decided_at = now()
     where id = p_id;
    if w.club_id is not null then
      perform public.notify(null, w.club_id, 'Bill chuyển khoản chưa được chấp nhận',
        w.label || '. Lý do: ' || btrim(p_reason), case w.kind when 'vip' then 'athletes' else 'tournaments' end);
    end if;
  end if;
  perform public.write_audit(auth.uid(),
    case when p_confirm then 'Xác nhận thu phí web' when w.status = 'confirmed' then 'Hủy ghi nhận phí web' else 'Từ chối bill phí web' end,
    w.club_name, w.label || ' · ' || w.amount || ' đ');
end $$;

revoke all on function public.web_price(text, int, int) from public, anon;
revoke all on function public.send_web_payment(text, text, int, int, uuid) from public, anon;
revoke all on function public.record_web_payment(text, int, uuid, int, int, uuid, text) from public, anon;
revoke all on function public.decide_web_payment(uuid, boolean, text) from public, anon;
grant execute on function public.web_price(text, int, int) to authenticated, service_role;
grant execute on function public.send_web_payment(text, text, int, int, uuid) to authenticated, service_role;
grant execute on function public.record_web_payment(text, int, uuid, int, int, uuid, text) to authenticated, service_role;
grant execute on function public.decide_web_payment(uuid, boolean, text) to authenticated, service_role;
