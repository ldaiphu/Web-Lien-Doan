-- Belt exams: start time and commune, printed on the club's "Tờ trình tổ chức thi lên đai".
-- Both are optional; older exams stay without them. belt_exams has table-level grants,
-- and guard_belt_exam leaves both columns to the club, like location.

alter table public.belt_exams add column if not exists exam_time text;
alter table public.belt_exams add column if not exists commune text;

alter table public.belt_exams
  add constraint belt_exams_exam_time_valid
  check (exam_time is null or exam_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$');

alter table public.belt_exams
  add constraint belt_exams_commune_valid
  check (commune is null or char_length(btrim(commune)) between 1 and 120);

comment on column public.belt_exams.exam_time is 'Start time HH:MM (24-hour), printed on the club''s request.';
comment on column public.belt_exams.commune is 'Commune / ward of Lâm Đồng where the exam is held, printed on the club''s request.';
