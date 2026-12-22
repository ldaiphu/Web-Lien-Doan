-- Whether a tournament's medal standings ("Tổng sắp huy chương") are kept from visitors and clubs
-- until the award ceremony reveals them. Off by default. Masters, the tournament's thư ký giải and
-- edit grantees switch it on the tournaments page, through the table's update grant and the
-- existing update policy (guard_tournament_fees checks only the fee columns). Checked in the app
-- only: tournament_results stay readable, as every category's medals stay public.
alter table public.tournaments
  add column if not exists medal_tally_hidden boolean not null default false;

comment on column public.tournaments.medal_tally_hidden is
  'Medal standings kept from visitors and clubs until the award ceremony (checked in the app).';
