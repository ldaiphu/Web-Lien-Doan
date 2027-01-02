-- "Chia nhóm thi" (the user, 2027-01-02): the club that holds a belt exam divides its candidates into
-- groups of one level, each candidate with a number, on one or more mats. The judges' links show the
-- groups. The layout is {size, mats, groups: [{no, level, mat, seats: [{id, n}]}]}; it changes no mark
-- and no result.

create table public.exam_groups (
  exam_id uuid primary key references public.belt_exams (id) on delete cascade,
  layout jsonb not null check (jsonb_typeof(layout) = 'object' and jsonb_typeof(layout -> 'groups') = 'array' and length(layout::text) <= 200000),
  updated_at timestamptz not null default now()
);
alter table public.exam_groups enable row level security;
create policy exam_groups_read on public.exam_groups for select to authenticated
  using ((select public.has_cap('view_exams')) or public.belt_exam_organizer(exam_id));
create policy exam_groups_insert on public.exam_groups for insert to authenticated
  with check (public.belt_exam_organizer(exam_id));
create policy exam_groups_update on public.exam_groups for update to authenticated
  using (public.belt_exam_organizer(exam_id)) with check (public.belt_exam_organizer(exam_id));
revoke all on public.exam_groups from anon, authenticated;
grant select, insert, update on public.exam_groups to authenticated;
grant all on public.exam_groups to service_role;

-- As in 20270109100000, plus the groups.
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
      where m.exam_id = l.exam_id and m.judge = l.judge and m.verdict is not null), '{}'::json),
    'groups', (select g.layout from public.exam_groups g where g.exam_id = l.exam_id));
end $$;
