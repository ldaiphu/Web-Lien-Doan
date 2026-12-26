-- Units outside the federation leave the site whole 7 days after their tournament ended (the user:
-- "các clb ngoài liên đoàn sau khi xong giải vẫn không bị xoá?", then "cách 2"). Until now a unit with a
-- confirmed fee kept its registrations, and so its row in clubs, for good.
-- Deleted with the unit: its registrations (card QR codes included), fee confirmations, signed lists,
-- weigh-ins and profiles. Kept: tournament_results and certificates, which hold the printed names and
-- only lose their link to the unit, so medals and certificate QR codes still work.
-- Registrations go first: deleting a profile first would update them and run validate_registration.

create or replace function public.purge_finished_tournament_accounts()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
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
   where c.id = r.club_id and c.guest and r.tournament_id = any (v_ids);
  delete from public.athletes a using public.clubs c
   where c.id = a.club_id and c.guest and (c.guest_tournament_id is null or c.guest_tournament_id = any (v_ids))
     and not exists (select 1 from public.registrations r where r.club_id = c.id);
  -- the unit's fee confirmations, unit name, documents and weigh-in signatures go with it (on delete cascade)
  delete from public.clubs c
   where c.guest and (c.guest_tournament_id is null or c.guest_tournament_id = any (v_ids))
     and not exists (select 1 from public.club_members m where m.club_id = c.id)
     and not exists (select 1 from public.registrations r where r.club_id = c.id)
     and not exists (select 1 from public.athletes a where a.club_id = c.id)
     and not exists (select 1 from public.belt_exam_entries e where e.club_id = c.id);
  return n;
end
$function$;
