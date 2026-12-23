-- Seeds of a tournament's entries for Sportdata SET ("số seed"), set and seen on the site by masters only
-- and written into column 24 ("Seeding") of the athlete entry file SET imports, so SET's draw
-- keeps seeded entries apart. One seed per entry; a team's members carry the team's seed.
--
-- A seed belongs to the entry in the category it was given for: the app ignores it once the entry
-- moves to another category, and deleting the entry deletes it.

create table public.entry_seeds (
  registration_id uuid primary key references public.registrations (id) on delete cascade,
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  category text not null check (length(category) between 1 and 200),
  seed smallint not null check (seed between 1 and 32),
  set_at timestamptz not null default now(),
  set_by uuid default auth.uid() references auth.users (id) on delete set null
);

comment on table public.entry_seeds is
  'Seed of a tournament entry for the SET draw (1 = top seed), set and read by masters only.';

create index entry_seeds_tournament on public.entry_seeds (tournament_id);

alter table public.entry_seeds enable row level security;

-- read: masters only (the user: nobody else sees the seeds); other accounts' SET file has none
create policy entry_seeds_read on public.entry_seeds
  for select to authenticated
  using (public.is_master());

-- writes: masters only, for an entry of that same tournament
create policy entry_seeds_insert on public.entry_seeds
  for insert to authenticated
  with check (
    public.is_master()
    and exists (select 1 from public.registrations r where r.id = registration_id and r.tournament_id = entry_seeds.tournament_id)
  );

create policy entry_seeds_update on public.entry_seeds
  for update to authenticated
  using (public.is_master())
  with check (
    public.is_master()
    and exists (select 1 from public.registrations r where r.id = registration_id and r.tournament_id = entry_seeds.tournament_id)
  );

create policy entry_seeds_delete on public.entry_seeds
  for delete to authenticated
  using (public.is_master());

grant select, insert, update, delete on public.entry_seeds to authenticated;
grant all on public.entry_seeds to service_role;
