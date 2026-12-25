-- "Lịch thi đấu" (2026-12-25): a tournament's categories on its mats, with the settings the times are
-- worked out from (mats, start, lunch break, minutes per bout). The user chose a schedule by category,
-- worked out in the app from the entries; this keeps only where each category is. Masters, the
-- tournament's thư ký giải and edit grantees write it; everyone reads it once it is published, the
-- tournament's staff before.
create table public.tournament_schedules (
  tournament_id uuid primary key references public.tournaments (id) on delete cascade,
  settings jsonb not null default '{}'::jsonb,
  slots jsonb not null default '[]'::jsonb,
  published_at timestamptz,
  updated_at timestamptz not null default now(),
  constraint tournament_schedules_settings_valid
    check (jsonb_typeof(settings) = 'object' and length(settings::text) <= 4000),
  constraint tournament_schedules_slots_valid
    check (jsonb_typeof(slots) = 'array' and jsonb_array_length(slots) <= 400 and length(slots::text) <= 60000)
);
comment on table public.tournament_schedules is
  'Lịch thi đấu: each category''s mat and place on it ([{category, mat, order}]) and the settings the expected times come from.';

alter table public.tournament_schedules enable row level security;

create trigger tournament_schedules_touch
  before update on public.tournament_schedules
  for each row execute function public.touch_updated_at();

create policy tournament_schedules_read_anon on public.tournament_schedules
  for select to anon
  using (published_at is not null);

create policy tournament_schedules_read on public.tournament_schedules
  for select to authenticated
  using (published_at is not null or coalesce(public.can_view_tournament(tournament_id), false));

create policy tournament_schedules_insert on public.tournament_schedules
  for insert to authenticated
  with check (coalesce(public.can_manage_tournament(tournament_id), false));

create policy tournament_schedules_update on public.tournament_schedules
  for update to authenticated
  using (coalesce(public.can_manage_tournament(tournament_id), false))
  with check (coalesce(public.can_manage_tournament(tournament_id), false));

create policy tournament_schedules_delete on public.tournament_schedules
  for delete to authenticated
  using (coalesce(public.can_manage_tournament(tournament_id), false));

grant select on public.tournament_schedules to anon;
grant select, insert, update, delete on public.tournament_schedules to authenticated;
grant all on public.tournament_schedules to service_role;
