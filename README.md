# Liên đoàn Karate Lâm Đồng — Web hồ sơ võ sinh & giải đấu

Flutter web + Supabase, deploy lên Cloudflare Workers (`web-lien-doan`).

## Chức năng
- **Trang chủ** – giới thiệu.
- **Tổng quan** (công khai) – tổng hồ sơ, số câu lạc bộ, số hồ sơ có chứng nhận cấp đai; số đơn vị và VĐV nam/nữ theo từng giải.
- **Hồ sơ** (cần mã câu lạc bộ) – thêm/sửa/xóa hồ sơ võ sinh, ảnh chân dung 3×4, ảnh chứng nhận, tìm kiếm không dấu, lọc theo cấp đai.
- **Giải đấu** (cần mã câu lạc bộ) – đăng ký VĐV theo nội dung thi đấu, danh sách đã đăng ký, tải **thẻ vận động viên** (PNG 9,5 × 13,5 cm).
- **Quản trị viên** (đăng nhập email/mật khẩu) – thêm câu lạc bộ, cấp/thu hồi mã xác nhận có hạn, quản lý giải đấu và nội dung thi đấu, xem/xóa mọi đăng ký.

## Cài đặt máy chủ (Supabase)
1. Chạy lần lượt các migration trong `supabase/migrations/` (SQL editor hoặc `supabase db push`). Project Supabase mới không tự cấp quyền bảng cho `anon`/`authenticated`, các migration đã cấp sẵn.
2. Authentication → Providers: bật **Email** và **Anonymous sign-ins** (câu lạc bộ đăng nhập ẩn danh rồi nhập mã).
3. Tạo tài khoản quản trị (Authentication → Users → Add user), rồi chạy:
   ```sql
   insert into public.admins (user_id)
   select id from auth.users where email = 'email-quan-tri@example.com';
   ```
4. Lấy **Project URL** và **Publishable key** (Project Settings → API Keys).

## Chạy local
```bash
cat > env.json <<'JSON'
{ "SUPABASE_URL": "https://<project>.supabase.co", "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_..." }
JSON
flutter pub get
cd presentation && flutter run -d chrome --dart-define-from-file=../env.json
```
`env.json` đã nằm trong `.gitignore`.

## Deploy
Push lên `main` → GitHub Actions kiểm tra, build và deploy lên Cloudflare Worker `web-lien-doan`. Cần khai báo trong repo GitHub (Settings → Secrets and variables → Actions):
- Variables (hoặc Secrets): `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`
- Secret: `CLOUDFLARE_API_TOKEN` (template "Edit Cloudflare Workers")

## Kiểm tra
```bash
flutter analyze
(cd data && flutter test)
(cd presentation && flutter test)
```
