-- Reading long lists fast (nearly all clubs join around 2027-01-05: about 87 clubs, 5,000 members).
-- The read policies called their functions once per row: at 5,000 members one read of "athletes" took
-- about 5 s for a club account, close to the API's 8 s limit. Each question is now asked once per query
-- (a scalar subquery), or once per club, tournament or exam. Who may read what does not change.

-- Every club whose member profiles the caller may read. Never null.
create or replace function public.readable_athlete_clubs()
returns uuid[]
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(array_agg(c.id) filter (where public.can_read_club(c.id) or public.can_edit_guest_athletes(c.id)), '{}')
    from public.clubs c;
$$;

-- Every tournament whose registrations the caller may read whole. Never null.
create or replace function public.readable_registration_tournaments()
returns uuid[]
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(array_agg(t.id) filter (where public.can_view_tournament(t.id) or public.office_controls_fees(t.id)), '{}')
    from public.tournaments t;
$$;

-- Every belt exam the caller's club organizes. Never null.
create or replace function public.organized_belt_exams()
returns uuid[]
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(array_agg(x.id) filter (where public.belt_exam_organizer(x.id)), '{}')
    from public.belt_exams x;
$$;

revoke all on function public.readable_athlete_clubs() from public, anon;
revoke all on function public.readable_registration_tournaments() from public, anon;
revoke all on function public.organized_belt_exams() from public, anon;
grant execute on function public.readable_athlete_clubs() to authenticated, service_role;
grant execute on function public.readable_registration_tournaments() to authenticated, service_role;
grant execute on function public.organized_belt_exams() to authenticated, service_role;

alter policy athletes_read on public.athletes
  using (club_id = any ((select public.readable_athlete_clubs())::uuid[]));

alter policy achievements_read on public.achievements
  using ((select public.has_cap('view_profiles')) or club_id = (select public.current_club_id()));

alter policy certificates_read on public.certificates
  using ((select public.has_cap('view_profiles') or public.has_cap('view_tournaments') or public.has_cap('view_exams'))
         or club_id = (select public.current_club_id()));

alter policy registrations_read on public.registrations
  using (tournament_id = any ((select public.readable_registration_tournaments())::uuid[])
         or club_id = (select public.current_club_id()));

alter policy belt_exam_entries_read on public.belt_exam_entries
  using ((select public.has_cap('view_exams'))
         or club_id = (select public.current_club_id())
         or exam_id = any ((select public.organized_belt_exams())::uuid[]));
