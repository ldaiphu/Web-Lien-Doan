-- Each judge also gives every candidate a verdict, "Đạt" or "Không đạt", as judging boards are used to
-- (the user, 2027-01-02: "mới có điểm chưa có đạt/ không đạt theo thói quen bgk"; chosen: the judge picks
-- it, it may differ from the marks, and the club's result follows most judges). A judge may give the
-- verdict before the marks, so a row may hold only a verdict.

alter table public.exam_judge_marks add column verdict boolean;
alter table public.exam_judge_marks alter column marks set default '{}'::jsonb;

-- The judge's tablet also gets its verdicts.
create or replace function public.exam_judge_sheet(p_token text)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  l public.exam_judge_links := public.exam_judge_link(p_token);
  e public.belt_exams;
begin
  if l.token is null then
    return null;
  end if;
  select * into e from public.belt_exams where id = l.exam_id;
  return json_build_object(
    'judge', l.judge,
    'judge_name', l.judge_name,
    'judges', (select count(*) from public.exam_judge_links x where x.exam_id = l.exam_id),
    'expires_at', l.expires_at,
    'open', public.exam_marking_open(l.exam_id),
    'exam', json_build_object('id', e.id, 'name', e.name, 'exam_date', e.exam_date, 'location', e.location),
    'entries', coalesce((select json_agg(json_build_object(
        'id', x.id, 'exam_id', x.exam_id, 'club_id', x.club_id, 'full_name', x.full_name, 'birth_year', x.birth_year,
        'gender', x.gender, 'current_belt', x.current_belt, 'target_belt', x.target_belt))
      from public.belt_exam_entries x where x.exam_id = l.exam_id), '[]'::json),
    'clubs', coalesce((select json_object_agg(c.id, c.name) from public.clubs c
      where c.id in (select x.club_id from public.belt_exam_entries x where x.exam_id = l.exam_id)), '{}'::json),
    'marks', coalesce((select json_object_agg(m.entry_id, m.marks) from public.exam_judge_marks m
      where m.exam_id = l.exam_id and m.judge = l.judge), '{}'::json),
    'verdicts', coalesce((select json_object_agg(m.entry_id, m.verdict) from public.exam_judge_marks m
      where m.exam_id = l.exam_id and m.judge = l.judge and m.verdict is not null), '{}'::json));
end $$;

-- A judge writes the marks and the verdict of one candidate; no marks and no verdict clear the row.
create function public.exam_judge_save(p_token text, p_entry uuid, p_marks jsonb, p_verdict boolean)
returns void language plpgsql security definer set search_path = public as $$
declare
  l public.exam_judge_links := public.exam_judge_link(p_token);
  v_marks jsonb := coalesce(p_marks, '{}'::jsonb);
begin
  if l.token is null then
    raise exception 'exam_judge_link_closed' using errcode = 'P0001';
  end if;
  if not public.exam_marking_open(l.exam_id) then
    raise exception 'exam_judge_sheet_closed' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.belt_exam_entries x where x.id = p_entry and x.exam_id = l.exam_id) then
    raise exception 'exam_mark_entry_invalid' using errcode = 'P0001';
  end if;
  if not public.valid_exam_marks(v_marks) then
    raise exception 'exam_marks_invalid' using errcode = '22023';
  end if;
  if v_marks = '{}'::jsonb and p_verdict is null then
    delete from public.exam_judge_marks where entry_id = p_entry and judge = l.judge;
    return;
  end if;
  insert into public.exam_judge_marks (entry_id, judge, exam_id, marks, verdict)
  values (p_entry, l.judge, l.exam_id, v_marks, p_verdict)
  on conflict (entry_id, judge) do update set marks = excluded.marks, verdict = excluded.verdict, updated_at = now();
end $$;

-- The three-argument save of 20270109090000 would leave the verdict as it was: only the new one is open.
revoke all on function public.exam_judge_save(text, uuid, jsonb) from public, anon, authenticated;
revoke all on function public.exam_judge_save(text, uuid, jsonb, boolean) from public;
grant execute on function public.exam_judge_save(text, uuid, jsonb, boolean) to anon, authenticated, service_role;
