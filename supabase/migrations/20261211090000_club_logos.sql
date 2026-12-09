-- Club logos: one round image per club, shown on the "Liên hệ" directory card and the club bar.
-- The app turns the uploaded picture into a round PNG (transparent outside the circle) before
-- uploading it to public-media under club-logos/<club_id>/. Who sets it is who edits the club's
-- contact details: masters for any club, a full club account (Trưởng CLB / HLV / trợ giảng or the
-- full club code) for its own club (can_access_club). Tournament-code accounts cannot.

alter table public.clubs add column if not exists logo_path text;

alter table public.clubs add constraint clubs_logo_path_valid
  check (logo_path is null or logo_path like ('club-logos/' || id::text || '/%'));

-- Sets (null clears) a club's logo. Returns the previous path when it changed, so the app
-- deletes that file.
create or replace function public.set_club_logo(p_club uuid, p_path text)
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
     and p_path !~ ('^club-logos/' || p_club::text || '/[A-Za-z0-9_-]+\.(png|jpe?g|webp)$') then
    raise exception 'invalid_logo_path' using errcode = '22023';
  end if;
  select c.logo_path into v_old from public.clubs c where c.id = p_club for update;
  if not found then
    raise exception 'club_not_found' using errcode = 'P0002';
  end if;
  update public.clubs set logo_path = p_path, contact_updated_at = now() where id = p_club;
  return case when v_old is distinct from p_path then v_old end;
end;
$$;

revoke all on function public.set_club_logo(uuid, text) from public, anon;
grant execute on function public.set_club_logo(uuid, text) to authenticated;

-- The directory gains logo_path (last column); a new return type needs drop + create.
drop function public.club_directory();
create function public.club_directory()
returns table(
  id uuid, name text, area text, address text, phone text, email text, contact_person text,
  schedule text, map_url text, facebook_url text, listed boolean, athletes integer,
  updated_at timestamptz, schedule_slots jsonb, logo_path text)
language sql
stable
security definer
set search_path = public
as $$
  select c.id, c.name, c.area, c.address, c.phone, c.email, c.contact_person, c.schedule,
         c.map_url, c.facebook_url, c.listed,
         (select count(*)::int from public.athletes a where a.club_id = c.id),
         c.contact_updated_at, c.schedule_slots, c.logo_path
  from public.clubs c
  where (not c.guest and (c.listed or public.is_staff())) or c.id = public.current_club_id()
  order by c.name;
$$;

revoke all on function public.club_directory() from public;
grant execute on function public.club_directory() to anon, authenticated, service_role;

-- Storage: the club (or a master) uploads and deletes files in its own club-logos/<club_id>/
-- folder. The bucket is public, so anyone reads the images by URL; the select policy lets the
-- storage API find a file before deleting it.
create policy public_media_club_logo_read on storage.objects
  for select to authenticated
  using (bucket_id = 'public-media' and (storage.foldername(name))[1] = 'club-logos');

create policy public_media_club_logo_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'public-media'
    and (storage.foldername(name))[1] = 'club-logos'
    and public.can_access_club(public.try_uuid((storage.foldername(name))[2])));

create policy public_media_club_logo_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'public-media'
    and (storage.foldername(name))[1] = 'club-logos'
    and public.can_access_club(public.try_uuid((storage.foldername(name))[2])));
