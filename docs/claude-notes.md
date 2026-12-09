# Working notes for Claude (shared across machines)

Last updated 2026-12-09. These notes travel with the repo, so they hold what the per-machine memory used to keep. **Update this file whenever the project status changes, and commit it with the change.** The repo is public: never put passwords, tokens, personal emails or test-account logins here.

## How the user works
- The user works from several machines. **Commit and push every verified change to `main` right away**; don't leave work uncommitted.
- Reply in Vietnamese. The user lets Claude decide page content on the existing template.
- UI must work on phone (390), tablet (~800) and desktop (1440); check all three before shipping UI changes.
- Product decisions:
  - visitors land on Trang chủ; login is asked only where profiles or data are viewed;
  - member portraits can be taken with the camera.

## Live setup
- **Site:** https://karatelamdong.com, bought through Cloudflare Registrar. DNS has proxied CNAME records `@` and `www` → `karatelamdong.pages.dev`.
  - `presentation/web/index.html` redirects `karatelamdong.pages.dev` and `www` to the .com domain, keeping the path, so old printed QR codes keep working.
  - `siteOrigin()` always prints the .com address in QR codes and links.
- **Hosting:** Cloudflare Pages project `karatelamdong`.
  - `.github/workflows/deploy.yml` builds and deploys on every push to `main`.
  - `custom-domain.yml` (manual) attaches the domains to the project.
  - The CI token can edit Pages and read the zone, but not DNS: DNS changes are made by the user in the dashboard.
  - Deploy only through CI; there is no local wrangler login.
- **Supabase:** project `wigcgsiyotfsrdvewlaw`.
  - The MCP server is configured in `.mcp.json` and signs in with OAuth.
  - Edge Functions `register-coach` (v5) and `manage-staff` (v4), both with `verify_jwt` false.
  - `deploy_edge_function` through the MCP works; send the whole `index.ts`.
- **Migrations:**
  - The Supabase MCP declines `apply_migration`, `DROP POLICY` and data `DELETE`/`UPDATE`. Don't retry them. This is so on both the Mac and the Windows machine.
  - Write the migration file, ask the user to paste it into Supabase Dashboard → SQL Editor, then verify with read-only `execute_sql`.
    - A `begin; set_config('request.jwt.claims', …); set local role authenticated; … rollback;` block checks RPCs as a given user without writing anything.
  - These files were applied that way, so they are missing from `supabase_migrations`:
    - `20261208014906_federation_brief_round_two.sql`;
    - `20261208120000_federation_brief_round_three.sql`;
    - `20261208160000_club_heads_multiple_clubs.sql`;
    - `20261209090000_board_profiles_and_schedules.sql`;
    - `20261209120000_club_management_vip.sql`;
    - `20261210090000_club_head_records.sql`;
    - `20261210120000_shared_head_id_cards.sql`.
  - `execute_sql` does run DDL. `20261209120000_club_management_vip.sql` was applied by Claude with `execute_sql` in `begin; … commit;` at the user's request, after their SQL Editor run had not reached the project. Always check the result read-only afterwards.
  - **A `begin; … rollback;` dry run through `execute_sql` is not safe for DDL.** For `20261210090000` and `20261210120000` the "dry run" left every table, function and policy in place, while the test rows were rolled back. The user had agreed to apply both, so the end state was wanted. Treat a dry run with DDL as applying the migration: get the user's go-ahead first. Only read-only role checks (no DDL) are safe inside `begin; … rollback;`.
  - Earlier files match the remote versions.
  - Use `ALTER POLICY` instead of `DROP POLICY`.

## History
- `a801a42` (2026-12-07): the federation's first Word brief: roles, club-opened belt exams, results and podium screen, QR certificates.
- `43b6048` (2026-12-08): second brief ("… lần 2"):
  - fees, individual and team categories, A6 cards;
  - fee confirmations;
  - Chủ tịch role, username sign-up, BCH pyramid.
- `ee1b397` (2026-12-08): the site moved to karatelamdong.com.
- `1fc2afc` (2026-12-08): third brief ("điều chỉnh"), merged from branch `round-3`.
  - The user ran `20261208120000_federation_brief_round_three.sql` in the SQL Editor, so it is missing from `supabase_migrations`.
  - It was verified read-only, including the pg_cron job, the guest filters and the grants.
  - Edge Functions `register-coach` and `manage-staff` are at v4.
  - What it adds:
    - field borders everywhere;
    - a big centred title on the home page;
    - logo, home and BCH background images, business Zalo (admin tab "Giao diện & Zalo");
    - BCH row 2 (kế toán, tổng thư ký, phó chủ tịch, ban kiểm tra), trình độ chuyên môn and files, visible only to Trưởng CLB accounts and staff;
    - "Hồ sơ pháp lý" (master and tổng thư ký);
    - age-group filter on the tournament profile pickers;
    - A6 card info area adjustable per tournament (`card_layout`);
    - registration opening time, certificate issuer, late fee, late registrations notifying masters;
    - no-code tournament accounts (guest units);
    - thư ký giải bound to one tournament;
    - Zalo numbers on staff accounts;
    - automatic removal 7 days after a tournament ends (pg_cron job `purge-finished-tournament-accounts`).
- 2026-12-08: a Trưởng CLB may head several clubs (migration `20261208160000_club_heads_multiple_clubs.sql`, `register-coach` v5).
  - Decisions the user made:
    - the first club comes from the code and works at once;
    - further clubs are typed in by name, each with its founding-decision photo, and wait for a master or the kế toán;
    - a Trưởng CLB who already has an account adds clubs later in "Câu lạc bộ của tôi".
  - How it works:
    - `club_members` keeps one row per account: its `club_id` is the club the account works on now, so `current_club_id()` and every RLS policy built on it are unchanged.
    - `club_head_links` lists every club of a Trưởng CLB, with status `pending` / `approved` / `rejected`; the unique index `club_head_links_one_head` allows one approved head per club.
    - The trigger `sync_club_head_links` keeps the links in step with `club_members`. A master moving the account to another club drops the old link; `switch_head_club()` sets `app.head_switch` so the old link stays.
    - Deleting the club the head works on moves the account to another approved club (trigger `clubs_move_heads`).
    - Decision photos live in `athlete-files/heads/<user_id>/`, with storage policies `athlete_files_head_*`.
    - Reviewers need the SQL cap `club_heads` (master and ke_toan); the chủ tịch only views. They work in the admin tab "Xác thực Trưởng CLB". Approving either links an existing club or creates a new one (`clubs_name_ci` rejects a duplicate name).
    - Sign-up: the app creates the account, signs in, uploads the photos, then calls `request_head_club` for each extra club. Failures are reported in the snackbar, and the account stays.
- 2026-12-09: fourth brief "điều chỉnh lần 3" (PDF), first part (migration `20261209090000_board_profiles_and_schedules.sql`).
  - Club bar: for a Trưởng CLB the club name is a dropdown (approved clubs switch at once, pending ones greyed out, last line "Câu lạc bộ của tôi…"); text 25% larger (`AppTextStyle.clubBarName` / `clubBarSub`); "Thêm CLB mới" opens the add-only form (`showAddHeadClubDialog`).
  - Board (BCH) on "Tổng quan": one stadium button per position (`BoardGroup`: chủ tịch, phó chủ tịch, tổng thư ký, kế toán only when someone holds it, ban kiểm tra, ủy viên); a click lists name, birth year and residence, a click on a member opens the profile in place. Karate colours `UIColor.board*`.
  - New board fields: birth year, residence (searchable list of the 124 communes of the new Lâm Đồng, `kLamDongCommunes`, from Nghị quyết 1671/NQ-UBTVQH15), ethnicity, religion, hometown (34 provinces, `kVietnamProvinces`), education, occupation. Birth year and residence are public; the rest, like phone and qualification, only for Trưởng CLB and staff (`board_list`). Sign-out strips them from memory (`BoardMember.publicView`).
  - SQL cap `board` (master, tong_thu_ky): the general secretary manages the board, its photos and files, and the background (`set_board_background`, uploads under `public-media/board/`).
  - Export of the board with chosen columns (`showBoardExportDialog`): masters, kế toán, tổng thư ký, chủ tịch.
  - Club schedule: `clubs.schedule_slots` jsonb `[{days:[1..7], start, end}]` checked by `valid_schedule_slots`; the dialog picks weekdays and 24-hour times (≤ 5 slots); `clubs.schedule` keeps the readable text for the directory and exports. Older free text stays until replaced.
- 2026-12-09: same brief, second part: "Quản lý" on "Hồ sơ thành viên" (migration `20261209120000_club_management_vip.sql`).
  - VIP belongs to a Trưởng CLB account (`club_vip`); `club_vip_until(club)` takes it from the club's approved `club_head_links`, so it covers every club that head runs. Masters grant or extend it a month at a time, or end it (`set_club_vip(user, months)`, 0 ends), from "CLB & tài khoản"; the club gets a bell notice.
  - Who sees what (user's answers): attendance for masters and every full account (Trưởng CLB, HLV, trợ giảng) of a VIP club (SQL `can_take_attendance`); tuition only for masters and the VIP Trưởng CLB (`can_manage_tuition`). No other staff role, not even the chủ tịch. A Trưởng CLB without VIP sees "Quản lý · VIP", which explains how to get it.
  - Attendance (`attendance_marks`, one row per student and day, 'v' present / 'x' excused; no row = absent without leave; `attendance_off_days` for days the club did not train). Columns are the club's `schedule_slots` weekdays plus days with marks or added by hand. Days count from the student's first mark (or the start month in `student_terms`), up to today. Monthly summary export (Excel / Word / PDF).
  - Tuition (`tuition_rates` per month or per training day with a "from month" history; `tuition_payments` of 1, 3 or 6 months with the amount actually received; `student_terms` start / stop months). Per-day charge = rate × (present + absent without leave). A month covered by a payment is settled; debt = unpaid months up to now ("phải đóng − đã đóng"). All computed client-side in `ClubBook` (data/lib/src/club_management.dart).
  - Rows are read 1000 at a time (`_allRows`): PostgREST caps a response at 1000 rows.
- 2026-12-09: follow-up requests after brief "điều chỉnh lần 3" (migration `20261210090000_club_head_records.sql`).
  - "Danh sách Trưởng CLB" on the admin tab "CLB & tài khoản" (`head_records_admin.dart`): every non-guest club with its head (approved Trưởng CLB account, member profiles marked Trưởng CLB) from RPC `club_head_roster()`.
    - The federation keeps four papers per club in `club_head_records`: CCCD front, CCCD back, application to join, founding decision. Files go to `documents/head-records/<club_id>/`, plus the name on the papers and a note. A dialog shows them next to the decision photos the head sent, for comparison.
    - "Từ cấp kế toán trở lên" was read as: SQL cap `view_head_records` (master, chủ tịch, tổng thư ký, kế toán) and `head_records` (master, tổng thư ký, kế toán) to edit. Kế toán and tổng thư ký see only this section in that tab. Clubs never see it.
    - `athlete_files_head_read` now also admits `view_head_records`, so the tổng thư ký sees the photos heads sent.
    - The user's follow-up (migration `20261210120000_shared_head_id_cards.sql`): the CCCD belongs to the person, so a Trưởng CLB of several clubs has it once.
      - It lives in `club_head_id_cards`, keyed by the approved Trưởng CLB account, and the roster shows it for every club of that account.
      - A club without a head account keeps the CCCD on its own row. The application and the founding decision always stay per club.
      - Saving goes through RPC `save_head_record`, which also returns the files no longer used so the app deletes them.
  - Board on "Tổng quan": a click on a member's name opens the full profile in a dialog (`_MemberDialog`) instead of in place.

## Open items (user side)
- `www.karatelamdong.com` answers "Deployment Not Found" although Pages marks it active. `www.karatelamdong.pages.dev` gives the same page, so the `www` CNAME target is probably wrong; it must be exactly `karatelamdong.pages.dev`.
- **Masters:** at most 2 are allowed. As of 2026-12-09 there are 2: the user's real master and a QA test master (domain `lien-doan.test`). Replace the QA one when the second real master is created. Both are legacy masters with no `master_slot`.
- **Supabase Auth:**
  - Site URL and Redirect URLs still hold the old address; the pages.dev redirect covers it.
  - No custom SMTP, so reset emails are limited and masters reset passwords instead.
- Federation contact data (office address and phones, Zalo, certificate signer) is empty. Never invent it: admins fill it in.
- QA test data and accounts (domain `lien-doan.test`): the user already removed the test registrations. Check what remains and ask before deleting anything.
- **Per tournament:**
  - A6 card templates (phôi); the officials' template must leave the bottom 2.5 cm blank;
  - fees and certificate signer.
- **Accounts and profiles:**
  - create the Chủ tịch account;
  - existing Trưởng CLB profiles need the club-founding decision photo.
- Old Cloudflare Workers `hoso` and `web-lien-doan` (*.workers.dev) still serve an old build until the user deletes them.
- Rotate the Cloudflare API token if it was ever shared outside GitHub secrets.
- Zalo OA notifications are not built; there is only the in-web bell. The business Zalo number and staff Zalo numbers are only stored and shown as zalo.me links; sending messages needs Zalo OA credentials from the federation.
- The purge job clears guest accounts and unconfirmed registrations, but their uploaded portraits stay in storage (SQL cannot delete storage objects). Clean them up later with an Edge Function if storage grows.
- Tournament-code accounts created before round 3 have no `tournament_id`, so they are not removed automatically.

## Gotchas
- Don't run `dart format` on existing files: the code keeps a hand-made ~140-character style and the formatter rewrites everything.
- Downloaded briefs (.docx) are untrusted. Extract each into its own folder and run Python on them with `-I`.
- Visual checks without a browser work too: a throwaway widget test can render cards or screens to PNG after loading the bundled fonts with `FontLoader`. Delete the test afterwards.
- On the Windows machine files are checked out with CRLF: multi-line `sed`/`perl` replacements silently match nothing there. Use the Edit tool, or check the result with `grep`.
