-- "Lưu tạm" for the own profile (user review, suggestion 14, 2026-12-13): a Trưởng CLB fills the
-- profile in steps and may keep what it has so far, files included, before it has every paper.
-- It can also go on later from another device: type on a computer, photograph the CCCD on a phone.
--
-- The draft is the account's alone. The federation never reads it, and nothing reviews it.
-- Sending the profile still goes through save_my_profile, which is unchanged. The app then
-- deletes the draft.
-- data holds what save_my_profile takes (AccountProfile.toJson). Its files are uploaded to
-- documents/profiles/<user id>/, where storage policies documents_profiles_* already let the
-- account write and delete them.

create table public.account_profile_drafts (
  user_id uuid primary key references auth.users (id) on delete cascade,
  data jsonb not null default '{}'
    constraint account_profile_drafts_data_valid check (jsonb_typeof(data) = 'object' and pg_column_size(data) <= 16384),
  updated_at timestamptz not null default now()
);
alter table public.account_profile_drafts enable row level security;

-- Only full club accounts keep an own profile.
create policy account_profile_drafts_own on public.account_profile_drafts for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid()
              and exists (select 1 from public.club_members m where m.user_id = auth.uid() and m.active and m.scope = 'full'));

-- The server's clock, so the app can tell whether the draft is newer than the profile sent.
create trigger account_profile_drafts_touch before insert or update on public.account_profile_drafts
  for each row execute function public.touch_updated_at();

revoke all on table public.account_profile_drafts from anon, authenticated;
grant select, insert, update, delete on table public.account_profile_drafts to authenticated;
grant all on table public.account_profile_drafts to service_role;
