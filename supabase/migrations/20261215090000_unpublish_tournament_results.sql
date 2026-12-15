-- "Hủy cập nhật vào hồ sơ" for tournament results, as belt exams have it (unpublish_exam_results).
-- It undoes publish_tournament_results: the medals it wrote into member profiles go away, the
-- tournament's QR certificates are revoked (their QR page says so) and the tournament no longer
-- counts as updated. The results themselves stay, so they can be fixed and updated again, which
-- revives the same certificates and codes (publish_tournament_results sets revoked = false).
--
-- Only what the update wrote is touched: achievements linked to a result of this tournament
-- (result_id or team_result_id). Medals typed in by clubs have neither link and stay.
-- Rights: whoever may update the results (can_manage_tournament: masters, the tournament's
-- thư ký giải, staff with an edit grant). New function; nothing else changes.

create or replace function public.unpublish_tournament_results(p_tournament uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  t public.tournaments;
  n int;
begin
  if not coalesce(public.can_manage_tournament(p_tournament), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select * into t from public.tournaments where id = p_tournament;
  if not found then
    raise exception 'tournament_not_found' using errcode = 'P0001';
  end if;
  if t.results_published_at is null then
    raise exception 'results_not_published' using errcode = 'P0001';
  end if;

  delete from public.achievements a
   where a.result_id in (select r.id from public.tournament_results r where r.tournament_id = p_tournament)
      or a.team_result_id in (select r.id from public.tournament_results r where r.tournament_id = p_tournament);

  -- Certificates of results deleted since were revoked by tournament_results_drop_certificate.
  update public.certificates c set revoked = true
   where c.kind = 'tournament' and not c.revoked
     and c.result_id in (select r.id from public.tournament_results r where r.tournament_id = p_tournament);
  get diagnostics n = row_count;

  update public.tournaments set results_published_at = null where id = p_tournament;
  insert into public.notifications (club_id, title, body, page)
  select distinct r.club_id, 'Kết quả giải đã được gỡ khỏi hồ sơ thành viên để sửa lại', t.name, 'tournaments'
  from public.tournament_results r where r.tournament_id = p_tournament and r.club_id is not null;
  return n;
end $$;

revoke execute on function public.unpublish_tournament_results(uuid) from public, anon;
grant execute on function public.unpublish_tournament_results(uuid) to authenticated, service_role;
