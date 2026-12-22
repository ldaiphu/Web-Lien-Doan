-- Member profiles for units outside the federation (guest units), kept only for their tournament.
--
-- A guest unit's tournament account enters its people in "Hồ sơ thành viên" before registering,
-- and so may whoever manages the guest unit's tournament (masters, its thư ký giải, edit grantees)
-- for units created without an account. The purge job deletes those profiles 7 days after the
-- tournament ends, with the unit's accounts and unconfirmed registrations.
--
-- Changes nothing for federation clubs: their profiles stay with can_access_club.

create or replace function public.can_edit_guest_athletes(p_club uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  -- Used as "or can_edit_guest_athletes(...)" in policies: never null.
  select coalesce((
    select c.guest and (
             coalesce(c.id = public.current_club_id() and public.current_club_scope() = 'tournament', false)
             or (c.guest_tournament_id is not null and coalesce(public.can_manage_tournament(c.guest_tournament_id), false)))
      from public.clubs c
     where c.id = p_club), false);
$$;

revoke execute on function public.can_edit_guest_athletes(uuid) from public, anon;
grant execute on function public.can_edit_guest_athletes(uuid) to authenticated, service_role;

alter policy athletes_read on public.athletes
  using (public.can_read_club(club_id) or public.can_edit_guest_athletes(club_id));
alter policy athletes_insert on public.athletes
  with check (public.can_access_club(club_id) or public.can_edit_guest_athletes(club_id));
alter policy athletes_update on public.athletes
  using (public.can_access_club(club_id) or public.can_edit_guest_athletes(club_id))
  with check (public.can_access_club(club_id) or public.can_edit_guest_athletes(club_id));
alter policy athletes_delete on public.athletes
  using (public.can_access_club(club_id) or public.can_edit_guest_athletes(club_id));

-- Portraits under athlete-files/<club>/: the unit's account already writes there (its own club),
-- and the thư ký giải through the `tournaments` cap; these cover edit grantees too.
create policy athlete_files_guest_read on storage.objects for select to authenticated
  using (bucket_id = 'athlete-files' and public.can_edit_guest_athletes(public.try_uuid((storage.foldername(name))[1])));
create policy athlete_files_guest_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'athlete-files' and public.can_edit_guest_athletes(public.try_uuid((storage.foldername(name))[1])));
create policy athlete_files_guest_delete on storage.objects for delete to authenticated
  using (bucket_id = 'athlete-files' and public.can_edit_guest_athletes(public.try_uuid((storage.foldername(name))[1])));

-- The purge job of 20261208120000, plus the guest units' profiles. Portrait files stay in storage
-- (SQL cannot delete storage objects), as for the registrations it deletes.
create or replace function public.purge_finished_tournament_accounts()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ids uuid[];
  n int := 0;
begin
  select coalesce(array_agg(t.id), '{}') into v_ids from public.tournaments t
   where t.start_date + greatest(t.days, 1) - 1 + 7 < (now() at time zone 'Asia/Ho_Chi_Minh')::date;

  with gone as (
    delete from auth.users u
     where u.id in (select m.user_id from public.club_members m where m.scope = 'tournament' and m.tournament_id = any (v_ids)
                    union
                    select a.user_id from public.admins a where a.role <> 'master' and a.tournament_id = any (v_ids))
    returning 1)
  select count(*) into n from gone;

  delete from public.registrations r using public.clubs c
   where c.id = r.club_id and c.guest and (c.guest_tournament_id is null or c.guest_tournament_id = any (v_ids))
     and not exists (select 1 from public.fee_confirmations f
                      where f.kind = 'tournament' and f.event_id = r.tournament_id and f.club_id = r.club_id);
  -- every profile of the unit; kept registrations and results keep the names they printed
  delete from public.athletes a using public.clubs c
   where c.id = a.club_id and c.guest and (c.guest_tournament_id is null or c.guest_tournament_id = any (v_ids));
  update public.clubs c set phone = null, email = null, contact_person = null, address = null
   where c.guest and (c.guest_tournament_id is null or c.guest_tournament_id = any (v_ids));
  delete from public.clubs c
   where c.guest and (c.guest_tournament_id is null or c.guest_tournament_id = any (v_ids))
     and not exists (select 1 from public.club_members m where m.club_id = c.id)
     and not exists (select 1 from public.registrations r where r.club_id = c.id)
     and not exists (select 1 from public.athletes a where a.club_id = c.id)
     and not exists (select 1 from public.belt_exam_entries e where e.club_id = c.id);
  return n;
end
$$;
