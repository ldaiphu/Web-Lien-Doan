-- Fix: a wrong code used to insert into club_login_attempts and then raise,
-- which rolled the insert back, so the 10-per-15-minutes throttle never fired.
-- Now a wrong or expired code records the attempt and returns no rows; the
-- client already reports an empty result as "Mã không hợp lệ hoặc đã hết hạn".
create or replace function public.claim_club(p_code text)
returns table (id uuid, name text, code_expires_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare
  c public.clubs;
  recent int;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select count(*) into recent from public.club_login_attempts a
  where a.user_id = auth.uid() and a.created_at > now() - interval '15 minutes';
  if recent >= 10 then
    raise exception 'too_many_attempts' using errcode = 'P0001';
  end if;

  select * into c from public.clubs cl
  where cl.access_code = btrim(p_code) and cl.code_expires_at > now();
  if not found then
    insert into public.club_login_attempts (user_id) values (auth.uid());
    return;
  end if;

  insert into public.club_sessions (user_id, club_id, access_code)
  values (auth.uid(), c.id, c.access_code)
  on conflict (user_id) do update
    set club_id = excluded.club_id, access_code = excluded.access_code, created_at = now();

  return query select c.id, c.name, c.code_expires_at;
end $$;
