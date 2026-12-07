# web-lien-doan — Liên đoàn Karate Lâm Đồng (Flutter web + Supabase)

Rebuilt from the Canva site https://karatelamdong.my.canva.site/ (the reference design). Pages: Trang chủ, Tổng quan (public stats), Liên hệ (public federation office + club directory), Hồ sơ (club athlete profiles), Giải đấu (tournaments + registrations, athlete card), Quản trị viên (clubs & access codes, tournaments, all registrations).

Workspace packages:
- `ui_kit/` — `UIColor`, `AppTextStyle` (Be Vietnam Pro bundled, `package: 'ui_kit'`), responsive helpers (`isWide` >= 900 sidebar, `isPhone` < 700), widgets `App*`.
- `data/` — models, `AppException` (Vietnamese messages), `LienDoanRepository` + `SupabaseLienDoanRepository`, `SupabaseConfig` (dart-define).
- `presentation/` — `AppState` (ChangeNotifier via `AppScope`), screens under `lib/screen/`, shared widgets in `lib/widgets/common.dart`.
- `supabase/migrations/` — schema, RLS, RPCs, storage bucket. Source of truth for the backend.

## Access model
- Anonymous visitors: tournaments, posts, belt exams, `federation_info` + `overview_stats` / `tournament_stats` / `club_directory` RPCs only (the directory never returns access codes).
- Club: anonymous Supabase sign-in, then `claim_club(code)`; RLS (`current_club_id()`) limits rows and storage folder `<club_id>/` to that club until the code changes/expires.
- Admin: real Supabase Auth user listed in `public.admins`.

## Rules
- Reply to the user in Vietnamese. **Code comments in English.**
- Colors only from `UIColor`, text only from `AppTextStyle`; no hex in `presentation`.
- Never commit secrets (`.env`, `env.json`, keystores, service-role keys, Cloudflare tokens). The Supabase publishable key is public; still pass it via `--dart-define`.
- Every schema change goes into a new file in `supabase/migrations/`; keep RLS on for every table.
- Before reporting done: `flutter analyze` (root) + `flutter test` in `data/` and `presentation/`; for UI changes also `flutter build web --release` and check phone + desktop widths.
- Run locally: `cd presentation && flutter run -d chrome --dart-define-from-file=../env.json`.
- Push: `GIT_SSH_COMMAND="ssh -i ~/.ssh/id_rsa4 -o IdentitiesOnly=yes" git push origin main` (repo `ldaiphu/Web-Lien-Doan`; push as GitHub account binhhoit, a collaborator; author `binhhoit@gmail.com`). GitHub Actions builds and deploys to the Cloudflare Pages project `karatelamdong` (https://karatelamdong.pages.dev); the token needs Account → Cloudflare Pages → Edit.
