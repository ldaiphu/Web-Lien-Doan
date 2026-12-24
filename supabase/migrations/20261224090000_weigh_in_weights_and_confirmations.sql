-- Weigh-in on the site, second part:
-- * the actual weight of each entry ("số ký thực tế"), typed by the tournament's managers to
--   compare with the class; the app proposes the verdict from it and the organisers' tolerance;
-- * the tolerance itself ("dung sai"), set per tournament at the scales by those who manage it;
-- * each unit's confirmation: its trưởng đoàn signs on the screen at the scales, and the
--   signature (a small PNG, base64) is printed on that unit's weigh-in sheet.

alter table public.weigh_ins add column weight_kg numeric(5, 2);
alter table public.weigh_ins
  add constraint weigh_ins_weight_valid check (weight_kg is null or (weight_kg >= 10 and weight_kg <= 250));
comment on column public.weigh_ins.weight_kg is
  'Actual weight in kg at the weigh-in (null: not typed in), compared with the class.';

alter table public.tournaments add column weigh_tolerance numeric(3, 1) not null default 0;
alter table public.tournaments
  add constraint tournaments_weigh_tolerance_valid check (weigh_tolerance >= 0 and weigh_tolerance <= 2);
comment on column public.tournaments.weigh_tolerance is
  'Kilograms an athlete may weigh over the class limit and still pass, set at the weigh-in.';

create table public.weigh_in_confirmations (
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  club_id uuid not null references public.clubs (id) on delete cascade,
  signer_name text not null check (length(btrim(signer_name)) between 2 and 120),
  signature_png text not null check (length(signature_png) between 100 and 400000),
  confirmed_at timestamptz not null default now(),
  confirmed_by uuid default auth.uid() references auth.users (id) on delete set null,
  primary key (tournament_id, club_id)
);

comment on table public.weigh_in_confirmations is
  'A unit''s confirmation of its weigh-in results: the trưởng đoàn''s name and the signature drawn on the screen.';

alter table public.weigh_in_confirmations enable row level security;

create policy weigh_in_confirmations_read on public.weigh_in_confirmations
  for select to authenticated
  using (public.can_view_tournament(tournament_id));

create policy weigh_in_confirmations_insert on public.weigh_in_confirmations
  for insert to authenticated
  with check (public.can_manage_tournament(tournament_id));

create policy weigh_in_confirmations_update on public.weigh_in_confirmations
  for update to authenticated
  using (public.can_manage_tournament(tournament_id))
  with check (public.can_manage_tournament(tournament_id));

create policy weigh_in_confirmations_delete on public.weigh_in_confirmations
  for delete to authenticated
  using (public.can_manage_tournament(tournament_id));

grant select, insert, update, delete on public.weigh_in_confirmations to authenticated;
grant all on public.weigh_in_confirmations to service_role;
