-- Tournament results kept from everyone but masters 7 days after the tournament ended (the user: "ẩn
-- thành tích với mọi người, nếu btc cần kiểm tra lại thì liên hệ admin, giữ thành tích trong hồ sơ và
-- trang tra cứu. ẩn sau 7 ngày kết thúc giải"). Same days as purge_finished_tournament_accounts: a
-- tournament ending on the 20th is hidden from the 28th. Achievements in profiles, certificates (and their
-- QR page) and search_tournament_athletes read other tables and are unchanged.
-- Replaces can_read_tournament_results of 20261225090000_privacy_tightening.sql; grants unchanged.

create or replace function public.can_read_tournament_results(p_tournament uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.is_master(), false)
      or (not coalesce((select t.start_date + greatest(t.days, 1) - 1 + 7 < (now() at time zone 'Asia/Ho_Chi_Minh')::date
                          from public.tournaments t where t.id = p_tournament), false)
          and (coalesce((select not t.medal_tally_hidden from public.tournaments t where t.id = p_tournament), true)
               or coalesce(public.can_view_tournament(p_tournament), false)));
$$;
