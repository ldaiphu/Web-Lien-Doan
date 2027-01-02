-- Clubs add candidates to a confirmed club exam until the end of the exam day (Vietnam time), no longer on
-- that day only (the user, 2027-01-02: "để tự bổ sung tới hết ngày thi"): an exam confirmed with an empty
-- list kept its club out until the day itself. The rest of 20261227090000_exam_day_additions.sql stays:
-- each such entry is marked added_late, the club may change or remove only those entries, and nobody is
-- added once the club has sent its mark sheet.
-- The office now gets one bell notice for the candidates a club adds together, not one for each.

create or replace function public.belt_exam_late_open(p_exam uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select e.club_id is not null
       and e.status = 'confirmed'
       and e.exam_date >= (now() at time zone 'Asia/Ho_Chi_Minh')::date
       and (e.club_id = public.current_club_id() or public.current_club_id() = any(e.guest_club_ids))
    from public.belt_exams e where e.id = p_exam), false);
$$;

create or replace function public.mark_late_exam_entry()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare v_exam text; v_club text;
begin
  -- Inside a security definer function current_user is the owner: read the caller's role from the JWT.
  if coalesce(auth.role(), '') <> 'authenticated' or coalesce(public.has_cap('exams'), false) then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    new.added_late := old.added_late;
    return new;
  end if;
  new.added_late := not coalesce(public.belt_exam_open(new.exam_id), false)
                    and coalesce(public.belt_exam_late_open(new.exam_id), false);
  if new.added_late then
    if exists (select 1 from public.belt_exam_mark_sheets s where s.exam_id = new.exam_id and s.submitted_at is not null) then
      raise exception 'exam_marks_sent' using errcode = 'P0001';
    end if;
    -- candidates are saved one by one: tell the office once for those the club adds within ten minutes
    if not exists (
      select 1 from public.belt_exam_entries x
      where x.exam_id = new.exam_id and x.club_id = new.club_id and x.added_late
        and x.created_at > now() - interval '10 minutes'
    ) then
      select name into v_exam from public.belt_exams where id = new.exam_id;
      select name into v_club from public.clubs where id = new.club_id;
      perform public.notify('exams', null, 'CLB bổ sung võ sinh vào kỳ thi',
        left(coalesce(v_club, '') || ' bổ sung võ sinh, xem nhãn "Bổ sung" trong danh sách dự thi – ' || coalesce(v_exam, ''), 500), 'exams');
    end if;
  end if;
  return new;
end $$;
