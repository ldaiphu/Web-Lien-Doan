-- The judging board of a belt exam ("Ban giám khảo"), entered by those who manage exams (kế toán,
-- masters) for the decision forming it ("Quyết định thành lập Ban giám khảo kỳ thi lên đai"), which
-- the site builds on the federation's form. One jsonb array per exam:
--   [{"salutation": "Ông" | "Bà", "name": text, "position": text, "role": text}, …]
-- Readable like the rest of the exam; only has_cap('exams') may change it: for anyone else the
-- trigger keeps the stored value ('[]' on insert), as guard_belt_exam does for decision_no.

alter table public.belt_exams add column if not exists judges jsonb not null default '[]'::jsonb;
comment on column public.belt_exams.judges is
  'Judging board of the exam for the decision forming it: [{salutation, name, position, role}]; written by has_cap(''exams'').';

alter table public.belt_exams add constraint belt_exams_judges_valid
  check (jsonb_typeof(judges) = 'array' and jsonb_array_length(judges) <= 15 and length(judges::text) <= 8000);

create or replace function public.guard_exam_judges()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  if not coalesce(public.has_cap('exams'), false) then
    new.judges := case when tg_op = 'INSERT' then '[]'::jsonb else old.judges end;
  end if;
  return new;
end;
$$;

revoke execute on function public.guard_exam_judges() from public, anon, authenticated;

create trigger belt_exams_judges_guard
  before insert or update of judges on public.belt_exams
  for each row execute function public.guard_exam_judges();
