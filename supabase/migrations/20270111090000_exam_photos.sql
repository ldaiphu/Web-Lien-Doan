-- Members' portraits on the big screen of a belt exam ("Chiếu kết quả"): a master allows it for the whole
-- site, off at first; only then does the control window show its switch. Masters change it through the
-- existing federation_info_admin_update policy; the table's grants already cover a new column.
alter table public.federation_info add column if not exists exam_photos boolean not null default false;

comment on column public.federation_info.exam_photos is
  'True: the result screen of belt exams may show members'' portraits, when whoever runs it turns them on.';
