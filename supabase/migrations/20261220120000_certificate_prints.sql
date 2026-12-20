-- Which achievement certificates have been printed onto the forms ("In lên phôi").
--
-- The print dialog no longer ticks a certificate that was printed before, on any computer. A row
-- is written when someone presses "In" or "Tải PDF" for a print run, and removed by "Bỏ đánh dấu
-- đã in". print_key is the result's id and the name printed (one per team member), so it stays the
-- same before and after the results are written into profiles, and a place given to someone else
-- reads as not printed.
--
-- Read by those who may view the tournament, written by those who manage it (the same people who
-- print), as can_view_tournament / can_manage_tournament say. Both are wrapped in coalesce: a
-- policy must never let a NULL through.

create table public.certificate_prints (
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  print_key text not null check (length(btrim(print_key)) between 1 and 300),
  printed_at timestamptz not null default now(),
  printed_by uuid default auth.uid() references auth.users (id) on delete set null,
  primary key (tournament_id, print_key)
);

alter table public.certificate_prints enable row level security;

create policy certificate_prints_read on public.certificate_prints for select to authenticated
  using (coalesce(public.can_view_tournament(tournament_id), false) or coalesce(public.can_manage_tournament(tournament_id), false));

create policy certificate_prints_insert on public.certificate_prints for insert to authenticated
  with check (coalesce(public.can_manage_tournament(tournament_id), false) and printed_by = auth.uid());

create policy certificate_prints_delete on public.certificate_prints for delete to authenticated
  using (coalesce(public.can_manage_tournament(tournament_id), false));

-- New tables get no privileges by default here. No update: a reprint keeps the first time
-- (insert … on conflict do nothing).
grant select, insert, delete on public.certificate_prints to authenticated;
grant all on public.certificate_prints to service_role;
