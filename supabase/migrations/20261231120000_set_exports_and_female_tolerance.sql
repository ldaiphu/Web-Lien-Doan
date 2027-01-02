-- "Thay đổi từ lần xuất trước": the athletes file last exported for Sportdata SET, kept per
-- tournament, so the site lists what changed since (SET only adds entries on import). And the
-- weigh-in tolerance for women, when the regulation gives them their own.

alter table public.tournaments add column weigh_tolerance_female numeric(3,1);
alter table public.tournaments add constraint tournaments_weigh_tolerance_female_valid
  check (weigh_tolerance_female is null or weigh_tolerance_female between 0 and 2);
comment on column public.tournaments.weigh_tolerance_female is
  'Kilograms a woman may weigh over or under her class at the weigh-in; null: the same as weigh_tolerance.';

create table public.set_exports (
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  kind text not null default 'athletes',
  lines jsonb not null,
  exported_at timestamptz not null default now(),
  exported_by uuid default auth.uid(),
  primary key (tournament_id, kind),
  constraint set_exports_kind_valid check (kind in ('athletes')),
  constraint set_exports_lines_valid check (jsonb_typeof(lines) = 'array' and octet_length(lines::text) <= 3000000)
);
comment on table public.set_exports is
  'The last file of each kind exported for Sportdata SET per tournament: the lines as exported, when and by whom.';

-- the time and the account are the server's, whatever the app sends
create function public.stamp_set_export() returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.exported_at := now();
  new.exported_by := auth.uid();
  return new;
end;
$$;
revoke all on function public.stamp_set_export() from public, anon, authenticated;

create trigger set_exports_stamp before insert or update on public.set_exports
  for each row execute function public.stamp_set_export();

alter table public.set_exports enable row level security;

create policy set_exports_read on public.set_exports for select to authenticated
  using (coalesce(public.can_manage_tournament(tournament_id), false));
create policy set_exports_insert on public.set_exports for insert to authenticated
  with check (coalesce(public.can_manage_tournament(tournament_id), false));
create policy set_exports_update on public.set_exports for update to authenticated
  using (coalesce(public.can_manage_tournament(tournament_id), false))
  with check (coalesce(public.can_manage_tournament(tournament_id), false));

revoke all on public.set_exports from anon, authenticated;
grant select, insert, update on public.set_exports to authenticated;
grant all on public.set_exports to service_role;
