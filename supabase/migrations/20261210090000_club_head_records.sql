-- Brief "điều chỉnh lần 3", follow-up (2026-12-09): a roster of club heads (Trưởng CLB) on the
-- admin tab "CLB & tài khoản", taken from the club list, with the federation's own copy of each
-- head's papers: citizen ID front and back (CCCD), the application to join the federation and the
-- club's founding decision. Staff compare them with the decision photo the head sent.
--
-- Who (the brief: "từ cấp kế toán trở lên"):
--   'view_head_records': master, chủ tịch, tổng thư ký, kế toán (view and download);
--   'head_records':      master, tổng thư ký, kế toán (upload, replace, remove).
-- Clubs never see these papers.

-- ================================================================ capabilities

create or replace function public.has_cap(p_cap text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(r = 'master' or case
      when scoped then p_cap in ('tournaments', 'tournament_fees', 'view_tournaments') and r = 'thu_ky_giai'
      else case p_cap
        when 'tournaments' then r in ('ke_toan', 'thu_ky_giai')
        when 'tournament_fees' then r in ('ke_toan', 'thu_ky_giai')
        when 'exams' then r = 'ke_toan'
        when 'exam_fees' then r = 'ke_toan'
        when 'club_heads' then r = 'ke_toan'
        when 'head_records' then r in ('ke_toan', 'tong_thu_ky')
        when 'news' then r = 'truyen_thong'
        when 'achievements' then r = 'thu_ky_giai'
        when 'legal_docs' then r = 'tong_thu_ky'
        when 'board' then r = 'tong_thu_ky'
        when 'export' then r in ('ke_toan', 'tong_thu_ky', 'chu_tich')
        when 'view_profiles' then r in ('bch', 'tong_thu_ky', 'ke_toan', 'thu_ky_giai', 'chu_tich')
        when 'view_tournaments' then r in ('ke_toan', 'thu_ky_giai', 'tong_thu_ky', 'chu_tich')
        when 'view_exams' then r in ('ke_toan', 'tong_thu_ky', 'chu_tich')
        when 'view_documents' then r in ('tong_thu_ky', 'chu_tich')
        when 'view_accounts' then r = 'chu_tich'
        when 'view_head_records' then r in ('ke_toan', 'tong_thu_ky', 'chu_tich')
        else false
      end
    end, false)
  from (select public.staff_role() as r, public.staff_tournament() is not null as scoped) x;
$$;

-- ================================================================ records

-- One row per club. Files live in the documents bucket under head-records/<club_id>/.
create table public.club_head_records (
  club_id uuid primary key references public.clubs(id) on delete cascade,
  head_name text check (head_name is null or length(head_name) between 1 and 120),
  id_front_path text,
  id_back_path text,
  application_path text,
  decision_path text,
  note text check (note is null or length(note) <= 500),
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now(),
  constraint club_head_records_paths check (
        (id_front_path is null or id_front_path like 'head-records/' || club_id::text || '/%')
    and (id_back_path is null or id_back_path like 'head-records/' || club_id::text || '/%')
    and (application_path is null or application_path like 'head-records/' || club_id::text || '/%')
    and (decision_path is null or decision_path like 'head-records/' || club_id::text || '/%'))
);
alter table public.club_head_records enable row level security;

create policy club_head_records_read on public.club_head_records for select to authenticated
  using (public.has_cap('view_head_records'));
create policy club_head_records_insert on public.club_head_records for insert to authenticated
  with check (public.has_cap('head_records'));
create policy club_head_records_update on public.club_head_records for update to authenticated
  using (public.has_cap('head_records')) with check (public.has_cap('head_records'));
create policy club_head_records_delete on public.club_head_records for delete to authenticated
  using (public.has_cap('head_records'));

create or replace function public.stamp_club_head_record()
returns trigger language plpgsql set search_path = public as $$
begin
  new.updated_by := auth.uid();
  new.updated_at := now();
  return new;
end $$;
create trigger club_head_records_stamp before insert or update on public.club_head_records
  for each row execute function public.stamp_club_head_record();

-- ================================================================ roster

-- Every club except tournament-only guest units, with its head: the approved Trưởng CLB account,
-- the member profiles marked Trưởng CLB, and the federation's record.
create or replace function public.club_head_roster()
returns table (club_id uuid, club_name text, area text, contact_person text,
               head_user_id uuid, head_name text, head_phone text, head_decision_path text,
               profile_heads jsonb,
               record_head_name text, id_front_path text, id_back_path text, application_path text,
               decision_path text, note text, updated_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.has_cap('view_head_records') then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  return query
    select c.id, c.name, c.area, c.contact_person,
           h.user_id, h.full_name, h.phone, h.decision_path,
           coalesce((select jsonb_agg(jsonb_build_object(
                               'id', a.id, 'full_name', a.full_name, 'birth_year', a.birth_year,
                               'phone', a.phone, 'club_decision_path', a.club_decision_path)
                             order by a.full_name)
                       from public.athletes a
                      where a.club_id = c.id and a.position = 'truong_clb'), '[]'::jsonb),
           r.head_name, r.id_front_path, r.id_back_path, r.application_path,
           r.decision_path, r.note, r.updated_at
      from public.clubs c
      left join lateral (
             select l.user_id, m.full_name, m.phone, l.decision_path
               from public.club_head_links l
               join public.club_members m on m.user_id = l.user_id
              where l.club_id = c.id and l.status = 'approved'
              order by l.created_at
              limit 1) h on true
      left join public.club_head_records r on r.club_id = c.id
     where not coalesce(c.guest, false)
     order by c.name;
end $$;

-- ================================================================ storage

create policy documents_head_records_read on storage.objects for select to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'head-records'
         and public.has_cap('view_head_records'));
create policy documents_head_records_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'documents' and (storage.foldername(name))[1] = 'head-records'
              and public.has_cap('head_records'));
create policy documents_head_records_delete on storage.objects for delete to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'head-records'
         and public.has_cap('head_records'));

-- The decision photos heads send with their clubs (athlete-files/heads/<user>/…) are compared
-- with the records, so whoever reads the records reads those too.
alter policy athlete_files_head_read on storage.objects using (
  bucket_id = 'athlete-files' and (storage.foldername(name))[1] = 'heads'
  and ((storage.foldername(name))[2] = auth.uid()::text
       or public.has_cap('club_heads') or public.has_cap('view_accounts')
       or public.has_cap('view_head_records')));

-- ================================================================ grants

grant select, insert, update, delete on public.club_head_records to authenticated;
grant all on public.club_head_records to service_role;
revoke all on table public.club_head_records from anon;
revoke execute on function public.club_head_roster() from public, anon;
revoke execute on function public.stamp_club_head_record() from public, anon;
grant execute on function public.club_head_roster() to authenticated, service_role;
