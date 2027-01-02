-- Decisions of a tournament the federation holds itself: "Quyết định tổ chức giải" and "Quyết định
-- thành lập Ban tổ chức giải", both numbered from the book of decisions. Masters, the office and the
-- tournament's thư ký giải (tournament_owner) take their numbers; the committee is kept on the tournament.
-- The office controls the fees of the federation's tournaments only: no longer those of a tournament a
-- club holds (made from its approved request).

alter table public.decision_numbers drop constraint decision_numbers_kind_check;
alter table public.decision_numbers add constraint decision_numbers_kind_check check (kind in (
  'tournament_approval', 'tournament_plan', 'tournament_committee', 'exam_board', 'exam_recognition', 'other'));

alter table public.tournaments
  add column organizing_committee jsonb not null default '[]'::jsonb,
  add column committee_decision_no text;
alter table public.tournaments add constraint tournaments_committee_valid check (
  jsonb_typeof(organizing_committee) = 'array' and jsonb_array_length(organizing_committee) <= 30
  and length(organizing_committee::text) <= 12000);
alter table public.tournaments add constraint tournaments_committee_no_valid check (
  committee_decision_no is null or char_length(committee_decision_no) <= 100);

comment on column public.tournaments.organizing_committee is
  'The organising committee (Ban tổ chức): [{salutation, name, position, role}], printed in its decision.';
comment on column public.tournaments.committee_decision_no is 'Number of the decision forming the organising committee.';

-- As before, plus: the tournament's own decisions may be numbered by its owners.
create or replace function public.issue_decision_number(p_kind text, p_ref uuid, p_title text, p_year integer)
returns public.decision_numbers
language plpgsql security definer set search_path = public as $$
declare
  d public.decision_numbers;
  n integer;
begin
  if not (coalesce(public.has_cap('exams'), false)
      or (p_kind in ('tournament_plan', 'tournament_committee') and p_ref is not null
          and coalesce(public.tournament_owner(p_ref), false))) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_year is null or p_year not between 2000 and 2100 then
    raise exception 'invalid_series';
  end if;
  if p_ref is not null then
    select * into d from public.decision_numbers x where x.kind = p_kind and x.ref_id = p_ref;
    if found then
      return d;
    end if;
  end if;
  insert into public.decision_series (year, next_no) values (p_year, 1) on conflict (year) do nothing;
  select s.next_no into n from public.decision_series s where s.year = p_year for update;
  while exists (select 1 from public.decision_numbers x where x.year = p_year and x.number = n) loop
    n := n + 1;
  end loop;
  insert into public.decision_numbers (year, number, kind, ref_id, title)
  values (p_year, n, p_kind, p_ref, btrim(p_title))
  returning * into d;
  update public.decision_series set next_no = n + 1, updated_at = now() where year = p_year;
  return d;
end $$;

-- As in 20261224100000, except a club's tournament (linked to its request).
create or replace function public.office_controls_fees(p_tournament uuid)
returns boolean
language sql stable security definer set search_path = public as $$
  select p_tournament is not null and coalesce(public.has_cap('exam_fees'), false)
    and not exists (select 1 from public.tournament_requests r where r.tournament_id = p_tournament);
$$;
