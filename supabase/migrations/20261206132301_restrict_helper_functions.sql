-- Helper functions exist for RLS policies and triggers, not as public RPCs.
-- Anonymous visitors (role anon) never need them. Club sessions and admins
-- (role authenticated) keep EXECUTE because policies evaluate them as the caller.
-- overview_stats / tournament_stats stay callable by anon on purpose.
revoke execute on function public.is_admin() from public, anon;
revoke execute on function public.current_club_id() from public, anon;
revoke execute on function public.can_access_club(uuid) from public, anon;
revoke execute on function public.try_uuid(text) from public, anon;
revoke execute on function public.validate_registration() from public, anon;
revoke execute on function public.touch_updated_at() from public, anon;
