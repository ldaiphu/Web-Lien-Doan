-- New rows must use the new belt list and at most two masters exist. Existing rows are
-- left as they are (NOT VALID): the app shows legacy belt names in the new form and
-- saves the new form on the next edit.
alter table public.athletes add constraint athletes_belt_rank_list check (belt_rank is null or belt_rank in (
  'Đai trắng', 'Đai vàng', 'Đai cam', 'Đai xanh lá', 'Đai xanh dương', 'Đai đỏ', 'Đai nâu cấp 1',
  'Huyền đai Nhất đẳng', 'Huyền đai Nhị đẳng', 'Huyền đai Tam đẳng', 'Huyền đai Tứ đẳng',
  'Huyền đai Ngũ đẳng', 'Huyền đai Lục đẳng', 'Huyền đai Thất đẳng')) not valid;
alter table public.belt_exam_entries add constraint belt_exam_entries_current_belt_list check (current_belt is null or current_belt in (
  'Đai trắng', 'Đai vàng', 'Đai cam', 'Đai xanh lá', 'Đai xanh dương', 'Đai đỏ', 'Đai nâu cấp 1',
  'Huyền đai Nhất đẳng', 'Huyền đai Nhị đẳng', 'Huyền đai Tam đẳng', 'Huyền đai Tứ đẳng',
  'Huyền đai Ngũ đẳng', 'Huyền đai Lục đẳng', 'Huyền đai Thất đẳng')) not valid;
alter table public.belt_exam_entries add constraint belt_exam_entries_target_belt_list check (target_belt in (
  'Đai vàng', 'Đai cam', 'Đai xanh lá', 'Đai xanh dương', 'Đai đỏ', 'Đai nâu cấp 1')) not valid;
alter table public.admins add constraint admins_master_needs_slot
  check ((role = 'master') = (master_slot is not null)) not valid;

-- Tournament regulations live in the documents bucket under regulations/ and are public.
create policy documents_regulations_public on storage.objects for select to anon, authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'regulations');
