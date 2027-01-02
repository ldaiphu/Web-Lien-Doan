-- Sponsors' upright banners on the home page (request of 2026-12-27, mostly karate uniform brands). Masters keep
-- them; everyone else reads only those shown and within their dates (Vietnam time), so a banner
-- being prepared or one that ended stays private. Pictures go to public-media `sponsors/`.
create table public.sponsors (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  tagline text not null default '',
  link_url text,
  picture_path text,
  look text not null default 'dark',
  starts_on date,
  ends_on date,
  shown boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Named checks: data/lib/src/errors.dart matches these names.
  constraint sponsors_name_valid check (length(btrim(name)) between 1 and 80),
  constraint sponsors_tagline_valid check (length(tagline) <= 160),
  constraint sponsors_link_valid check (link_url is null or (link_url ~* '^https?://\S+$' and length(link_url) <= 500)),
  constraint sponsors_picture_valid check (picture_path is null or picture_path ~ '^sponsors/[A-Za-z0-9_-]+\.[a-z]{3,4}$'),
  constraint sponsors_look_valid check (look in ('picture', 'dark', 'light', 'logo')),
  constraint sponsors_dates_valid check (ends_on is null or starts_on is null or ends_on >= starts_on)
);

alter table public.sponsors enable row level security;

create policy sponsors_read on public.sponsors for select to anon, authenticated
  using (shown
         and coalesce(starts_on <= (now() at time zone 'Asia/Ho_Chi_Minh')::date, true)
         and coalesce(ends_on >= (now() at time zone 'Asia/Ho_Chi_Minh')::date, true));
create policy sponsors_master_read on public.sponsors for select to authenticated
  using (coalesce((select public.is_master()), false));
create policy sponsors_insert on public.sponsors for insert to authenticated
  with check (coalesce(public.is_master(), false));
create policy sponsors_update on public.sponsors for update to authenticated
  using (coalesce(public.is_master(), false)) with check (coalesce(public.is_master(), false));
create policy sponsors_delete on public.sponsors for delete to authenticated
  using (coalesce(public.is_master(), false));

create trigger sponsors_touch before update on public.sponsors
  for each row execute function public.touch_updated_at();

grant select on public.sponsors to anon, authenticated;
grant insert, update, delete on public.sponsors to authenticated;
grant all on public.sponsors to service_role;

-- Masters already upload and delete in public-media; the storage API also needs to read a file it deletes.
create policy public_media_sponsors_read on storage.objects for select to authenticated
  using (bucket_id = 'public-media' and (storage.foldername(name))[1] = 'sponsors'
         and coalesce(public.is_master(), false));
