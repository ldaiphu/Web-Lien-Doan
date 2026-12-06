-- Staff roles (rows of public.admins):
--   master: everything an admin can do + manages staff accounts and their roles.
--   admin : manages clubs / codes, tournaments, every profile and registration.
--   viewer: read-only access to every club's profiles and registrations
--           (no access codes, no changes).
-- Clubs (code sessions) and anonymous visitors are unchanged.
alter table public.admins
  add column role text not null default 'admin' check (role in ('master', 'admin', 'viewer')),
  add column updated_at timestamptz not null default now();

-- Role of the signed-in staff member, or null.
create or replace function public.staff_role()
returns text language sql stable security definer set search_path = public as $$
  select role from public.admins where user_id = auth.uid();
$$;

-- Write access to every club: master and admin.
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid() and role in ('master', 'admin'));
$$;

-- Read access to every club: any staff role.
create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

create or replace function public.is_master()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid() and role = 'master');
$$;

create or replace function public.can_read_club(p_club uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_staff() or (p_club is not null and p_club = public.current_club_id());
$$;

revoke all on function public.staff_role() from public, anon;
revoke all on function public.is_staff() from public, anon;
revoke all on function public.is_master() from public, anon;
revoke all on function public.can_read_club(uuid) from public, anon;
grant execute on function public.staff_role() to authenticated;
grant execute on function public.is_staff() to authenticated;
grant execute on function public.is_master() to authenticated;
grant execute on function public.can_read_club(uuid) to authenticated;

-- Reads go through can_read_club (viewers included); writes keep can_access_club.
alter policy athletes_read on public.athletes using (public.can_read_club(club_id));
alter policy registrations_read on public.registrations using (public.can_read_club(club_id));
alter policy athlete_files_read on storage.objects
  using (bucket_id = 'athlete-files'
         and public.can_read_club(public.try_uuid((storage.foldername(name))[1])));

-- Club list for the UI. Access codes only for master/admin; viewers get names,
-- a club session gets its own club.
create or replace function public.list_clubs()
returns table (id uuid, name text, access_code text, code_expires_at timestamptz,
               code_updated_at timestamptz, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select c.id, c.name,
         case when public.is_admin() or c.id = public.current_club_id() then c.access_code end,
         c.code_expires_at, c.code_updated_at, c.created_at
  from public.clubs c
  where public.is_staff() or c.id = public.current_club_id()
  order by c.name;
$$;
revoke all on function public.list_clubs() from public, anon;
grant execute on function public.list_clubs() to authenticated;

-- Staff list with emails (master only). Accounts are created / changed by the
-- manage-staff Edge Function, which runs with the service role.
create or replace function public.list_staff()
returns table (user_id uuid, email text, role text, created_at timestamptz, last_sign_in_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_master() then
    raise exception 'not_master' using errcode = 'P0001';
  end if;
  return query
    select a.user_id, u.email::text, a.role, a.created_at, u.last_sign_in_at
    from public.admins a join auth.users u on u.id = a.user_id
    order by case a.role when 'master' then 0 when 'admin' then 1 else 2 end, u.email;
end $$;
revoke all on function public.list_staff() from public, anon;
grant execute on function public.list_staff() to authenticated;

-- For the Edge Function only: find an existing account by email.
create or replace function public.auth_user_id_by_email(p_email text)
returns uuid language sql stable security definer set search_path = public as $$
  select id from auth.users where lower(email) = lower(btrim(p_email)) limit 1;
$$;
revoke all on function public.auth_user_id_by_email(text) from public, anon, authenticated;
grant execute on function public.auth_user_id_by_email(text) to service_role;

-- Never leave the federation without a master.
create or replace function public.keep_one_master()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.role = 'master' and (tg_op = 'DELETE' or new.role <> 'master')
     and not exists (select 1 from public.admins where role = 'master' and user_id <> old.user_id) then
    raise exception 'last_master' using errcode = 'P0001';
  end if;
  if tg_op = 'UPDATE' then
    new.updated_at := now();
    return new;
  end if;
  return old;
end $$;
revoke all on function public.keep_one_master() from public, anon, authenticated;

create trigger admins_keep_one_master before update or delete on public.admins
  for each row execute function public.keep_one_master();
