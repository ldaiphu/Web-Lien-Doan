-- "Liên hệ" fills itself from what the federation verified (the user: "phần liên hệ tự động cập nhật người
-- phụ trách, sđt, địa chỉ cơ bản (phường, xã nào) còn các phần khác cán bộ clb tự cập nhật và chỉnh sửa";
-- then "Chọn khi thêm CLB" and "tự động chỉ là gợi ý").
--   * club_head_contacts(): for each listed club, the name and phone of its approved Trưởng CLB from the
--     verified profile. The page shows them while the club leaves "Người phụ trách" / "Số điện thoại"
--     empty, so they follow the profile; whatever the club types wins.
--   * The commune: a Trưởng CLB picks it when adding a club (club_head_links.commune, through a
--     3-argument request_head_club). Approving the club copies it into clubs.area ("Phường, xã, đặc khu"
--     on the card and in the filters) unless the club already has one. The club can change it later.
-- Nothing existing is replaced: the 2-argument request_head_club stays for browsers on the old version.

alter table public.club_head_links add column commune text
  check (commune is null or length(btrim(commune)) between 1 and 120);
comment on column public.club_head_links.commune is
  'Commune, ward or special zone of Lâm Đồng the head gave for a club it asked to add; copied to clubs.area on approval.';

create function public.request_head_club(p_name text, p_decision_path text, p_commune text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare v_id uuid;
begin
  v_id := public.request_head_club(p_name, p_decision_path);
  update public.club_head_links set commune = left(nullif(btrim(coalesce(p_commune, '')), ''), 120) where id = v_id;
  return v_id;
end $$;
revoke execute on function public.request_head_club(text, text, text) from public, anon;
grant execute on function public.request_head_club(text, text, text) to authenticated, service_role;

create function public.copy_head_link_commune()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.clubs c set area = new.commune
   where c.id = new.club_id and nullif(btrim(coalesce(c.area, '')), '') is null;
  return new;
end $$;
revoke execute on function public.copy_head_link_commune() from public, anon, authenticated;

create trigger club_head_links_commune after insert or update of status, club_id on public.club_head_links
  for each row when (new.status = 'approved' and new.club_id is not null and new.commune is not null)
  execute function public.copy_head_link_commune();

-- Name and phone of each listed club's verified Trưởng CLB, for "Liên hệ" (public, like club_directory).
create function public.club_head_contacts()
returns table (club_id uuid, full_name text, phone text)
language sql
stable
security definer
set search_path = public
as $$
  select l.club_id, p.full_name, nullif(btrim(coalesce(p.phone, '')), '')
    from public.club_head_links l
    join public.clubs c on c.id = l.club_id
    join public.account_profiles p on p.user_id = l.user_id and p.status = 'approved'
   where l.status = 'approved'
     and not c.guest and (c.listed or public.is_staff() or c.id = public.current_club_id());
$$;
revoke execute on function public.club_head_contacts() from public;
grant execute on function public.club_head_contacts() to anon, authenticated, service_role;
