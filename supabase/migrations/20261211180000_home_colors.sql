-- Home page colours chosen by masters (request of 2026-12-09, "thêm nút đổi màu"): the band at
-- the top (federation name, slogan, photo; black by default) and the background of the part
-- below it (news, schedule, coach guide). Stored as #RRGGBB like contact_bg_color; null = the
-- default. Masters change them through the existing federation_info_admin_update policy.
alter table public.federation_info add column if not exists home_band_color text;
alter table public.federation_info add column if not exists home_bg_color text;

alter table public.federation_info add constraint federation_info_home_band_color_valid
  check (home_band_color is null or home_band_color ~ '^#[0-9A-Fa-f]{6}$');

alter table public.federation_info add constraint federation_info_home_bg_color_valid
  check (home_bg_color is null or home_bg_color ~ '^#[0-9A-Fa-f]{6}$');
