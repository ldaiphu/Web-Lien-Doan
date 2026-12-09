-- Three pictures and a colour (requests of 2026-12-09):
--   1. a tournament logo, shown at the top right of the podium screen (/trao-huy);
--   2. a background photo behind a club's card on "Liên hệ", set by whoever edits the club's
--      contact details (masters, and full club accounts for their own club: can_access_club);
--   3. the background colour of the "Liên hệ" page, chosen freely by masters.

-- 1. Tournament logo (public-media tournament-logos/). Masters and the thư ký giải upload with
-- public_media_admin_insert (cap 'tournaments'); edit grantees through the grant policy below.
alter table public.tournaments add column if not exists logo_path text;

alter table public.tournaments add constraint tournaments_logo_path_valid
  check (logo_path is null or logo_path like 'tournament-logos/%');

alter policy public_media_tournament_grant_insert on storage.objects
  with check (
    bucket_id = 'public-media'
    and (storage.foldername(name))[1] = any (array['covers', 'cards', 'tournament-logos'])
    and public.has_tournament_edit_grant());

-- 2. Club contact background (public-media club-backgrounds/<club_id>/).
alter table public.clubs add column if not exists contact_bg_path text;

alter table public.clubs add constraint clubs_contact_bg_path_valid
  check (contact_bg_path is null or contact_bg_path like ('club-backgrounds/' || id::text || '/%'));

-- Sets (null clears) a club's contact background. Returns the previous path when it changed, so
-- the app deletes that file.
create or replace function public.set_club_background(p_club uuid, p_path text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old text;
begin
  if p_club is null or not public.can_access_club(p_club) then
    raise exception 'not_allowed_contact' using errcode = '42501';
  end if;
  if p_path is not null
     and p_path !~ ('^club-backgrounds/' || p_club::text || '/[A-Za-z0-9_-]+\.(png|jpe?g|webp)$') then
    raise exception 'invalid_background_path' using errcode = '22023';
  end if;
  select c.contact_bg_path into v_old from public.clubs c where c.id = p_club for update;
  if not found then
    raise exception 'club_not_found' using errcode = 'P0002';
  end if;
  update public.clubs set contact_bg_path = p_path, contact_updated_at = now() where id = p_club;
  return case when v_old is distinct from p_path then v_old end;
end;
$$;

revoke all on function public.set_club_background(uuid, text) from public, anon;
grant execute on function public.set_club_background(uuid, text) to authenticated;

-- The directory gains contact_bg_path (last column); a new return type needs drop + create.
-- Body copied from the live function (20261211090000_club_logos.sql) on 2026-12-09.
drop function public.club_directory();
create function public.club_directory()
returns table(
  id uuid, name text, area text, address text, phone text, email text, contact_person text,
  schedule text, map_url text, facebook_url text, listed boolean, athletes integer,
  updated_at timestamptz, schedule_slots jsonb, logo_path text, contact_bg_path text)
language sql
stable
security definer
set search_path = public
as $$
  select c.id, c.name, c.area, c.address, c.phone, c.email, c.contact_person, c.schedule,
         c.map_url, c.facebook_url, c.listed,
         (select count(*)::int from public.athletes a where a.club_id = c.id),
         c.contact_updated_at, c.schedule_slots, c.logo_path, c.contact_bg_path
  from public.clubs c
  where (not c.guest and (c.listed or public.is_staff())) or c.id = public.current_club_id()
  order by c.name;
$$;

revoke all on function public.club_directory() from public;
grant execute on function public.club_directory() to anon, authenticated, service_role;

-- Storage, like the club logos: the club (or a master) uploads and deletes in its own folder.
-- The bucket is public; the select policy lets the storage API find a file before deleting it.
create policy public_media_club_bg_read on storage.objects
  for select to authenticated
  using (bucket_id = 'public-media' and (storage.foldername(name))[1] = 'club-backgrounds');

create policy public_media_club_bg_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'public-media'
    and (storage.foldername(name))[1] = 'club-backgrounds'
    and public.can_access_club(public.try_uuid((storage.foldername(name))[2])));

create policy public_media_club_bg_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'public-media'
    and (storage.foldername(name))[1] = 'club-backgrounds'
    and public.can_access_club(public.try_uuid((storage.foldername(name))[2])));

-- 3. Background colour of the "Liên hệ" page (#RRGGBB, null = the site's default). Masters
-- change it through the existing federation_info_admin_update policy (is_admin()).
alter table public.federation_info add column if not exists contact_bg_color text;

alter table public.federation_info add constraint federation_info_contact_bg_color_valid
  check (contact_bg_color is null or contact_bg_color ~ '^#[0-9A-Fa-f]{6}$');
