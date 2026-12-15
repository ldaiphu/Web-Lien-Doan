-- "Ban Thường vụ": a board member may also sit on the standing committee. It is public, like the
-- title: the member's dialog on "Tổng quan" prints "<chức vụ> – Ban Thường vụ".
--
-- board_list() returns a table, so the new column needs drop + create (run in the SQL Editor).
-- Its body is the one of 20261211120000_president_sees_board.sql plus the new column.

begin;

alter table public.board_members add column if not exists standing_committee boolean not null default false;

drop function public.board_list();

-- Phone: staff and Trưởng CLB accounts; everything else: 'view_board'.
create function public.board_list()
returns table (id uuid, full_name text, title text, workplace text, phone text, photo_path text, sort_order integer,
               qualification text, qualification_paths text[], birth_year smallint, residence text, ethnicity text,
               religion text, hometown text, education text, occupation text, standing_committee boolean)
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
         case when x.details then b.occupation end,
         b.standing_committee
  from public.board_members b,
       (select public.can_see_board_details() or public.has_cap('view_board') as phone,
               public.has_cap('view_board') as details) x
  order by b.sort_order, b.full_name;
$$;

revoke all on function public.board_list() from public;
grant execute on function public.board_list() to anon, authenticated, service_role;

commit;
