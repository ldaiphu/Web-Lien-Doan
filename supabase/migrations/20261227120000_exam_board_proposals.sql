-- The judging board a club proposes when it opens a belt exam ("Đề xuất Ban giám khảo"), apart from
-- the exam's free note. It is never public: belt_exams is readable by visitors once an exam is
-- confirmed, so the proposal has a table of its own, read only by the organizing club's full accounts
-- and the staff who follow exams (not by invited clubs). Same shape as belt_exams.judges:
--   [{"salutation": "Ông" | "Bà", "name": text, "position": text, "role": text}, …]
-- The club writes it while its exam is still proposed, like the exam itself; the board of the decision
-- stays in belt_exams.judges.

create table public.belt_exam_proposals (
  exam_id uuid primary key references public.belt_exams (id) on delete cascade,
  judges jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  constraint belt_exam_proposals_judges_valid
    check (jsonb_typeof(judges) = 'array' and jsonb_array_length(judges) <= 15 and length(judges::text) <= 8000)
);
comment on table public.belt_exam_proposals is
  'Judging board proposed by the club that holds a belt exam; internal, never shown to visitors.';

alter table public.belt_exam_proposals enable row level security;
revoke all on public.belt_exam_proposals from anon, authenticated;
grant select, insert, update on public.belt_exam_proposals to authenticated;
grant all on public.belt_exam_proposals to service_role;

create policy belt_exam_proposals_read on public.belt_exam_proposals for select to authenticated
  using (
    (select coalesce(public.has_cap('exams') or public.has_cap('view_exams'), false))
    or exists (
      select 1 from public.belt_exams e
       where e.id = exam_id
         and e.club_id = (select public.current_club_id())
         and (select public.current_club_scope()) = 'full'
    )
  );

create policy belt_exam_proposals_insert on public.belt_exam_proposals for insert to authenticated
  with check (exists (
    select 1 from public.belt_exams e
     where e.id = exam_id
       and e.club_id is not null
       and ((select coalesce(public.has_cap('exams'), false))
            or (e.club_id = (select public.current_club_id())
                and (select public.current_club_scope()) = 'full'
                and e.status = 'proposed'))
  ));

create policy belt_exam_proposals_update on public.belt_exam_proposals for update to authenticated
  using (exists (
    select 1 from public.belt_exams e
     where e.id = exam_id
       and ((select coalesce(public.has_cap('exams'), false))
            or (e.club_id = (select public.current_club_id())
                and (select public.current_club_scope()) = 'full'
                and e.status = 'proposed'))
  ))
  with check (exists (
    select 1 from public.belt_exams e
     where e.id = exam_id
       and ((select coalesce(public.has_cap('exams'), false))
            or (e.club_id = (select public.current_club_id())
                and (select public.current_club_scope()) = 'full'
                and e.status = 'proposed'))
  ));

create trigger belt_exam_proposals_touch
  before update on public.belt_exam_proposals
  for each row execute function public.touch_updated_at();
