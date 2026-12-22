-- "Liên hệ": clubs of the same Trưởng CLB sit next to each other, each keeping its own card, with a
-- line "Cùng Trưởng CLB với: …".
--
-- club_directory returns one more column, head_group: for a club whose approved Trưởng CLB heads
-- at least two approved clubs, the id of the first of those clubs (by id), else null. It names
-- no person and no account, only a club id the directory already shows.
--
-- The output changes, so the function is dropped and created again (nothing depends on it). The
-- body is the live one of 20261211160000_logos_and_backgrounds.sql plus the new column.

drop function public.club_directory();

create function public.club_directory()
returns table (
  id uuid, name text, area text, address text, phone text, email text, contact_person text, schedule text,
  map_url text, facebook_url text, listed boolean, athletes integer, updated_at timestamptz,
  schedule_slots jsonb, logo_path text, contact_bg_path text, head_group uuid
)
language sql
stable
security definer
set search_path = public
as $$
  select c.id, c.name, c.area, c.address, c.phone, c.email, c.contact_person, c.schedule,
         c.map_url, c.facebook_url, c.listed,
         (select count(*)::int from public.athletes a where a.club_id = c.id),
         c.contact_updated_at, c.schedule_slots, c.logo_path, c.contact_bg_path,
         (select (array_agg(l2.club_id order by l2.club_id::text))[1]
            from public.club_head_links l
            join public.club_head_links l2 on l2.user_id = l.user_id and l2.status = 'approved' and l2.club_id is not null
           where l.club_id = c.id and l.status = 'approved'
          having count(*) > 1)
  from public.clubs c
  where (not c.guest and (c.listed or public.is_staff())) or c.id = public.current_club_id()
  order by c.name;
$$;

revoke execute on function public.club_directory() from public;
grant execute on function public.club_directory() to anon, authenticated, service_role;
