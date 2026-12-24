-- The federation office (ke_toan) controls the fees of the tournaments the federation runs (request of
-- 2026-12-24): it sees what each unit owes, enters the receiving account and confirms payments, like
-- masters and the tournament's thư ký giải. It does not set the fee amounts, and gets no other right on
-- a tournament. Every tournament on the site is the federation's today; when clubs may hold their own,
-- narrow office_controls_fees() to the federation's.

create or replace function public.office_controls_fees(p_tournament uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p_tournament is not null and coalesce(public.has_cap('exam_fees'), false);
$$;
revoke execute on function public.office_controls_fees(uuid) from public, anon;
grant execute on function public.office_controls_fees(uuid) to authenticated, service_role;

create or replace function public.can_confirm_fee_for(p_kind text, p_event uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(case p_kind
    when 'tournament' then public.tournament_owner(p_event) or public.office_controls_fees(p_event)
    else public.has_cap('exam_fees') end, false);
$$;

create or replace function public.can_edit_payment_account(p_tournament uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(case when p_tournament is null then public.has_cap('exam_fees')
                       else public.tournament_owner(p_tournament) or public.office_controls_fees(p_tournament) end, false);
$$;

-- The amounts stay with masters and the thư ký giải (it asked can_confirm_fee_for before).
create or replace function public.guard_tournament_fees()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null
     and (new.fee_individual_1, new.fee_individual_2, new.fee_team_4, new.fee_team_7, new.fee_late)
         is distinct from (old.fee_individual_1, old.fee_individual_2, old.fee_team_4, old.fee_team_7, old.fee_late)
     and not coalesce(public.tournament_owner(new.id), false) then
    raise exception 'fees_owner_only' using errcode = '42501';
  end if;
  return new;
end;
$$;

-- Fees are worked out from the entries, under the names the units compete with.
alter policy registrations_read on public.registrations
  using (public.can_view_tournament(tournament_id) or public.office_controls_fees(tournament_id) or club_id = public.current_club_id());
alter policy tournament_units_read on public.tournament_units
  using (coalesce(club_id = public.current_club_id(), false) or coalesce(public.can_view_tournament(tournament_id), false)
         or public.office_controls_fees(tournament_id));
