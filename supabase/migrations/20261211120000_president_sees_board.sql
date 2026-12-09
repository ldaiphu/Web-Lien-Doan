-- The chủ tịch sees the whole executive board (BCH) on "Tổng quan", like masters, the tổng thư ký
-- and the kế toán: residence, background, qualification and its files. Viewing only: editing the
-- board stays with the 'board' cap, and so does exporting it (client side).
--
-- New cap 'view_board' (master, tổng thư ký, kế toán, chủ tịch). The rest of has_cap is the live
-- body from 20261210150000_board_visibility_tiers.sql.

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
        when 'board' then r in ('tong_thu_ky', 'ke_toan')
        when 'view_board' then r in ('tong_thu_ky', 'ke_toan', 'chu_tich')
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

-- Phone: staff and Trưởng CLB accounts; everything else: 'view_board'.
create or replace function public.board_list()
returns table (id uuid, full_name text, title text, workplace text, phone text, photo_path text, sort_order integer,
               qualification text, qualification_paths text[], birth_year smallint, residence text, ethnicity text,
               religion text, hometown text, education text, occupation text)
language sql stable security definer set search_path = public as $$
  select b.id, b.full_name, b.title, b.workplace,
         case when x.phone then b.phone end,
         b.photo_path, b.sort_order,
         case when x.details then b.qualification end,
         case when x.details then b.qualification_paths else '{}'::text[] end,
         b.birth_year,
         case when x.details then b.residence end,
         case when x.details then b.ethnicity end,
         case when x.details then b.religion end,
         case when x.details then b.hometown end,
         case when x.details then b.education end,
         case when x.details then b.occupation end
  from public.board_members b,
       (select public.can_see_board_details() or public.has_cap('view_board') as phone,
               public.has_cap('view_board') as details) x
  order by b.sort_order, b.full_name;
$$;

-- Qualification files of the board: read by whoever sees the whole board.
alter policy documents_board_read on storage.objects
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'board' and public.has_cap('view_board'));
