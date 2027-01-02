-- "Link cho giám khảo" (the user, 2027-01-02: "tương tự như làm cho tổ cân, bao nhiêu giám khảo thì
-- chấm ở bảng đó hoặc do CLB tự nhập điểm cuối cùng"). The club that holds a belt exam opens one link
-- per judge (1 to 7, named after its judging board), valid 1 to 3 days; a judge opens it on a tablet or
-- phone without an account and marks every part of every candidate. The club's "Bảng chấm thi" takes
-- the average of the judges ("Lấy điểm giám khảo"), which the club checks, saves and sends as before;
-- typing the final marks by hand still works. The judges' marks never change a result by themselves.

create table public.exam_judge_links (
  token text primary key default replace(gen_random_uuid()::text, '-', ''),
  exam_id uuid not null references public.belt_exams (id) on delete cascade,
  judge smallint not null check (judge between 1 and 7),
  judge_name text not null default '' check (length(judge_name) <= 120),
  expires_at timestamptz not null,
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (exam_id, judge)
);
alter table public.exam_judge_links enable row level security;
create policy exam_judge_links_read on public.exam_judge_links for select to authenticated
  using (public.belt_exam_organizer(exam_id));
create policy exam_judge_links_delete on public.exam_judge_links for delete to authenticated
  using (public.belt_exam_organizer(exam_id));
revoke all on public.exam_judge_links from anon, authenticated;
grant select, delete on public.exam_judge_links to authenticated;
grant all on public.exam_judge_links to service_role;

-- One judge's marks of one candidate; written only through exam_judge_save.
create table public.exam_judge_marks (
  entry_id uuid not null references public.belt_exam_entries (id) on delete cascade,
  judge smallint not null check (judge between 1 and 7),
  exam_id uuid not null references public.belt_exams (id) on delete cascade,
  marks jsonb not null check (public.valid_exam_marks(marks)),
  updated_at timestamptz not null default now(),
  primary key (entry_id, judge)
);
create index exam_judge_marks_exam on public.exam_judge_marks (exam_id);
alter table public.exam_judge_marks enable row level security;
create policy exam_judge_marks_read on public.exam_judge_marks for select to authenticated
  using (public.has_cap('view_exams') or public.belt_exam_organizer(exam_id));
revoke all on public.exam_judge_marks from anon, authenticated;
grant select on public.exam_judge_marks to authenticated;
grant all on public.exam_judge_marks to service_role;

-- Marks may still be written: the exam is confirmed, before its results deadline, and the club has
-- not sent its sheet (can_mark_exam without the organizer check, for the judges' links).
create function public.exam_marking_open(p_exam uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((
    select e.status = 'confirmed' and e.results_due is not null and now() <= e.results_due
           and not exists (select 1 from public.belt_exam_mark_sheets s where s.exam_id = e.id and s.submitted_at is not null)
      from public.belt_exams e where e.id = p_exam), false);
$$;

-- Opens one link per name (judge 1, 2 … in that order) until the end of the day (Vietnam), [p_days]
-- days counting today. The links before are replaced; marks of judges past the new count are dropped.
create function public.open_exam_judge_links(p_exam uuid, p_names text[], p_days int)
returns setof public.exam_judge_links language plpgsql security definer set search_path = public as $$
declare
  v_n int := coalesce(array_length(p_names, 1), 0);
  v_until timestamptz;
begin
  if not coalesce(public.can_mark_exam(p_exam), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if v_n not between 1 and 7 then
    raise exception 'exam_judges_count' using errcode = '22023';
  end if;
  if p_days is null or p_days not between 1 and 3 then
    raise exception 'weigh_link_days' using errcode = '22023';
  end if;
  v_until := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + make_interval(days => p_days)) at time zone 'Asia/Ho_Chi_Minh';
  delete from public.exam_judge_links where exam_id = p_exam;
  delete from public.exam_judge_marks where exam_id = p_exam and judge > v_n;
  return query
    insert into public.exam_judge_links (exam_id, judge, judge_name, expires_at)
    select p_exam, n::smallint, left(btrim(coalesce(name, '')), 120), v_until
      from unnest(p_names) with ordinality as x(name, n)
    returning *;
end $$;

-- The link of a token, while it works.
create function public.exam_judge_link(p_token text)
returns public.exam_judge_links language sql stable security definer set search_path = public as $$
  select l.* from public.exam_judge_links l
   where length(coalesce(p_token, '')) = 32 and l.token = p_token and l.expires_at > now();
$$;

-- What a judge's tablet shows: the exam, the candidates and this judge's own marks; null once the link
-- is closed, replaced or past its time.
create function public.exam_judge_sheet(p_token text)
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
      where m.exam_id = l.exam_id and m.judge = l.judge), '{}'::json));
end $$;

-- A judge writes the marks of one candidate; empty marks clear them.
create function public.exam_judge_save(p_token text, p_entry uuid, p_marks jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare
  l public.exam_judge_links := public.exam_judge_link(p_token);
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
  if not public.valid_exam_marks(coalesce(p_marks, '{}'::jsonb)) then
    raise exception 'exam_marks_invalid' using errcode = '22023';
  end if;
  if coalesce(p_marks, '{}'::jsonb) = '{}'::jsonb then
    delete from public.exam_judge_marks where entry_id = p_entry and judge = l.judge;
    return;
  end if;
  insert into public.exam_judge_marks (entry_id, judge, exam_id, marks)
  values (p_entry, l.judge, l.exam_id, p_marks)
  on conflict (entry_id, judge) do update set marks = excluded.marks, updated_at = now();
end $$;

revoke all on function public.exam_marking_open(uuid) from public, anon, authenticated;
revoke all on function public.exam_judge_link(text) from public, anon, authenticated;
revoke all on function public.open_exam_judge_links(uuid, text[], int) from public, anon;
revoke all on function public.exam_judge_sheet(text) from public;
revoke all on function public.exam_judge_save(text, uuid, jsonb) from public;
grant execute on function public.open_exam_judge_links(uuid, text[], int) to authenticated, service_role;
grant execute on function public.exam_judge_sheet(text) to anon, authenticated, service_role;
grant execute on function public.exam_judge_save(text, uuid, jsonb) to anon, authenticated, service_role;
