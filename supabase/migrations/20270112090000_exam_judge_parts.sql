-- "Phân công nội dung thi cho ban giám khảo" (the user, 2027-01-02): each judge's link marks only the
-- parts the club gave that judge (Kata, Waza, Kumite, Kihon, Thể lực); every part by default, as before.
-- The verdict "Đạt / Không đạt" stays with every judge. The club's "Lấy điểm giám khảo" averages each
-- part over the judges who marked it, so nothing changes there.
--
-- Also (the user: "đã có nút bật tắt cho admin cho phép kỳ thi đó chưa", then "chỉ admin"): only a
-- master lets an exam be marked through judges' links, off by default; turned off, its links stop.

alter table public.belt_exams add column judge_links boolean not null default false;
comment on column public.belt_exams.judge_links is
  'True: a master let the organizing club mark this exam through "Link cho giám khảo".';

-- Clubs and other staff may write their exams, but judge_links stays a master's (or the service's).
create function public.belt_exams_judge_links_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_master() then
    new.judge_links := case when tg_op = 'INSERT' then false else old.judge_links end;
  end if;
  return new;
end $$;
revoke all on function public.belt_exams_judge_links_guard() from public, anon, authenticated;
create trigger belt_exams_judge_links_guard before insert or update on public.belt_exams
  for each row execute function public.belt_exams_judge_links_guard();

alter table public.exam_judge_links
  add column parts text[] not null default array['kata', 'waza', 'kumite', 'kihon', 'the_luc']
  check (cardinality(parts) >= 1 and parts <@ array['kata', 'waza', 'kumite', 'kihon', 'the_luc']);

-- As in 20270109090000, and only while a master allows links for the exam.
create or replace function public.exam_judge_link(p_token text)
returns public.exam_judge_links language sql stable security definer set search_path = public as $$
  select l.* from public.exam_judge_links l join public.belt_exams e on e.id = l.exam_id
   where length(coalesce(p_token, '')) = 32 and l.token = p_token and l.expires_at > now() and e.judge_links;
$$;

-- Parts from json (["kata", "kumite"]); null or empty gives every part, unknown names are an error.
create function public.exam_judge_parts_of(p jsonb)
returns text[] language plpgsql immutable set search_path = public as $$
declare
  v text[];
begin
  if p is null or jsonb_typeof(p) <> 'array' or jsonb_array_length(p) = 0 then
    return array['kata', 'waza', 'kumite', 'kihon', 'the_luc'];
  end if;
  select array_agg(distinct x) into v from jsonb_array_elements_text(p) as x;
  if not v <@ array['kata', 'waza', 'kumite', 'kihon', 'the_luc'] then
    raise exception 'exam_judge_parts_invalid' using errcode = '22023';
  end if;
  return v;
end $$;

-- As in 20270109090000, plus each judge's parts: p_parts is a json list with one list of parts per name
-- (null: every part for every judge).
create function public.open_exam_judge_links(p_exam uuid, p_names text[], p_days int, p_parts jsonb)
returns setof public.exam_judge_links language plpgsql security definer set search_path = public as $$
declare
  v_n int := coalesce(array_length(p_names, 1), 0);
  v_until timestamptz;
begin
  if not coalesce(public.can_mark_exam(p_exam), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.belt_exams e where e.id = p_exam and e.judge_links) then
    raise exception 'exam_judge_links_off' using errcode = 'P0001';
  end if;
  if v_n not between 1 and 7 then
    raise exception 'exam_judges_count' using errcode = '22023';
  end if;
  if p_days is null or p_days not between 1 and 3 then
    raise exception 'weigh_link_days' using errcode = '22023';
  end if;
  if p_parts is not null and (jsonb_typeof(p_parts) <> 'array' or jsonb_array_length(p_parts) <> v_n) then
    raise exception 'exam_judge_parts_invalid' using errcode = '22023';
  end if;
  v_until := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + make_interval(days => p_days)) at time zone 'Asia/Ho_Chi_Minh';
  delete from public.exam_judge_links where exam_id = p_exam;
  delete from public.exam_judge_marks where exam_id = p_exam and judge > v_n;
  return query
    insert into public.exam_judge_links (exam_id, judge, judge_name, expires_at, parts)
    select p_exam, n::smallint, left(btrim(coalesce(name, '')), 120), v_until, public.exam_judge_parts_of(p_parts -> (n::int - 1))
      from unnest(p_names) with ordinality as x(name, n)
    returning *;
end $$;

-- Changes one judge's parts without a new link; the marks of parts taken away go.
create function public.set_exam_judge_parts(p_token text, p_parts jsonb)
returns public.exam_judge_links language plpgsql security definer set search_path = public as $$
declare
  l public.exam_judge_links;
  v text[] := public.exam_judge_parts_of(p_parts);
begin
  select * into l from public.exam_judge_links where token = p_token;
  if l.token is null or not coalesce(public.can_mark_exam(l.exam_id), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  update public.exam_judge_links set parts = v where token = p_token returning * into l;
  update public.exam_judge_marks m set marks = m.marks - (select coalesce(array_agg(k), '{}') from jsonb_object_keys(m.marks) k where k <> all (v))
   where m.exam_id = l.exam_id and m.judge = l.judge;
  delete from public.exam_judge_marks m where m.exam_id = l.exam_id and m.judge = l.judge and m.marks = '{}'::jsonb and m.verdict is null;
  return l;
end $$;

-- As in 20270110090000, plus this judge's parts.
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
    'parts', l.parts,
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
      where m.exam_id = l.exam_id and m.judge = l.judge and m.verdict is not null), '{}'::json),
    'groups', (select g.layout from public.exam_groups g where g.exam_id = l.exam_id));
end $$;

-- As in 20270109100000, refusing marks of parts not given to this judge.
create or replace function public.exam_judge_save(p_token text, p_entry uuid, p_marks jsonb, p_verdict boolean)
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
  if exists (select 1 from jsonb_object_keys(v_marks) k where k <> all (l.parts)) then
    raise exception 'exam_judge_part_not_given' using errcode = 'P0001';
  end if;
  if v_marks = '{}'::jsonb and p_verdict is null then
    delete from public.exam_judge_marks where entry_id = p_entry and judge = l.judge;
    return;
  end if;
  insert into public.exam_judge_marks (entry_id, judge, exam_id, marks, verdict)
  values (p_entry, l.judge, l.exam_id, v_marks, p_verdict)
  on conflict (entry_id, judge) do update set marks = excluded.marks, verdict = excluded.verdict, updated_at = now();
end $$;

-- The three-argument opener would give every judge every part: only the new one is open.
revoke all on function public.exam_judge_parts_of(jsonb) from public, anon, authenticated;
revoke all on function public.open_exam_judge_links(uuid, text[], int) from public, anon, authenticated;
revoke all on function public.open_exam_judge_links(uuid, text[], int, jsonb) from public, anon;
revoke all on function public.set_exam_judge_parts(text, jsonb) from public, anon;
grant execute on function public.open_exam_judge_links(uuid, text[], int, jsonb) to authenticated, service_role;
grant execute on function public.set_exam_judge_parts(text, jsonb) to authenticated, service_role;
