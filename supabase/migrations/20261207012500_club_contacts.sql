-- Contact page: public directory of clubs (training address, phone, person in
-- charge, schedule) and the federation office. Access codes never leave
-- list_clubs(); the directory exposes contact fields only.

alter table public.clubs
  add column area text check (area is null or length(area) <= 80),
  add column address text check (address is null or length(address) <= 300),
  add column phone text check (phone is null or length(phone) <= 60),
  add column email text check (email is null or length(email) <= 120),
  add column contact_person text check (contact_person is null or length(contact_person) <= 120),
  add column schedule text check (schedule is null or length(schedule) <= 300),
  add column map_url text check (map_url is null or (map_url ~* '^https?://' and length(map_url) <= 500)),
  add column facebook_url text check (facebook_url is null or (facebook_url ~* '^https?://' and length(facebook_url) <= 300)),
  add column listed boolean not null default true,
  add column contact_updated_at timestamptz;

-- Directory for everyone (anonymous visitors included). Hidden clubs are still
-- returned to staff and to the club's own session so they can be edited.
create or replace function public.club_directory()
returns table (id uuid, name text, area text, address text, phone text, email text,
               contact_person text, schedule text, map_url text, facebook_url text,
               listed boolean, athletes int, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select c.id, c.name, c.area, c.address, c.phone, c.email, c.contact_person, c.schedule,
         c.map_url, c.facebook_url, c.listed,
         (select count(*)::int from public.athletes a where a.club_id = c.id),
         c.contact_updated_at
  from public.clubs c
  where c.listed or public.is_staff() or c.id = public.current_club_id()
  order by c.name;
$$;
revoke all on function public.club_directory() from public;
grant execute on function public.club_directory() to anon, authenticated;

-- Contact fields of one club: master/admin for any club, a club session (coach)
-- for its own club. Only master/admin may hide or show a club.
create or replace function public.update_club_contact(
  p_club uuid,
  p_area text,
  p_address text,
  p_phone text,
  p_email text,
  p_contact_person text,
  p_schedule text,
  p_map_url text,
  p_facebook_url text,
  p_listed boolean default null
)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_admin boolean := public.is_admin();
begin
  if not v_admin and (p_club is null or p_club is distinct from public.current_club_id()) then
    raise exception 'not_allowed_contact' using errcode = '42501';
  end if;
  update public.clubs set
    area = nullif(btrim(p_area), ''),
    address = nullif(btrim(p_address), ''),
    phone = nullif(btrim(p_phone), ''),
    email = nullif(btrim(p_email), ''),
    contact_person = nullif(btrim(p_contact_person), ''),
    schedule = nullif(btrim(p_schedule), ''),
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
revoke all on function public.update_club_contact(uuid, text, text, text, text, text, text, text, text, boolean) from public, anon;
grant execute on function public.update_club_contact(uuid, text, text, text, text, text, text, text, text, boolean) to authenticated;

-- Federation office: a single row, readable by everyone, edited by master/admin.
create table public.federation_info (
  id smallint primary key default 1 check (id = 1),
  office_name text check (office_name is null or length(office_name) <= 160),
  address text check (address is null or length(address) <= 300),
  phone text check (phone is null or length(phone) <= 60),
  email text check (email is null or length(email) <= 120),
  working_hours text check (working_hours is null or length(working_hours) <= 200),
  map_url text check (map_url is null or (map_url ~* '^https?://' and length(map_url) <= 500)),
  facebook_url text check (facebook_url is null or (facebook_url ~* '^https?://' and length(facebook_url) <= 300)),
  website_url text check (website_url is null or (website_url ~* '^https?://' and length(website_url) <= 300)),
  updated_at timestamptz not null default now()
);
insert into public.federation_info (id) values (1);

alter table public.federation_info enable row level security;
create policy federation_info_read on public.federation_info
  for select to anon, authenticated using (true);
create policy federation_info_admin_update on public.federation_info
  for update to authenticated using (public.is_admin()) with check (public.is_admin());

grant select on public.federation_info to anon, authenticated;
grant update on public.federation_info to authenticated;
grant all on public.federation_info to service_role;
