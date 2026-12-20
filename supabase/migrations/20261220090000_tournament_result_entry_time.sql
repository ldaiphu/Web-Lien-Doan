-- When each tournament result was first entered.
--
-- The results sheet ("Kết quả thi đấu") and the certificate print run ("In lên phôi") list the
-- categories in the order their results came in, as the bouts end. updated_at cannot tell that:
-- fill_tournament_result sets it on every change, and renaming a unit touches all of its results.
--
-- entered_at is set once, when the row is inserted, and never changed by the app. Rows entered
-- before this column stay null on purpose: the app then reads their updated_at, which for them is
-- still the best guess (a backfill would need an UPDATE of every row).
--
-- No new grant: tournament_results has table-level grants (anon select; authenticated select,
-- insert, update, delete), which cover the new column. RLS is unchanged.

alter table public.tournament_results add column entered_at timestamptz;
alter table public.tournament_results alter column entered_at set default now();

comment on column public.tournament_results.entered_at is
  'When the result was first entered (default now() on insert, never updated). Orders the results sheet and the certificate print run.';
