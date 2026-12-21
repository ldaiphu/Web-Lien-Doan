-- Club-opened belt exams may invite other clubs ("CLB cùng tham gia").
-- The organizing club picks the invited clubs while the exam waits for confirmation; an invited club
-- enters its own candidates while the exam is still "proposed" and before the list deadline.
-- The organizing club sees every entry of its exam (for its request to the federation) and may remove
-- any entry while the exam is open. Federation exams are unchanged.

alter table public.belt_exams add column if not exists guest_club_ids uuid[] not null default '{}';
comment on column public.belt_exams.guest_club_ids is
  'Clubs invited by the organizing club to enter candidates in its exam (club exams only).';

-- Tidies the list (no organizer, no duplicates), refuses unknown or guest units, and notifies
-- newly invited clubs.
create or replace function public.check_exam_guest_clubs()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old uuid[] := case when tg_op = 'UPDATE' then old.guest_club_ids else '{}'::uuid[] end;
  v_club text;
  c uuid;
begin
  if new.club_id is null then
    new.guest_club_ids := '{}';
    return new;
  end if;
  new.guest_club_ids := coalesce(array(
    select distinct g from unnest(coalesce(new.guest_club_ids, '{}')) g where g is distinct from new.club_id
  ), '{}');
  if cardinality(new.guest_club_ids) > 30 then
    raise exception 'exam_guest_clubs_too_many' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from unnest(new.guest_club_ids) g
    where not exists (select 1 from public.clubs k where k.id = g and not k.guest)
  ) then
    raise exception 'exam_guest_club_invalid' using errcode = 'P0001';
  end if;
  select name into v_club from public.clubs where id = new.club_id;
  foreach c in array new.guest_club_ids loop
    if not (c = any(v_old)) then
      perform public.notify(null, c, coalesce(v_club, 'Câu lạc bộ') || ' mời cùng tham gia kỳ thi thăng đai',
                            new.name || ' · ngày ' || to_char(new.exam_date, 'DD/MM/YYYY'), 'exams');
    end if;
  end loop;
  return new;
end $$;

revoke execute on function public.check_exam_guest_clubs() from public, anon, authenticated;

create trigger belt_exams_guest_clubs
  before insert or update of guest_club_ids, club_id on public.belt_exams
  for each row execute function public.check_exam_guest_clubs();

-- True for a full account of the club that organizes the exam.
create or replace function public.belt_exam_organizer(p_exam uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select e.club_id is not null and e.club_id = public.current_club_id() and public.current_club_scope() = 'full'
    from public.belt_exams e where e.id = p_exam), false);
$$;

revoke execute on function public.belt_exam_organizer(uuid) from public, anon;
grant execute on function public.belt_exam_organizer(uuid) to authenticated, service_role;

-- Entries may change: the organizer while its exam is proposed (as before); an invited club while it
-- is proposed and before the list deadline; anyone while a federation exam is open (as before).
create or replace function public.belt_exam_open(p_exam uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select case
      when e.club_id is not null then e.status = 'proposed' and (
        e.club_id = public.current_club_id()
        or (public.current_club_id() = any(e.guest_club_ids)
            and (e.registration_deadline is null or now() <= e.registration_deadline)))
      else e.status = 'confirmed' and (e.registration_deadline is null or now() <= e.registration_deadline)
    end
    from public.belt_exams e where e.id = p_exam), false);
$$;

alter policy belt_exams_read_signed_in on public.belt_exams
  using (status = any (array['confirmed', 'completed'])
         or club_id = public.current_club_id()
         or coalesce(public.current_club_id() = any(guest_club_ids), false)
         or public.has_cap('view_exams'));

alter policy belt_exam_entries_read on public.belt_exam_entries
  using (public.has_cap('view_exams') or club_id = public.current_club_id() or public.belt_exam_organizer(exam_id));

alter policy belt_exam_entries_delete on public.belt_exam_entries
  using (public.has_cap('exams')
         or (public.can_access_club(club_id) and public.belt_exam_open(exam_id))
         or (public.belt_exam_organizer(exam_id) and public.belt_exam_open(exam_id)));
