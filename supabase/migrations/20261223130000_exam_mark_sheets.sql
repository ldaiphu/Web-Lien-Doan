-- "Bảng chấm thi" on the web: the club that held a belt exam types in the judges' marks from the signed
-- paper sheet, saves as it goes, then sends them to the federation, which locks them. The marks only
-- propose results: the kế toán still checks them and writes the results in "Chấm kết quả".

-- One mark: a score from 0 to 10 (5 and up passes) or "dat" / "khong_dat", by part of the exam.
create or replace function public.valid_exam_marks(p jsonb)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(jsonb_typeof(p) = 'object' and not exists (
    select 1 from jsonb_each(case when jsonb_typeof(p) = 'object' then p else '{}'::jsonb end) m
    where m.key not in ('kata', 'waza', 'kumite', 'kihon', 'the_luc')
       or not case jsonb_typeof(m.value)
            when 'number' then (m.value #>> '{}')::numeric between 0 and 10
            when 'string' then (m.value #>> '{}') in ('dat', 'khong_dat')
            else false end), false);
$$;

create table public.belt_exam_marks (
  entry_id uuid primary key references public.belt_exam_entries (id) on delete cascade,
  exam_id uuid not null references public.belt_exams (id) on delete cascade,
  marks jsonb not null default '{}' check (public.valid_exam_marks(marks)),
  -- Chosen by hand; null = worked out from the marks.
  result text check (result in ('passed', 'failed', 'top', 'runner_up')),
  note text check (length(note) <= 300),
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now()
);
create index belt_exam_marks_exam on public.belt_exam_marks (exam_id);
alter table public.belt_exam_marks enable row level security;

-- When the club sent the sheet; null again once the federation gives it back.
create table public.belt_exam_mark_sheets (
  exam_id uuid primary key references public.belt_exams (id) on delete cascade,
  submitted_at timestamptz,
  submitted_by uuid references auth.users (id) on delete set null
);
alter table public.belt_exam_mark_sheets enable row level security;

-- The organizing club's full accounts (Trưởng CLB, HLV, trợ giảng), while the federation takes
-- results and until the sheet is sent.
create or replace function public.can_mark_exam(p_exam uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.belt_exam_organizer(p_exam)
    and exists (select 1 from public.belt_exams e
                 where e.id = p_exam and e.status = 'confirmed' and e.results_due is not null and now() <= e.results_due)
    and not exists (select 1 from public.belt_exam_mark_sheets s where s.exam_id = p_exam and s.submitted_at is not null);
$$;

create policy belt_exam_marks_read on public.belt_exam_marks for select to authenticated
  using (public.has_cap('view_exams') or public.belt_exam_organizer(exam_id));
create policy belt_exam_marks_insert on public.belt_exam_marks for insert to authenticated
  with check (public.can_mark_exam(exam_id));
create policy belt_exam_marks_update on public.belt_exam_marks for update to authenticated
  using (public.can_mark_exam(exam_id)) with check (public.can_mark_exam(exam_id));
create policy belt_exam_mark_sheets_read on public.belt_exam_mark_sheets for select to authenticated
  using (public.has_cap('view_exams') or public.belt_exam_organizer(exam_id));

-- A mark belongs to an entry of its own exam.
create or replace function public.stamp_exam_mark()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.belt_exam_entries e where e.id = new.entry_id and e.exam_id = new.exam_id) then
    raise exception 'exam_mark_entry_invalid' using errcode = 'P0001';
  end if;
  new.updated_by := auth.uid();
  new.updated_at := now();
  return new;
end $$;
create trigger belt_exam_marks_stamp before insert or update on public.belt_exam_marks
  for each row execute function public.stamp_exam_mark();

-- The club sends its sheet, with a photo or scan of the signed paper sheet already among its result files.
create or replace function public.submit_exam_marks(p_exam uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_name text;
begin
  if not public.can_mark_exam(p_exam) then raise exception 'not_allowed' using errcode = '42501'; end if;
  if not exists (select 1 from public.belt_exam_entries where exam_id = p_exam)
     or exists (select 1 from public.belt_exam_entries e
                 where e.exam_id = p_exam
                   and not exists (select 1 from public.belt_exam_marks m
                                    where m.entry_id = e.id and (m.marks <> '{}'::jsonb or m.result is not null))) then
    raise exception 'exam_marks_missing' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.documents d
                  where d.exam_id = p_exam and d.is_exam_result and d.club_id = public.current_club_id()) then
    raise exception 'exam_paper_sheet_missing' using errcode = 'P0001';
  end if;
  insert into public.belt_exam_mark_sheets (exam_id, submitted_at, submitted_by) values (p_exam, now(), auth.uid())
    on conflict (exam_id) do update set submitted_at = excluded.submitted_at, submitted_by = excluded.submitted_by;
  select name into v_name from public.belt_exams where id = p_exam;
  perform public.notify('exams', null, 'Câu lạc bộ đã gửi bảng chấm thi thăng đai', v_name, 'exams');
end $$;

-- The federation gives the sheet back to the club for corrections.
create or replace function public.reopen_exam_marks(p_exam uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_name text;
  v_club uuid;
begin
  if not coalesce(public.has_cap('exams'), false) then raise exception 'not_allowed' using errcode = '42501'; end if;
  select name, club_id into v_name, v_club from public.belt_exams where id = p_exam and status = 'confirmed';
  if not found then raise exception 'exam_not_confirmed' using errcode = 'P0001'; end if;
  update public.belt_exam_mark_sheets set submitted_at = null where exam_id = p_exam and submitted_at is not null;
  if found then
    perform public.notify(null, v_club, 'Liên đoàn mở lại bảng chấm thi để câu lạc bộ sửa', v_name, 'exams');
  end if;
end $$;

revoke all on public.belt_exam_marks, public.belt_exam_mark_sheets from anon;
grant select, insert, update on public.belt_exam_marks to authenticated;
grant select on public.belt_exam_mark_sheets to authenticated;
grant all on public.belt_exam_marks, public.belt_exam_mark_sheets to service_role;
revoke execute on function public.can_mark_exam(uuid), public.submit_exam_marks(uuid), public.reopen_exam_marks(uuid) from public, anon;
grant execute on function public.can_mark_exam(uuid), public.submit_exam_marks(uuid), public.reopen_exam_marks(uuid) to authenticated, service_role;
revoke execute on function public.stamp_exam_mark() from public, anon, authenticated;
