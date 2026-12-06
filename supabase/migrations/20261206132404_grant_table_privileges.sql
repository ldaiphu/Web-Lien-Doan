-- This project does not auto-grant table privileges to the Data API roles, so
-- grant exactly what the app uses. RLS policies still decide which rows each
-- role can see or change. club_sessions / club_login_attempts stay private:
-- they are only touched by the SECURITY DEFINER RPCs.
grant usage on schema public to anon, authenticated;
grant select on public.tournaments to anon;
grant select, insert, update, delete on public.tournaments to authenticated;
grant select, insert, update, delete on public.clubs to authenticated;
grant select, insert, update, delete on public.athletes to authenticated;
grant select, insert, update, delete on public.registrations to authenticated;
grant select on public.admins to authenticated;
