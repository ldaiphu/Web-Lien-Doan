-- Printing achievement certificates onto the organisers' printed forms ("phôi"). The site prints
-- only the four fill-in lines (name, unit, achievement, category) and the QR code.
--   certificate_layout: where those go on this tournament's form, in mm, and how they look
--     (data/lib/src/certificate_print.dart); '{}' is the standard layout.
--   certificate_form_path: a picture of the blank form, shown behind the layout on screen and
--     never printed. It holds the organisers' printed signature, so it stays private:
--     documents/certificate-forms/<tournament_id>/, for those who manage the tournament.
-- Both columns are written like the rest of the tournament (tournaments_admin_update:
-- can_manage_tournament; tournaments_guard_fees looks only at the fee columns).
-- How far a computer's printer shifts the page is kept on that computer, not here.

alter table public.tournaments
  add column if not exists certificate_layout jsonb not null default '{}'::jsonb,
  add column if not exists certificate_form_path text;

alter table public.tournaments add constraint tournaments_certificate_layout_valid
  check (jsonb_typeof(certificate_layout) = 'object' and pg_column_size(certificate_layout) <= 8192);

alter table public.tournaments add constraint tournaments_certificate_form_path_valid
  check (certificate_form_path is null or certificate_form_path like ('certificate-forms/' || id::text || '/%'));

-- The form picture: whoever manages the tournament reads, adds and deletes it. (Masters and the
-- thư ký giải could already add files anywhere in documents; edit grantees could not.)
create policy documents_certificate_forms_read on storage.objects
  for select to authenticated
  using (bucket_id = 'documents'
         and (storage.foldername(name))[1] = 'certificate-forms'
         and coalesce(public.can_manage_tournament(public.try_uuid((storage.foldername(name))[2])), false));

create policy documents_certificate_forms_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'documents'
              and (storage.foldername(name))[1] = 'certificate-forms'
              and coalesce(public.can_manage_tournament(public.try_uuid((storage.foldername(name))[2])), false));

create policy documents_certificate_forms_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'documents'
         and (storage.foldername(name))[1] = 'certificate-forms'
         and coalesce(public.can_manage_tournament(public.try_uuid((storage.foldername(name))[2])), false));
