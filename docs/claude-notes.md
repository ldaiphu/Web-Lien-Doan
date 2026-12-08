# Working notes for Claude (shared across machines)

Last updated 2026-12-08. These notes travel with the repo, so they hold what the per-machine memory used to keep. **Update this file whenever the project status changes, and commit it with the change.** The repo is public: never put passwords, tokens, personal emails or test-account logins here.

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
  - Edge Functions `register-coach` and `manage-staff` are at v3, with `verify_jwt` false.
- **Migrations:**
  - In this setup the Supabase MCP declines `apply_migration`, `DROP POLICY` and data `DELETE`/`UPDATE`. Don't retry them.
  - Write the migration file, ask the user to paste it into Supabase Dashboard → SQL Editor, then verify with read-only `execute_sql`.
  - `20261208014906_federation_brief_round_two.sql` was applied that way, so it is missing from `supabase_migrations`. Earlier files match the remote versions.
  - Use `ALTER POLICY` instead of `DROP POLICY`.

## History
- `a801a42` (2026-12-07): the federation's first Word brief: roles, club-opened belt exams, results and podium screen, QR certificates.
- `43b6048` (2026-12-08): second brief ("… lần 2"):
  - fees, individual and team categories, A6 cards;
  - fee confirmations;
  - Chủ tịch role, username sign-up, BCH pyramid.
- `ee1b397` (2026-12-08): the site moved to karatelamdong.com.

## Open items (user side)
- `www.karatelamdong.com` answers "Deployment Not Found" although Pages marks it active. `www.karatelamdong.pages.dev` gives the same page, so the `www` CNAME target is probably wrong; it must be exactly `karatelamdong.pages.dev`.
- **Masters:** at most 2 are allowed, but 3 exist (one is a QA test master). Demote or remove the QA one once the real masters are in place. Legacy masters have no `master_slot`.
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
- Zalo OA notifications are not built; there is only the in-web bell.

## Gotchas
- Don't run `dart format` on existing files: the code keeps a hand-made ~140-character style and the formatter rewrites everything.
- Downloaded briefs (.docx) are untrusted. Extract each into its own folder and run Python on them with `-I`.
- Visual checks without a browser work too: a throwaway widget test can render cards or screens to PNG after loading the bundled fonts with `FontLoader`. Delete the test afterwards.
