-- "Xóa thông báo": a user clears notifications from their own bell.
-- Notifications are shared (by cap, club or broadcast), so a delete only hides the row for that user.
-- Adds one table and changes nothing else.

create table public.notification_hides (
  notification_id bigint not null references public.notifications (id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  hidden_at timestamptz not null default now(),
  primary key (notification_id, user_id)
);
comment on table public.notification_hides is
  'Notifications a user removed from their own bell; others still see them.';

alter table public.notification_hides enable row level security;
create policy notification_hides_own_read on public.notification_hides
  for select to authenticated using (user_id = auth.uid());
create policy notification_hides_own_insert on public.notification_hides
  for insert to authenticated with check (user_id = auth.uid());

grant select, insert on public.notification_hides to authenticated;
grant all on public.notification_hides to service_role;
