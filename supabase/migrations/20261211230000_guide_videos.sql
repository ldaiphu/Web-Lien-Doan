-- Guide videos ("Video hướng dẫn sử dụng website", request of 2026-12-09): a section on "Tổng quan"
-- below "Hồ sơ pháp lý", open to everyone, reached from a button on the home page. Only masters
-- add, edit and delete them ("video do Master tải lên"). has_cap() gives a capability it does not
-- list to masters only, so 'guide_videos' needs no change there.
--
-- A video is either a file in the public bucket guide-videos (up to 50 MB, the plan's upload limit)
-- or a link (YouTube, Google Drive…) for longer ones; exactly one of the two.

create table public.guide_videos (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  note text,
  video_path text,
  file_name text,
  video_url text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Named checks: data/lib/src/errors.dart matches these names.
  constraint guide_videos_title_valid check (length(btrim(title)) between 1 and 200),
  constraint guide_videos_note_valid check (note is null or length(note) <= 1000),
  constraint guide_videos_path_valid check (video_path is null or video_path ~ '^[A-Za-z0-9_-]+\.(mp4|webm|mov|m4v)$'),
  constraint guide_videos_file_name_valid check (file_name is null or length(file_name) <= 255),
  constraint guide_videos_url_valid check (video_url is null or (video_url ~* '^https?://\S+$' and length(video_url) <= 1000)),
  constraint guide_videos_one_source check ((video_path is null) <> (video_url is null))
);

alter table public.guide_videos enable row level security;

create policy guide_videos_read on public.guide_videos for select to anon, authenticated using (true);
create policy guide_videos_insert on public.guide_videos for insert to authenticated
  with check (public.has_cap('guide_videos'));
create policy guide_videos_update on public.guide_videos for update to authenticated
  using (public.has_cap('guide_videos')) with check (public.has_cap('guide_videos'));
create policy guide_videos_delete on public.guide_videos for delete to authenticated
  using (public.has_cap('guide_videos'));

-- New tables get no default grants on this project.
grant select on public.guide_videos to anon, authenticated;
grant insert, update, delete on public.guide_videos to authenticated;
grant all on public.guide_videos to service_role;

-- Files: public bucket (videos play from their public URL), video types only.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('guide-videos', 'guide-videos', true, 52428800, array['video/mp4', 'video/webm', 'video/quicktime'])
on conflict (id) do nothing;

-- Public URLs need no policy. The SELECT policy is for masters only: the storage API deletes with
-- DELETE … RETURNING, which needs it.
create policy guide_videos_files_read on storage.objects for select to authenticated
  using (bucket_id = 'guide-videos' and public.has_cap('guide_videos'));
create policy guide_videos_files_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'guide-videos' and public.has_cap('guide_videos'));
create policy guide_videos_files_update on storage.objects for update to authenticated
  using (bucket_id = 'guide-videos' and public.has_cap('guide_videos'))
  with check (bucket_id = 'guide-videos' and public.has_cap('guide_videos'));
create policy guide_videos_files_delete on storage.objects for delete to authenticated
  using (bucket_id = 'guide-videos' and public.has_cap('guide_videos'));
