-- "Tờ trình xin tổ chức giải": whether the club runs the tournament on the federation's website, for
-- 200,000 VND a tournament (the user, 2027-01-01; the price is in the app, kTournamentWebFee). Null on
-- requests sent before. The club writes it with the rest of the request, only while it waits
-- (guard_tournament_request).
alter table public.tournament_requests add column use_web boolean;
