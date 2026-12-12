-- Brief of 2026-12-12 (round 6), the parts that need the database. Additive: new columns, a new
-- check helper, a new RPC and one more document kind; the live client keeps working.
-- Apply after 20261212090000_brief_round_five.sql (search_tournament_athletes uses
-- tournament_unit_name()).
--   1. Home page: masters edit the slogan (text, font, size, position, effect), show several home
--      photos that slide by themselves every 5 seconds, and a short 9:16 clip left of the photos.
--   2. "Tổng quan" → "Tra cứu thành viên" also finds athletes who took part in the federation's
--      tournaments: portrait, birth year, unit and the results the federation published.
--   3. "Giải đấu": a guide video on creating an account for units outside the federation, uploaded
--      by masters (guide_videos gets a placement).
--   4. Member profiles: the federation certificate (number, date of issue, photo).
--   5. "Thi thăng đai": the kế toán sends the club the decision to hold the exam ("Quyết định tổ
--      chức kỳ thi"), a document kind of its own next to the recognition decision.

-- ================================================================ 1. home page

-- slogan: {"line1", "line2", "font", "size", "position", "align", "effect"}; null = the built-in one.
-- hero_paths: the home photos in order (public-media hero/…); hero_path keeps the first one, which
--   older clients show. hero_autoplay: slide to the next photo every 5 seconds.
-- home_clip_path: a short portrait video in the public bucket guide-videos (masters upload there).
-- Masters write them through the existing federation_info_admin_update policy (is_admin()).
alter table public.federation_info
  add column if not exists slogan jsonb,
  add column if not exists hero_paths text[] not null default '{}',
  add column if not exists hero_autoplay boolean not null default true,
  add column if not exists home_clip_path text;

create or replace function public.valid_hero_paths(p text[])
returns boolean language sql immutable set search_path = public as $$
  select cardinality(p) <= 10
     and not exists (select 1 from unnest(p) x where x is null or x !~ '^hero/[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp|gif)$');
$$;

-- Named checks: data/lib/src/errors.dart matches these names.
alter table public.federation_info
  add constraint federation_info_slogan_valid
    check (slogan is null or (jsonb_typeof(slogan) = 'object' and length(slogan::text) <= 2000)),
  add constraint federation_info_hero_paths_valid check (public.valid_hero_paths(hero_paths)),
  add constraint federation_info_home_clip_path_valid
    check (home_clip_path is null or home_clip_path ~ '^[A-Za-z0-9_-]+\.(mp4|webm|mov|m4v)$');

-- Older single photo becomes the first of the list.
update public.federation_info set hero_paths = array[hero_path]
 where id = 1 and hero_path ~ '^hero/[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp|gif)$' and cardinality(hero_paths) = 0;

-- ================================================================ 2. tournament athletes

-- Everyone who competed (registrations of kind 'athlete') whose name or unit matches, one row per
-- person: the profile when the entry came from one, else the name (accents and case ignored) and
-- birth year. Each comes with the tournaments and categories entered, and the certificates of the
-- results the federation published (not revoked), with the code of their QR check page.
create or replace function public.search_tournament_athletes(p_query text)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  q text := public.fold_vi(btrim(coalesce(p_query, '')));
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
             'key', p.person,
             'full_name', p.full_name,
             'birth_year', p.birth_year,
             'gender', p.gender,
             'unit_name', p.unit_name,
             'portrait_path', p.portrait_path,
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
end $$;

revoke execute on function public.search_tournament_athletes(text) from public;
grant execute on function public.search_tournament_athletes(text) to anon, authenticated, service_role;

-- ================================================================ 3. guide video for outside units

-- 'overview': "Tổng quan" → "Video hướng dẫn sử dụng website"; 'tournament_guest': the button on
-- "Giải đấu" for units outside the federation creating a tournament account.
alter table public.guide_videos
  add column if not exists placement text not null default 'overview',
  add constraint guide_videos_placement_valid check (placement in ('overview', 'tournament_guest'));

-- ================================================================ 4. federation certificate

-- Read and written like the rest of the member profile; the photo sits in athlete-files under the
-- club's folder, like the belt certificate scans.
alter table public.athletes
  add column if not exists federation_cert_no text,
  add column if not exists federation_cert_date date,
  add column if not exists federation_cert_path text,
  add constraint athletes_federation_cert_valid check (
    coalesce(length(federation_cert_no), 0) <= 60 and coalesce(length(federation_cert_path), 0) <= 300);

-- ================================================================ 5. decision to hold the exam

-- 'exam_plan': "Quyết định tổ chức kỳ thi", sent by the federation to the club before the exam,
-- like 'exam_decision' ("Quyết định công nhận kết quả thi") after it. Same rights: staff with
-- the exams cap write it, view_exams reads it, the club reads what it is sent.
alter table public.documents drop constraint documents_kind_check;
alter table public.documents add constraint documents_kind_check
  check (kind in ('exam_application', 'exam_plan', 'exam_decision', 'tournament_list', 'other'));

-- Live body of 2026-12-13 (pg_get_functiondef), with 'exam_plan' added to the exam kinds.
create or replace function public.can_staff_document(p_kind text, p_write boolean)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_master()
      or (not p_write and public.has_cap('view_documents'))
      or (p_kind in ('exam_application', 'exam_plan', 'exam_decision', 'exam_result')
          and public.has_cap(case when p_write then 'exams' else 'view_exams' end))
      or (p_kind = 'tournament_list'
          and public.has_cap(case when p_write then 'tournaments' else 'view_tournaments' end));
$$;
