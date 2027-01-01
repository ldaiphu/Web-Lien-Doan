-- "Tờ trình xin tổ chức giải": whether the club runs the tournament on the federation's website, for
-- a fee by its number of athletes (web_prices, 20270106090000_web_payments.sql). Null on
-- requests sent before. The club writes it with the rest of the request, only while it waits
-- (guard_tournament_request).
alter table public.tournament_requests add column use_web boolean;
