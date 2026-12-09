-- can_access_club returned NULL, not false, for a signed-in account that works on no club
-- (staff other than masters): `false or (p_club = NULL and …)` is NULL. RLS treats NULL as
-- false, but set_club_logo and set_club_background test `if … or not can_access_club(p_club)`,
-- and `not NULL` lets the call through, so such an account could clear or repoint another
-- club's logo or background path (uploading files stayed blocked by the storage policies).
-- Helpers used as `if not f(…)` must never return NULL. Body copied from the live function on
-- 2026-12-09; only the coalesce is new.
create or replace function public.can_access_club(p_club uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    public.is_master()
      or (p_club is not null and p_club = public.current_club_id() and public.current_club_scope() = 'full'),
    false);
$$;
