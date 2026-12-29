-- "Kho ảnh" of VIP clubs (the user, 2026-12-29): the Trưởng CLB, HLV and trợ giảng of a VIP club keep
-- the club's photos, private to them and the masters.
--   * the limit is per VIP account: all the clubs of one Trưởng CLB share it. 200 MB while the project is
--     on Supabase's free plan (1 GB in all); 2 GB later: change club_photo_quota() only;
--   * once VIP ends: no more uploads, photos can still be seen, downloaded and deleted; nothing is
--     deleted by itself.
-- Files: club-photos/<club>/<id>.<ext>, with a small copy at club-photos/<club>/thumb/<id>.<ext>.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('club-photos', 'club-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create or replace function public.club_photo_quota()
returns bigint language sql immutable set search_path = public as $$
  select 200::bigint * 1024 * 1024;
$$;

-- Clubs whose photos the account may see, as folder names (masters are checked apart); [p_head]: only
-- those it heads, where it may delete anybody's photos.
create or replace function public.club_photo_folders(p_head boolean default false)
returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(m.club_id::text), '{}')
    from public.club_members m
   where m.user_id = auth.uid() and m.active and m.scope = 'full' and m.club_id is not null
     and (not coalesce(p_head, false) or m.position = 'truong_clb');
$$;

-- Bytes used by the VIP account behind [p_club]: every club its approved Trưởng CLB heads.
create or replace function public.club_photo_used(p_club uuid)
returns bigint language sql stable security definer set search_path = public as $$
  select coalesce(sum((o.metadata->>'size')::bigint), 0)::bigint
    from storage.objects o
   where o.bucket_id = 'club-photos'
     and (storage.foldername(o.name))[1] in (
       select p_club::text
       union
       select b.club_id::text
         from public.club_head_links a
         join public.club_head_links b on b.user_id = a.user_id and b.status = 'approved'
        where a.club_id = p_club and a.status = 'approved');
$$;

create or replace function public.can_add_club_photo(p_club uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(p_club is not null and public.can_take_attendance(p_club)
                  and public.club_photo_used(p_club) < public.club_photo_quota(), false);
$$;

-- The club's photos, newest first, with the space used and the limit.
create or replace function public.club_photos(p_club uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if p_club is null or not coalesce(public.is_master() or p_club::text = any (public.club_photo_folders()), false) then
    raise exception 'club_photos_denied' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'quota', public.club_photo_quota(),
    'used', public.club_photo_used(p_club),
    'photos', coalesce((
      select jsonb_agg(jsonb_build_object(
               'path', o.name,
               'size', coalesce((o.metadata->>'size')::bigint, 0),
               'at', o.created_at,
               'mine', coalesce(o.owner_id = auth.uid()::text, false))
             order by o.created_at desc, o.name)
        from storage.objects o
       where o.bucket_id = 'club-photos' and o.name like p_club::text || '/%'
         and array_length(storage.foldername(o.name), 1) = 1), '[]'::jsonb));
end $$;

create policy club_photos_read on storage.objects for select to authenticated
  using (bucket_id = 'club-photos'
         and ((select public.is_master())
              or (storage.foldername(name))[1] = any ((select public.club_photo_folders())::text[])));
create policy club_photos_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'club-photos'
              and public.can_add_club_photo(public.try_uuid((storage.foldername(name))[1])));
create policy club_photos_delete on storage.objects for delete to authenticated
  using (bucket_id = 'club-photos'
         and ((select public.is_master())
              or (storage.foldername(name))[1] = any ((select public.club_photo_folders(true))::text[])
              or (owner_id = (select auth.uid())::text
                  and (storage.foldername(name))[1] = any ((select public.club_photo_folders())::text[]))));

revoke all on function public.club_photo_quota() from public, anon;
revoke all on function public.club_photo_folders(boolean) from public, anon;
revoke all on function public.club_photo_used(uuid) from public, anon, authenticated;
revoke all on function public.can_add_club_photo(uuid) from public, anon;
revoke all on function public.club_photos(uuid) from public, anon;
grant execute on function public.club_photo_quota() to authenticated, service_role;
grant execute on function public.club_photo_folders(boolean) to authenticated, service_role;
grant execute on function public.club_photo_used(uuid) to service_role;
grant execute on function public.can_add_club_photo(uuid) to authenticated, service_role;
grant execute on function public.club_photos(uuid) to authenticated, service_role;
