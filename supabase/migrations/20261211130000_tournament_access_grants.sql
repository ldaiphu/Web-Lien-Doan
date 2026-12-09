-- Tournament rights per tournament (federation request 2026-12-09).
--
-- On the "Giải đấu" admin tab the thư ký giải now has master-level rights: create, edit and
-- delete tournaments, registrations, results, fees, cards, and granting access. A thư ký giải
-- bound to one tournament (admins.tournament_id) keeps those rights within that tournament.
-- Every other staff account (kế toán, tổng thư ký, chủ tịch, BCH, truyền thông) loses its old
-- tournament rights: a master or the tournament's thư ký giải grants each account, per
-- tournament, "view" or "edit". Fees (tournament fee settings and fee confirmations) stay with
-- masters and the thư ký giải only; grantees never see or change them. Belt-exam fees are not
-- affected (kế toán, cap exam_fees). Clubs still see their own fees and confirmations.

-- ------------------------------------------------------------------ grants

create table if not exists public.tournament_staff_access (
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  user_id uuid not null references public.admins(user_id) on delete cascade,
  level text not null check (level in ('view', 'edit')),
  granted_by uuid references auth.users(id) on delete set null,
  granted_at timestamptz not null default now(),
  primary key (tournament_id, user_id)
);

create index if not exists tournament_staff_access_user on public.tournament_staff_access (user_id);

alter table public.tournament_staff_access enable row level security;

-- ------------------------------------------------------------------ capabilities

-- Same as the live body after 20261211120000_president_sees_board.sql (view_board kept), except
-- that the tournament caps (tournaments, tournament_fees, view_tournaments) now belong to the
-- thư ký giải alone (masters have every cap). Other staff reach a tournament only through
-- tournament_staff_access.
create or replace function public.has_cap(p_cap text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(r = 'master' or case
      when scoped then p_cap in ('tournaments', 'tournament_fees', 'view_tournaments') and r = 'thu_ky_giai'
      else case p_cap
        when 'tournaments' then r = 'thu_ky_giai'
        when 'tournament_fees' then r = 'thu_ky_giai'
        when 'exams' then r = 'ke_toan'
        when 'exam_fees' then r = 'ke_toan'
        when 'club_heads' then r = 'ke_toan'
        when 'head_records' then r in ('ke_toan', 'tong_thu_ky')
        when 'news' then r = 'truyen_thong'
        when 'achievements' then r = 'thu_ky_giai'
        when 'legal_docs' then r = 'tong_thu_ky'
        when 'board' then r in ('tong_thu_ky', 'ke_toan')
        when 'view_board' then r in ('tong_thu_ky', 'ke_toan', 'chu_tich')
        when 'export' then r in ('ke_toan', 'tong_thu_ky', 'chu_tich')
        when 'view_profiles' then r in ('bch', 'tong_thu_ky', 'ke_toan', 'thu_ky_giai', 'chu_tich')
        when 'view_tournaments' then r = 'thu_ky_giai'
        when 'view_exams' then r in ('ke_toan', 'tong_thu_ky', 'chu_tich')
        when 'view_documents' then r in ('tong_thu_ky', 'chu_tich')
        when 'view_accounts' then r = 'chu_tich'
        when 'view_head_records' then r in ('ke_toan', 'tong_thu_ky', 'chu_tich')
        else false
      end
    end, false)
  from (select public.staff_role() as r, public.staff_tournament() is not null as scoped) x;
$$;

-- Masters and the thư ký giải of [p_tournament] (any tournament when not bound to one): full
-- rights over it, its fees and its grants. These helpers never return null: callers write
-- `if not can_manage_tournament(…) then raise`, which a null would let through.
create or replace function public.tournament_owner(p_tournament uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(public.has_cap('tournaments')
     and (public.staff_tournament() is null or public.staff_tournament() = p_tournament), false);
$$;

-- The caller's granted level on [p_tournament]: 'view', 'edit' or null.
create or replace function public.tournament_grant(p_tournament uuid)
returns text
language sql
stable
security definer
set search_path to 'public'
as $$
  select g.level from public.tournament_staff_access g
  where g.tournament_id = p_tournament and g.user_id = auth.uid();
$$;

-- The caller may edit at least one tournament through a grant (uploads of covers, card
-- templates, regulations and portraits).
create or replace function public.has_tournament_edit_grant()
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select exists (select 1 from public.tournament_staff_access g where g.user_id = auth.uid() and g.level = 'edit');
$$;

create or replace function public.can_manage_tournament(p_tournament uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select public.tournament_owner(p_tournament) or coalesce(public.tournament_grant(p_tournament) = 'edit', false);
$$;

create or replace function public.can_view_tournament(p_tournament uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(public.has_cap('view_tournaments')
          and (public.staff_tournament() is null or public.staff_tournament() = p_tournament), false)
      or public.tournament_grant(p_tournament) is not null;
$$;

-- can_confirm_fee_for keeps its body: with the narrowed caps it now means masters and the
-- tournament's thư ký giải.

-- Rows: the account's own grants, and every grant of the tournaments the caller owns. Changes
-- go through set_tournament_access only.
create policy tournament_staff_access_read on public.tournament_staff_access
  for select to authenticated
  using (user_id = auth.uid() or public.tournament_owner(tournament_id));

revoke all on table public.tournament_staff_access from anon, authenticated;
grant select on table public.tournament_staff_access to authenticated;

-- Grants [p_level] ('view' / 'edit', null removes) on [p_tournament] to staff account [p_user].
-- Only masters and the tournament's thư ký giải; masters and thư ký giải accounts are never
-- targets (they already hold the rights, or are bound to their own tournament).
create or replace function public.set_tournament_access(p_tournament uuid, p_user uuid, p_level text)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_role text;
begin
  if p_tournament is null or not public.tournament_owner(p_tournament) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_level is not null and p_level not in ('view', 'edit') then
    raise exception 'invalid_access_level' using errcode = '22023';
  end if;
  if not exists (select 1 from public.tournaments t where t.id = p_tournament) then
    raise exception 'tournament_not_found' using errcode = 'P0002';
  end if;
  select case when a.role = 'master' then 'master' when a.president then 'chu_tich' else coalesce(a.duty, 'tong_thu_ky') end
    into v_role
  from public.admins a where a.user_id = p_user;
  if v_role is null then
    raise exception 'staff_not_found' using errcode = 'P0002';
  end if;
  if v_role in ('master', 'thu_ky_giai') then
    raise exception 'access_not_grantable' using errcode = '22023';
  end if;
  if p_level is null then
    delete from public.tournament_staff_access where tournament_id = p_tournament and user_id = p_user;
  else
    insert into public.tournament_staff_access (tournament_id, user_id, level, granted_by)
    values (p_tournament, p_user, p_level, auth.uid())
    on conflict (tournament_id, user_id) do update
      set level = excluded.level, granted_by = excluded.granted_by, granted_at = now();
  end if;
end;
$$;

revoke all on function public.set_tournament_access(uuid, uuid, text) from public, anon;
grant execute on function public.set_tournament_access(uuid, uuid, text) to authenticated;

-- Staff accounts that may be granted access to [p_tournament], with their level (null: none).
-- Empty for callers who do not own the tournament.
create or replace function public.tournament_access_list(p_tournament uuid)
returns table(user_id uuid, email text, role text, level text)
language sql
stable
security definer
set search_path to 'public'
as $$
  select a.user_id, u.email::text,
         case when a.president then 'chu_tich' else coalesce(a.duty, 'tong_thu_ky') end,
         g.level
  from public.admins a
  join auth.users u on u.id = a.user_id
  left join public.tournament_staff_access g on g.tournament_id = p_tournament and g.user_id = a.user_id
  where public.tournament_owner(p_tournament)
    and a.role <> 'master'
    and (a.president or coalesce(a.duty, 'tong_thu_ky') <> 'thu_ky_giai')
  order by 3, 2;
$$;

revoke all on function public.tournament_access_list(uuid) from public, anon;
grant execute on function public.tournament_access_list(uuid) to authenticated;

revoke all on function public.tournament_owner(uuid) from public, anon;
grant execute on function public.tournament_owner(uuid) to authenticated;
revoke all on function public.tournament_grant(uuid) from public, anon;
grant execute on function public.tournament_grant(uuid) to authenticated;
revoke all on function public.has_tournament_edit_grant() from public, anon;
grant execute on function public.has_tournament_edit_grant() to authenticated;

-- ------------------------------------------------------------------ fees: owners only

-- Tournament fee confirmations: only those who confirm them (masters, the thư ký giải) and the
-- club itself. Belt-exam fees are unchanged.
alter policy fee_confirmations_read on public.fee_confirmations
  using ((kind <> 'tournament' and public.has_cap('view_exams'))
         or public.can_confirm_fee_for(kind, event_id)
         or club_id = public.current_club_id());

-- A grantee who edits a tournament cannot change its fees. Sessions without a user (SQL
-- editor, service role) are not checked.
create or replace function public.guard_tournament_fees()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if auth.uid() is not null
     and (new.fee_individual_1, new.fee_individual_2, new.fee_team_4, new.fee_team_7, new.fee_late)
         is distinct from (old.fee_individual_1, old.fee_individual_2, old.fee_team_4, old.fee_team_7, old.fee_late)
     and not public.can_confirm_fee_for('tournament', new.id) then
    raise exception 'fees_owner_only' using errcode = '42501';
  end if;
  return new;
end;
$$;

create trigger tournaments_guard_fees
  before update on public.tournaments
  for each row execute function public.guard_tournament_fees();

-- ------------------------------------------------------------------ what grantees read

-- Certificates of a tournament's results (the result screen lists them with their QR code).
create policy certificates_tournament_grant_read on public.certificates
  for select to authenticated
  using (kind = 'tournament'
         and exists (select 1 from public.tournament_results r
                     where r.id = certificates.result_id and public.tournament_grant(r.tournament_id) is not null));

-- Signed lists the clubs sent for a granted tournament.
create policy documents_tournament_grant_read on public.documents
  for select to authenticated
  using (kind = 'tournament_list' and tournament_id is not null and public.tournament_grant(tournament_id) is not null);

-- The files of those lists (same body as before, plus the granted tournament lists).
create or replace function public.can_read_document_file(p_name text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select public.is_master()
      or (storage.foldername(p_name))[1] = public.current_club_id()::text
      or ((storage.foldername(p_name))[1] = 'federation' and public.current_club_id() is not null)
      or exists (select 1 from public.documents d
                 where d.file_path = p_name
                   and (public.can_staff_document(case when d.is_exam_result then 'exam_result' else d.kind end, false)
                        or (d.kind = 'tournament_list' and d.tournament_id is not null
                            and public.tournament_grant(d.tournament_id) is not null)));
$$;

-- Portraits of the people registered for a granted tournament.
create policy athlete_files_tournament_grant_read on storage.objects
  for select to authenticated
  using (bucket_id = 'athlete-files'
         and exists (select 1 from public.registrations r
                     where r.portrait_path = objects.name and public.tournament_grant(r.tournament_id) is not null));

-- ------------------------------------------------------------------ what edit grantees upload

-- Portraits of people they register (club folders, as the thư ký giải does).
create policy athlete_files_tournament_grant_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'athlete-files'
              and public.try_uuid((storage.foldername(name))[1]) is not null
              and public.has_tournament_edit_grant());

-- A new regulation file.
create policy documents_regulations_grant_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'documents'
              and (storage.foldername(name))[1] = 'regulations'
              and public.has_tournament_edit_grant());

-- Tournament cover photos and card templates.
create policy public_media_tournament_grant_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'public-media'
              and (storage.foldername(name))[1] in ('covers', 'cards')
              and public.has_tournament_edit_grant());
