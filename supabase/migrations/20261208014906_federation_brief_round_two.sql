-- Federation brief, round 2 ("Cải thiện và chỉnh sửa trang web liên đoàn lần 2"):
-- president account, username sign-up with a contact email, tournament fees / signer /
-- individual and team categories, fee confirmations that make card and belt QR codes
-- valid, team results, club-founding decision for Trưởng CLB, certificate orientation,
-- home hero and tournament cover images, and files sent by clubs that only masters delete.

-- ================================================================ president (Chủ tịch liên đoàn)

-- Views and downloads everything, the admin page included, without changing anything.
-- Kept apart from duty so the existing duty list stays as it is.
alter table public.admins add column president boolean not null default false;

create or replace function public.assign_master_slot()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.role = 'master' then
    new.president := false;
    if new.master_slot is null then
      select s into new.master_slot from generate_series(1, 2) s
       where not exists (select 1 from public.admins a where a.master_slot = s and a.user_id <> new.user_id)
       order by s limit 1;
      if new.master_slot is null then
        raise exception 'max_masters' using errcode = 'P0001';
      end if;
    end if;
  else
    new.master_slot := null;
    new.duty := coalesce(new.duty, 'tong_thu_ky');
  end if;
  return new;
end $$;

create or replace function public.staff_role()
returns text language sql stable security definer set search_path = public as $$
  select case when a.role = 'master' then 'master' when a.president then 'chu_tich' else coalesce(a.duty, 'tong_thu_ky') end
  from public.admins a where a.user_id = auth.uid();
$$;

-- Master: everything. Chủ tịch: every view right and exports. Other roles: the Word file.
create or replace function public.has_cap(p_cap text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(r = 'master' or case p_cap
      when 'tournaments' then r in ('ke_toan', 'thu_ky_giai')
      when 'tournament_fees' then r in ('ke_toan', 'thu_ky_giai')
      when 'exams' then r = 'ke_toan'
      when 'exam_fees' then r = 'ke_toan'
      when 'news' then r = 'truyen_thong'
      when 'achievements' then r = 'thu_ky_giai'
      when 'export' then r in ('ke_toan', 'tong_thu_ky', 'chu_tich')
      when 'view_profiles' then r in ('bch', 'tong_thu_ky', 'ke_toan', 'thu_ky_giai', 'chu_tich')
      when 'view_tournaments' then r in ('ke_toan', 'thu_ky_giai', 'tong_thu_ky', 'chu_tich')
      when 'view_exams' then r in ('ke_toan', 'tong_thu_ky', 'chu_tich')
      when 'view_documents' then r in ('tong_thu_ky', 'chu_tich')
      when 'view_accounts' then r = 'chu_tich'
      else false
    end, false)
  from (select public.staff_role() as r) x;
$$;

create or replace function public.list_staff_accounts()
returns table (user_id uuid, email text, role text, master_slot smallint, created_at timestamptz, last_sign_in_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (public.is_master() or public.has_cap('view_accounts')) then
    raise exception 'not_master' using errcode = 'P0001';
  end if;
  return query
    select a.user_id, u.email::text,
           case when a.role = 'master' then 'master' when a.president then 'chu_tich' else coalesce(a.duty, 'tong_thu_ky') end,
           a.master_slot, a.created_at, u.last_sign_in_at
    from public.admins a join auth.users u on u.id = a.user_id
    order by a.master_slot nulls last, a.president desc,
             array_position(array['bch', 'tong_thu_ky', 'ke_toan', 'thu_ky_giai', 'truyen_thong'], a.duty),
             u.email;
end $$;

-- ================================================================ club accounts

-- Club accounts sign in with a username; the email is only for contact.
alter table public.club_members add column contact_email text
  check (contact_email is null or (length(contact_email) <= 120 and contact_email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'));

-- Club accounts with the contact email (masters manage, the president views).
create or replace function public.list_member_accounts()
returns table (user_id uuid, email text, full_name text, phone text, club_id uuid, active boolean,
               member_position text, scope text, contact_email text, created_at timestamptz, last_sign_in_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (public.is_master() or public.has_cap('view_accounts')) then
    raise exception 'not_master' using errcode = 'P0001';
  end if;
  return query
    select m.user_id, u.email::text, m.full_name, m.phone, m.club_id, m.active, m.position, m.scope, m.contact_email,
           m.created_at, u.last_sign_in_at
    from public.club_members m join auth.users u on u.id = m.user_id
    order by m.full_name;
end $$;

-- ================================================================ tournaments

-- Categories are individual or team (at most 4 or 7 people); fees per entry kind; the
-- certificate signer of this tournament (QR page only); an optional cover image.
alter table public.tournaments
  add column category_kinds jsonb not null default '{}'::jsonb check (jsonb_typeof(category_kinds) = 'object'),
  add column fee_individual_1 int check (fee_individual_1 is null or fee_individual_1 between 0 and 100000000),
  add column fee_individual_2 int check (fee_individual_2 is null or fee_individual_2 between 0 and 100000000),
  add column fee_team_4 int check (fee_team_4 is null or fee_team_4 between 0 and 100000000),
  add column fee_team_7 int check (fee_team_7 is null or fee_team_7 between 0 and 100000000),
  add column signer_name text check (signer_name is null or length(signer_name) <= 120),
  add column signer_title text check (signer_title is null or length(signer_title) <= 120),
  add column cover_path text;

-- Team entries share a team number per club and category; every person gets a card code
-- (QR on the athlete / official card).
alter table public.registrations
  add column team_no smallint check (team_no is null or team_no between 1 and 50),
  add column card_code text not null default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12));
create unique index registrations_card_code on public.registrations (card_code);
create index registrations_team on public.registrations (tournament_id, club_id, category, team_no) where team_no is not null;

create or replace function public.validate_registration()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  t public.tournaments;
  v_found boolean;
  v_kind text;
  v_max int;
begin
  -- A deleted tournament sets tournament_id to null: keep the row as it is.
  if tg_op = 'UPDATE' and new.tournament_id is null and old.tournament_id is not null then
    return new;
  end if;
  select * into t from public.tournaments where id = new.tournament_id;
  v_found := found;
  if tg_op = 'INSERT' or new.tournament_id is distinct from old.tournament_id
     or new.category is distinct from old.category or new.kind is distinct from old.kind then
    if not v_found then
      raise exception 'tournament_not_found' using errcode = 'P0001';
    end if;
    if new.kind = 'athlete' and not (new.category = any (t.categories)) then
      raise exception 'category_not_in_tournament' using errcode = 'P0001';
    end if;
  end if;
  v_kind := case when v_found then t.category_kinds ->> new.category end;
  if new.kind = 'athlete' and v_kind in ('team4', 'team7') then
    new.team_no := coalesce(new.team_no, 1);
    v_max := case v_kind when 'team4' then 4 else 7 end;
    if (select count(*) from public.registrations r
         where r.tournament_id = new.tournament_id and r.club_id = new.club_id and r.category = new.category
           and r.kind = 'athlete' and r.team_no = new.team_no and r.id <> new.id) >= v_max then
      raise exception 'team_full' using errcode = 'P0001';
    end if;
  else
    new.team_no := null;
  end if;
  if new.athlete_id is not null and not exists (
    select 1 from public.athletes a where a.id = new.athlete_id and a.club_id = new.club_id
  ) then
    raise exception 'athlete_not_in_club' using errcode = 'P0001';
  end if;
  return new;
end $$;

-- ================================================================ fee confirmations

-- Kế toán / thư ký giải confirm that a club paid a tournament's fees; kế toán confirms
-- belt-exam fees. Card QR codes and belt certificates are valid only after that.
create table public.fee_confirmations (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('tournament', 'exam')),
  event_id uuid not null,
  club_id uuid not null references public.clubs (id) on delete cascade,
  amount bigint check (amount is null or amount between 0 and 10000000000),
  note text check (note is null or length(note) <= 500),
  confirmed_by uuid default auth.uid() references auth.users (id) on delete set null,
  confirmed_at timestamptz not null default now(),
  unique (kind, event_id, club_id)
);
alter table public.fee_confirmations enable row level security;
create index fee_confirmations_club on public.fee_confirmations (club_id);

create or replace function public.can_confirm_fee(p_kind text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.has_cap(case p_kind when 'tournament' then 'tournament_fees' else 'exam_fees' end);
$$;

create policy fee_confirmations_read on public.fee_confirmations for select to authenticated using (
  public.has_cap(case kind when 'tournament' then 'view_tournaments' else 'view_exams' end)
  or public.can_confirm_fee(kind)
  or club_id = public.current_club_id());
create policy fee_confirmations_insert on public.fee_confirmations for insert to authenticated
  with check (public.can_confirm_fee(kind));
create policy fee_confirmations_update on public.fee_confirmations for update to authenticated
  using (public.can_confirm_fee(kind)) with check (public.can_confirm_fee(kind));
create policy fee_confirmations_delete on public.fee_confirmations for delete to authenticated
  using (public.can_confirm_fee(kind));
grant select, insert, update, delete on public.fee_confirmations to authenticated;

create or replace function public.stamp_fee_confirmation()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.confirmed_by := auth.uid();
  new.confirmed_at := now();
  return new;
end $$;
create trigger fee_confirmations_stamp before insert or update on public.fee_confirmations
  for each row execute function public.stamp_fee_confirmation();

create or replace function public.notify_fee_confirmation()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.notify(null, new.club_id,
    case new.kind when 'tournament' then 'Liên đoàn đã xác nhận lệ phí thi đấu' else 'Liên đoàn đã xác nhận lệ phí thi thăng đai' end,
    coalesce((select name from public.tournaments where id = new.event_id),
             (select name from public.belt_exams where id = new.event_id), ''),
    case new.kind when 'tournament' then 'tournaments' else 'exams' end);
  return new;
end $$;
create trigger fee_confirmations_notify after insert on public.fee_confirmations
  for each row execute function public.notify_fee_confirmation();

-- ================================================================ card QR (public)

-- Page behind the QR on an athlete / official card: valid once the club's fees are confirmed.
create or replace function public.verify_card(p_code text)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  r public.registrations;
  t public.tournaments;
begin
  select * into r from public.registrations where card_code = upper(btrim(coalesce(p_code, '')));
  if not found then
    return null;
  end if;
  select * into t from public.tournaments where id = r.tournament_id;
  return json_build_object(
    'code', r.card_code,
    'full_name', r.full_name,
    'birth_year', r.birth_year,
    'gender', r.gender,
    'club_name', (select c.name from public.clubs c where c.id = r.club_id),
    'portrait_path', coalesce(r.portrait_path, (select a.portrait_path from public.athletes a where a.id = r.athlete_id)),
    'official', r.kind = 'coach',
    'categories', (select json_agg(x.category order by x.created_at) from public.registrations x
                    where x.tournament_id = r.tournament_id and x.club_id = r.club_id and x.kind = r.kind
                      and lower(btrim(x.full_name)) = lower(btrim(r.full_name)) and x.birth_year = r.birth_year),
    'tournament_name', t.name,
    'start_date', t.start_date,
    'days', t.days,
    'location', t.location,
    'fee_confirmed', exists (select 1 from public.fee_confirmations f
                              where f.kind = 'tournament' and f.event_id = r.tournament_id and f.club_id = r.club_id));
end $$;

-- Card and podium portraits may be signed by anyone who has the (random) path.
create or replace function public.is_public_portrait(p_name text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.athletes where portrait_path = p_name)
      or exists (select 1 from public.certificates where portrait_path = p_name)
      or exists (select 1 from public.tournament_results where portrait_path = p_name)
      or exists (select 1 from public.registrations where portrait_path = p_name);
$$;

-- ================================================================ certificates

-- Team members get their own certificate (source = their registration, result_id = the team's row).
alter table public.certificates add column result_id uuid;
create index certificates_result on public.certificates (result_id) where result_id is not null;
alter table public.achievements add column team_result_id uuid references public.tournament_results (id) on delete cascade;
create unique index achievements_team_member on public.achievements (team_result_id, athlete_id) where team_result_id is not null;

-- QR page: belt certificates wait for the exam fee confirmation (fee_pending).
create or replace function public.check_certificate(p_code text)
returns table (code text, kind text, full_name text, gender text, birth_year int, club_name text,
               portrait_path text, event_name text, event_date date, detail text, issuer text,
               issued_on date, signer_name text, signer_title text, revoked boolean, fee_pending boolean)
language sql stable security definer set search_path = public as $$
  select c.code, c.kind, c.full_name, c.gender, c.birth_year, c.club_name, c.portrait_path, c.event_name,
         c.event_date, c.detail, c.issuer, c.issued_on,
         coalesce(c.signer_name, f.signer_name), coalesce(c.signer_title, f.signer_title), c.revoked,
         c.kind = 'belt' and not exists (
           select 1 from public.belt_exam_entries e
             join public.fee_confirmations p on p.kind = 'exam' and p.event_id = e.exam_id and p.club_id = e.club_id
            where e.id = c.source_id)
  from public.certificates c
  left join public.federation_info f on f.id = 1
  where c.code = upper(btrim(p_code));
$$;

-- A team result shows the club ("Đồng đội CLB …"), not one member.
create or replace function public.fill_tournament_result()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  r public.registrations;
begin
  if new.registration_id is not null then
    select * into r from public.registrations where id = new.registration_id;
    if found then
      new.club_id := r.club_id;
      new.gender := r.gender;
      if r.team_no is not null then
        new.full_name := left('Đồng đội ' || coalesce((select c.name from public.clubs c where c.id = r.club_id), '')
                              || case when r.team_no > 1 then ' (đội ' || r.team_no || ')' else '' end, 120);
        new.athlete_id := null;
        new.portrait_path := null;
        new.birth_year := null;
      else
        new.full_name := r.full_name;
        new.athlete_id := r.athlete_id;
        new.portrait_path := coalesce(r.portrait_path, (select a.portrait_path from public.athletes a where a.id = r.athlete_id));
        new.birth_year := r.birth_year;
      end if;
    end if;
  end if;
  if new.club_id is not null then
    select c.name into new.club_name from public.clubs c where c.id = new.club_id;
  end if;
  new.updated_at := now();
  return new;
end $$;

-- Writes medals into member profiles and issues certificates (every member of a team),
-- signed by the tournament's signer, else the federation's.
create or replace function public.publish_tournament_results(p_tournament uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  t public.tournaments;
  f public.federation_info;
  r public.tournament_results;
  v_lead public.registrations;
  m public.registrations;
  v_medal text;
  v_label text;
  v_signer text;
  v_title text;
  v_members uuid[];
  n int := 0;
begin
  if not public.has_cap('tournaments') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select * into t from public.tournaments where id = p_tournament;
  if not found then
    raise exception 'tournament_not_found' using errcode = 'P0001';
  end if;
  select * into f from public.federation_info where id = 1;
  v_signer := coalesce(nullif(btrim(t.signer_name), ''), f.signer_name);
  v_title := coalesce(nullif(btrim(t.signer_title), ''), f.signer_title);

  for r in select * from public.tournament_results where tournament_id = p_tournament loop
    v_medal := case r.place when 1 then 'gold' when 2 then 'silver' else 'bronze' end;
    v_label := case r.place when 1 then 'Huy chương Vàng' when 2 then 'Huy chương Bạc' else 'Huy chương Đồng' end;
    v_lead := null;
    if r.registration_id is not null then
      select * into v_lead from public.registrations where id = r.registration_id;
    end if;

    if v_lead.team_no is not null then
      v_members := array(select x.id from public.registrations x
                          where x.tournament_id = p_tournament and x.club_id = v_lead.club_id and x.kind = 'athlete'
                            and x.category = v_lead.category and x.team_no = v_lead.team_no);
      delete from public.achievements a where a.team_result_id = r.id
        and a.athlete_id not in (select x.athlete_id from public.registrations x where x.id = any (v_members) and x.athlete_id is not null);
      update public.certificates c set revoked = true
       where c.kind = 'tournament' and c.result_id = r.id and not (c.source_id = any (v_members));
      for m in select * from public.registrations x where x.id = any (v_members) loop
        if m.athlete_id is not null then
          insert into public.achievements (athlete_id, club_id, tournament_id, event_name, category, medal, achieved_on, verified, team_result_id)
          values (m.athlete_id, m.club_id, p_tournament, t.name, r.category, v_medal, t.start_date, true, r.id)
          on conflict (team_result_id, athlete_id) where team_result_id is not null do update
            set event_name = excluded.event_name, category = excluded.category, medal = excluded.medal,
                achieved_on = excluded.achieved_on, verified = true;
        end if;
        insert into public.certificates (kind, source_id, result_id, athlete_id, club_id, full_name, gender, birth_year, club_name,
                                         portrait_path, event_name, event_date, detail, signer_name, signer_title)
        values ('tournament', m.id, r.id, m.athlete_id, m.club_id, m.full_name, m.gender, m.birth_year, r.club_name,
                coalesce(m.portrait_path, (select a.portrait_path from public.athletes a where a.id = m.athlete_id)),
                t.name, t.start_date, v_label || ' – ' || r.category || ' (đồng đội)', v_signer, v_title)
        on conflict (kind, source_id) do update
          set result_id = excluded.result_id, athlete_id = excluded.athlete_id, club_id = excluded.club_id,
              full_name = excluded.full_name, gender = excluded.gender, birth_year = excluded.birth_year,
              club_name = excluded.club_name, portrait_path = excluded.portrait_path, event_name = excluded.event_name,
              event_date = excluded.event_date, detail = excluded.detail, signer_name = excluded.signer_name,
              signer_title = excluded.signer_title, revoked = false;
        n := n + 1;
      end loop;
      continue;
    end if;

    if r.athlete_id is not null then
      insert into public.achievements (athlete_id, club_id, tournament_id, event_name, category, medal, achieved_on, verified, result_id)
      values (r.athlete_id, r.club_id, p_tournament, t.name, r.category, v_medal, t.start_date, true, r.id)
      on conflict (result_id) where result_id is not null do update
        set athlete_id = excluded.athlete_id, event_name = excluded.event_name, category = excluded.category,
            medal = excluded.medal, achieved_on = excluded.achieved_on, verified = true;
    end if;
    insert into public.certificates (kind, source_id, result_id, athlete_id, club_id, full_name, gender, birth_year, club_name,
                                     portrait_path, event_name, event_date, detail, signer_name, signer_title)
    values ('tournament', r.id, r.id, r.athlete_id, r.club_id, r.full_name, r.gender, r.birth_year, r.club_name,
            r.portrait_path, t.name, t.start_date, v_label || ' – ' || r.category, v_signer, v_title)
    on conflict (kind, source_id) do update
      set result_id = excluded.result_id, athlete_id = excluded.athlete_id, club_id = excluded.club_id,
          full_name = excluded.full_name, gender = excluded.gender, birth_year = excluded.birth_year,
          club_name = excluded.club_name, portrait_path = excluded.portrait_path, event_name = excluded.event_name,
          event_date = excluded.event_date, detail = excluded.detail, signer_name = excluded.signer_name,
          signer_title = excluded.signer_title, revoked = false;
    n := n + 1;
  end loop;

  update public.tournaments set results_published_at = now() where id = p_tournament;
  insert into public.notifications (club_id, title, body, page)
  select distinct r2.club_id, 'Kết quả giải đã cập nhật vào hồ sơ thành viên', t.name, 'tournaments'
  from public.tournament_results r2 where r2.tournament_id = p_tournament and r2.club_id is not null;
  return n;
end $$;

-- A deleted result revokes its certificates (team members included).
create or replace function public.drop_certificate()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'tournament_results' then
    update public.certificates set revoked = true
     where kind = 'tournament' and (source_id = old.id or result_id = old.id);
  else
    update public.certificates set revoked = true where kind = 'belt' and source_id = old.id;
  end if;
  return old;
end $$;

-- ================================================================ members

-- Trưởng CLB profiles carry the federation's club-founding decision (A4 portrait scan);
-- each certificate image is shown in a portrait or landscape A4 frame.
alter table public.athletes
  add column club_decision_path text,
  add column certificate_portrait boolean[] not null default '{}' check (cardinality(certificate_portrait) <= 3);

-- ================================================================ images

alter table public.federation_info add column hero_path text;

-- ================================================================ documents

-- Files sent by clubs: only masters (and the sender) delete them; other staff delete
-- only what the federation sent.
alter policy documents_delete on public.documents using (
  public.is_master()
  or (direction = 'to_club' and public.can_staff_document(case when is_exam_result then 'exam_result' else kind end, true))
  or (direction = 'to_federation' and uploaded_by = auth.uid()));

-- ================================================================ privileges

revoke execute on function public.list_member_accounts() from public, anon;
revoke execute on function public.can_confirm_fee(text) from public, anon;
grant execute on function public.list_member_accounts() to authenticated;
grant execute on function public.can_confirm_fee(text) to authenticated;
grant execute on function public.verify_card(text) to anon, authenticated;
grant execute on function public.check_certificate(text) to anon, authenticated;
