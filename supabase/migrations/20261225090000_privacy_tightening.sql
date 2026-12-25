-- Privacy tightening, the user's four picks after the review of who reads what (2026-12-25).
-- The app hid these on screen only; the server now keeps them back as well.

-- 1. Belt exam results until the federation publishes them --------------------------------------
-- Clubs could read their candidates' results through the API as soon as the office graded them.
-- The result column is no longer readable from the table; belt_exam_entry_results() gives each
-- account the results it may see: staff who follow exams always, the candidate's club and the
-- organizing club once the exam is completed. Writes are unchanged (guard_exam_entry still keeps
-- results to the "exams" cap).
revoke select on public.belt_exam_entries from authenticated;
grant select (id, exam_id, club_id, athlete_id, full_name, birth_year, gender, current_belt, target_belt, created_at)
  on public.belt_exam_entries to authenticated;

create function public.belt_exam_entry_results()
returns table (id uuid, result text)
language sql
stable
security definer
set search_path = public
as $$
  select e.id, e.result
    from public.belt_exam_entries e
    join public.belt_exams x on x.id = e.exam_id
   where coalesce(public.has_cap('exams') or public.has_cap('view_exams'), false)
      or (x.status = 'completed'
          and (e.club_id = public.current_club_id() or coalesce(public.belt_exam_organizer(e.exam_id), false)));
$$;
revoke all on function public.belt_exam_entry_results() from public, anon;
grant execute on function public.belt_exam_entry_results() to authenticated, service_role;

-- 2. Tournament results kept for the award ceremony -------------------------------------------
-- "Giữ kín kết quả với khách" (tournaments.medal_tally_hidden) hid the standings, but the results of
-- each category stayed public. While it is on, only the tournament's owners and grantees read them.
create function public.can_read_tournament_results(p_tournament uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select not t.medal_tally_hidden from public.tournaments t where t.id = p_tournament), true)
      or coalesce(public.can_view_tournament(p_tournament), false);
$$;
revoke all on function public.can_read_tournament_results(uuid) from public;
grant execute on function public.can_read_tournament_results(uuid) to anon, authenticated, service_role;

alter policy tournament_results_read on public.tournament_results
  using (public.can_read_tournament_results(tournament_id));

-- 3. A Trưởng CLB's signature is read by its own account only --------------------------------
-- documents/profiles/<uid>/signature-<ms>.png. Staff who read profiles (and masters through
-- can_read_document_file) could download it; the app never shows it to them.
create function public.is_others_signature(p_name text)
returns boolean
language sql
stable
set search_path = public
as $$
  select coalesce((storage.foldername(p_name))[1] = 'profiles'
                  and storage.filename(p_name) like 'signature-%'
                  and (storage.foldername(p_name))[2] is distinct from auth.uid()::text, false);
$$;
revoke all on function public.is_others_signature(text) from public, anon;
grant execute on function public.is_others_signature(text) to authenticated, service_role;

alter policy documents_profiles_read on storage.objects
  using (bucket_id = 'documents'
         and (storage.foldername(name))[1] = 'profiles'
         and coalesce(public.can_read_account_profile(public.try_uuid((storage.foldername(name))[2])), false)
         and not public.is_others_signature(name));

alter policy documents_files_read on storage.objects
  using (bucket_id = 'documents' and public.can_read_document_file(name) and not public.is_others_signature(name));

-- 4. Children's pictures and birth years -------------------------------------------------------
-- 4a. The public member searches ("Tra cứu thành viên") give visitors who are not signed in names,
--     units and medals, but no portrait and no birth year. The search key of a person without a
--     profile held the birth year, so it is hashed.
create or replace function public.search_members(p_query text)
returns json
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  q text := public.fold_vi(btrim(coalesce(p_query, '')));
  phones boolean := public.can_see_phones();
  signed boolean := auth.uid() is not null;
begin
  if length(q) < 2 then
    return '[]'::json;
  end if;
  q := replace(replace(replace(q, '\', '\\'), '%', '\%'), '_', '\_');
  return coalesce((
    select json_agg(x) from (
      select a.id, a.full_name, a.position, a.position_other,
             case when signed then a.birth_year end as birth_year, a.gender, c.name as club_name,
             a.belt_rank, case when signed then a.portrait_path end as portrait_path,
             case when phones then a.phone end as phone,
             coalesce((select json_agg(json_build_object('event_name', h.event_name, 'category', h.category,
                                                         'medal', h.medal, 'achieved_on', h.achieved_on)
                                       order by h.achieved_on desc nulls last)
                       from public.achievements h where h.athlete_id = a.id), '[]'::json) as achievements
      from public.athletes a
      join public.clubs c on c.id = a.club_id
      where not c.guest
        and (public.fold_vi(a.full_name) like '%' || q || '%'
             or public.fold_vi(c.name) like '%' || q || '%')
      order by array_position(array['truong_clb', 'hlv', 'tro_giang', 'vo_sinh', 'khac'], a.position), a.full_name
      limit 40
    ) x), '[]'::json);
end $function$;

create or replace function public.search_tournament_athletes(p_query text)
returns json
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  q text := public.fold_vi(btrim(coalesce(p_query, '')));
  signed boolean := auth.uid() is not null;
begin
  if length(q) < 2 then
    return '[]'::json;
  end if;
  q := replace(replace(replace(q, '\', '\\'), '%', '\%'), '_', '\_');
  return coalesce((
    with regs as (
      select coalesce(r.athlete_id::text, public.name_key(r.full_name) || ':' || r.birth_year) as person,
             r.full_name, r.birth_year, r.gender, r.category, r.created_at,
             t.id as tournament_id, t.name as tournament_name, t.start_date,
             public.tournament_unit_name(t.id, r.club_id) as unit_name,
             coalesce(r.portrait_path, a.portrait_path) as portrait
        from public.registrations r
        join public.tournaments t on t.id = r.tournament_id
        left join public.athletes a on a.id = r.athlete_id
       where r.kind = 'athlete'
    ),
    hits as (
      select distinct g.person from regs g
       where public.fold_vi(g.full_name) like '%' || q || '%'
          or public.fold_vi(coalesce(g.unit_name, '')) like '%' || q || '%'
    ),
    people as (
      select g.person,
             (array_agg(g.full_name order by g.start_date desc, g.created_at desc))[1] as full_name,
             (array_agg(g.birth_year order by g.start_date desc, g.created_at desc))[1] as birth_year,
             (array_agg(g.gender order by g.start_date desc, g.created_at desc))[1] as gender,
             (array_agg(g.unit_name order by g.start_date desc, g.created_at desc))[1] as unit_name,
             (array_agg(g.portrait order by g.start_date desc, g.created_at desc) filter (where g.portrait is not null))[1] as portrait_path
        from regs g join hits h on h.person = g.person
       group by g.person
       order by 2
       limit 40
    ),
    per_tournament as (
      select g.person, g.tournament_name, g.start_date,
             (array_agg(g.unit_name))[1] as unit_name,
             array_agg(distinct g.category) as categories
        from regs g
       where g.person in (select person from people)
       group by g.person, g.tournament_id, g.tournament_name, g.start_date
    )
    select json_agg(json_build_object(
             'key', md5(p.person),
             'full_name', p.full_name,
             'birth_year', case when signed then p.birth_year end,
             'gender', p.gender,
             'unit_name', p.unit_name,
             'portrait_path', case when signed then p.portrait_path end,
             'tournaments', (select json_agg(json_build_object('name', pt.tournament_name, 'start_date', pt.start_date,
                                                               'unit_name', pt.unit_name, 'categories', pt.categories)
                                             order by pt.start_date desc)
                               from per_tournament pt where pt.person = p.person),
             'achievements', coalesce((select json_agg(json_build_object('event_name', c.event_name, 'event_date', c.event_date,
                                                                         'detail', c.detail, 'code', c.code)
                                                       order by c.event_date desc nulls last, c.detail)
                                         from public.certificates c
                                        where c.kind = 'tournament' and not c.revoked
                                          and coalesce(c.athlete_id::text, public.name_key(c.full_name) || ':' || c.birth_year) = p.person),
                                       '[]'::json))
           order by p.full_name)
      from people p
  ), '[]'::json);
end $function$;

-- 4b. The thư ký giải (cap view_tournaments) read every file of every club's members: belt
--     certificate scans, decision photos. They now read the pictures of their own tournaments'
--     entries and results only; staff who follow profiles or exams keep what they had.
create function public.can_view_entry_picture(p_name text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.registrations r
                  where r.portrait_path = p_name and coalesce(public.can_view_tournament(r.tournament_id), false))
      or exists (select 1 from public.tournament_results r
                  where r.portrait_path = p_name and coalesce(public.can_view_tournament(r.tournament_id), false));
$$;
revoke all on function public.can_view_entry_picture(text) from public, anon;
grant execute on function public.can_view_entry_picture(text) to authenticated, service_role;

alter policy athlete_files_read on storage.objects
  using (bucket_id = 'athlete-files'
         and (coalesce(public.can_read_club(public.try_uuid((storage.foldername(name))[1])), false)
              or coalesce(public.has_cap('view_exams'), false)
              or public.can_view_entry_picture(name)));

-- 5. The clubs' view copies of their e-certificates ------------------------------------------
-- The user's pick: clubs view the belt certificate and the Thủ khoa's certificate of merit but do
-- not download them. The office (cap "exams") draws each copy with "BẢN XEM" across it and saves it
-- at athlete-files/<club>/ecert/<code>-belt|honor.jpg, which the club reads through athlete_files_read
-- (can_read_club); the blank form never reaches the club. Clubs no longer write in that folder, so a
-- copy cannot be replaced from a club account.
create policy athlete_files_ecert_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'athlete-files'
              and (storage.foldername(name))[2] = 'ecert'
              and public.try_uuid((storage.foldername(name))[1]) is not null
              and coalesce(public.has_cap('exams'), false));

create policy athlete_files_ecert_update on storage.objects
  for update to authenticated
  using (bucket_id = 'athlete-files'
         and (storage.foldername(name))[2] = 'ecert'
         and coalesce(public.has_cap('exams'), false))
  with check (bucket_id = 'athlete-files'
              and (storage.foldername(name))[2] = 'ecert'
              and public.try_uuid((storage.foldername(name))[1]) is not null
              and coalesce(public.has_cap('exams'), false));

alter policy athlete_files_insert on storage.objects
  with check (bucket_id = 'athlete-files'
              and (public.is_master()
                   or ((storage.foldername(name))[2] is distinct from 'ecert'
                       and (public.has_cap('tournaments')
                            or public.try_uuid((storage.foldername(name))[1]) = public.current_club_id()))));

alter policy athlete_files_update on storage.objects
  using (bucket_id = 'athlete-files'
         and (public.is_master()
              or ((storage.foldername(name))[2] is distinct from 'ecert'
                  and (public.has_cap('tournaments')
                       or public.try_uuid((storage.foldername(name))[1]) = public.current_club_id()))));

alter policy athlete_files_delete on storage.objects
  using (bucket_id = 'athlete-files'
         and (public.is_master()
              or ((storage.foldername(name))[2] is distinct from 'ecert'
                  and (public.has_cap('tournaments')
                       or public.try_uuid((storage.foldername(name))[1]) = public.current_club_id()))));
