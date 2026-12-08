-- Federation brief "điều chỉnh lần 3" (2026-12-09), first part:
--   * personal details of the executive board (birth year, ethnicity, religion, home province,
--     residence in the new Lâm Đồng province, education, occupation);
--   * the general secretary (tổng thư ký) keeps the board like a master (cap 'board');
--   * club training schedules picked as weekdays and 24-hour times (clubs.schedule_slots).

-- ================================================================ capabilities

-- 'board': the executive board on "Tổng quan" (profiles, photos, files, background).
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
        else false
      end
    end, false)
  from (select public.staff_role() as r, public.staff_tournament() is not null as scoped) x;
$$;

-- ================================================================ executive board

alter table public.board_members
  add column birth_year smallint check (birth_year is null or birth_year between 1900 and 2100),
  add column ethnicity text check (ethnicity is null or length(ethnicity) <= 60),
  add column religion text check (religion is null or length(religion) <= 60),
  add column hometown text check (hometown is null or length(hometown) <= 80),
  add column residence text check (residence is null or length(residence) <= 120),
  add column education text check (education is null or length(education) <= 120),
  add column occupation text check (occupation is null or length(occupation) <= 160);

alter policy board_members_master_read on public.board_members using (public.has_cap('board'));
alter policy board_members_master_insert on public.board_members with check (public.has_cap('board'));
alter policy board_members_master_update on public.board_members
  using (public.has_cap('board')) with check (public.has_cap('board'));
alter policy board_members_master_delete on public.board_members using (public.has_cap('board'));

-- Public list. Birth year and residence are public (the board list shows them); phone,
-- qualification, ethnicity, religion, home province, education and occupation only for
-- Trưởng CLB accounts and staff.
drop function public.board_list();
create function public.board_list()
returns table (id uuid, full_name text, title text, workplace text, phone text, photo_path text, sort_order int,
               qualification text, qualification_paths text[], birth_year smallint, residence text,
               ethnicity text, religion text, hometown text, education text, occupation text)
language sql stable security definer set search_path = public as $$
  select b.id, b.full_name, b.title, b.workplace,
         case when x.d then b.phone end,
         b.photo_path, b.sort_order,
         case when x.d then b.qualification end,
         case when x.d then b.qualification_paths else '{}'::text[] end,
         b.birth_year, b.residence,
         case when x.d then b.ethnicity end,
         case when x.d then b.religion end,
         case when x.d then b.hometown end,
         case when x.d then b.education end,
         case when x.d then b.occupation end
  from public.board_members b, (select public.can_see_board_details() as d) x
  order by b.sort_order, b.full_name;
$$;
revoke all on function public.board_list() from public;
grant execute on function public.board_list() to anon, authenticated, service_role;

-- Board photos and backgrounds: public-media/board/…; qualification files: documents/board/….
create policy public_media_board_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'public-media' and (storage.foldername(name))[1] = 'board' and public.has_cap('board'));
create policy public_media_board_update on storage.objects for update to authenticated
  using (bucket_id = 'public-media' and (storage.foldername(name))[1] = 'board' and public.has_cap('board'));
create policy public_media_board_delete on storage.objects for delete to authenticated
  using (bucket_id = 'public-media' and (storage.foldername(name))[1] = 'board' and public.has_cap('board'));
create policy documents_board_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'documents' and (storage.foldername(name))[1] = 'board' and public.has_cap('board'));
create policy documents_board_delete on storage.objects for delete to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'board' and public.has_cap('board'));

-- Background of the board section (federation_info itself stays master-only).
create or replace function public.set_board_background(p_path text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_path text := nullif(btrim(p_path), '');
begin
  if not public.has_cap('board') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if v_path is not null and v_path !~ '^(board|brand)/[A-Za-z0-9._-]{1,80}$' then
    raise exception 'invalid_path' using errcode = '22023';
  end if;
  update public.federation_info set board_bg_path = v_path, updated_at = now() where id = 1;
end $$;
revoke all on function public.set_board_background(text) from public, anon;
grant execute on function public.set_board_background(text) to authenticated;

-- ================================================================ training schedules

-- [{"days": [1, 3, 5], "start": "17:30", "end": "19:00"}, …]: 1 = Monday … 7 = Sunday, 24-hour
-- times, at most 7 slots. clubs.schedule keeps the readable text for the directory and exports.
create or replace function public.valid_schedule_slots(p jsonb)
returns boolean language plpgsql immutable set search_path = public as $$
declare
  s jsonb;
  d jsonb;
begin
  if p is null then
    return true;
  end if;
  if jsonb_typeof(p) <> 'array' then
    return false;
  end if;
  if jsonb_array_length(p) > 7 then
    return false;
  end if;
  for s in select value from jsonb_array_elements(p) loop
    if jsonb_typeof(s) <> 'object' or coalesce(jsonb_typeof(s -> 'days'), '') <> 'array' then
      return false;
    end if;
    if jsonb_array_length(s -> 'days') not between 1 and 7 then
      return false;
    end if;
    for d in select value from jsonb_array_elements(s -> 'days') loop
      if jsonb_typeof(d) <> 'number' or (d #>> '{}') !~ '^[1-7]$' then
        return false;
      end if;
    end loop;
    if coalesce(s ->> 'start', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
       or coalesce(s ->> 'end', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then
      return false;
    end if;
    if s ->> 'start' >= s ->> 'end' then
      return false;
    end if;
  end loop;
  return true;
end $$;

alter table public.clubs
  add column schedule_slots jsonb not null default '[]'::jsonb
    constraint clubs_schedule_slots_valid check (public.valid_schedule_slots(schedule_slots));

drop function public.club_directory();
create function public.club_directory()
returns table (id uuid, name text, area text, address text, phone text, email text, contact_person text, schedule text,
               map_url text, facebook_url text, listed boolean, athletes integer, updated_at timestamptz,
               schedule_slots jsonb)
language sql stable security definer set search_path = public as $$
  select c.id, c.name, c.area, c.address, c.phone, c.email, c.contact_person, c.schedule,
         c.map_url, c.facebook_url, c.listed,
         (select count(*)::int from public.athletes a where a.club_id = c.id),
         c.contact_updated_at, c.schedule_slots
  from public.clubs c
  where (not c.guest and (c.listed or public.is_staff())) or c.id = public.current_club_id()
  order by c.name;
$$;
revoke all on function public.club_directory() from public;
grant execute on function public.club_directory() to anon, authenticated, service_role;

-- Same rules as before; p_schedule_slots null (older pages) keeps the stored slots.
drop function public.update_club_contact(uuid, text, text, text, text, text, text, text, text, boolean);
create function public.update_club_contact(
  p_club uuid,
  p_area text,
  p_address text,
  p_phone text,
  p_email text,
  p_contact_person text,
  p_schedule text,
  p_map_url text,
  p_facebook_url text,
  p_listed boolean default null,
  p_schedule_slots jsonb default null
)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_admin boolean := public.is_admin();
begin
  if not v_admin and (p_club is null or p_club is distinct from public.current_club_id()) then
    raise exception 'not_allowed_contact' using errcode = '42501';
  end if;
  if not public.valid_schedule_slots(p_schedule_slots) then
    raise exception 'invalid_schedule' using errcode = '22023';
  end if;
  update public.clubs set
    area = nullif(btrim(p_area), ''),
    address = nullif(btrim(p_address), ''),
    phone = nullif(btrim(p_phone), ''),
    email = nullif(btrim(p_email), ''),
    contact_person = nullif(btrim(p_contact_person), ''),
    schedule = nullif(btrim(p_schedule), ''),
    schedule_slots = coalesce(p_schedule_slots, schedule_slots),
    map_url = nullif(btrim(p_map_url), ''),
    facebook_url = nullif(btrim(p_facebook_url), ''),
    listed = case when v_admin then coalesce(p_listed, listed) else listed end,
    contact_updated_at = now()
  where id = p_club;
  if not found then
    raise exception 'club_not_found' using errcode = 'P0002';
  end if;
end;
$$;
revoke all on function public.update_club_contact(uuid, text, text, text, text, text, text, text, text, boolean, jsonb)
  from public, anon;
grant execute on function public.update_club_contact(uuid, text, text, text, text, text, text, text, text, boolean, jsonb)
  to authenticated, service_role;
