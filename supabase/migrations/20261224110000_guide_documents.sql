-- Guide documents (request of 2026-12-24: "sửa phần video hướng dẫn thành tài liệu hướng dẫn sử dụng
-- website để có thể tải file pdf lên", the guides for units outside the federation too): the guide list
-- ("Tài liệu hướng dẫn sử dụng website", until now "Video hướng dẫn") also takes PDF files, kept in the
-- same public bucket guide-videos. Rights are unchanged: masters add, edit and delete; everyone reads.

alter table public.guide_videos drop constraint guide_videos_path_valid;
alter table public.guide_videos add constraint guide_videos_path_valid
  check (video_path is null or video_path ~ '^[A-Za-z0-9_-]+\.(mp4|webm|mov|m4v|pdf)$');

update storage.buckets
   set allowed_mime_types = array['video/mp4', 'video/webm', 'video/quicktime', 'application/pdf']
 where id = 'guide-videos';
