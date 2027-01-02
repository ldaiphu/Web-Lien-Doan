-- "Biểu mẫu" on the admin page: the wording of the papers the site makes (requests, decisions,
-- reports), rewritten by masters and the federation's office. One row per passage that differs from
-- the wording in the app (data/lib/src/form_wording.dart names the ids); no row = the original.
create table public.form_texts (
  id text primary key,
  text text not null,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  -- Named checks: data/lib/src/errors.dart matches these names.
  constraint form_texts_id_valid check (id ~ '^[a-z]+(_[a-z]+)*\.[a-z0-9_]{1,40}$' and length(id) <= 80),
  constraint form_texts_text_valid check (length(btrim(text)) between 1 and 1500)
);
comment on table public.form_texts is 'Rewritten passages of the papers the site makes; the fields in braces are filled in by the app.';

create or replace function public.stamp_form_text()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
begin
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end
$function$;
revoke all on function public.stamp_form_text() from public, anon, authenticated;

create trigger form_texts_stamp before insert or update on public.form_texts
  for each row execute function public.stamp_form_text();

alter table public.form_texts enable row level security;

-- Clubs print their requests with it too, so every signed-in account reads it.
create policy form_texts_read on public.form_texts for select to authenticated using (true);
create policy form_texts_insert on public.form_texts for insert to authenticated
  with check (coalesce((select public.has_cap('exams')), false));
create policy form_texts_update on public.form_texts for update to authenticated
  using (coalesce((select public.has_cap('exams')), false))
  with check (coalesce((select public.has_cap('exams')), false));
create policy form_texts_delete on public.form_texts for delete to authenticated
  using (coalesce((select public.has_cap('exams')), false));

revoke all on public.form_texts from anon, authenticated;
grant select, insert, update, delete on public.form_texts to authenticated;
grant all on public.form_texts to service_role;
