-- "Báo cáo kết quả giải": the organisers' written report on a tournament to the federation.
-- Whoever manages the tournament writes the draft (content) and sends it (sent_content, a copy that
-- later edits of the draft do not change). The office, tổng thư ký and chủ tịch read it once sent.
-- The figures are kept in the text, so the report outlives the units' entries.

create table public.tournament_reports (
  tournament_id uuid primary key references public.tournaments (id) on delete cascade,
  content jsonb not null default '{}'::jsonb,
  sent_content jsonb,
  sent_at timestamptz,
  sent_by uuid,
  updated_at timestamptz not null default now(),
  constraint tournament_reports_content_valid
    check (jsonb_typeof(content) = 'object' and octet_length(content::text) <= 100000),
  constraint tournament_reports_sent_valid
    check (sent_content is null or (jsonb_typeof(sent_content) = 'object' and octet_length(sent_content::text) <= 100000))
);
comment on table public.tournament_reports is
  'The organisers'' report on a tournament to the federation: draft (content) and the copy sent (sent_content).';

-- The server keeps the time and the sender.
create function public.stamp_tournament_report()
returns trigger
language plpgsql set search_path = public as $$
begin
  new.updated_at := now();
  if tg_op = 'UPDATE' then
    new.tournament_id := old.tournament_id;
    if new.sent_content is null or new.sent_content = old.sent_content then
      -- a report once sent is never taken back
      new.sent_content := old.sent_content;
      new.sent_at := old.sent_at;
      new.sent_by := old.sent_by;
      return new;
    end if;
  elsif new.sent_content is null then
    new.sent_at := null;
    new.sent_by := null;
    return new;
  end if;
  new.sent_at := now();
  new.sent_by := auth.uid();
  return new;
end $$;
revoke execute on function public.stamp_tournament_report() from public, anon, authenticated;

create trigger tournament_reports_stamp before insert or update on public.tournament_reports
  for each row execute function public.stamp_tournament_report();

-- Tells the office of each copy sent. After the row is written: a before-insert trigger would also
-- fire for an upsert that ends as an update.
create function public.notify_tournament_report()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.sent_at is not null and (tg_op = 'INSERT' or new.sent_at is distinct from old.sent_at) then
    insert into public.notifications (cap, title, body, page)
    select 'exams', 'Báo cáo của Ban tổ chức giải', t.name, 'admin'
    from public.tournaments t where t.id = new.tournament_id;
  end if;
  return null;
end $$;
revoke execute on function public.notify_tournament_report() from public, anon, authenticated;

create trigger tournament_reports_notify after insert or update on public.tournament_reports
  for each row execute function public.notify_tournament_report();

alter table public.tournament_reports enable row level security;

create policy tournament_reports_read on public.tournament_reports for select to authenticated
  using (coalesce(public.can_view_tournament(tournament_id), false)
    or (sent_at is not null and coalesce((select public.has_cap('exams')) or (select public.has_cap('view_exams')), false)));
create policy tournament_reports_insert on public.tournament_reports for insert to authenticated
  with check (coalesce(public.can_manage_tournament(tournament_id), false));
create policy tournament_reports_update on public.tournament_reports for update to authenticated
  using (coalesce(public.can_manage_tournament(tournament_id), false))
  with check (coalesce(public.can_manage_tournament(tournament_id), false));

revoke all on public.tournament_reports from anon, authenticated;
grant select, insert, update on public.tournament_reports to authenticated;
grant all on public.tournament_reports to service_role;

-- Pictures: documents/tournament-reports/<tournament>/…
create policy documents_tournament_reports_read on storage.objects
  for select to authenticated
  using (bucket_id = 'documents'
         and (storage.foldername(name))[1] = 'tournament-reports'
         and coalesce(public.can_view_tournament(public.try_uuid((storage.foldername(name))[2]))
           or public.has_cap('exams') or public.has_cap('view_exams'), false));
create policy documents_tournament_reports_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'documents'
              and (storage.foldername(name))[1] = 'tournament-reports'
              and coalesce(public.can_manage_tournament(public.try_uuid((storage.foldername(name))[2])), false));
create policy documents_tournament_reports_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'documents'
         and (storage.foldername(name))[1] = 'tournament-reports'
         and coalesce(public.can_manage_tournament(public.try_uuid((storage.foldername(name))[2])), false));
