-- Built-in picture behind the sign-in panel, picked by masters in "Giao diện & Zalo" (request of
-- 2026-12-22: "tạo thêm 1 số ảnh mặc định nền, ảnh bìa giải đấu và nền thẻ A6"; the user chose that
-- masters pick it). Stores the key of one of the app's bundled pictures; null = the first (the
-- congress photo). Masters change it through the existing federation_info_admin_update policy;
-- the table's grants already cover a new column (as for the page colours).
alter table public.federation_info add column if not exists gate_bg text;

alter table public.federation_info add constraint federation_info_gate_bg_valid
  check (gate_bg is null or gate_bg ~ '^[a-z0-9-]{1,30}$');

comment on column public.federation_info.gate_bg is
  'Key of the bundled picture behind the sign-in panel (null = the first), picked by masters.';
