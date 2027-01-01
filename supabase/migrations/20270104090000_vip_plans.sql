-- VIP plans (the user's prices, 2027-01-01): Gói 1 is "Quản lý" (attendance, tuition), Gói 2 adds the
-- photo store. Sold for 1, 6 or 12 months; the prices are in web_prices (20270106090000). Runs after
-- 20270103090000_vip_photos.sql.

alter table public.club_vip add column plan smallint not null default 1 check (plan in (1, 2));

-- Plan of a club's running VIP (the best one when it has several heads); null when not VIP.
create function public.club_vip_plan(p_club uuid)
returns smallint language sql stable security definer set search_path = public as $$
  select max(v.plan)
    from public.club_head_links l
    join public.club_vip v on v.user_id = l.user_id
   where l.club_id = p_club and l.status = 'approved' and v.expires_at > now();
$$;

-- Adding photos needs Gói 2 (masters aside); seeing and deleting those left does not.
create or replace function public.can_add_club_photo(p_club uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(p_club is not null and public.can_take_attendance(p_club)
                  and (public.is_master() or public.club_vip_plan(p_club) = 2)
                  and public.club_photo_used(p_club) < public.club_photo_quota(), false);
$$;

-- As before, with the plan: it holds from now on, for the time left too. A page opened before this
-- migration sends no plan and gets Gói 1.
drop function public.set_club_vip(uuid, int);
create function public.set_club_vip(p_user uuid, p_months int, p_plan int default 1)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  v_until timestamptz;
  v_club uuid;
begin
  if not coalesce(public.is_master(), false) then
    raise exception 'not_master' using errcode = '42501';
  end if;
  if p_months is null or p_months < 0 or p_months > 12 then
    raise exception 'invalid_vip_months' using errcode = '22023';
  end if;
  if p_plan is null or p_plan not in (1, 2) then
    raise exception 'invalid_vip_plan' using errcode = '22023';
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
  insert into public.club_vip (user_id, expires_at, granted_by, plan)
  values (p_user, now() + make_interval(months => p_months), auth.uid(), p_plan)
  on conflict (user_id) do update
    set expires_at = greatest(public.club_vip.expires_at, now()) + make_interval(months => p_months),
        granted_by = auth.uid(),
        granted_at = now(),
        plan = excluded.plan
  returning expires_at into v_until;
  perform public.notify(null, v_club, 'Câu lạc bộ được kích hoạt VIP Gói ' || p_plan,
    'Trang Quản lý (' || case p_plan when 2 then 'điểm danh, học phí, kho ảnh' else 'điểm danh, học phí' end
      || ') ở Hồ sơ thành viên mở đến '
      || to_char(v_until at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM/YYYY') || '.',
    'athletes');
  return v_until;
end $$;

-- The log names the plan; the rest of the function is as in 20270101090000.
create or replace function public.audit_change()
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
        v_detail := 'gói ' || (r ->> 'plan') || ', đến ' || to_char((r ->> 'expires_at')::timestamptz at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY');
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

revoke all on function public.club_vip_plan(uuid) from public, anon;
revoke all on function public.set_club_vip(uuid, int, int) from public, anon;
grant execute on function public.club_vip_plan(uuid) to authenticated, service_role;
grant execute on function public.set_club_vip(uuid, int, int) to authenticated, service_role;
