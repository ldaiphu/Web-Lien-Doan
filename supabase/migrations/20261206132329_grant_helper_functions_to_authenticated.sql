-- RLS policies (tables and storage) and triggers run these helpers as the caller,
-- so signed-in roles (club sessions are anonymous auth users = authenticated) need
-- EXECUTE explicitly: on this project it was only inherited from PUBLIC.
grant execute on function public.is_admin() to authenticated;
grant execute on function public.current_club_id() to authenticated;
grant execute on function public.can_access_club(uuid) to authenticated;
grant execute on function public.try_uuid(text) to authenticated;
grant execute on function public.validate_registration() to authenticated;
grant execute on function public.touch_updated_at() to authenticated;
