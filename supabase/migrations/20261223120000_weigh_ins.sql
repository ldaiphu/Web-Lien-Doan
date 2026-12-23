-- Weigh-in ("cân ký") of a tournament's Kumite weight categories, marked on the site by those who
-- manage the tournament (masters, its thư ký giải, edit grantees) from the paper sheet the scale
-- team filled in and the units signed: one verdict per entry, "ok", "over" (heavier than the
-- class) or "under" (light enough for the class below).
--
-- The verdict belongs to the entry in the category it was given for: moving the entry to another
-- class drops it (the app deletes it), and deleting the entry deletes it.

create table public.weigh_ins (
  registration_id uuid primary key references public.registrations (id) on delete cascade,
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  category text not null check (length(category) between 1 and 200),
  result text not null check (result in ('ok', 'over', 'under')),
  weighed_at timestamptz not null default now(),
  weighed_by uuid default auth.uid() references auth.users (id) on delete set null
);

comment on table public.weigh_ins is
  'Weigh-in verdict of a tournament entry in a Kumite weight category (ok, over, under), marked by the tournament''s managers.';

create index weigh_ins_tournament on public.weigh_ins (tournament_id);

alter table public.weigh_ins enable row level security;

create policy weigh_ins_read on public.weigh_ins
  for select to authenticated
  using (public.can_view_tournament(tournament_id));

-- writes: the tournament's managers, for an entry of that same tournament
create policy weigh_ins_insert on public.weigh_ins
  for insert to authenticated
  with check (
    public.can_manage_tournament(tournament_id)
    and exists (select 1 from public.registrations r where r.id = registration_id and r.tournament_id = weigh_ins.tournament_id)
  );

create policy weigh_ins_update on public.weigh_ins
  for update to authenticated
  using (public.can_manage_tournament(tournament_id))
  with check (
    public.can_manage_tournament(tournament_id)
    and exists (select 1 from public.registrations r where r.id = registration_id and r.tournament_id = weigh_ins.tournament_id)
  );

create policy weigh_ins_delete on public.weigh_ins
  for delete to authenticated
  using (public.can_manage_tournament(tournament_id));

grant select, insert, update, delete on public.weigh_ins to authenticated;
grant all on public.weigh_ins to service_role;

-- The organisers' rule for holding a category ("tùy vào quy định của BTC"): at least this many
-- athletes (teams, for a team category) from this many different units. Set in "Gộp / hủy nội dung
-- thiếu VĐV" by those who manage the tournament (the table's update policy already says who).
alter table public.tournaments
  add column min_category_entries smallint not null default 3,
  add column min_category_units smallint not null default 3;

alter table public.tournaments
  add constraint tournaments_min_category_entries_valid check (min_category_entries between 1 and 8),
  add constraint tournaments_min_category_units_valid check (min_category_units between 1 and 8);

comment on column public.tournaments.min_category_entries is
  'Athletes (teams for a team category) a category needs to be held; fewer: merged or cancelled.';
comment on column public.tournaments.min_category_units is
  'Different units a category needs to be held.';
