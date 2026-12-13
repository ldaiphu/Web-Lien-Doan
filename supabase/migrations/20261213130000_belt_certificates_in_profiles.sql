-- Member profiles and belt exams (2026-12-13, the user's requests after testing on the live site):
--   1. Each certificate scan of a profile carries what the paper says: the belt, the certificate
--      number, the date of issue, and for a belt earned outside the federation's exams a photo of
--      the decision recognising it. The number and date now sit next to their paper.
--   2. "Hủy cập nhật vào hồ sơ": undoes publish_exam_results after a mistaken or test update.
-- Changes no existing function. Apply after 20261213120000_exam_black_belt_and_checks.sql if that
-- file exists (its check levels never change a belt, and the undo skips them too).

-- ================================================================ 1. certificate details

-- One object per scan, in the order of certificate_paths:
--   {"belt": text|null, "no": text|null, "date": "YYYY-MM-DD"|null, "decision": athlete-files path|null}
-- The decision photo sits in athlete-files under the club's folder, like the scans. Profiles saved
-- before this column show belt_certificate_no / belt_certificate_date on the first scan (the app
-- reads them so), and the app keeps writing those two from the first scan for the exports.
alter table public.athletes
  add column if not exists certificate_details jsonb not null default '[]'::jsonb,
  add constraint athletes_certificate_details_valid check (
    jsonb_typeof(certificate_details) = 'array'
    and jsonb_array_length(certificate_details) <= 3
    and length(certificate_details::text) <= 3000);

-- ================================================================ 2. undo an exam update

-- Members get back the belt they held before the exam, unless their profile has moved on since;
-- the exam's certificates are revoked (their QR page says so), and the exam is open for grading
-- again, so it can be fixed and updated anew (publish_exam_results revives the certificates).
-- Returns how many profiles got their belt back.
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

  update public.athletes a set belt_rank = en.current_belt
    from public.belt_exam_entries en
   where en.exam_id = p_exam
     and en.athlete_id = a.id
     and en.result in ('passed', 'top', 'runner_up')
     and en.target_belt not like 'Kiểm tra %'
     and a.belt_rank is not distinct from en.target_belt;
  get diagnostics n = row_count;

  update public.certificates c set revoked = true
   where c.kind = 'belt'
     and c.source_id in (select id from public.belt_exam_entries where exam_id = p_exam);

  update public.belt_exams set status = 'confirmed' where id = p_exam;
  return n;
end $$;

revoke execute on function public.unpublish_exam_results(uuid) from public, anon;
grant execute on function public.unpublish_exam_results(uuid) to authenticated, service_role;
