-- Sign-up asks for the code first (user review, suggestion 13, 2026-12-13): the app checks the code
-- before showing the other fields, and fills in the name and phone the federation typed for a
-- personal Trưởng CLB code. register-coach v7 still decides at sign-up; this only reads.
--
-- The rules mirror register-coach v7:
--   * a personal code (head_invites) matches in capitals, unused and not expired;
--   * a club's tournament code matches as typed (trimmed) while it is valid;
--   * a club code (access_code) is retired.
-- Only the person holding a personal code sees the name and phone the federation typed for it
-- ("TR" + 8 of 32 characters: not guessable). A tournament code only gives the club's name,
-- which the club directory already shows.

create or replace function public.signup_code_info(p_code text)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v_code text := btrim(coalesce(p_code, ''));
  i public.head_invites;
  v_club text;
  v_until timestamptz;
begin
  if length(v_code) not between 6 and 64 then
    raise exception 'invalid_code' using errcode = 'P0001';
  end if;

  select * into i from public.head_invites h where h.code = upper(v_code);
  if found then
    if i.used_at is not null then
      raise exception 'invite_used' using errcode = 'P0001';
    end if;
    if i.expires_at <= now() then
      raise exception 'invite_expired' using errcode = 'P0001';
    end if;
    return json_build_object('kind', 'head', 'full_name', i.full_name, 'phone', i.phone, 'expires_at', i.expires_at);
  end if;

  select c.name, c.tournament_code_expires_at into v_club, v_until
    from public.clubs c
   where c.tournament_code = v_code and c.tournament_code_expires_at > now();
  if found then
    return json_build_object('kind', 'tournament', 'club_name', v_club, 'expires_at', v_until);
  end if;

  if exists (select 1 from public.clubs c where c.access_code = v_code) then
    raise exception 'club_code_retired' using errcode = 'P0001';
  end if;
  raise exception 'invalid_code' using errcode = 'P0001';
end $$;

revoke all on function public.signup_code_info(text) from public;
grant execute on function public.signup_code_info(text) to anon, authenticated, service_role;
