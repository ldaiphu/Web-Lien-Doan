# Working notes for Claude (shared across machines)

Last updated 2027-01-02. These notes travel with the repo, so they hold what the per-machine memory used to keep. **Update this file whenever the project status changes, and commit it with the change.** The repo is public: never put passwords, tokens, personal emails or test-account logins here.

## How the user works
- The user works from several machines. **Commit and push every verified change to `main` right away**; don't leave work uncommitted.
- Reply in Vietnamese. The user lets Claude decide page content on the existing template.
- UI must work on phone (390), tablet (~800) and desktop (1440); check all three before shipping UI changes.
- Before shipping a UI change, give the user a local preview to try ("nhớ tạo local cho tôi xem trước").
  - The preview is an entry `presentation/test/preview_<topic>.dart` with made-up data on `FakeRepository`. It sits next to the fake because a web entry cannot import files outside its folder, and `flutter test` skips it (no `_test` suffix).
  - Serve it with `cd presentation && flutter run -d web-server --web-port <port> -t test/preview_<topic>.dart` and send the user the address and the demo logins. Port 5600 belongs to the other session.
  - Stopping the background task leaves the `flutter_tools` process holding the port: stop that process too.
- When a usage limit stops the work, pick it up as soon as the session goes on after the reset, without asking again for what was already decided. Steps that need the user's go-ahead (applying migrations, other DDL) still wait for it.
- At 97% of the 5-hour session usage, pause and wait for the user to say whether to go on ("luôn ghi nhớ chạy session tới 97% là tạm ngưng chờ tôi ra lệnh tiếp tục hay không", 2026-12-13). Overage is off for the account, so at 100% the work just stops.
  - In the VS Code extension Claude can't see the percentage. A test status line never ran there, the transcript records the limit only once a request is refused, and hooks get no usage data. So stop at once on any usage warning, and on long tasks report after each step so the user can stop the work.
  - The terminal CLI gives its status line `rate_limits.five_hour.used_percentage`. There, a status line that saves it and a PreToolUse hook that asks before tools at ≥ 97% could enforce the stop, if the user wants it.
- Texts for clubs and members don't say that the admin can see, edit or step in (the user, 2026-12-29: "không cần ghi admin liên đoàn có thể xem, sửa hoặc can thiệp"; the admin is the founder, not the executive board). Say what is true for others instead ("khách vào web không xem được"), and never claim that only the club can see something. Steps the federation does (verifying, approving, fees) and texts for staff stay as they are.
- Guides and reports for the user (2027-01-02): **PDF only** ("chỉ giữ file pdf"), file names in Vietnamese **with their accents** ("đặt tên file có dấu"). On the Windows machine they are in `D:\Tài liệu và hình ảnh\2. Website - báo cáo, hướng dẫn`, and every rename or deletion there goes in `Nhật ký di chuyển.csv`.
- A PDF that introduces new features **always says "Đang thử nghiệm"**, on the cover and on every page (the user, 2027-01-02: "pdf giới thiệu tính năng mới luôn có ghi chú đang thử nghiệm"). Add new features to `presentation/tool/feature_intro/`.
- Product decisions:
  - visitors land on Trang chủ; login is asked only where profiles or data are viewed;
  - member portraits can be taken with the camera.

## Saving tokens
The user asked for this on every machine (2026-12-29). This file is loaded into every session: keep it short (under about 45 KB).
- **Where notes go:** only rules, work in progress, open items and gotchas belong here. A finished feature goes at the end of `docs/claude-history.md`, a migration's log at the end of `docs/claude-migrations.md`, both in a few lines. Never add an `@` import of those two files.
- **Reading:** find the place with grep first, then read that part only. Never open the two files above, or other big files, whole. Limit long command output (`head`, `tail`, a filter).
- **Before changing a feature**, grep `docs/claude-history.md` for its screen, widget key or function: it holds the user's earlier choices.
- **Work:** run the tests of the changed part while working and the full checks of `CLAUDE.md` once before reporting. No subagents unless the user asks. Keep replies short.
- **Remind the user** when it helps: `/clear` or a new session for a new subject, Sonnet through `/model` for small changes (texts, colours), small related requests in one message, `/context` to see what takes room.
- **Tools looked at on 2026-12-28 (from their documents, not tried):** OmniRoute: don't use it (account and members' data at risk). Ponytail: not needed, its idea is the "Keep it simple" rule. Graphify: worth a try on a copy of the project first. Each extra MCP server or plugin costs tokens too.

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
  - On the **Pro plan** since 2027-01-01 (100 GB storage, 8 GB database, daily backups). "Tình trạng web" counts against 100 GB.
  - The MCP server is configured in `.mcp.json` and signs in with OAuth.
  - Edge Functions `register-coach` (v8), `manage-staff` (v6), `club-staff` (v1) and `mat-accounts` (v1), all with `verify_jwt` false.
  - `deploy_edge_function` through the MCP works; send the whole `index.ts`.
- **Migrations:**
  - The Supabase MCP declines `apply_migration`, `DROP POLICY` and data `DELETE`/`UPDATE`. Don't retry them. This is so on both the Mac and the Windows machine.
  - Write the migration file, ask the user to paste it into Supabase Dashboard → SQL Editor, then verify with read-only `execute_sql`.
    - A `begin; set_config('request.jwt.claims', …); set local role authenticated; … rollback;` block checks RPCs as a given user without writing anything.
  - The log of every migration (how it was applied and checked, and which are missing from `supabase_migrations`) is in `docs/claude-migrations.md`.
    - **New tables get no privileges by default here**: `authenticated` could not even SELECT `athlete_loans` until the grant. Give each new table `grant select … to authenticated` (and `all` to `service_role`), and revoke RPCs from `public, anon` when visitors don't need them.
  - **Before redefining `has_cap` (or any shared function), copy the live body with `pg_get_functiondef` right before applying, and recheck it afterwards.** Two sessions work on this project at once: tell each other before applying anything.
  - Per-account checks with `set_config('request.jwt.claims', …)` give every row the same answer unless the claims are set and the checks run in one lateral subquery per row: `cross join lateral (select <checks> from (select set_config(…, true) as s offset 0) z)`. Add `auth.uid() = user_id` as a check of the check.
  - `execute_sql` does run DDL. `20261209120000_club_management_vip.sql` was applied by Claude with `execute_sql` in `begin; … commit;` at the user's request, after their SQL Editor run had not reached the project. Always check the result read-only afterwards.
  - **A `begin; … rollback;` dry run through `execute_sql` is not safe for DDL.** For `20261210090000` and `20261210120000` the "dry run" left every table, function and policy in place, while the test rows were rolled back. The user had agreed to apply both, so the end state was wanted. Treat a dry run with DDL as applying the migration: get the user's go-ahead first. Only read-only role checks (no DDL) are safe inside `begin; … rollback;`.
  - Earlier files match the remote versions.
  - Use `ALTER POLICY` instead of `DROP POLICY`.

## Rules learned from past work
Details are in `docs/claude-history.md`.
- **Never in the repo, tests or previews:** the federation's forms and briefs with real names, stamps or signatures, lists of real children, SET files with real names, real sponsors' brands. The site never draws a stamp, and never makes up a name or a contact.
- **Lists:** PostgREST returns at most 1000 rows and says nothing about the rest: read lists that can grow with `readAllRows`; show long ones with `PagedItems` / `PagedTable`.
- **RLS:** a read policy must not call a function per row: use `(select f())` or `= any ((select ids_f())::uuid[])`. Helpers used as `if not f(…)` must never return NULL (`coalesce(…, false)`).
- **Papers:** a new sentence in an official paper goes in `FormPassage` (`form_wording.dart`), never change an id. Text entering a PDF goes through `composeVi`. Be Vietnam Pro has no "→", "›", "≤" or "⋯".
- **Pages:** a new page uses the `KeepOnBack` mixin; code that sets `page` directly calls `history.replace(pagePath(page))`. A new `admin` notification needs its tab in `adminTabOf`.
- **Models:** `AppState.saveBoardMember` copies every field: add new ones there. Fields saved by their own method (judges, seeds, medal tally …) stay out of `toJson`.
- **Dialogs:** a dialog with a `TextEditingController` disposes it in its own `State`. Steppers read the current value at the tap.
- **Previews and guides:** restart a preview after changing what it shows. When a screen in a picture guide changes, tell the user that guide is out of date.
- **Birth dates:** certificates, cards and age groups use `birthYear`. Eight live profiles may have a wrong year from the old Excel bug (the user has the list): fix them before their files are imported again.
- **Results:** hidden from everyone but masters 7 days after a tournament ended; any clean-up of guest units must keep every figure of the tournament.

## In progress
- VIP plans and the website fee for clubs' tournaments (the user, 2027-01-01), live since 2027-01-02, both switches off until a master turns them on; the receiving account is still to be entered by a master.
  - `VipPlan` (`club_management.dart`): Gói 1 (attendance, tuition, belt exam fees) 119,000 / 109,000 / 99,000 VND a month for 1 / 6 / 12 months, Gói 2 (adds "Kho ảnh") 139,000 / 129,000 / 119,000. Masters pick plan and months in `showVipGrantDialog`; clubs see the features (`VipFeatureList`) and, with the switch on, the prices under "Quản lý · VIP". A new plan holds at once for the time left too. Photos left from Gói 2 can still be seen and deleted on Gói 1.
  - "Tờ trình xin tổ chức giải" asks whether the club uses the federation's website: the fee has 3 levels by expected athletes: up to 100 200,000, up to 300 500,000, above 1,000,000 VND (the user, 2027-01-01: "cho 3 mức phí và admin có thể điều chỉnh được"). The server keeps it on the request (`web_fee`). "Không" = no tournament to create on the site.
  - QR payments (the user, 2027-01-01: "tự tạo mã QR theo stk admin cấp khi lựa chọn, clb CK xong gửi bill cho admin"): masters enter one account in the admin tab "VIP & phí web" (`web_fees_admin.dart`); a Trưởng CLB picks plan and months in "Quản lý · VIP" (or "Gia hạn VIP"), a club pays the website fee from its request ("Đóng phí web"); both see the QR code and send the bill (`web_payments.dart`, bucket `web-bills`). A master's "Đã nhận tiền" starts the VIP. Direct sales ("Kích hoạt VIP", "Đã thu phí web") go in the same book, with sales by month, VIPs ending within 30 days and an export. Kept apart from "Thu chi" until the user says whose money it is. Another plan while VIP runs only through a master. All prices are in the table `web_prices`, changed by masters in "Sửa bảng giá" (`WebPrices`); two switches there (`vip_open`, `tournament_open`, off at first; the user: "thêm nút bật tính năng mua VIP") show clubs the plans and the tournament fee or hide them; the amount on the QR code is the one recorded, with a note when it differs from the list.
  - Preview: `test/preview_vip_plans.dart` (port 5607).
- Working from the phone: live since 2027-01-01 (details in `docs/claude-history.md`). Branch previews at `https://<branch>.karatelamdong.pages.dev` on demo data; a cloud session works on a branch and merges only on the user's "ok".
- "Kho ảnh" for VIP clubs: live since 2027-01-01, 2 GB per VIP account (`club_photo_quota()`); details in `docs/claude-history.md`. VIP price plans: live, see above.
  - The privacy policy, live with it (the user: "khi tạo tài khoản là đồng ý với các chính sách này"), `widgets/privacy_policy.dart`: opened from the sign-up, the profile of HLV and trợ giảng, and the foot of the menu. It must stay true: change it with the access rules, the storage provider or how long data is kept.
- "Văn phòng AI", the user's 3D office for making short videos, is a separate project and is not in this repo (which is public). To go on with it on the desktop computer (the user, 2026-12-29): the user copies `van-phong-ai-mang-sang-may-ban.zip` from `D:\QuangTrung` on the laptop, unpacks it, opens that folder in VS Code and starts from its `GHI-CHU.md`, which holds the setup, how it works and the open questions.
- "Võ Đường Số" (was "Sổ Võ Đường", then "DojoVN"): the member, attendance and tuition pages rented by the month to clubs outside the federation (the user, 2026-12-25: "có thể làm theo cơ chế thu phí cho các CLB ngoài liên đoàn không?", then "làm thử với tên miền miễn phí nào đó cho tôi xem"). Only a try-out so far.
  - Address since 2027-01-02: https://voduongso.pages.dev (Cloudflare Pages project `voduongso`, noindex; the user chose the address, then the name). The projects `sovoduong` and `dojovn` keep old builds until the user deletes them.
  - **Its own private repo since 2027-01-02** (the user: "tạo 1 repo mới cho trang voduongso cũng như tạo folder lưu riêng cho nó ở ổ D"): `ldaiphu/voduongso`, the history of `club-rental-demo` as its `main`, only its own workflow (deploys `voduongso` on a push to `main`; with its own repo secret `CLOUDFLARE_API_TOKEN`, added by the user on 2027-01-02). Folder on the Windows machine: `D:\voduongso`. Work on it there from now on. The branch `club-rental-demo` here and the worktree `D:\club-rental-demo` stay until the user deletes them; never merge that branch: it strips the federation from shared screens.
  - Made-up data in memory (`FakeRepository`), no Supabase, reset on reload. `presentation/test/club_rental_demo.dart`, `test/club_rental/`, test `club_rental_test.dart`.
  - It shows the landing page, the club's pages, the plans with a sample QR code, what an expired club sees (read-only, export still open, attendance and tuition locked) and the operator confirming payments. The prices (99,000 / 199,000 / 349,000 VND a month, 10 % and 20 % off for 6 and 12 months) are Claude's examples.
  - Since 2027-01-02 also tournaments, certificate and card checks by the unit, and belt exams (fees, judge links, groups, the result screen).
  - The combined exam fee and tuition and the later changes of the exams go there through the session that works on it (the user, 2027-01-02: "giao việc voduongso cho bên kia").
  - Waiting for the user: price per club or per student, who receives the money, Karate only or other martial arts too, a paid domain. Claude advised a separate Supabase project, and asking an accountant or lawyer about charging fees and children's data first.
- Electronic scoreboards for kata and kumite (the user asked on 2026-12-14 whether the site could have them, after "read the karate rules").
  - Read: the WKF Kata rules 2026 (wkf.net) and the WKF Kumite rules 2024; the 2026 Kumite PDF on wkf.net answered with a placeholder image, so its changes come from a news summary (no kicking a fallen opponent, video-review buttons for 1/2/3 points). A national federation may adapt the rules if its tournament bulletin says so (Kata art. 9, Kumite art. 17).
    - Kumite: Yuko 1 (tsuki/uchi), Waza-ari 2 (chudan kick), Ippon 3 (jodan kick, or a technique on a fallen opponent); 3 min seniors and U21, 2 min cadets and juniors, 1.5 min under 14, clock stops at each "Yame", buzzer at 15 s left; win by an 8-point lead, more points at time-up, then Senshu (lost for an avoidance penalty in the last 15 s), then more Ippon, more Waza-ari, then Hantei; penalties Chui 1–3, Hansoku-chui, Hansoku, Shikkaku; teams by bouts won, then points, then an extra bout; elimination with repechage, two bronzes.
    - Kata 2026: one-on-one AKA / AO; each judge scores both 5.0–10.0 in 0.1 and votes for the higher; majority of 5 (elimination) or 7 judges wins; points are not totalled or shown; flags (5 judges) when no electronic system; 35 s from the call to the first move; team medal bouts add Bunkai, 5 min in all; elimination with repechage; Kiken gives the opponent 4 votes.
  - Proposed, in order: (1) the medal standings, done (`docs/claude-history.md`); (2) a kumite scoreboard and flag-judged kata on one computer (control window + big-screen window synced like the podium screen, so it works without internet); (3) draws and brackets with results filling "Kết quả & trao huy chương" by themselves; (4) kata judges scoring on their phones (needs Wi-Fi or 4G, Supabase Realtime). Saving bouts needs a migration: ask first.
  - Before step 2, ask the user: plain WKF rules or the federation's own adaptations (bout length per age group, kata by flags or by points), and how many computers and screens each mat has.
- "Màn hình tổ cân" (weigh-in tablets by link, signer's card checked): live since 2027-01-02, details in `docs/claude-history.md`. Live scanning was not confirmed on a real iPhone or Android; "Chụp ảnh mã QR" is the fallback.
- "Link cho giám khảo" (belt exams marked by each judge on a phone, averaged into "Bảng chấm thi"; each judge marks the parts given, a master allows each exam): live since 2027-01-02, details in `docs/claude-history.md`. Picture guide: `tool/exam_judge_guide/exam_judge_guide_test.dart` (PDF with groups and the result screen; a tablet version with `--dart-define=EXAM_JUDGE_GUIDE_TABLET=true`, the kit's `Guide(tablet: true)` frame); rebuild it when these screens change.
- Draws and brackets and the scoreboard: **live since 2026-12-30** (migration `20261229100000_tournament_brackets.sql` applied by Claude with `execute_sql` at the user's "làm thay tôi"). Details in `docs/claude-history.md`. Each tournament chooses "Bốc thăm bằng SET" (default; SET's sheets are the official ones, the animation on screen 2 is only for show) or drawing on the site.
  - "Thư ký sàn" and the SET-style scoreboard: live since 2027-01-02 (migration `20270108090000_mat_secretaries.sql`, Edge Function `mat-accounts`). Medals from a bracket never replace a hand-entered result without a manager's yes (`tournament_results.from_bracket`).
- Data from vietnamkarate.net in member profiles (the user, 2027-01-02: "xem có thể tích hợp cách giấy chứng nhận, mã QR xác nhận và thành tích vđv vào hồ sơ thành viên"). **Waiting for that site's owner:** the user wants it read automatically ("tôi chờ bên đó đồng ý để tự động lấy thông tin từ trên đó aplly vào hồ sơ thành viên", 2027-01-02). Build nothing and read nothing from it by program until the user says they agreed.
  - There (public pages only were read): certificates of the national coaches' course are checked by number at `/taphuan/xacthuc.php?so=<number>` (the page names "Bộ môn Karate - Cục Thể dục Thể thao Việt Nam"; only a number that does not exist was tried). Athletes' pages `ho-so-vdv.php?id=&source=` show medals since 2023 and sport titles with their decisions; the search takes a name, not a unit. No API and no terms for reuse found.
  - Needed from them: written consent, an API or a regular data file for Lâm Đồng only, a lasting code per person with the full birth date (names repeat), and for each certificate its number, date and whether it still holds.
  - Then: match by name, birth date and unit, a person decides when it is not one clear match, and the source is shown in the profile. The privacy policy has to name this source.
- **Queued, in this order.** The user asked to be reminded once the decision template is done ("nhắc lại tôi sau khi việc này xong"); the decision shipped on 2026-12-13 (`docs/claude-history.md`) and the user was reminded then. Report when each item is done and wait for the user's confirmation before starting the next ("mỗi gạch đầu dòng xong thì báo tôi để confirm").
  - **Remind the user on Thursday 2026-12-17** ("các việc này hãy nhắc tôi vào thứ 5 tuần này", said on Sunday 2026-12-13): quick fixes 1–8 and suggestions 9–15 of item 1 are live (12 since 2026-12-14); item 2 is not started. A session-only reminder was also set, which is lost if that session ends.
  1. Use the site as a user would ("vào vai trò User", every role: visitor, Trưởng CLB, HLV, the staff roles) and give suggestions that would make it easier to use.
     - Done 2026-12-13, on the preview data. The suggested order was 1–8, then 9, 10 and 13, before the video.
     - The user said "tiep tuc di": quick fixes 1–8 shipped on 2026-12-13, then 9 ("Đăng ký theo bảng") the same day (`docs/claude-history.md`). Next is 10, then 13, each after a local preview as always.
     - Split between the two sessions on 2026-12-13 ("chia các việc còn lại thành 2 để làm bên kia luôn cho tôi"). Each session previews each item locally, reports it to the user and waits for the OK before pushing; rebase on `origin/main` right before each push.
       - Session "Video hướng dẫn sử dụng web" (preview port 5604): 10, 11 and 15 (live), then item 2 (the video) once every UI item is live. It owns `admin_page.dart`, `admin_todo.dart` and `ui_kit/lib/src/text_style.dart`.
       - Session "Thư mục memory claudecode" (preview port 5601): 13, 14 and 12 (all live), in that order (sign-up, then the Trưởng CLB profile, then tournament admin). It owns the sign-up form in `widgets/common.dart`, `own_profile.dart` and `tournament_admin.dart`.
     - Quick fixes (done):
       1. "Quên mật khẩu" sends emails that username accounts never get: make "Nhắn Zalo admin" the main action, and tell HLV and trợ giảng to ask their Trưởng CLB.
       2. The club bar shows the login as `<username>@karatelamdong.test`: show the username only.
       3. The floating "Liên hệ nhận mã Trưởng CLB" button still shows when signed in, and covers content on phones.
       4. "Tổng quan": hide board positions with 0 people and empty sections, and put "Tra cứu thành viên" first.
       5. Fill in the phone in a new Trưởng CLB's profile from the sign-up.
       6. Attendance: an "Đặt lịch tập" button right there, and the tab "Quản lý võ sinh" renamed "Điểm danh".
       7. The three stat cards of "Hồ sơ thành viên" stack on phones: make them compact.
       8. Hide "Quản trị viên" from visitors.
     - Bigger changes:
       9. A registration grid (athletes × categories). Done: "Đăng ký theo bảng".
       10. A "Việc cần xử lý" panel on the admin page. Done.
       11. Wrap the 9 admin tabs instead of scrolling them sideways. Done.
       12. Tournament admin: the list first, and a "Tạo giải đấu" form in steps. Done.
       13. Sign-up: the code first, then the name and phone filled in from the invite. Done.
       14. The Trưởng CLB profile in steps, with "Lưu tạm". Done.
       15. Small 11 px grey text: raise it to 12–13 px with more contrast. Done.
  2. One full guide video for the federation's users, made with the apps on the Windows machine (`presentation/tool/guide_video/`). Tell the user which apps to download if they would make the video better ("cần ứng dụng nào để tối ưu video thì báo để tôi tải về"), for example a Vietnamese voice for narration.
     - Started 2026-12-22. The user chose a series of short lessons, a Vietnamese voice and both layouts ("cả 2 kiểu": every lesson for desktops and for phones).
     - Rearranged the same day for federation clubs ("làm riêng cho CLB liên đoàn không cần đánh số bài"), in the user's order: 1 account and profile of the Trưởng CLB, 2 HLV and trợ giảng accounts (adding the club first), 3 members, 4 belt exams, 5 athletes from profiles with "Đăng ký theo bảng", a team from profiles and the club's officials from profiles, then fee, signed list and cards, 6 results (medal standings, results by category, the medal in the athlete's profile), 7 the tournament account of a unit outside the federation (for the "Giải đấu" page's `tournament_guest` videos).
       - The videos carry no lesson numbers: the pages read "VIDEO HƯỚNG DẪN SỬ DỤNG WEBSITE" (`guideVideoHeading`) and the lesson's name, the desktop margin "BƯỚC" under the step number; the files are named by the lesson alone. `g.lesson(n, …)` keeps `n` only to number the folders under `_frames`.
       - "Master" reads "admin Liên đoàn" in every guide's own text (videos and the Trưởng CLB, kế toán and thư ký giải picture guides). The kế toán reads "Văn phòng Liên đoàn" in the videos and the picture guides, as on the site since 2026-12-22; the office guide is now "Hướng dẫn công việc của Văn phòng Liên đoàn". Each video also has its slides as a PDF next to it, saved from its .pptx with PowerPoint. The site's own screens still say "Master" where they do (the "Quyền truy cập" dialog, for one).
     - How: `Guide(layout:)` with `--dart-define=GUIDE_VIDEO=phone|desktop` makes `club_head_guide_test.dart` (1–4) and `tournament_guide_test.dart` (5–7: `_videoClubEntries`, `_videoResults`, then its account part) write lessons (`g.lesson`, `g.saveVideo`) instead of guide pages; the tournament guide's guest-unit athlete and official parts stay picture-only.
       - Desktop frames: the site at 1280 × 720 taken at 1.2×, on a dark page with the step number on the left and the text below. Phone frames: the picture guide's page. `g.nav` / `g.signInButton` / `g.openDrawer` follow the layout.
       - The voice reads `guideSpeech(title. text)`, or the shot's `say:`; `guideSpeech` reads CLB, HLV, CCCD, A6, QR and the site's name in words.
     - `tool/guide_video/make_videos.ps1 -Out <folder>` renders both guides in both layouts, then `build_lesson.ps1` speaks each line, puts it on its slide in PowerPoint (`AddMediaObject2` off the slide + effect 83) and exports MP4 + .pptx.
     - The voice: "Microsoft An", a man (`build_lesson.ps1 -Engine windows`, the default), installed with `Add-WindowsCapability -Online -Name Language.TextToSpeech~~~vi-VN~0.0.1.0`, elevated. The user asked for a woman's voice, then went back to the man's the same day ("sửa lại thành giọng nam đi").
       - The female voice stays available as `-Engine piper`. Windows has no Vietnamese woman's voice, and Edge's online HoaiMy now needs a protection token meant to keep other software out, which Claude did not get around. So the user picked Piper (offline) from four samples: voice vais1000 (medium, 22 kHz).
       - `setup_piper.ps1` downloads Piper 1.2 for Windows and the voice into `D:\Tools\piper` (else `%LOCALAPPDATA%\piper`), where `-Engine piper` looks. The voice was made for Piper 1.5: the copy `*-p12.onnx.json` leaves out its five two-letter phonemes, so "ai, ao, ay, ây" may sound slightly off.
       - Piper gets each line through a UTF-8 file (`cmd /c … < file`): a PowerShell pipe would turn the Vietnamese into "?".
     - Built on 2026-12-22 with "Microsoft An": the 14 videos, 0:59 to 3:42, 9 to 41 MB (under the 50 MB limit), with their .pptx, in the Windows Desktop folder "Video huong dan su dung website" ("May tinh", "Dien thoai"). The user has since deleted them from the computer (the last five on 2027-01-02): build them again when asked. The user uploads them to "Video hướng dẫn" themselves ("video lưu ra ngoài desktop tôi sẽ tự tải lên"). The first 16 (numbered) are in each layout's "Ban cu" subfolder; the female-voice build was replaced.
     - Rebuild after UI changes on these screens: `make_videos.ps1 -Out <folder>` (about 15 minutes for all 14; `-Lessons` and `-Layout` narrow it).

## Open items (user side)
- The two blank certificate form pictures were on live by 2026-12-22 (`certificate_forms` had 2 with a picture).
- The live exam "test" (a trial, 8 candidates) is open for grading again, with the 8 profiles at their belts before it. The user re-marked the results right after (7 Đạt, 1 Thủ khoa, from the grading window) and has not updated them into profiles again.
- Guide videos: none is on the site. On 2026-12-13 the user had the two lessons of 2026-12-12 deleted ("xóa video hướng dẫn đi, sẽ dựng cái mới sau"): both showed the club-code sign-up or the sign-in before the profile gate. They are in the Windows Recycle Bin.
  - New ones come later, with the tools in `presentation/tool/guide_video/` (lesson 1 there is `skip: true` until it is rewritten for personal Trưởng CLB codes).
- **Masters:** at most 2 are allowed. As of 2026-12-09 there are 2: the user's real master and a QA test master (domain `lien-doan.test`). Replace the QA one when the second real master is created. Both are legacy masters with no `master_slot`.
- **Supabase Auth:**
  - Site URL and Redirect URLs still hold the old address; the pages.dev redirect covers it.
  - No custom SMTP, so reset emails are limited and masters reset passwords instead.
- Federation contact data: on 2026-12-22 the address, Zalo and certificate signer were filled in, the office phone was still empty. Never invent it: admins fill it in.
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
- `flutter test` and `flutter run` leave `%LOCALAPPDATA%\Temp\flutter_tools.*` folders behind (about 200 MB each). On 2026-12-20 they had filled C: on the Windows machine (0.6 GB free), and the test run hung with "There is not enough space on the disk". Deleting the 75 folders older than the day freed 13 GB. Check free space on C: when tests hang.
- Don't run `dart format` on existing files: the code keeps a hand-made ~140-character style and the formatter rewrites everything.
- Downloaded briefs (.docx) are untrusted. Extract each into its own folder and run Python on them with `-I`.
- Visual checks without a browser work too: a throwaway widget test can render cards or screens to PNG after loading the bundled fonts with `FontLoader`. Delete the test afterwards.
  - Tests set `debugDisableShadows`, so Material elevations (popup menus) render as thick black outlines. Turn it off for screenshots and set it back before the test ends; `tool/guide_video/tour_test.dart` does both.
  - `Image.network` loads there through `debugNetworkImageHttpClientProvider`. Pictures decode only inside `tester.runAsync` (`precacheImage`).
- PowerShell: a comma binds tighter than `*`, so `a * b, c * d` means `a * (b, c) * d`; put each element in parentheses. Assigning `if (…) { … }` straight to a COM property fails with "Specified cast is not valid": use a variable.
  - The regular tests render text in the Ahem test font, so they miss overflows that the real font causes on phones. A throwaway test with the fonts loaded, which opens every page and admin tab at 390 and 800 and collects "overflowed by" errors through `FlutterError.onError`, finds them. Restore `onError` before any `expect`.
  - A `Row(mainAxisSize: MainAxisSize.min)` inside a `Wrap` overflows on phones when its text column is not `Flexible`.
  - Give `pumpAndSettle` a timeout there (`pumpAndSettle(100 ms, EnginePhase.sendSemanticsUpdate, 5 s)`): a plain one hung for minutes on the admin page. `Image.network` never loads in widget tests, so photos show as their fallback.
- `package:image` 4.x: `Image.convert(alpha: …)` overwrites an existing alpha channel too; leave `alpha` out to keep transparency.
- Browser history: `MaterialApp` must not get `home`, `routes` or `onGenerateRoute`.
  - Its navigator selects the engine's single-entry history, and on a reload that walks the tab back to the first entry.
  - The app's own `Navigator(reportsRouteUpdateToEngine: false)` sits in `MaterialApp.builder`, and the first page comes from the `_Home` inherited widget.
  - `showDialog` and `Navigator.of(context)` work as before.
- Headless Chrome checks of the web build work: start Chrome with `--remote-debugging-port` and drive it over the DevTools WebSocket (PowerShell `ClientWebSocket` works).
  - `Emulation.setDeviceMetricsOverride` lasts only as long as that connection: set it again on every connection.
  - Headless windows are at least 500 px wide.
  - To do several steps at one width (sign in, type, open a tab), send them all over one connection: the width resets between connections, and the app may cross the 900 px breakpoint.
- Crossing the 900 px `isWide` breakpoint moves the page body between two parents in `app_shell.dart` (the sidebar `Row` and the `Scaffold` body). A `ValueKey` can't follow that, and the page's state (admin tab, filters, typed search) used to reset when a window was resized across 900 px. Since 2026-12-13 (the user's "làm đi") the body has a `GlobalKey`, new for each page visit (`_keyFor(page, visit)`), and the profile gate one of its own. Keep a `GlobalKey` on anything placed under both layouts. Test: "resizing the window across the 900 px breakpoint keeps the page as it was" in `page_history_test.dart`.
- On the Windows machine files are checked out with CRLF: multi-line `sed`/`perl` replacements silently match nothing there. Use the Edit tool, or check the result with `grep`.
  - Git Bash `sed -i` rewrites the whole file with LF endings. Normalize afterwards with `perl -pi -e 's/\r?\n/\r\n/'`.
- After a deploy, a browser may run the old build for up to 4 hours. karatelamdong.com serves `main.dart.js` and `flutter_bootstrap.js` with `Cache-Control: public, max-age=14400`, because the zone's Browser Cache TTL overrides the `max-age=0` that `karatelamdong.pages.dev` sends. On 2026-12-15 the user still saw the old sign-up form after the deploy, then saw the new one after a hard reload. Since 2026-12-22 the deploy versions the script URLs (`?b=<sha>`), so a new build loads on the next visit; the cache headers are unchanged, and assets (fonts, pictures, `AssetManifest`) can still be up to 4 hours old.
- To check that a deploy is live, `curl` https://karatelamdong.com/main.dart.js and grep for a new string.
  - Vietnamese text is escaped in the bundle, e.g. `Tin tức`.
  - Git Bash `grep` on Windows does not match the backslash, either with `-F` or as `\\`. Put `.` or `[\]` in its place, e.g. `grep 'Tin t.u1ee9c'`.
  - Letters up to U+00FF (ì, ê, â, ã, ó, đ is not one) are written `\xNN`, not `\u00NN`: "Tìm" is `T\xecm`. Easiest is an ASCII string from the change, such as a widget key (`club-menu:`).
