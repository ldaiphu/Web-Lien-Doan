-- Fix for 20261211210000_athlete_loans.sql, found right after it was applied (no loan existed yet):
-- in decide_athlete_loan and cancel_athlete_loan, "l.from_club_id = current_club_id()" is NULL for an
-- account without a club (visitors, staff other than the tournament's owners), so "if not (… or …)"
-- let them through. Every club comparison is now wrapped in coalesce(…, false).
-- Also the grants this project gives explicitly: clubs and staff read the table under RLS, and only
-- signed-in accounts call the RPCs.

create or replace function public.decide_athlete_loan(p_loan uuid, p_approve boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  l public.athlete_loans;
begin
  select * into l from public.athlete_loans where id = p_loan for update;
  if not found then
    raise exception 'loan_not_found' using errcode = 'P0001';
  end if;
  if not (coalesce(l.from_club_id = public.current_club_id() and public.current_club_scope() = 'full', false)
          or coalesce(public.tournament_owner(l.tournament_id), false)) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if l.status <> 'pending' then
    raise exception 'loan_decided' using errcode = 'P0001';
  end if;
  if p_approve and exists (select 1 from public.registrations r
                            where r.tournament_id = l.tournament_id and r.athlete_id = l.athlete_id
                              and r.club_id <> l.to_club_id) then
    raise exception 'athlete_already_registered' using errcode = 'P0001';
  end if;
  update public.athlete_loans
     set status = case when p_approve then 'approved' else 'rejected' end, decided_by = auth.uid(), decided_at = now()
   where id = p_loan;
  perform public.notify(null, l.to_club_id,
    (select name from public.clubs where id = l.from_club_id)
      || case when p_approve then ' đồng ý cho mượn VĐV ' else ' không cho mượn VĐV ' end
      || (select full_name from public.athletes where id = l.athlete_id),
    (select name from public.tournaments where id = l.tournament_id), 'tournaments');
end $$;

create or replace function public.cancel_athlete_loan(p_loan uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  l public.athlete_loans;
  v_club uuid := public.current_club_id();
begin
  select * into l from public.athlete_loans where id = p_loan for update;
  if not found then
    raise exception 'loan_not_found' using errcode = 'P0001';
  end if;
  if not (coalesce(l.to_club_id = v_club, false)
          or coalesce(l.from_club_id = v_club and public.current_club_scope() = 'full', false)
          or coalesce(public.tournament_owner(l.tournament_id), false)) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if exists (select 1 from public.registrations r
              where r.tournament_id = l.tournament_id and r.athlete_id = l.athlete_id and r.club_id = l.to_club_id) then
    raise exception 'loan_in_use' using errcode = 'P0001';
  end if;
  delete from public.athlete_loans where id = p_loan;
  if l.status <> 'rejected' then
    perform public.notify(null, case when coalesce(v_club = l.to_club_id, false) then l.from_club_id else l.to_club_id end,
      'Đã hủy phiếu mượn VĐV ' || (select full_name from public.athletes where id = l.athlete_id),
      (select name from public.tournaments where id = l.tournament_id), 'tournaments');
  end if;
end $$;

revoke all on table public.athlete_loans from anon, authenticated;
grant select on table public.athlete_loans to authenticated;
grant all on table public.athlete_loans to service_role;

revoke all on function public.request_athlete_loan(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.request_athlete_loan(uuid, uuid, uuid, text) to authenticated;
revoke all on function public.decide_athlete_loan(uuid, boolean) from public, anon;
grant execute on function public.decide_athlete_loan(uuid, boolean) to authenticated;
revoke all on function public.cancel_athlete_loan(uuid) from public, anon;
grant execute on function public.cancel_athlete_loan(uuid) to authenticated;
revoke all on function public.athlete_loans_list(uuid) from public, anon;
grant execute on function public.athlete_loans_list(uuid) to authenticated;
