-- "Danh sách trọng tài": the federation's referees, kept by masters and the office (cap exams), and
-- the referees of each tournament, picked by whoever manages it. Never public: the list holds phones.

create table public.referees (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  birth_year int,
  unit text not null default '',
  level text not null default '',
  licence text not null default '',
  phone text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint referees_name_valid check (char_length(btrim(full_name)) between 2 and 80),
  constraint referees_birth_year_valid check (birth_year is null or birth_year between 1920 and 2020),
  constraint referees_level_valid check (level in ('', 'international', 'national', 'provincial')),
  constraint referees_texts_valid
    check (char_length(unit) <= 120 and char_length(licence) <= 120 and char_length(phone) <= 20)
);
comment on table public.referees is 'The federation''s referees; read by the staff who run tournaments, never public.';

create trigger referees_touch before update on public.referees
  for each row execute function public.touch_updated_at();

alter table public.referees enable row level security;

create policy referees_read on public.referees for select to authenticated
  using (coalesce((select public.has_cap('exams')) or (select public.has_cap('view_exams'))
    or (select public.has_cap('tournaments')) or (select public.has_tournament_edit_grant()), false));
create policy referees_insert on public.referees for insert to authenticated
  with check (coalesce((select public.has_cap('exams')), false));
create policy referees_update on public.referees for update to authenticated
  using (coalesce((select public.has_cap('exams')), false))
  with check (coalesce((select public.has_cap('exams')), false));
create policy referees_delete on public.referees for delete to authenticated
  using (coalesce((select public.has_cap('exams')), false));

revoke all on public.referees from anon, authenticated;
grant select, insert, update, delete on public.referees to authenticated;
grant all on public.referees to service_role;

-- One row per tournament: [{referee_id?, name, unit, level, licence, role, mat?}], a copy of the
-- names and ranks as they were.
create table public.tournament_referees (
  tournament_id uuid primary key references public.tournaments (id) on delete cascade,
  people jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  constraint tournament_referees_people_valid
    check (jsonb_typeof(people) = 'array' and jsonb_array_length(people) <= 100 and octet_length(people::text) <= 60000)
);
comment on table public.tournament_referees is 'The referees of a tournament with their task and mat.';

create trigger tournament_referees_touch before update on public.tournament_referees
  for each row execute function public.touch_updated_at();

alter table public.tournament_referees enable row level security;

create policy tournament_referees_read on public.tournament_referees for select to authenticated
  using (coalesce(public.can_view_tournament(tournament_id), false)
    or coalesce((select public.has_cap('exams')) or (select public.has_cap('view_exams')), false));
create policy tournament_referees_insert on public.tournament_referees for insert to authenticated
  with check (coalesce(public.can_manage_tournament(tournament_id), false));
create policy tournament_referees_update on public.tournament_referees for update to authenticated
  using (coalesce(public.can_manage_tournament(tournament_id), false))
  with check (coalesce(public.can_manage_tournament(tournament_id), false));

revoke all on public.tournament_referees from anon, authenticated;
grant select, insert, update on public.tournament_referees to authenticated;
grant all on public.tournament_referees to service_role;
