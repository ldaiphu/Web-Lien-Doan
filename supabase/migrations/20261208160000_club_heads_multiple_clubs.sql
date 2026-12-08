-- A Trưởng CLB account may head several clubs, working on one club at a time.
--
-- club_members keeps one row per account; its club_id is the club the account works on now,
-- so current_club_id() and every policy built on it are unchanged.
-- club_head_links lists every club a Trưởng CLB account heads, each with a photo of the
-- federation's founding decision (quyết định thành lập CLB):
--   - the club of the sign-up code (or the club a master assigns) is approved at once;
--   - further clubs are typed in by name and wait for a master or the accountant (kế toán),
--     who links each one to an existing club or creates the club.
-- The account switches between its approved clubs with switch_head_club().

create table public.club_head_links (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users on delete cascade,
  -- Null while a typed-in club waits for review.
  club_id uuid references public.clubs on delete cascade,
  -- Name typed by the Trưởng CLB (the club's name once linked).
  club_name text not null check (length(btrim(club_name)) between 2 and 120),
  -- athlete-files bucket, folder heads/<user_id>/.
  decision_path text check (decision_path is null or length(decision_path) <= 300),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  review_note text check (review_note is null or length(review_note) <= 500),
  reviewed_by uuid references auth.users on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint club_head_links_approved_club check (status <> 'approved' or club_id is not null)
);
create unique index club_head_links_user_club on public.club_head_links (user_id, club_id) where club_id is not null;
-- One Trưởng CLB per club.
create unique index club_head_links_one_head on public.club_head_links (club_id) where status = 'approved';
create unique index club_head_links_one_request on public.club_head_links (user_id, lower(btrim(club_name)))
  where status = 'pending';
create index club_head_links_club on public.club_head_links (club_id);

-- Rows change only through the functions below; reviewers and the account itself read them.
alter table public.club_head_links enable row level security;
grant select on public.club_head_links to authenticated;

-- ================================================================ rights

-- Master: everything. Chủ tịch: every view right and exports. Tổng thư ký also keeps the
-- legal documents. A secretary bound to one tournament only works on that tournament.
-- New: club_heads (review the clubs of Trưởng CLB accounts) for the accountant.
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

-- The signed-in account is an active Trưởng CLB (full club access).
create or replace function public.is_club_head()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.club_members m
     where m.user_id = auth.uid() and m.active and m.scope = 'full' and m.position = 'truong_clb');
$$;

create policy club_head_links_read on public.club_head_links for select to authenticated
  using (user_id = auth.uid() or public.has_cap('club_heads') or public.has_cap('view_accounts'));

-- Decision photos: athlete-files/heads/<user_id>/<file>. The Trưởng CLB uploads into their own
-- folder; reviewers read them (staff who see profiles already read files outside club folders).
create policy athlete_files_head_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'athlete-files' and (storage.foldername(name))[1] = 'heads'
              and (storage.foldername(name))[2] = auth.uid()::text and public.is_club_head());
create policy athlete_files_head_read on storage.objects for select to authenticated
  using (bucket_id = 'athlete-files' and (storage.foldername(name))[1] = 'heads'
         and ((storage.foldername(name))[2] = auth.uid()::text
              or public.has_cap('club_heads') or public.has_cap('view_accounts')));
create policy athlete_files_head_delete on storage.objects for delete to authenticated
  using (bucket_id = 'athlete-files' and (storage.foldername(name))[1] = 'heads'
         and ((storage.foldername(name))[2] = auth.uid()::text or public.is_master()));

-- ================================================================ keep links in step

-- Every Trưởng CLB account has an approved link to the club it works on. A master moving the
-- account to another club drops the old link; switch_head_club() keeps it (app.head_switch).
-- Accounts that stop being Trưởng CLB lose their links.
create or replace function public.sync_club_head_links()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    delete from public.club_head_links where user_id = old.user_id;
    return old;
  end if;
  if new.scope <> 'full' or new.position is distinct from 'truong_clb' then
    delete from public.club_head_links where user_id = new.user_id;
    return new;
  end if;
  if tg_op = 'UPDATE' and old.club_id is distinct from new.club_id
     and coalesce(current_setting('app.head_switch', true), '') <> 'on' then
    delete from public.club_head_links where user_id = new.user_id and club_id = old.club_id;
  end if;
  insert into public.club_head_links (user_id, club_id, club_name, status, reviewed_at)
  select new.user_id, c.id, c.name, 'approved', now() from public.clubs c where c.id = new.club_id
  on conflict (user_id, club_id) where club_id is not null
    do update set status = 'approved', review_note = null;
  return new;
end $$;
create trigger club_members_head_links after insert or update of club_id, position, scope or delete
  on public.club_members for each row execute function public.sync_club_head_links();

-- Deleting the club a Trưởng CLB works on moves the account to another of its approved clubs
-- (without one, the account goes with the club as before).
create or replace function public.move_heads_off_club()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_next uuid;
begin
  for r in select m.user_id from public.club_members m
            where m.club_id = old.id and m.scope = 'full' and m.position = 'truong_clb' loop
    select l.club_id into v_next from public.club_head_links l
     where l.user_id = r.user_id and l.status = 'approved' and l.club_id <> old.id
     order by l.created_at limit 1;
    if v_next is not null then
      perform set_config('app.head_switch', 'on', true);
      update public.club_members set club_id = v_next where user_id = r.user_id;
      perform set_config('app.head_switch', '', true);
    end if;
  end loop;
  return old;
end $$;
create trigger clubs_move_heads before delete on public.clubs
  for each row execute function public.move_heads_off_club();

-- Existing Trưởng CLB accounts: their club is approved.
insert into public.club_head_links (user_id, club_id, club_name, status, reviewed_at)
select m.user_id, m.club_id, c.name, 'approved', now()
  from public.club_members m join public.clubs c on c.id = m.club_id
 where m.scope = 'full' and m.position = 'truong_clb'
on conflict do nothing;

-- ================================================================ notifications

create or replace function public.notify_head_link()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_name text;
  v_club uuid;
begin
  select m.full_name, m.club_id into v_name, v_club from public.club_members m where m.user_id = new.user_id;
  if tg_op = 'INSERT' and new.status = 'pending' then
    perform public.notify('club_heads', null, 'Trưởng CLB đề nghị xác thực thêm câu lạc bộ',
                          coalesce(v_name, 'Trưởng CLB') || ' · ' || new.club_name, 'admin');
  elsif tg_op = 'UPDATE' and old.status = 'pending' and new.status <> 'pending' and v_club is not null then
    if new.status = 'approved' then
      perform public.notify(null, v_club, 'Đã xác thực câu lạc bộ ' || new.club_name,
        'Trưởng CLB ' || coalesce(v_name, '') || ' chuyển sang câu lạc bộ này ở mục "Câu lạc bộ của tôi".', 'athletes');
    else
      perform public.notify(null, v_club, 'Câu lạc bộ ' || new.club_name || ' chưa được xác thực',
                            coalesce(new.review_note, 'Liên hệ liên đoàn để biết thêm chi tiết.'), 'athletes');
    end if;
  end if;
  return new;
end $$;
create trigger club_head_links_notify after insert or update of status on public.club_head_links
  for each row execute function public.notify_head_link();

-- ================================================================ Trưởng CLB

-- Clubs of the signed-in Trưởng CLB; is_current marks the club it works on now.
create or replace function public.my_head_clubs()
returns table (id uuid, club_id uuid, club_name text, decision_path text, status text, review_note text,
               is_current boolean, reviewed_at timestamptz, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select l.id, l.club_id, coalesce(c.name, l.club_name), l.decision_path, l.status, l.review_note,
         coalesce(l.club_id = m.club_id, false), l.reviewed_at, l.created_at
    from public.club_head_links l
    left join public.clubs c on c.id = l.club_id
    left join public.club_members m on m.user_id = l.user_id
   where l.user_id = auth.uid()
   order by coalesce(l.club_id = m.club_id, false) desc, l.created_at;
$$;

create or replace function public.head_file_ok(p_path text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_path is not null and p_path like 'heads/' || auth.uid()::text || '/%'
     and position('..' in p_path) = 0 and length(p_path) <= 300;
$$;

-- Asks the federation to add a club typed in by name, with its decision photo.
create or replace function public.request_head_club(p_name text, p_decision_path text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_name text := regexp_replace(btrim(coalesce(p_name, '')), '\s+', ' ', 'g');
  v_id uuid;
begin
  if not public.is_club_head() then
    raise exception 'not_club_head' using errcode = 'P0001';
  end if;
  if length(v_name) not between 2 and 120 then
    raise exception 'invalid_club_name' using errcode = 'P0001';
  end if;
  if not public.head_file_ok(p_decision_path) then
    raise exception 'invalid_decision_file' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.club_head_links l left join public.clubs c on c.id = l.club_id
              where l.user_id = auth.uid() and l.status = 'approved'
                and lower(coalesce(c.name, l.club_name)) = lower(v_name)) then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.club_head_links l
              where l.user_id = auth.uid() and l.status = 'pending' and lower(btrim(l.club_name)) = lower(v_name)) then
    raise exception 'already_requested' using errcode = 'P0001';
  end if;
  if (select count(*) from public.club_head_links l where l.user_id = auth.uid() and l.status = 'pending') >= 10 then
    raise exception 'too_many_requests' using errcode = 'P0001';
  end if;
  insert into public.club_head_links (user_id, club_name, decision_path, status)
  values (auth.uid(), v_name, p_decision_path, 'pending')
  returning id into v_id;
  return v_id;
end $$;

-- New decision photo for one of the account's clubs; returns the replaced file (to delete it).
create or replace function public.set_head_club_decision(p_link uuid, p_decision_path text)
returns text language plpgsql security definer set search_path = public as $$
declare
  v_old text;
begin
  if not public.is_club_head() then
    raise exception 'not_club_head' using errcode = 'P0001';
  end if;
  if not public.head_file_ok(p_decision_path) then
    raise exception 'invalid_decision_file' using errcode = 'P0001';
  end if;
  select l.decision_path into v_old from public.club_head_links l where l.id = p_link and l.user_id = auth.uid() for update;
  if not found then
    raise exception 'head_link_not_found' using errcode = 'P0001';
  end if;
  update public.club_head_links set decision_path = p_decision_path where id = p_link;
  return v_old;
end $$;

-- Drops a club from the account (not the one it works on); returns its decision photo.
create or replace function public.remove_head_club(p_link uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  l public.club_head_links;
begin
  select * into l from public.club_head_links x where x.id = p_link and x.user_id = auth.uid();
  if not found then
    raise exception 'head_link_not_found' using errcode = 'P0001';
  end if;
  if l.club_id is not null and l.club_id = (select m.club_id from public.club_members m where m.user_id = auth.uid()) then
    raise exception 'head_current_club' using errcode = 'P0001';
  end if;
  delete from public.club_head_links where id = p_link;
  return l.decision_path;
end $$;

-- Works on another approved club from now on.
create or replace function public.switch_head_club(p_club uuid)
returns json language plpgsql security definer set search_path = public as $$
declare
  v_name text;
begin
  if not public.is_club_head() then
    raise exception 'not_club_head' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.club_head_links l
                  where l.user_id = auth.uid() and l.club_id = p_club and l.status = 'approved') then
    raise exception 'head_club_not_approved' using errcode = 'P0001';
  end if;
  perform set_config('app.head_switch', 'on', true);
  update public.club_members set club_id = p_club where user_id = auth.uid();
  perform set_config('app.head_switch', '', true);
  select c.name into v_name from public.clubs c where c.id = p_club;
  return json_build_object('club_id', p_club, 'club_name', v_name);
end $$;

-- ================================================================ review (master, kế toán)

-- Every link with its account, for reviewers (and the president, read-only).
create or replace function public.list_head_clubs()
returns table (id uuid, user_id uuid, email text, full_name text, phone text, current_club_id uuid,
               club_id uuid, club_name text, decision_path text, status text, review_note text,
               reviewed_at timestamptz, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (public.has_cap('club_heads') or public.has_cap('view_accounts')) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  return query
    select l.id, l.user_id, u.email::text, m.full_name, m.phone, m.club_id, l.club_id,
           coalesce(c.name, l.club_name), l.decision_path, l.status, l.review_note, l.reviewed_at, l.created_at
      from public.club_head_links l
      join public.club_members m on m.user_id = l.user_id
      join auth.users u on u.id = l.user_id
      left join public.clubs c on c.id = l.club_id
     order by m.full_name, l.created_at;
end $$;

-- Approves a typed-in club, linking it to p_club or creating a club named p_name (default:
-- the typed name), or rejects it with p_note. Returns the club when approved.
create or replace function public.review_head_club(p_link uuid, p_approve boolean, p_club uuid default null,
                                                   p_name text default null, p_note text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  l public.club_head_links;
  v_club uuid := p_club;
  v_name text;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if not public.has_cap('club_heads') then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  select * into l from public.club_head_links x where x.id = p_link for update;
  if not found then
    raise exception 'head_link_not_found' using errcode = 'P0001';
  end if;
  if l.status <> 'pending' then
    raise exception 'already_reviewed' using errcode = 'P0001';
  end if;
  if not p_approve then
    update public.club_head_links
       set status = 'rejected', review_note = left(v_note, 500), reviewed_by = auth.uid(), reviewed_at = now()
     where id = p_link;
    return null;
  end if;

  if v_club is null then
    v_name := regexp_replace(btrim(coalesce(nullif(btrim(p_name), ''), l.club_name)), '\s+', ' ', 'g');
    if length(v_name) not between 2 and 120 then
      raise exception 'invalid_club_name' using errcode = 'P0001';
    end if;
    -- clubs_name_ci rejects a name that is already taken: link that club instead.
    insert into public.clubs (name) values (v_name) returning id into v_club;
  else
    select c.name into v_name from public.clubs c where c.id = v_club and not c.guest;
    if not found then
      raise exception 'club_not_found' using errcode = 'P0001';
    end if;
  end if;

  if exists (select 1 from public.club_head_links x where x.user_id = l.user_id and x.club_id = v_club) then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.club_head_links x where x.club_id = v_club and x.status = 'approved')
     or exists (select 1 from public.club_members m
                 where m.club_id = v_club and m.active and m.scope = 'full' and m.position = 'truong_clb'
                   and m.user_id <> l.user_id) then
    raise exception 'club_has_head' using errcode = 'P0001';
  end if;

  update public.club_head_links
     set club_id = v_club, club_name = v_name, status = 'approved', review_note = left(v_note, 500),
         reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_link;
  return v_club;
end $$;

-- ================================================================ grants

revoke all on function public.is_club_head() from public, anon;
revoke all on function public.my_head_clubs() from public, anon;
revoke all on function public.head_file_ok(text) from public, anon;
revoke all on function public.request_head_club(text, text) from public, anon;
revoke all on function public.set_head_club_decision(uuid, text) from public, anon;
revoke all on function public.remove_head_club(uuid) from public, anon;
revoke all on function public.switch_head_club(uuid) from public, anon;
revoke all on function public.list_head_clubs() from public, anon;
revoke all on function public.review_head_club(uuid, boolean, uuid, text, text) from public, anon;
revoke all on function public.sync_club_head_links() from public, anon, authenticated;
revoke all on function public.move_heads_off_club() from public, anon, authenticated;
revoke all on function public.notify_head_link() from public, anon, authenticated;

grant execute on function public.is_club_head() to authenticated;
grant execute on function public.my_head_clubs() to authenticated;
grant execute on function public.head_file_ok(text) to authenticated;
grant execute on function public.request_head_club(text, text) to authenticated;
grant execute on function public.set_head_club_decision(uuid, text) to authenticated;
grant execute on function public.remove_head_club(uuid) to authenticated;
grant execute on function public.switch_head_club(uuid) to authenticated;
grant execute on function public.list_head_clubs() to authenticated;
grant execute on function public.review_head_club(uuid, boolean, uuid, text, text) to authenticated;
