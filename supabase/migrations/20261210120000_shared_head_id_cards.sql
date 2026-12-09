-- The CCCD (citizen ID) belongs to the person, not the club: a Trưởng CLB who heads several
-- clubs has one copy, kept on the account and shared by all its clubs, so nothing is stored twice.
-- The application to join and the founding decision stay per club (club_head_records).
-- A club without an approved Trưởng CLB account keeps its head's CCCD on the club row.

-- ================================================================ CCCD per account

create table public.club_head_id_cards (
  user_id uuid primary key references auth.users(id) on delete cascade,
  id_front_path text check (id_front_path is null or id_front_path like 'head-records/%'),
  id_back_path text check (id_back_path is null or id_back_path like 'head-records/%'),
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);
alter table public.club_head_id_cards enable row level security;

create policy club_head_id_cards_read on public.club_head_id_cards for select to authenticated
  using (public.has_cap('view_head_records'));
create policy club_head_id_cards_insert on public.club_head_id_cards for insert to authenticated
  with check (public.has_cap('head_records'));
create policy club_head_id_cards_update on public.club_head_id_cards for update to authenticated
  using (public.has_cap('head_records')) with check (public.has_cap('head_records'));
create policy club_head_id_cards_delete on public.club_head_id_cards for delete to authenticated
  using (public.has_cap('head_records'));

create trigger club_head_id_cards_stamp before insert or update on public.club_head_id_cards
  for each row execute function public.stamp_club_head_record();

-- ================================================================ roster

-- Same columns as before; the CCCD comes from the head's account when the club has one
-- (falling back to a copy kept on the club before the account was linked).
create or replace function public.club_head_roster()
returns table (club_id uuid, club_name text, area text, contact_person text,
               head_user_id uuid, head_name text, head_phone text, head_decision_path text,
               profile_heads jsonb,
               record_head_name text, id_front_path text, id_back_path text, application_path text,
               decision_path text, note text, updated_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.has_cap('view_head_records') then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  return query
    select c.id, c.name, c.area, c.contact_person,
           h.user_id, h.full_name, h.phone, h.decision_path,
           coalesce((select jsonb_agg(jsonb_build_object(
                               'id', a.id, 'full_name', a.full_name, 'birth_year', a.birth_year,
                               'phone', a.phone, 'club_decision_path', a.club_decision_path)
                             order by a.full_name)
                       from public.athletes a
                      where a.club_id = c.id and a.position = 'truong_clb'), '[]'::jsonb),
           r.head_name,
           coalesce(i.id_front_path, r.id_front_path), coalesce(i.id_back_path, r.id_back_path),
           r.application_path, r.decision_path, r.note,
           nullif(greatest(coalesce(r.updated_at, '-infinity'), coalesce(i.updated_at, '-infinity')), '-infinity')
      from public.clubs c
      left join lateral (
             select l.user_id, m.full_name, m.phone, l.decision_path
               from public.club_head_links l
               join public.club_members m on m.user_id = l.user_id
              where l.club_id = c.id and l.status = 'approved'
              order by l.created_at
              limit 1) h on true
      left join public.club_head_records r on r.club_id = c.id
      left join public.club_head_id_cards i on i.user_id = h.user_id
     where not coalesce(c.guest, false)
     order by c.name;
end $$;

-- ================================================================ save

-- Saves the papers of p_club's head in one go: the CCCD on the head's account when the club has
-- an approved Trưởng CLB account (shared by all its clubs), else on the club. Returns the files
-- no longer used, for the caller to delete from storage.
create or replace function public.save_head_record(p_club uuid, p_head_name text, p_id_front text, p_id_back text,
                                                   p_application text, p_decision text, p_note text)
returns text[] language plpgsql security definer set search_path = public as $$
declare
  v_user uuid;
  v_front text := nullif(btrim(coalesce(p_id_front, '')), '');
  v_back text := nullif(btrim(coalesce(p_id_back, '')), '');
  v_old text[] := '{}';
  v_new text[];
begin
  if not public.has_cap('head_records') then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.clubs c where c.id = p_club and not coalesce(c.guest, false)) then
    raise exception 'club_not_found' using errcode = 'P0001';
  end if;
  select l.user_id into v_user
    from public.club_head_links l
   where l.club_id = p_club and l.status = 'approved'
   order by l.created_at
   limit 1;
  v_old := v_old || coalesce((select array[r.id_front_path, r.id_back_path, r.application_path, r.decision_path]
                                from public.club_head_records r where r.club_id = p_club), '{}');
  if v_user is not null then
    v_old := v_old || coalesce((select array[i.id_front_path, i.id_back_path]
                                  from public.club_head_id_cards i where i.user_id = v_user), '{}');
    insert into public.club_head_id_cards (user_id, id_front_path, id_back_path)
      values (v_user, v_front, v_back)
      on conflict (user_id) do update
        set id_front_path = excluded.id_front_path, id_back_path = excluded.id_back_path;
  end if;
  insert into public.club_head_records (club_id, head_name, id_front_path, id_back_path, application_path, decision_path, note)
    values (p_club,
            nullif(btrim(coalesce(p_head_name, '')), ''),
            case when v_user is null then v_front end,
            case when v_user is null then v_back end,
            nullif(btrim(coalesce(p_application, '')), ''),
            nullif(btrim(coalesce(p_decision, '')), ''),
            nullif(btrim(coalesce(p_note, '')), ''))
    on conflict (club_id) do update
      set head_name = excluded.head_name, id_front_path = excluded.id_front_path, id_back_path = excluded.id_back_path,
          application_path = excluded.application_path, decision_path = excluded.decision_path, note = excluded.note;
  v_new := array_remove(array[v_front, v_back, nullif(btrim(coalesce(p_application, '')), ''),
                              nullif(btrim(coalesce(p_decision, '')), '')], null);
  return array(select distinct p from unnest(v_old) p where p is not null and p <> all (v_new));
end $$;

-- ================================================================ grants

grant select, insert, update, delete on public.club_head_id_cards to authenticated;
grant all on public.club_head_id_cards to service_role;
revoke all on table public.club_head_id_cards from anon;
revoke execute on function public.save_head_record(uuid, text, text, text, text, text, text) from public, anon;
grant execute on function public.save_head_record(uuid, text, text, text, text, text, text) to authenticated, service_role;
