-- "Hủy cập nhật vào hồ sơ" follows what the update actually did (the user's go-ahead of 2026-12-13).
-- unpublish_exam_results (20261213130000) gave belts back only to entries whose result is still a
-- pass. On the live exam "test" every result had gone back to pending after the update, while the
-- profiles kept the new belts and the certificates stayed valid, so the undo would have left them.
-- A belt now goes back for every entry that holds a valid belt certificate of the exam: only
-- publish_exam_results makes those, for passes on a real belt, at the moment it writes the belt.
-- The rest is unchanged: a profile changed by hand since keeps its belt, the exam's certificates are
-- revoked, and the exam is confirmed again.

create or replace function public.unpublish_exam_results(p_exam uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  e public.belt_exams;
  n int;
begin
  if not public.has_cap('exams') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select * into e from public.belt_exams where id = p_exam;
  if not found then
    raise exception 'exam_not_found' using errcode = 'P0001';
  end if;
  if e.status <> 'completed' then
    raise exception 'exam_not_completed' using errcode = 'P0001';
  end if;

  -- Before the certificates are revoked: they say which entries the update gave a belt.
  update public.athletes a set belt_rank = en.current_belt
    from public.belt_exam_entries en
   where en.exam_id = p_exam
     and en.athlete_id = a.id
     and en.target_belt not like 'Kiểm tra %'
     and a.belt_rank is not distinct from en.target_belt
     and exists (select 1 from public.certificates c
                  where c.kind = 'belt' and c.source_id = en.id and not c.revoked);
  get diagnostics n = row_count;

  update public.certificates c set revoked = true
   where c.kind = 'belt'
     and c.source_id in (select id from public.belt_exam_entries where exam_id = p_exam);

  update public.belt_exams set status = 'confirmed' where id = p_exam;
  return n;
end $$;

revoke execute on function public.unpublish_exam_results(uuid) from public, anon;
grant execute on function public.unpublish_exam_results(uuid) to authenticated, service_role;
