-- Candidates added on the exam day by the clubs of a club-opened belt exam.
-- Once the federation confirms such an exam its list is closed (belt_exam_open). On the exam day itself
-- (Vietnam time), the organizing club and the clubs it invited may still add their own candidates; each
-- such entry is marked added_late, the office (cap "exams") gets a bell notice, and the club may change or
-- remove only those entries, the same day. Once the club has sent its mark sheet no candidate is added.

alter table public.belt_exam_entries add column added_late boolean not null default false;
comment on column public.belt_exam_entries.added_late is
  'Added by a club on the exam day, after the federation confirmed the exam. Set by the server only.';
grant select (added_late) on public.belt_exam_entries to authenticated;

-- The exam day window for the signed-in club. Never NULL.
create function public.belt_exam_late_open(p_exam uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select e.club_id is not null
       and e.status = 'confirmed'
       and e.exam_date = (now() at time zone 'Asia/Ho_Chi_Minh')::date
       and (e.club_id = public.current_club_id() or public.current_club_id() = any(e.guest_club_ids))
    from public.belt_exams e where e.id = p_exam), false);
$$;
revoke execute on function public.belt_exam_late_open(uuid) from public, anon;
grant execute on function public.belt_exam_late_open(uuid) to authenticated, service_role;

-- Marks exam day entries, keeps the mark from being changed by clubs, refuses them once the mark sheet
-- was sent, and tells the office.
create function public.mark_late_exam_entry()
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
    select name into v_exam from public.belt_exams where id = new.exam_id;
    select name into v_club from public.clubs where id = new.club_id;
    perform public.notify('exams', null, 'Võ sinh bổ sung trong ngày thi',
      left(coalesce(v_club, '') || ': ' || new.full_name || ' (' || new.birth_year || ') – ' || coalesce(v_exam, ''), 500), 'exams');
  end if;
  return new;
end $$;
revoke execute on function public.mark_late_exam_entry() from public, anon, authenticated;

create trigger belt_exam_entries_late before insert or update on public.belt_exam_entries
  for each row execute function public.mark_late_exam_entry();

alter policy belt_exam_entries_insert on public.belt_exam_entries with check (
  public.has_cap('exams')
  or (public.can_access_club(club_id) and public.belt_exam_open(exam_id))
  or (public.can_access_club(club_id) and public.belt_exam_late_open(exam_id)));
alter policy belt_exam_entries_update on public.belt_exam_entries
  using (public.has_cap('exams')
         or (public.can_access_club(club_id) and public.belt_exam_open(exam_id))
         or (added_late and public.can_access_club(club_id) and public.belt_exam_late_open(exam_id)))
  with check (public.has_cap('exams')
         or (public.can_access_club(club_id) and public.belt_exam_open(exam_id))
         or (added_late and public.can_access_club(club_id) and public.belt_exam_late_open(exam_id)));
alter policy belt_exam_entries_delete on public.belt_exam_entries
  using (public.has_cap('exams')
         or (public.can_access_club(club_id) and public.belt_exam_open(exam_id))
         or (public.belt_exam_organizer(exam_id) and public.belt_exam_open(exam_id))
         or (added_late and public.can_access_club(club_id) and public.belt_exam_late_open(exam_id)));
