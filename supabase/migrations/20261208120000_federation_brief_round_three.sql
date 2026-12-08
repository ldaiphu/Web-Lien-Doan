-- Federation brief, round 3 ("điều chỉnh"): federation logo and board background chosen by
-- masters, a business Zalo number, board titles of the control committee with a professional
-- qualification (and its files) shown only to Trưởng CLB and above, legal documents kept by
-- masters and the general secretary, registration opening time, certificate issuer, late fee
-- (with a notice to masters), adjustable card layout, tournament accounts without a code,
-- tournament secretaries bound to one tournament, and accounts removed 7 days after the end.

-- ================================================================ federation look

alter table public.federation_info
  add column logo_path text,
  add column board_bg_path text,
  add column zalo_business text check (zalo_business is null or length(zalo_business) <= 60);

-- ================================================================ executive board

alter table public.board_members
  add column qualification text check (qualification is null or length(qualification) <= 500),
  add column qualification_paths text[] not null default '{}' check (cardinality(qualification_paths) <= 5);

-- Phone numbers and qualifications of the board: staff and Trưởng CLB accounts only.
create or replace function public.can_see_board_details()
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_staff() or exists (
    select 1 from public.club_members m
     where m.user_id = auth.uid() and m.active and m.scope = 'full' and m.position = 'truong_clb');
$$;

drop function public.board_list();
create function public.board_list()
returns table (id uuid, full_name text, title text, workplace text, phone text, photo_path text, sort_order int,
               qualification text, qualification_paths text[])
language sql stable security definer set search_path = public as $$
  select b.id, b.full_name, b.title, b.workplace,
         case when public.can_see_board_details() then b.phone end,
         b.photo_path, b.sort_order,
         case when public.can_see_board_details() then b.qualification end,
         case when public.can_see_board_details() then b.qualification_paths else '{}'::text[] end
  from public.board_members b
  order by b.sort_order, b.full_name;
$$;

-- Qualification files live in the private documents bucket, folder "board" (masters upload).
create policy documents_board_read on storage.objects for select to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'board' and public.can_see_board_details());

-- ================================================================ roles

alter table public.admins
  add column zalo text check (zalo is null or length(zalo) <= 30),
  add column tournament_id uuid references public.tournaments (id) on delete cascade;
create index admins_tournament on public.admins (tournament_id) where tournament_id is not null;

-- Only a tournament secretary (thư ký giải) can be bound to one tournament.
create or replace function public.assign_master_slot()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.role = 'master' then
    new.president := false;
    new.tournament_id := null;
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
    if new.president or new.duty <> 'thu_ky_giai' then
      new.tournament_id := null;
    end if;
  end if;
  return new;
end $$;

-- The tournament a staff account is bound to (null: every tournament).
create or replace function public.staff_tournament()
returns uuid language sql stable security definer set search_path = public as $$
  select a.tournament_id from public.admins a where a.user_id = auth.uid();
$$;

-- Master: everything. Chủ tịch: every view right and exports. Tổng thư ký also keeps the
-- legal documents. A secretary bound to one tournament only works on that tournament.
create or replace function public.has_cap(p_cap text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(r = 'master' or case
      when scoped then p_cap in ('tournaments', 'tournament_fees', 'view_tournaments') and r = 'thu_ky_giai'
      else case p_cap
        when 'tournaments' then r in ('ke_toan', 'thu_ky_giai')
        when 'tournament_fees' then r in ('ke_toan', 'thu_ky_giai')
        when 'exams' then r = 'ke_toan'
        when 'exam_fees' then r = 'ke_toan'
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

create or replace function public.can_manage_tournament(p_tournament uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.has_cap('tournaments')
     and (public.staff_tournament() is null or public.staff_tournament() = p_tournament);
$$;

create or replace function public.can_view_tournament(p_tournament uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.has_cap('view_tournaments')
     and (public.staff_tournament() is null or public.staff_tournament() = p_tournament);
$$;

create or replace function public.can_confirm_fee_for(p_kind text, p_event uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select case p_kind
    when 'tournament' then public.has_cap('tournament_fees')
                           and (public.staff_tournament() is null or public.staff_tournament() = p_event)
    else public.has_cap('exam_fees') end;
$$;

drop function public.list_staff_accounts();
create function public.list_staff_accounts()
returns table (user_id uuid, email text, role text, master_slot smallint, created_at timestamptz, last_sign_in_at timestamptz,
               zalo text, tournament_id uuid)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (public.is_master() or public.has_cap('view_accounts')) then
    raise exception 'not_master' using errcode = 'P0001';
  end if;
  return query
    select a.user_id, u.email::text,
           case when a.role = 'master' then 'master' when a.president then 'chu_tich' else coalesce(a.duty, 'tong_thu_ky') end,
           a.master_slot, a.created_at, u.last_sign_in_at, a.zalo, a.tournament_id
    from public.admins a join auth.users u on u.id = a.user_id
    order by a.master_slot nulls last, a.president desc,
             array_position(array['bch', 'tong_thu_ky', 'ke_toan', 'thu_ky_giai', 'truyen_thong'], a.duty),
             u.email;
end $$;

-- ================================================================ legal documents (Hồ sơ pháp lý)

create table public.legal_documents (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 1 and 200),
  note text check (note is null or length(note) <= 500),
  file_path text not null check (length(file_path) <= 300),
  file_name text not null check (length(file_name) <= 200),
  sort_order int not null default 0,
  uploaded_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.legal_documents enable row level security;
create policy legal_documents_read on public.legal_documents for select to anon, authenticated using (true);
create policy legal_documents_insert on public.legal_documents for insert to authenticated
  with check (public.has_cap('legal_docs'));
create policy legal_documents_update on public.legal_documents for update to authenticated
  using (public.has_cap('legal_docs')) with check (public.has_cap('legal_docs'));
create policy legal_documents_delete on public.legal_documents for delete to authenticated
  using (public.has_cap('legal_docs'));
grant select on public.legal_documents to anon, authenticated;
grant insert, update, delete on public.legal_documents to authenticated;
grant all on public.legal_documents to service_role;

-- Files: documents bucket, folder "legal" (public, like the regulations).
create policy documents_legal_public on storage.objects for select to anon, authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'legal');
create policy documents_legal_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'documents' and (storage.foldername(name))[1] = 'legal' and public.has_cap('legal_docs'));
create policy documents_legal_update on storage.objects for update to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'legal' and public.has_cap('legal_docs'));
create policy documents_legal_delete on storage.objects for delete to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = 'legal' and public.has_cap('legal_docs'));

-- ================================================================ tournaments

-- Registration opening time, issuer printed on the tournament's certificates, late fee per
-- athlete entered after the deadline, and the card layout (info area, QR) set by masters.
alter table public.tournaments
  add column registration_opens_at timestamptz,
  add column certificate_issuer text check (certificate_issuer is null or length(certificate_issuer) <= 200),
  add column fee_late int check (fee_late is null or fee_late between 0 and 100000000),
  add column card_layout jsonb not null default '{}'::jsonb check (jsonb_typeof(card_layout) = 'object');

create or replace function public.tournament_open(p_tournament uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select (t.registration_opens_at is null or now() >= t.registration_opens_at)
                      and (t.registration_deadline is null or now() <= t.registration_deadline)
                   from public.tournaments t where t.id = p_tournament), false);
$$;

alter policy tournaments_admin_insert on public.tournaments
  with check (public.has_cap('tournaments') and public.staff_tournament() is null);
alter policy tournaments_admin_update on public.tournaments
  using (public.can_manage_tournament(id)) with check (public.can_manage_tournament(id));
alter policy tournaments_admin_delete on public.tournaments
  using (public.has_cap('tournaments') and public.staff_tournament() is null);

alter policy tournament_results_insert on public.tournament_results
  with check (public.can_manage_tournament(tournament_id));
alter policy tournament_results_update on public.tournament_results
  using (public.can_manage_tournament(tournament_id)) with check (public.can_manage_tournament(tournament_id));
alter policy tournament_results_delete on public.tournament_results
  using (public.can_manage_tournament(tournament_id));

alter policy fee_confirmations_read on public.fee_confirmations using (
  case kind when 'tournament' then public.can_view_tournament(event_id) else public.has_cap('view_exams') end
  or public.can_confirm_fee_for(kind, event_id)
  or club_id = public.current_club_id());
alter policy fee_confirmations_insert on public.fee_confirmations
  with check (public.can_confirm_fee_for(kind, event_id));
alter policy fee_confirmations_update on public.fee_confirmations
  using (public.can_confirm_fee_for(kind, event_id)) with check (public.can_confirm_fee_for(kind, event_id));
alter policy fee_confirmations_delete on public.fee_confirmations
  using (public.can_confirm_fee_for(kind, event_id));

create or replace function public.rename_tournament_category(p_tournament uuid, p_old text, p_new text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.can_manage_tournament(p_tournament) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.tournaments t where t.id = p_tournament and btrim(p_new) = any (t.categories)) then
    raise exception 'category_not_in_tournament' using errcode = 'P0001';
  end if;
  update public.registrations set category = btrim(p_new)
   where tournament_id = p_tournament and kind = 'athlete' and category = p_old;
  update public.tournament_results set category = btrim(p_new)
   where tournament_id = p_tournament and category = p_old;
  update public.achievements set category = btrim(p_new)
   where tournament_id = p_tournament and category = p_old;
end $$;

-- ================================================================ registrations

-- Entries made after the deadline (only staff can still enter them) are marked late, carry
-- the late fee and are reported to masters together with the account that entered them.
alter table public.registrations
  add column is_late boolean not null default false,
  add column created_by uuid default auth.uid() references auth.users (id) on delete set null;

alter policy registrations_read on public.registrations
  using (public.can_view_tournament(tournament_id) or club_id = public.current_club_id());
alter policy registrations_insert on public.registrations
  with check (public.can_manage_tournament(tournament_id) or (club_id = public.current_club_id() and public.tournament_open(tournament_id)));
alter policy registrations_update on public.registrations
  using (public.can_manage_tournament(tournament_id) or (club_id = public.current_club_id() and public.tournament_open(tournament_id)))
  with check (public.can_manage_tournament(tournament_id) or (club_id = public.current_club_id() and public.tournament_open(tournament_id)));
alter policy registrations_delete on public.registrations
  using (public.can_manage_tournament(tournament_id) or (club_id = public.current_club_id() and public.tournament_open(tournament_id)));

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
  if tg_op = 'INSERT' or new.tournament_id is distinct from old.tournament_id then
    new.is_late := v_found and t.registration_deadline is not null and now() > t.registration_deadline;
  else
    new.is_late := old.is_late;
  end if;
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
  else
    new.created_by := old.created_by;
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

create or replace function public.notify_late_registrations()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  g record;
begin
  for g in
    select n.tournament_id, n.club_id, count(*) as entries, (array_agg(n.created_by))[1] as entered_by
      from new_rows n where n.is_late group by n.tournament_id, n.club_id
  loop
    perform public.notify('master', null,
      'Đăng ký muộn: ' || coalesce((select c.name from public.clubs c where c.id = g.club_id), 'đơn vị') || ' (' || g.entries || ' lượt)',
      coalesce((select t.name from public.tournaments t where t.id = g.tournament_id), '')
        || ' · người nhập: ' || coalesce((select split_part(u.email, '@', 1) from auth.users u where u.id = g.entered_by), 'không rõ'),
      'tournaments');
  end loop;
  return null;
end $$;
create trigger registrations_notify_late after insert on public.registrations
  referencing new table as new_rows for each statement execute function public.notify_late_registrations();

-- ================================================================ certificates

-- Tournament certificates name the tournament's issuer when it has one.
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
  v_issuer text;
  v_members uuid[];
  n int := 0;
begin
  if not public.can_manage_tournament(p_tournament) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select * into t from public.tournaments where id = p_tournament;
  if not found then
    raise exception 'tournament_not_found' using errcode = 'P0001';
  end if;
  select * into f from public.federation_info where id = 1;
  v_signer := coalesce(nullif(btrim(t.signer_name), ''), f.signer_name);
  v_title := coalesce(nullif(btrim(t.signer_title), ''), f.signer_title);
  v_issuer := coalesce(nullif(btrim(t.certificate_issuer), ''), 'Liên đoàn Karate tỉnh Lâm Đồng');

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
                                         portrait_path, event_name, event_date, detail, issuer, signer_name, signer_title)
        values ('tournament', m.id, r.id, m.athlete_id, m.club_id, m.full_name, m.gender, m.birth_year, r.club_name,
                coalesce(m.portrait_path, (select a.portrait_path from public.athletes a where a.id = m.athlete_id)),
                t.name, t.start_date, v_label || ' – ' || r.category || ' (đồng đội)', v_issuer, v_signer, v_title)
        on conflict (kind, source_id) do update
          set result_id = excluded.result_id, athlete_id = excluded.athlete_id, club_id = excluded.club_id,
              full_name = excluded.full_name, gender = excluded.gender, birth_year = excluded.birth_year,
              club_name = excluded.club_name, portrait_path = excluded.portrait_path, event_name = excluded.event_name,
              event_date = excluded.event_date, detail = excluded.detail, issuer = excluded.issuer,
              signer_name = excluded.signer_name, signer_title = excluded.signer_title, revoked = false;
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
                                     portrait_path, event_name, event_date, detail, issuer, signer_name, signer_title)
    values ('tournament', r.id, r.id, r.athlete_id, r.club_id, r.full_name, r.gender, r.birth_year, r.club_name,
            r.portrait_path, t.name, t.start_date, v_label || ' – ' || r.category, v_issuer, v_signer, v_title)
    on conflict (kind, source_id) do update
      set result_id = excluded.result_id, athlete_id = excluded.athlete_id, club_id = excluded.club_id,
          full_name = excluded.full_name, gender = excluded.gender, birth_year = excluded.birth_year,
          club_name = excluded.club_name, portrait_path = excluded.portrait_path, event_name = excluded.event_name,
          event_date = excluded.event_date, detail = excluded.detail, issuer = excluded.issuer,
          signer_name = excluded.signer_name, signer_title = excluded.signer_title, revoked = false;
    n := n + 1;
  end loop;

  update public.tournaments set results_published_at = now() where id = p_tournament;
  insert into public.notifications (club_id, title, body, page)
  select distinct r2.club_id, 'Kết quả giải đã cập nhật vào hồ sơ thành viên', t.name, 'tournaments'
  from public.tournament_results r2 where r2.tournament_id = p_tournament and r2.club_id is not null;
  return n;
end $$;

-- ================================================================ tournament accounts

-- Units outside the federation sign up for one tournament without a code: they get a guest
-- unit of their own (not listed, name unique within that tournament).
alter table public.clubs
  add column guest boolean not null default false,
  add column guest_tournament_id uuid references public.tournaments (id) on delete set null;
drop index public.clubs_name_ci;
create unique index clubs_name_ci on public.clubs (lower(btrim(name))) where not guest;
create unique index clubs_guest_name on public.clubs (guest_tournament_id, lower(btrim(name))) where guest;

-- Tournament-only accounts are bound to the tournament they signed up for.
alter table public.club_members add column tournament_id uuid references public.tournaments (id) on delete set null;
create index club_members_tournament on public.club_members (tournament_id) where tournament_id is not null;

drop function public.list_clubs();
create function public.list_clubs()
returns table (id uuid, name text, access_code text, code_expires_at timestamptz, code_updated_at timestamptz,
               created_at timestamptz, guest boolean, guest_tournament_id uuid)
language sql stable security definer set search_path = public as $$
  select c.id, c.name,
         case when public.is_admin() or c.id = public.current_club_id() then c.access_code end,
         c.code_expires_at, c.code_updated_at, c.created_at, c.guest, c.guest_tournament_id
  from public.clubs c
  where public.is_staff() or c.id = public.current_club_id()
  order by c.guest, c.name;
$$;

-- The public directory lists federation clubs only.
create or replace function public.club_directory()
returns table (id uuid, name text, area text, address text, phone text, email text, contact_person text, schedule text,
               map_url text, facebook_url text, listed boolean, athletes integer, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select c.id, c.name, c.area, c.address, c.phone, c.email, c.contact_person, c.schedule,
         c.map_url, c.facebook_url, c.listed,
         (select count(*)::int from public.athletes a where a.club_id = c.id),
         c.contact_updated_at
  from public.clubs c
  where (not c.guest and (c.listed or public.is_staff())) or c.id = public.current_club_id()
  order by c.name;
$$;

create or replace function public.notify_club_member()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.notify('clubs', null, 'Tài khoản câu lạc bộ mới: ' || new.full_name,
    (select c.name || case when c.guest then ' (đơn vị ngoài liên đoàn)' else '' end from public.clubs c where c.id = new.club_id)
      || ' · ' || case
      when new.scope = 'tournament' then 'chỉ giải đấu'
        || coalesce(' – ' || (select t.name from public.tournaments t where t.id = new.tournament_id), '')
      when new.position = 'truong_clb' then 'Trưởng CLB'
      when new.position = 'tro_giang' then 'Trợ giảng'
      else 'Huấn luyện viên' end,
    'admin');
  return new;
end $$;

-- People of guest units are not federation members: keep them out of the overview figures
-- and the public member search (tournament figures still count them as participants).
create or replace function public.overview_stats()
returns json language sql stable security definer set search_path = public as $$
  with members as (
    select a.* from public.athletes a join public.clubs c on c.id = a.club_id where not c.guest
  )
  select json_build_object(
    'athletes', (select count(*) from members),
    'clubs', (select count(distinct club_id) from members),
    'certified', (select count(*) from members
                  where cardinality(certificate_paths) > 0 or certificate_path is not null
                     or nullif(btrim(coalesce(belt_certificate_no, '')), '') is not null)
  );
$$;

create or replace function public.search_members(p_query text)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  q text := public.fold_vi(btrim(coalesce(p_query, '')));
  phones boolean := public.can_see_phones();
begin
  if length(q) < 2 then
    return '[]'::json;
  end if;
  q := replace(replace(replace(q, '\', '\\'), '%', '\%'), '_', '\_');
  return coalesce((
    select json_agg(x) from (
      select a.id, a.full_name, a.position, a.position_other, a.birth_year, a.gender, c.name as club_name,
             a.belt_rank, a.portrait_path,
             case when phones then a.phone end as phone,
             coalesce((select json_agg(json_build_object('event_name', h.event_name, 'category', h.category,
                                                         'medal', h.medal, 'achieved_on', h.achieved_on)
                                       order by h.achieved_on desc nulls last)
                       from public.achievements h where h.athlete_id = a.id), '[]'::json) as achievements
      from public.athletes a
      join public.clubs c on c.id = a.club_id
      where not c.guest
        and (public.fold_vi(a.full_name) like '%' || q || '%'
             or public.fold_vi(c.name) like '%' || q || '%')
      order by array_position(array['truong_clb', 'hlv', 'tro_giang', 'vo_sinh', 'khac'], a.position), a.full_name
      limit 40
    ) x), '[]'::json);
end $$;

-- ================================================================ automatic removal

-- Seven days after a tournament ends: its tournament-only accounts and bound secretaries
-- are deleted; guest units lose the entries whose fees were never confirmed (confirmed
-- entries keep their card QR codes) and their contact details; empty guest units go.
create or replace function public.purge_finished_tournament_accounts()
returns int language plpgsql security definer set search_path = public as $$
declare
  v_ids uuid[];
  n int := 0;
begin
  select coalesce(array_agg(t.id), '{}') into v_ids from public.tournaments t
   where t.start_date + greatest(t.days, 1) - 1 + 7 < (now() at time zone 'Asia/Ho_Chi_Minh')::date;

  with gone as (
    delete from auth.users u
     where u.id in (select m.user_id from public.club_members m where m.scope = 'tournament' and m.tournament_id = any (v_ids)
                    union
                    select a.user_id from public.admins a where a.role <> 'master' and a.tournament_id = any (v_ids))
    returning 1)
  select count(*) into n from gone;

  delete from public.registrations r using public.clubs c
   where c.id = r.club_id and c.guest and (c.guest_tournament_id is null or c.guest_tournament_id = any (v_ids))
     and not exists (select 1 from public.fee_confirmations f
                      where f.kind = 'tournament' and f.event_id = r.tournament_id and f.club_id = r.club_id);
  update public.clubs c set phone = null, email = null, contact_person = null, address = null
   where c.guest and (c.guest_tournament_id is null or c.guest_tournament_id = any (v_ids));
  delete from public.clubs c
   where c.guest and (c.guest_tournament_id is null or c.guest_tournament_id = any (v_ids))
     and not exists (select 1 from public.club_members m where m.club_id = c.id)
     and not exists (select 1 from public.registrations r where r.club_id = c.id)
     and not exists (select 1 from public.athletes a where a.club_id = c.id)
     and not exists (select 1 from public.belt_exam_entries e where e.club_id = c.id);
  return n;
end $$;

-- A deleted tournament takes its bound accounts with it.
create or replace function public.drop_tournament_accounts()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from auth.users u
   where u.id in (select m.user_id from public.club_members m where m.scope = 'tournament' and m.tournament_id = old.id
                  union
                  select a.user_id from public.admins a where a.role <> 'master' and a.tournament_id = old.id);
  return old;
end $$;
create trigger tournaments_drop_accounts before delete on public.tournaments
  for each row execute function public.drop_tournament_accounts();

create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('purge-finished-tournament-accounts', '30 18 * * *',
                     'select public.purge_finished_tournament_accounts()');

-- ================================================================ privileges

revoke execute on function public.purge_finished_tournament_accounts() from public, anon, authenticated;
revoke execute on function public.drop_tournament_accounts() from public, anon, authenticated;
revoke execute on function public.notify_late_registrations() from public, anon, authenticated;
revoke execute on function public.can_see_board_details() from public, anon;
revoke execute on function public.staff_tournament() from public, anon;
revoke execute on function public.can_manage_tournament(uuid) from public, anon;
revoke execute on function public.can_view_tournament(uuid) from public, anon;
revoke execute on function public.can_confirm_fee_for(text, uuid) from public, anon;
revoke execute on function public.list_staff_accounts() from public, anon;
revoke execute on function public.list_clubs() from public, anon;
grant execute on function public.can_see_board_details() to authenticated;
grant execute on function public.staff_tournament() to authenticated;
grant execute on function public.can_manage_tournament(uuid) to authenticated;
grant execute on function public.can_view_tournament(uuid) to authenticated;
grant execute on function public.can_confirm_fee_for(text, uuid) to authenticated;
grant execute on function public.list_staff_accounts() to authenticated;
grant execute on function public.list_clubs() to authenticated;
grant execute on function public.board_list() to anon, authenticated;
grant execute on function public.purge_finished_tournament_accounts() to service_role;
grant execute on function public.board_list() to service_role;
grant execute on function public.list_clubs() to service_role;
grant execute on function public.list_staff_accounts() to service_role;
