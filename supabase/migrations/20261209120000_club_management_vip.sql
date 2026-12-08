-- Federation brief "điều chỉnh lần 3" (2026-12-09), second part: "Quản lý" on the club profile
-- page, with attendance (điểm danh) and tuition (học phí). Only masters and clubs whose Trưởng CLB
-- a master made VIP (a month at a time) see it; no other staff role does.
--   * attendance: masters, and the Trưởng CLB, HLV and trợ giảng accounts of a VIP club;
--   * tuition: masters and the VIP Trưởng CLB.
-- Answers of the user (2026-12-09): per-day tuition = rate × (present + unexcused absences);
-- 3- and 6-month payments are recorded with the amount actually paid.

-- ================================================================ VIP

create table public.club_vip (
  user_id uuid primary key references auth.users (id) on delete cascade,
  expires_at timestamptz not null,
  granted_by uuid references auth.users (id) on delete set null,
  granted_at timestamptz not null default now()
);
alter table public.club_vip enable row level security;
create policy club_vip_read on public.club_vip for select to authenticated
  using (user_id = auth.uid() or public.is_master());
grant select on public.club_vip to authenticated;
grant all on public.club_vip to service_role;

-- End of a club's VIP period: that of its approved Trưởng CLB; null when none or expired.
-- A Trưởng CLB heading several clubs makes all of them VIP.
create or replace function public.club_vip_until(p_club uuid)
returns timestamptz language sql stable security definer set search_path = public as $$
  select max(v.expires_at)
    from public.club_head_links l
    join public.club_vip v on v.user_id = l.user_id
   where l.club_id = p_club and l.status = 'approved' and v.expires_at > now();
$$;

-- Attendance: masters, or an active full-access account (Trưởng CLB, HLV, trợ giảng) of the VIP club.
create or replace function public.can_take_attendance(p_club uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_master() or (
    p_club is not null
    and exists (select 1 from public.club_members m
                 where m.user_id = auth.uid() and m.active and m.scope = 'full' and m.club_id = p_club)
    and public.club_vip_until(p_club) is not null);
$$;

-- Tuition: masters, or the VIP Trưởng CLB working on the club.
create or replace function public.can_manage_tuition(p_club uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_master() or (
    p_club is not null
    and exists (select 1 from public.club_members m
                 where m.user_id = auth.uid() and m.active and m.scope = 'full' and m.club_id = p_club
                   and m.position = 'truong_clb')
    and public.club_vip_until(p_club) is not null);
$$;

-- Masters grant or extend VIP by whole months from today or from the current end; 0 ends it.
create or replace function public.set_club_vip(p_user uuid, p_months int)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  v_until timestamptz;
  v_club uuid;
begin
  if not public.is_master() then
    raise exception 'not_master' using errcode = '42501';
  end if;
  if p_months is null or p_months < 0 or p_months > 12 then
    raise exception 'invalid_vip_months' using errcode = '22023';
  end if;
  select m.club_id into v_club from public.club_members m
   where m.user_id = p_user and m.position = 'truong_clb' and m.scope = 'full';
  if v_club is null then
    raise exception 'vip_not_head' using errcode = 'P0001';
  end if;
  if p_months = 0 then
    delete from public.club_vip where user_id = p_user;
    return null;
  end if;
  insert into public.club_vip (user_id, expires_at, granted_by)
  values (p_user, now() + make_interval(months => p_months), auth.uid())
  on conflict (user_id) do update
    set expires_at = greatest(public.club_vip.expires_at, now()) + make_interval(months => p_months),
        granted_by = auth.uid(),
        granted_at = now()
  returning expires_at into v_until;
  perform public.notify(null, v_club, 'Câu lạc bộ được kích hoạt VIP',
    'Trang Quản lý (điểm danh, học phí) ở Hồ sơ thành viên mở đến '
      || to_char(v_until at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM/YYYY') || '.',
    'athletes');
  return v_until;
end $$;

-- ================================================================ attendance

-- The athlete belongs to the club the row is written for.
create or replace function public.athlete_in_club(p_athlete uuid, p_club uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.athletes a where a.id = p_athlete and a.club_id = p_club);
$$;

-- One mark per athlete and day: 'v' present, 'x' excused absence. No row on a training day
-- means an absence without leave.
create table public.attendance_marks (
  club_id uuid not null references public.clubs (id) on delete cascade,
  athlete_id uuid not null references public.athletes (id) on delete cascade,
  day date not null,
  mark text not null check (mark in ('v', 'x')),
  updated_by uuid default auth.uid() references auth.users (id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (athlete_id, day)
);
create index attendance_marks_club_day on public.attendance_marks (club_id, day);
alter table public.attendance_marks enable row level security;
create policy attendance_marks_read on public.attendance_marks for select to authenticated
  using (public.can_take_attendance(club_id));
create policy attendance_marks_insert on public.attendance_marks for insert to authenticated
  with check (public.can_take_attendance(club_id) and public.athlete_in_club(athlete_id, club_id)
              and day <= (now() at time zone 'Asia/Ho_Chi_Minh')::date);
create policy attendance_marks_update on public.attendance_marks for update to authenticated
  using (public.can_take_attendance(club_id))
  with check (public.can_take_attendance(club_id) and public.athlete_in_club(athlete_id, club_id)
              and day <= (now() at time zone 'Asia/Ho_Chi_Minh')::date);
create policy attendance_marks_delete on public.attendance_marks for delete to authenticated
  using (public.can_take_attendance(club_id));
grant select, insert, update, delete on public.attendance_marks to authenticated;
grant all on public.attendance_marks to service_role;

-- Training days the club cancelled (holidays, storms…): not counted for anyone.
create table public.attendance_off_days (
  club_id uuid not null references public.clubs (id) on delete cascade,
  day date not null,
  note text check (note is null or length(note) <= 120),
  primary key (club_id, day)
);
alter table public.attendance_off_days enable row level security;
create policy attendance_off_days_read on public.attendance_off_days for select to authenticated
  using (public.can_take_attendance(club_id));
create policy attendance_off_days_insert on public.attendance_off_days for insert to authenticated
  with check (public.can_take_attendance(club_id));
create policy attendance_off_days_update on public.attendance_off_days for update to authenticated
  using (public.can_take_attendance(club_id)) with check (public.can_take_attendance(club_id));
create policy attendance_off_days_delete on public.attendance_off_days for delete to authenticated
  using (public.can_take_attendance(club_id));
grant select, insert, update, delete on public.attendance_off_days to authenticated;
grant all on public.attendance_off_days to service_role;

-- ================================================================ tuition

-- Rate of a club from a month on: per month, or per training day ('day').
create table public.tuition_rates (
  club_id uuid not null references public.clubs (id) on delete cascade,
  from_month date not null check (from_month = date_trunc('month', from_month)::date),
  mode text not null check (mode in ('month', 'day')),
  amount integer not null check (amount between 0 and 100000000),
  updated_at timestamptz not null default now(),
  primary key (club_id, from_month)
);

-- Per student: first and last month of training (null: from the first attendance mark / still
-- training). Attendance and tuition count only these months; the Trưởng CLB sets them.
create table public.student_terms (
  athlete_id uuid primary key references public.athletes (id) on delete cascade,
  club_id uuid not null references public.clubs (id) on delete cascade,
  start_month date check (start_month is null or start_month = date_trunc('month', start_month)::date),
  stop_month date check (stop_month is null or stop_month = date_trunc('month', stop_month)::date),
  constraint student_terms_range check (start_month is null or stop_month is null or start_month <= stop_month)
);

-- A payment covers 1, 3 or 6 months from from_month, for the amount actually received.
create table public.tuition_payments (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs (id) on delete cascade,
  athlete_id uuid not null references public.athletes (id) on delete cascade,
  from_month date not null check (from_month = date_trunc('month', from_month)::date),
  months smallint not null check (months in (1, 3, 6)),
  amount integer not null check (amount between 0 and 1000000000),
  paid_on date not null default ((now() at time zone 'Asia/Ho_Chi_Minh')::date),
  note text check (note is null or length(note) <= 200),
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index tuition_payments_club on public.tuition_payments (club_id, athlete_id);

alter table public.tuition_rates enable row level security;
alter table public.student_terms enable row level security;
alter table public.tuition_payments enable row level security;

create policy tuition_rates_read on public.tuition_rates for select to authenticated
  using (public.can_manage_tuition(club_id));
create policy tuition_rates_insert on public.tuition_rates for insert to authenticated
  with check (public.can_manage_tuition(club_id));
create policy tuition_rates_update on public.tuition_rates for update to authenticated
  using (public.can_manage_tuition(club_id)) with check (public.can_manage_tuition(club_id));
create policy tuition_rates_delete on public.tuition_rates for delete to authenticated
  using (public.can_manage_tuition(club_id));

-- Attendance takers read the terms (they decide which days count); only tuition managers write them.
create policy student_terms_read on public.student_terms for select to authenticated
  using (public.can_take_attendance(club_id));
create policy student_terms_insert on public.student_terms for insert to authenticated
  with check (public.can_manage_tuition(club_id) and public.athlete_in_club(athlete_id, club_id));
create policy student_terms_update on public.student_terms for update to authenticated
  using (public.can_manage_tuition(club_id))
  with check (public.can_manage_tuition(club_id) and public.athlete_in_club(athlete_id, club_id));
create policy student_terms_delete on public.student_terms for delete to authenticated
  using (public.can_manage_tuition(club_id));

create policy tuition_payments_read on public.tuition_payments for select to authenticated
  using (public.can_manage_tuition(club_id));
create policy tuition_payments_insert on public.tuition_payments for insert to authenticated
  with check (public.can_manage_tuition(club_id) and public.athlete_in_club(athlete_id, club_id));
create policy tuition_payments_update on public.tuition_payments for update to authenticated
  using (public.can_manage_tuition(club_id))
  with check (public.can_manage_tuition(club_id) and public.athlete_in_club(athlete_id, club_id));
create policy tuition_payments_delete on public.tuition_payments for delete to authenticated
  using (public.can_manage_tuition(club_id));

grant select, insert, update, delete on public.tuition_rates, public.student_terms, public.tuition_payments to authenticated;
grant all on public.tuition_rates, public.student_terms, public.tuition_payments to service_role;

-- ================================================================ grants

-- Signed-in accounts only (RLS already filters; this keeps anonymous API keys off entirely).
revoke all on public.club_vip, public.attendance_marks, public.attendance_off_days, public.tuition_rates,
  public.student_terms, public.tuition_payments from anon;

revoke all on function public.club_vip_until(uuid) from public, anon;
revoke all on function public.can_take_attendance(uuid) from public, anon;
revoke all on function public.can_manage_tuition(uuid) from public, anon;
revoke all on function public.set_club_vip(uuid, int) from public, anon;
revoke all on function public.athlete_in_club(uuid, uuid) from public, anon;
grant execute on function public.club_vip_until(uuid) to authenticated, service_role;
grant execute on function public.can_take_attendance(uuid) to authenticated, service_role;
grant execute on function public.can_manage_tuition(uuid) to authenticated, service_role;
grant execute on function public.set_club_vip(uuid, int) to authenticated, service_role;
grant execute on function public.athlete_in_club(uuid, uuid) to authenticated, service_role;
