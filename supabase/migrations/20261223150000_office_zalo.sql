-- Second Zalo on "Liên hệ" (request of 2026-12-23): the button "Liên hệ" opens two lines, the
-- masters' Zalo (federation_info.zalo) and the office's. Masters fill it in through the existing
-- federation_info_admin_update policy; the table's grants already cover a new column.
alter table public.federation_info add column if not exists zalo_office text;

alter table public.federation_info add constraint federation_info_zalo_office_valid
  check (zalo_office is null or length(zalo_office) <= 300);

comment on column public.federation_info.zalo_office is
  'Zalo of the federation office: a phone number or a zalo.me link. Public, like zalo.';
