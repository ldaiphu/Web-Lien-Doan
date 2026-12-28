-- "Gửi thông báo" and "Nhật ký" for masters (request of 2026-12-29).
-- Adds the table audit_log, the functions write_audit, audit_change, send_notice and eight triggers.
-- Replaces no function and changes no existing table.

-- ================================================================ audit log

create table public.audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor uuid references auth.users (id) on delete set null,
  -- kept as text, so the line still says who after the account is gone
  actor_login text,
  action text not null check (length(action) <= 80),
  target text check (length(target) <= 300),
  detail text check (length(detail) <= 500)
);
comment on table public.audit_log is
  'Who changed rights, accounts and records, and when. Read by masters; written only by triggers, RPCs and Edge Functions.';

alter table public.audit_log enable row level security;
create policy audit_log_master_read on public.audit_log
  for select to authenticated using ((select coalesce(public.is_master(), false)));
revoke all on public.audit_log from anon, authenticated;
grant select on public.audit_log to authenticated;
grant all on public.audit_log to service_role;

create function public.write_audit(p_actor uuid, p_action text, p_target text, p_detail text default null)
returns void language sql security definer set search_path = public as $$
  insert into public.audit_log (actor, actor_login, action, target, detail)
  values (p_actor, (select u.email from auth.users u where u.id = p_actor), left(p_action, 80), left(p_target, 300), left(p_detail, 500));
$$;
-- only Edge Functions (service role) and the definer functions below: nobody writes a line by hand
revoke all on function public.write_audit(uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.write_audit(uuid, text, text, text) to service_role;

-- One line per change worth following. Without a signed-in user (the purge job, the SQL editor,
-- Edge Functions, which write their own lines) nothing is logged.
create function public.audit_change()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_actor uuid := auth.uid();
  -- the row as json: each table has its own columns
  o jsonb := case when tg_op = 'INSERT' then '{}'::jsonb else to_jsonb(old) end;
  n jsonb := case when tg_op = 'DELETE' then '{}'::jsonb else to_jsonb(new) end;
  r jsonb := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  v_club text;
  v_action text;
  v_target text;
  v_detail text;
begin
  if v_actor is null then
    return null;
  end if;
  begin
    if r ? 'club_id' then
      select c.name into v_club from public.clubs c where c.id = (r ->> 'club_id')::uuid;
    end if;
    case tg_table_name
      when 'club_members' then
        -- a Trưởng CLB switching between their own clubs is not a change of rights
        if (r ->> 'user_id')::uuid = v_actor then
          return null;
        end if;
        v_target := r ->> 'full_name';
        v_detail := v_club;
        if tg_op = 'DELETE' then
          v_action := 'Gỡ tài khoản';
        elsif o -> 'active' is distinct from n -> 'active' then
          v_action := case when (n ->> 'active')::boolean then 'Mở khóa tài khoản' else 'Khóa tài khoản' end;
        elsif o -> 'club_id' is distinct from n -> 'club_id' then
          v_action := 'Đổi câu lạc bộ của tài khoản';
        elsif o -> 'position' is distinct from n -> 'position' then
          v_action := 'Đổi chức vụ tài khoản';
        end if;
      when 'club_vip' then
        v_action := case tg_op when 'DELETE' then 'Hủy VIP' when 'INSERT' then 'Kích hoạt VIP' else 'Gia hạn VIP' end;
        select m.full_name into v_target from public.club_members m where m.user_id = (r ->> 'user_id')::uuid;
        v_detail := 'đến ' || to_char((r ->> 'expires_at')::timestamptz at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY');
      when 'clubs' then
        v_target := r ->> 'name';
        if tg_op = 'DELETE' then
          v_action := 'Xóa câu lạc bộ';
        elsif o -> 'name' is distinct from n -> 'name' then
          v_action := 'Đổi tên câu lạc bộ';
          v_detail := 'tên cũ: ' || (o ->> 'name');
        end if;
      when 'athletes' then
        v_action := 'Xóa hồ sơ thành viên';
        v_target := r ->> 'full_name';
        v_detail := v_club;
      when 'tournaments' then
        v_action := 'Xóa giải đấu';
        v_target := r ->> 'name';
      when 'belt_exams' then
        v_action := 'Xóa kỳ thi thăng đai';
        v_target := r ->> 'name';
      when 'fee_confirmations' then
        v_action := 'Hủy xác nhận lệ phí';
        v_target := v_club;
        v_detail := concat_ws(' · ', case r ->> 'kind' when 'exam' then 'thi thăng đai' else 'giải đấu' end, (r ->> 'amount') || ' đ');
      when 'finance_entries' then
        v_action := case tg_op when 'DELETE' then 'Xóa dòng thu chi' else 'Sửa dòng thu chi' end;
        v_target := r ->> 'description';
        v_detail := case tg_op when 'DELETE' then (o ->> 'amount') || ' đ' else (o ->> 'amount') || ' đ sang ' || (n ->> 'amount') || ' đ' end;
      else
        null;
    end case;
    if v_action is not null then
      perform public.write_audit(v_actor, v_action, v_target, v_detail);
    end if;
  exception when others then
    -- the log never stands in the way of the work itself
    raise warning 'audit_change on %: %', tg_table_name, sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.audit_change() from public, anon, authenticated;

create trigger club_members_audit after update or delete on public.club_members
  for each row execute function public.audit_change();
create trigger club_vip_audit after insert or update or delete on public.club_vip
  for each row execute function public.audit_change();
create trigger clubs_audit after update or delete on public.clubs
  for each row execute function public.audit_change();
create trigger athletes_audit after delete on public.athletes
  for each row execute function public.audit_change();
create trigger tournaments_audit after delete on public.tournaments
  for each row execute function public.audit_change();
create trigger belt_exams_audit after delete on public.belt_exams
  for each row execute function public.audit_change();
create trigger fee_confirmations_audit after delete on public.fee_confirmations
  for each row execute function public.audit_change();
create trigger finance_entries_audit after update or delete on public.finance_entries
  for each row execute function public.audit_change();

-- ================================================================ notices to clubs

-- A master writes to the bell of the clubs in [p_clubs], or of every federation club (null).
-- One line per club, not a broadcast: a broadcast would also reach the units outside the federation.
create function public.send_notice(p_title text, p_body text, p_clubs uuid[] default null)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_title text := btrim(coalesce(p_title, ''));
  v_body text := nullif(btrim(coalesce(p_body, '')), '');
  v_count int;
begin
  if not coalesce(public.is_master(), false) then
    raise exception 'not_master' using errcode = '42501';
  end if;
  if length(v_title) not between 1 and 200 or length(coalesce(v_body, '')) > 500 then
    raise exception 'notice_invalid' using errcode = '22023';
  end if;
  insert into public.notifications (club_id, title, body)
  select c.id, v_title, v_body from public.clubs c
   where not c.guest and (p_clubs is null or c.id = any (p_clubs));
  get diagnostics v_count = row_count;
  if v_count = 0 then
    raise exception 'notice_no_clubs' using errcode = '22023';
  end if;
  perform public.write_audit(auth.uid(), 'Gửi thông báo', v_title,
    case when p_clubs is null then 'tất cả ' else '' end || v_count || ' câu lạc bộ');
  return v_count;
end $$;
revoke all on function public.send_notice(text, text, uuid[]) from public, anon;
grant execute on function public.send_notice(text, text, uuid[]) to authenticated, service_role;
