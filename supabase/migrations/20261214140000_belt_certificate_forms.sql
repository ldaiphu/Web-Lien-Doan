-- Printing the federation's own forms ("phôi"): the belt certificate ("GIẤY CHỨNG NHẬN /
-- CERTIFICATE", A4 portrait) and the certificate of merit for Thủ khoa ("GIẤY KHEN", A4 landscape).
-- The site prints only the fill-in text and the QR code (data/lib/src/certificate_print.dart).
--   1. belt_exams.recognition_no / recognition_date: the decision recognising the results, printed
--      as "Quyết định số" and "Ngày". Written straight to the two columns by those who manage exams
--      (belt_exams_admin_update); the app never sends them with the rest of the exam.
--   2. Certificate numbers ("Số (Number): <n>/2026/LĐK"): the site continues the federation's series.
--      certificate_series keeps the next number per year; the kế toán types it once from the
--      federation's book (set_certificate_series). number_belt_certificates gives the next numbers
--      to the belt certificates printed for the first time, in the order printed; a certificate
--      keeps its number for every reprint, and when revoked and revived.
--   3. certificate_forms: where the lines go on each form, and a picture of the blank form (shown
--      behind the layout on screen, never printed; it carries the printed signature and stamp, so it
--      is private: documents/certificate-forms/belt/ and …/belt-honor/).
-- Those who manage exams (has_cap 'exams': kế toán, masters) change all of it; those who view
-- exams (view_exams: tổng thư ký, chủ tịch) read it.

-- 1. the recognition decision ------------------------------------------------------------------

alter table public.belt_exams
  add column if not exists recognition_no text,
  add column if not exists recognition_date date;

alter table public.belt_exams add constraint belt_exams_recognition_no_valid
  check (recognition_no is null or length(recognition_no) <= 40);

-- 2. certificate numbers -----------------------------------------------------------------------

alter table public.certificates
  add column if not exists serial_no integer,
  add column if not exists serial_year integer;

alter table public.certificates add constraint certificates_serial_valid
  check ((serial_no is null) = (serial_year is null)
         and (serial_no is null or (serial_no > 0 and serial_year between 2000 and 2100 and kind = 'belt')));

create unique index if not exists certificates_serial_unique
  on public.certificates (serial_year, serial_no) where serial_no is not null;

create table if not exists public.certificate_series (
  year integer primary key check (year between 2000 and 2100),
  next_no integer not null check (next_no between 1 and 9999999),
  updated_at timestamptz not null default now()
);

alter table public.certificate_series enable row level security;

create policy certificate_series_read on public.certificate_series
  for select to authenticated
  using (coalesce(public.has_cap('exams') or public.has_cap('view_exams'), false));

grant select on public.certificate_series to authenticated;
grant all on public.certificate_series to service_role;

-- The next number of [p_year]: it must come after every number already given that year.
create or replace function public.set_certificate_series(p_year integer, p_next integer)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  used integer;
begin
  if not coalesce(public.has_cap('exams'), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_year is null or p_year not between 2000 and 2100 or p_next is null or p_next not between 1 and 9999999 then
    raise exception 'invalid_series';
  end if;
  select max(c.serial_no) into used from public.certificates c where c.serial_year = p_year;
  if used is not null and p_next <= used then
    raise exception 'series_taken' using detail = used::text;
  end if;
  insert into public.certificate_series as s (year, next_no) values (p_year, p_next)
  on conflict (year) do update set next_no = excluded.next_no, updated_at = now();
end $$;

-- Numbers the valid belt certificates among [p_codes] that have none yet, in the order given, from
-- [p_year]'s series; returns the number of every one of them that has one.
create or replace function public.number_belt_certificates(p_codes text[], p_year integer)
returns table (code text, serial_no integer)
language plpgsql
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  n integer;
  todo record;
begin
  if not coalesce(public.has_cap('exams'), false) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select s.next_no into n from public.certificate_series s where s.year = p_year for update;
  for todo in
    select ce.id as cert_id
    from unnest(p_codes) with ordinality as x(cert_code, ord)
    join public.certificates ce on ce.code = x.cert_code
    where ce.kind = 'belt' and not ce.revoked and ce.serial_no is null
    order by x.ord
  loop
    if n is null then
      raise exception 'series_not_set';
    end if;
    update public.certificates set serial_no = n, serial_year = p_year where id = todo.cert_id;
    n := n + 1;
  end loop;
  if n is not null then
    update public.certificate_series set next_no = n, updated_at = now() where year = p_year;
  end if;
  return query
    select ce.code, ce.serial_no
    from public.certificates ce
    where ce.code = any (p_codes) and ce.kind = 'belt' and ce.serial_no is not null;
end $$;

revoke all on function public.set_certificate_series(integer, integer) from public, anon;
revoke all on function public.number_belt_certificates(text[], integer) from public, anon;
grant execute on function public.set_certificate_series(integer, integer) to authenticated;
grant execute on function public.number_belt_certificates(text[], integer) to authenticated;

-- 3. the federation's forms --------------------------------------------------------------------

create table if not exists public.certificate_forms (
  kind text primary key check (kind in ('belt', 'belt_honor')),
  layout jsonb not null default '{}'::jsonb
    check (jsonb_typeof(layout) = 'object' and pg_column_size(layout) <= 8192),
  form_path text
    check (form_path is null or form_path like ('certificate-forms/' || replace(kind, '_', '-') || '/%'))
);

alter table public.certificate_forms enable row level security;

create policy certificate_forms_read on public.certificate_forms
  for select to authenticated
  using (coalesce(public.has_cap('exams') or public.has_cap('view_exams'), false));

create policy certificate_forms_insert on public.certificate_forms
  for insert to authenticated
  with check (coalesce(public.has_cap('exams'), false));

create policy certificate_forms_update on public.certificate_forms
  for update to authenticated
  using (coalesce(public.has_cap('exams'), false))
  with check (coalesce(public.has_cap('exams'), false));

grant select, insert, update on public.certificate_forms to authenticated;
grant all on public.certificate_forms to service_role;

-- The form pictures. (Masters already read and add anything in documents.)
create policy documents_federation_forms_read on storage.objects
  for select to authenticated
  using (bucket_id = 'documents'
         and (storage.foldername(name))[1] = 'certificate-forms'
         and (storage.foldername(name))[2] in ('belt', 'belt-honor')
         and coalesce(public.has_cap('exams') or public.has_cap('view_exams'), false));

create policy documents_federation_forms_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'documents'
              and (storage.foldername(name))[1] = 'certificate-forms'
              and (storage.foldername(name))[2] in ('belt', 'belt-honor')
              and coalesce(public.has_cap('exams'), false));

create policy documents_federation_forms_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'documents'
         and (storage.foldername(name))[1] = 'certificate-forms'
         and (storage.foldername(name))[2] in ('belt', 'belt-honor')
         and coalesce(public.has_cap('exams'), false));
