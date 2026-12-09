-- Background colour of every other page, chosen by masters (request of 2026-12-09, "thêm nút đổi
-- màu nền cho tất cả các trang"): Tổng quan, Giải đấu, Thi thăng đai, Hồ sơ thành viên, Văn bản and
-- Quản trị viên. Stored as #RRGGBB like contact_bg_color and the home colours; null = the default.
-- Masters change them through the existing federation_info_admin_update policy.
alter table public.federation_info add column if not exists overview_bg_color text;
alter table public.federation_info add column if not exists tournaments_bg_color text;
alter table public.federation_info add column if not exists exams_bg_color text;
alter table public.federation_info add column if not exists athletes_bg_color text;
alter table public.federation_info add column if not exists documents_bg_color text;
alter table public.federation_info add column if not exists admin_bg_color text;

alter table public.federation_info add constraint federation_info_overview_bg_color_valid
  check (overview_bg_color is null or overview_bg_color ~ '^#[0-9A-Fa-f]{6}$');

alter table public.federation_info add constraint federation_info_tournaments_bg_color_valid
  check (tournaments_bg_color is null or tournaments_bg_color ~ '^#[0-9A-Fa-f]{6}$');

alter table public.federation_info add constraint federation_info_exams_bg_color_valid
  check (exams_bg_color is null or exams_bg_color ~ '^#[0-9A-Fa-f]{6}$');

alter table public.federation_info add constraint federation_info_athletes_bg_color_valid
  check (athletes_bg_color is null or athletes_bg_color ~ '^#[0-9A-Fa-f]{6}$');

alter table public.federation_info add constraint federation_info_documents_bg_color_valid
  check (documents_bg_color is null or documents_bg_color ~ '^#[0-9A-Fa-f]{6}$');

alter table public.federation_info add constraint federation_info_admin_bg_color_valid
  check (admin_bg_color is null or admin_bg_color ~ '^#[0-9A-Fa-f]{6}$');
