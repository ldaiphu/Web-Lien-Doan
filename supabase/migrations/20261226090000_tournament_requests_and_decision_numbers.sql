-- The federation's book of decision numbers ("Số: n/QĐ-LĐKRT"), one series per year, and clubs'
-- requests to hold a tournament ("Tờ trình xin tổ chức giải") with the decision allowing it.
-- Masters and the office (cap 'exams') give numbers and decide; tổng thư ký and chủ tịch read
-- ('view_exams'); the thư ký giải reads the requests to create the tournament from one.

-- ------------------------------------------------------------------ decision numbers

create table public.decision_series (
  year integer primary key check (year between 2000 and 2100),
  next_no integer not null check (next_no between 1 and 9999999),
  updated_at timestamptz not null default now()
);

create table public.decision_numbers (
  id uuid primary key default gen_random_uuid(),
  year integer not null check (year between 2000 and 2100),
  number integer not null check (number between 1 and 9999999),
  kind text not null check (kind in ('tournament_approval', 'exam_board', 'exam_recognition', 'other')),
  ref_id uuid,
  title text not null check (char_length(btrim(title)) between 1 and 300),
  issued_at timestamptz not null default now(),
  issued_by uuid default auth.uid(),
  constraint decision_numbers_unique unique (year, number)
);
create unique index decision_numbers_one_per_ref on public.decision_numbers (kind, ref_id) where ref_id is not null;

comment on table public.decision_numbers is 'Numbers given to the federation''s decisions, one book per year; written only by RPCs.';

alter table public.decision_series enable row level security;
alter table public.decision_numbers enable row level security;

create policy decision_series_read on public.decision_series for select to authenticated
  using (coalesce(public.has_cap('exams') or public.has_cap('view_exams'), false));
create policy decision_numbers_read on public.decision_numbers for select to authenticated
  using (coalesce(public.has_cap('exams') or public.has_cap('view_exams'), false));

revoke all on public.decision_series, public.decision_numbers from anon, authenticated;
grant select on public.decision_series, public.decision_numbers to authenticated;
grant all on public.decision_series, public.decision_numbers to service_role;

-- The next free number of [p_year] for a decision; a decision already numbered ([p_kind], [p_ref])
-- keeps its number, so a reprint never takes a new one.
create function public.issue_decision_number(p_kind text, p_ref uuid, p_title text, p_year integer)
returns public.decision_numbers
language plpgsql security definer set search_path = public as $$
declare
  d public.decision_numbers;
  n integer;
begin
  if not coalesce(public.has_cap('exams'), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_year is null or p_year not between 2000 and 2100 then
    raise exception 'invalid_series';
  end if;
  if p_ref is not null then
    select * into d from public.decision_numbers x where x.kind = p_kind and x.ref_id = p_ref;
    if found then
      return d;
    end if;
  end if;
  insert into public.decision_series (year, next_no) values (p_year, 1) on conflict (year) do nothing;
  select s.next_no into n from public.decision_series s where s.year = p_year for update;
  while exists (select 1 from public.decision_numbers x where x.year = p_year and x.number = n) loop
    n := n + 1;
  end loop;
  insert into public.decision_numbers (year, number, kind, ref_id, title)
  values (p_year, n, p_kind, p_ref, btrim(p_title))
  returning * into d;
  update public.decision_series set next_no = n + 1, updated_at = now() where year = p_year;
  return d;
end $$;

-- The number the next decision of [p_year] takes, set once from the federation's own book.
create function public.set_decision_series(p_year integer, p_next integer)
returns void
language plpgsql security definer set search_path = public as $$
declare
  used integer;
begin
  if not coalesce(public.has_cap('exams'), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_year is null or p_year not between 2000 and 2100 or p_next is null or p_next not between 1 and 9999999 then
    raise exception 'invalid_series';
  end if;
  select max(x.number) into used from public.decision_numbers x where x.year = p_year;
  if used is not null and p_next <= used then
    raise exception 'series_taken' using detail = used::text;
  end if;
  insert into public.decision_series as s (year, next_no) values (p_year, p_next)
  on conflict (year) do update set next_no = excluded.next_no, updated_at = now();
end $$;

-- Changes the number of a decision already given (a typing slip, a number used on paper).
create function public.renumber_decision(p_id uuid, p_number integer)
returns public.decision_numbers
language plpgsql security definer set search_path = public as $$
declare
  d public.decision_numbers;
begin
  if not coalesce(public.has_cap('exams'), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_number is null or p_number not between 1 and 9999999 then
    raise exception 'invalid_series';
  end if;
  begin
    update public.decision_numbers set number = p_number where id = p_id returning * into d;
  exception when unique_violation then
    raise exception 'decision_number_taken' using detail = p_number::text;
  end;
  if d.id is null then
    raise exception 'decision_not_found';
  end if;
  update public.decision_series set next_no = greatest(next_no, p_number + 1), updated_at = now() where year = d.year;
  perform set_config('app.request_decision', 'on', true);
  update public.tournament_requests set decision_no = d.number where decision_id = d.id;
  perform set_config('app.request_decision', '', true);
  return d;
end $$;

revoke execute on function public.issue_decision_number(text, uuid, text, integer) from public, anon;
revoke execute on function public.set_decision_series(integer, integer) from public, anon;
revoke execute on function public.renumber_decision(uuid, integer) from public, anon;
grant execute on function public.issue_decision_number(text, uuid, text, integer) to authenticated, service_role;
grant execute on function public.set_decision_series(integer, integer) to authenticated, service_role;
grant execute on function public.renumber_decision(uuid, integer) to authenticated, service_role;

-- ------------------------------------------------------------------ tournament requests

create table public.tournament_requests (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 3 and 200),
  start_date date not null,
  days smallint not null default 1 check (days between 1 and 30),
  location text not null check (char_length(btrim(location)) between 2 and 300),
  commune text check (commune is null or char_length(commune) between 1 and 120),
  expected_athletes integer check (expected_athletes is null or expected_athletes between 1 and 5000),
  categories text check (categories is null or char_length(categories) <= 4000),
  note text check (note is null or char_length(note) <= 2000),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  reject_reason text check (reject_reason is null or char_length(reject_reason) <= 1000),
  decision_id uuid references public.decision_numbers (id) on delete set null,
  -- the decision's number, copied here so the club and the thư ký giải read it without the book
  decision_no integer,
  decision_date date,
  decided_at timestamptz,
  decided_by uuid,
  tournament_id uuid references public.tournaments (id) on delete set null,
  created_at timestamptz not null default now(),
  created_by uuid default auth.uid(),
  updated_at timestamptz not null default now()
);
create index tournament_requests_club on public.tournament_requests (club_id);

comment on table public.tournament_requests is 'A club''s request to hold a tournament; decided only by decide_tournament_request.';

-- A full account of a federation club (not a guest unit) writes its own club's requests.
create function public.can_request_tournament(p_club uuid)
returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(p_club = public.current_club_id() and public.current_club_scope() = 'full'
    and exists (select 1 from public.clubs c where c.id = p_club and not c.guest), false);
$$;
revoke execute on function public.can_request_tournament(uuid) from public, anon;
grant execute on function public.can_request_tournament(uuid) to authenticated, service_role;

-- Clubs never set the status, the decision or the tournament, and change a request only while it waits.
create function public.guard_tournament_request()
returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' then
    if old.status <> 'pending' then
      raise exception 'request_decided';
    end if;
    new.club_id := old.club_id;
    new.created_at := old.created_at;
    new.created_by := old.created_by;
  end if;
  new.status := 'pending';
  new.reject_reason := null;
  new.decision_id := null;
  new.decision_no := null;
  new.decision_date := null;
  new.decided_at := null;
  new.decided_by := null;
  new.tournament_id := null;
  new.updated_at := now();
  return new;
end $$;
revoke execute on function public.guard_tournament_request() from public, anon, authenticated;

-- The RPCs below write with app.request_decision set, which this trigger lets through.
create trigger tournament_requests_guard before insert or update on public.tournament_requests
  for each row when (coalesce(current_setting('app.request_decision', true), '') <> 'on')
  execute function public.guard_tournament_request();

create function public.notify_tournament_request()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications (cap, title, body, page)
  select 'exams', 'Tờ trình xin tổ chức giải mới', c.name || ': ' || new.name, 'admin'
  from public.clubs c where c.id = new.club_id;
  return new;
end $$;
revoke execute on function public.notify_tournament_request() from public, anon, authenticated;

create trigger tournament_requests_notify after insert on public.tournament_requests
  for each row execute function public.notify_tournament_request();

alter table public.tournament_requests enable row level security;

create policy tournament_requests_read on public.tournament_requests for select to authenticated
  using (coalesce(public.can_access_club(club_id) or public.has_cap('exams') or public.has_cap('view_exams')
    or public.has_cap('tournaments'), false));
create policy tournament_requests_insert on public.tournament_requests for insert to authenticated
  with check (public.can_request_tournament(club_id));
create policy tournament_requests_update on public.tournament_requests for update to authenticated
  using (public.can_request_tournament(club_id) and status = 'pending')
  with check (public.can_request_tournament(club_id));
create policy tournament_requests_delete on public.tournament_requests for delete to authenticated
  using (public.can_request_tournament(club_id) and status = 'pending');

revoke all on public.tournament_requests from anon, authenticated;
grant select, insert, update, delete on public.tournament_requests to authenticated;
grant all on public.tournament_requests to service_role;

-- Approves (with the next decision number of the decision's year) or refuses a waiting request,
-- and tells the club.
create function public.decide_tournament_request(p_id uuid, p_approve boolean, p_reason text, p_date date)
returns public.tournament_requests
language plpgsql security definer set search_path = public as $$
declare
  r public.tournament_requests;
  d public.decision_numbers;
  club text;
  day date := coalesce(p_date, current_date);
begin
  if not coalesce(public.has_cap('exams'), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select * into r from public.tournament_requests where id = p_id for update;
  if not found then
    raise exception 'request_not_found';
  end if;
  if r.status <> 'pending' then
    raise exception 'request_decided';
  end if;
  select c.name into club from public.clubs c where c.id = r.club_id;
  perform set_config('app.request_decision', 'on', true);
  if p_approve then
    d := public.issue_decision_number('tournament_approval', r.id,
      'Cho phép ' || coalesce(club, 'CLB') || ' tổ chức ' || r.name, extract(year from day)::integer);
    update public.tournament_requests
       set status = 'approved', decision_id = d.id, decision_no = d.number, decision_date = day, reject_reason = null,
           decided_at = now(), decided_by = auth.uid(), updated_at = now()
     where id = r.id returning * into r;
    insert into public.notifications (club_id, title, body, page)
    values (r.club_id, 'Liên đoàn đã duyệt tờ trình tổ chức giải',
      r.name || ': Quyết định số ' || d.number || '/QĐ-LĐKRT', 'tournaments');
  else
    update public.tournament_requests
       set status = 'rejected', reject_reason = nullif(btrim(coalesce(p_reason, '')), ''),
           decided_at = now(), decided_by = auth.uid(), updated_at = now()
     where id = r.id returning * into r;
    insert into public.notifications (club_id, title, body, page)
    values (r.club_id, 'Liên đoàn chưa duyệt tờ trình tổ chức giải',
      r.name || coalesce(': ' || r.reject_reason, ''), 'tournaments');
  end if;
  perform set_config('app.request_decision', '', true);
  return r;
end $$;

-- Links an approved request to the tournament created from it.
create function public.link_tournament_request(p_id uuid, p_tournament uuid)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(public.can_manage_tournament(p_tournament), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  perform set_config('app.request_decision', 'on', true);
  update public.tournament_requests set tournament_id = p_tournament, updated_at = now()
   where id = p_id and status = 'approved';
  if not found then
    raise exception 'request_not_found';
  end if;
  perform set_config('app.request_decision', '', true);
end $$;

revoke execute on function public.decide_tournament_request(uuid, boolean, text, date) from public, anon;
revoke execute on function public.link_tournament_request(uuid, uuid) from public, anon;
grant execute on function public.decide_tournament_request(uuid, boolean, text, date) to authenticated, service_role;
grant execute on function public.link_tournament_request(uuid, uuid) to authenticated, service_role;
