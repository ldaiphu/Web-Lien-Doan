-- Puts back the purge of 20261222150000 the same day: deleting a guest unit's entries and fee
-- confirmations would have left them out of the tournament's totals (report, lists, fee summary), and
-- the user wants the clean-up to change no figure. Units with a confirmed fee keep their entries.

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
