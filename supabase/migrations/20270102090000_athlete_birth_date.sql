-- Full birth date of a member, when it is known (typed in the profile or read from the Excel file).
-- birth_year stays required and is what age groups, certificates and cards use.
alter table public.athletes add column if not exists birth_date date;

alter table public.athletes add constraint athletes_birth_date_valid
  check (birth_date is null or extract(year from birth_date)::int = birth_year);

comment on column public.athletes.birth_date is 'Full birth date when known; its year is birth_year.';
