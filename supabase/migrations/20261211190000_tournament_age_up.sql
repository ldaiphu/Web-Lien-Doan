-- Whether athletes of the next younger age group may register one group up. On by default; the
-- federation turns it off for a tournament whose regulations forbid it. Checked in the app, like
-- the age groups themselves.
alter table public.tournaments
  add column if not exists allow_age_up boolean not null default true;
