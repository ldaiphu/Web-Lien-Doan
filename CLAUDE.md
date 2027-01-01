# web-lien-doan — Liên đoàn Karate tỉnh Lâm Đồng (Flutter web + Supabase)

Rebuilt from the Canva site https://karatelamdong.my.canva.site/ and the federation's Word brief "Cải thiện và chỉnh sửa trang web liên đoàn" (2026-12). Pages: Trang chủ, Tổng quan (BCH, member search, stats), Giải đấu (VĐV/HLV registrations, cards, results), Thi thăng đai (club-opened exams), Liên hệ, Hồ sơ thành viên, Văn bản (with preview), Quản trị viên (tabs by role). Stand-alone routes: `/xac-nhan/<code>` (certificate QR), `/the/<code>` (athlete / official card QR, valid once the club's fee is confirmed) and `/trao-huy/<tournament>` (podium second screen), also as `?xac-nhan=` / `?the=` / `?trao-huy=`. Round 2 of the brief (2026-12-08) added these features:
- tournament fees (`TournamentFees`);
- individual and team categories;
- A6 cards drawn in `card_painter.dart`;
- `fee_confirmations`;
- the Chủ tịch role.

Workspace packages:
- `ui_kit/` — `UIColor`, `AppTextStyle` (Be Vietnam Pro bundled, `package: 'ui_kit'`), responsive helpers (`isWide` >= 900 sidebar, `isPhone` < 700), widgets `App*`.
- `data/` — models, belts (`kBeltRanks`, `kExamTargetBelts`, `MemberPosition`), `AppException` (Vietnamese messages), `LienDoanRepository` + `SupabaseLienDoanRepository`, exports (xlsx/docx/html/pdf with QR), `SupabaseConfig` (dart-define).
- `presentation/` — `AppState` (ChangeNotifier via `AppScope`; role getters mirror SQL `has_cap`), screens under `lib/screen/`, shared widgets in `lib/widgets/`.
- `supabase/migrations/` — schema, RLS, RPCs, storage. Source of truth for the backend. `supabase/functions/` — `register-coach`, `manage-staff`, `club-staff` (verify_jwt false, they check rights themselves).

## Access model
- Anonymous visitors: tournaments, results, posts, confirmed exams, `federation_info`, board, stats RPCs, `club_directory`, `verify_certificate`.
- Club accounts (since 2026-12-13 club codes no longer make accounts):
  - A Trưởng CLB signs up with the name and phone that a master or the kế toán listed for it (`head_invites`, since 2026-12-15; personal codes sent before still work) and starts without a club.
  - It fills its own profile (`account_profiles`), which a master or the kế toán verifies; only then does it add its clubs.
  - It creates one HLV and one trợ giảng account per club (Edge Function `club-staff`). These three accounts have scope `full`; HLV and trợ giảng fill a profile at their first sign-in.
  - A tournament code gives scope `tournament` (Giải đấu only).
  - RLS via `current_club_id()` / `current_club_scope()`. They sign in with a username (`<username>@karatelamdong.test`, see `loginToEmail`); `club_members.contact_email` is only for contact. A Trưởng CLB may head several clubs (`club_head_links`), working on one at a time: `club_members.club_id` is the current club, `switch_head_club()` changes it, and typed-in clubs wait for a master or the kế toán (cap `club_heads`).
- Staff (`public.admins`): master (max 2, `master_slot`), chu_tich (`president` flag: views and downloads everything, changes nothing), bch, ke_toan, truyen_thong, thu_ky_giai, tong_thu_ky. Capabilities live in SQL `has_cap()`, including `tournament_fees` / `exam_fees`. Files sent by clubs are deleted only by masters (or the sender). Passwords are never stored: masters reset them.

## Working across machines
The user works from several machines, so nothing may live only on one of them:
- **Commit and push every verified change to `main` right away.**
- **Cloud sessions (the user on the phone, Claude Code on the web):** never push to `main`. Work on the session's own branch and push it: `.github/workflows/preview.yml` checks it and serves `presentation/test/preview_branch.dart` (made-up data) at `https://<branch>.karatelamdong.pages.dev`; make that entry open the changed screen, then give the user the link from the run's summary (`gh run view`). Merge into `main` only after the user's "ok". There is no Supabase MCP there: migrations wait for a computer.
- Project status, open items, gotchas and how to save tokens live in @docs/claude-notes.md (loaded every session, keep it short). Finished work goes in `docs/claude-history.md`, migration logs in `docs/claude-migrations.md`: search those two, never read them whole. Commit the notes with the change; per-machine memory is not shared.
- **New machine setup:**
  - copy `env.example.json` to `env.json` and fill it from GitHub → Settings → Secrets and variables → Actions → Variables;
  - the Supabase MCP comes from `.mcp.json` and `.claude/settings.json`; sign in when Claude Code asks;
  - pushing needs that machine's own GitHub access to `ldaiphu/Web-Lien-Doan`.

## Rules
- Reply to the user in Vietnamese. **Code comments in English.**
- **Keep it simple.** Pick the simplest solution that meets the request, reuse existing widgets and helpers before writing new ones, and add nothing that was not asked for. Security, input checks, tests and accessibility are not extras.
- Colors only from `UIColor`, text only from `AppTextStyle`; no hex in `presentation`.
- Never commit secrets (`.env`, `env.json`, keystores, service-role keys, Cloudflare tokens). The Supabase publishable key is public; still pass it via `--dart-define`.
- Every schema change goes into a new file in `supabase/migrations/`; keep RLS on for every table.
- Before reporting done: `flutter analyze` (root) + `flutter test` in `data/` and `presentation/`; for UI changes also `flutter build web --release` and check phone + desktop widths.
- Run locally: `cd presentation && flutter run -d chrome --dart-define-from-file=../env.json`.
- Push: on the original Mac, `GIT_SSH_COMMAND="ssh -i ~/.ssh/id_rsa4 -o IdentitiesOnly=yes" git push origin main` (repo `ldaiphu/Web-Lien-Doan`; push as GitHub account binhhoit, a collaborator; author `binhhoit@gmail.com`). On other machines, a plain `git push origin main` with that machine's credentials. GitHub Actions builds and deploys to the Cloudflare Pages project `karatelamdong`. The site is https://karatelamdong.com (bought through Cloudflare Registrar). `index.html` redirects karatelamdong.pages.dev and www to it, and `siteOrigin()` always prints the .com address in QR codes. The token needs Account → Cloudflare Pages → Edit; it has no DNS edit permission, so DNS changes are made in the dashboard.
