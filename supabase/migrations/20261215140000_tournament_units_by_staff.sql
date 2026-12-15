-- "Thêm đơn vị tham gia giải": whoever manages a tournament (masters, its thư ký giải, edit
-- grantees) adds a unit that sent its list straight to the organisers instead of using the site.
-- It is a guest unit of that tournament, like the ones outside units make when they sign up
-- without a code: no account, not in the club directory, and the purge job treats it the same.
-- A federation club, or a unit this tournament already has, is picked instead: the name is
-- compared without accents, case, spaces or punctuation (name_key), and the error names it.

create function public.create_tournament_unit(p_tournament uuid, p_name text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_key text := public.name_key(v_name);
  v_club record;
  v_id uuid;
begin
  if not coalesce(public.can_manage_tournament(p_tournament), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.tournaments t where t.id = p_tournament) then
    raise exception 'tournament_not_found';
  end if;
  if length(v_name) < 2 or length(v_name) > 120 or v_key = '' then
    raise exception 'unit_name_invalid';
  end if;
  select c.id, c.name, c.guest into v_club
    from public.clubs c
   where public.name_key(c.name) = v_key and (not c.guest or c.guest_tournament_id = p_tournament)
   order by c.guest
   limit 1;
  if found then
    raise exception using
      message = case when v_club.guest then 'unit_in_tournament' else 'unit_is_federation_club' end,
      detail = v_club.name;
  end if;
  insert into public.clubs (name, guest, guest_tournament_id, listed)
  values (v_name, true, p_tournament, false)
  returning id into v_id;
  return v_id;
end $$;

revoke all on function public.create_tournament_unit(uuid, text) from public, anon;
grant execute on function public.create_tournament_unit(uuid, text) to authenticated, service_role;
