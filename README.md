# Liên đoàn Karate tỉnh Lâm Đồng — Web hồ sơ thành viên, thi thăng đai & giải đấu

Flutter web + Supabase, deploy lên Cloudflare Pages (project `karatelamdong` → https://karatelamdong.pages.dev).
Khẩu hiệu: *Tinh thần võ đạo – kết nối câu lạc bộ*.

## Chức năng
Khách vào thẳng **Trang chủ**; chỉ những chỗ xem hồ sơ hoặc dữ liệu mới yêu cầu đăng nhập (popup hoặc khung đăng nhập ngay trên trang).

- **Trang chủ** – khẩu hiệu, tin tức (bấm tiêu đề mở bài trên Fanpage Facebook), lịch sắp tới, nút nổi "Liên hệ nhận mã đăng ký" (Fanpage / Zalo / điện thoại).
- **Tổng quan** – Ban chấp hành (ảnh, họ tên, chức vụ, nơi công tác; số điện thoại chỉ hiện với tài khoản CLB/liên đoàn), tìm kiếm thành viên (ảnh, chức vụ, năm sinh, CLB, đai, thành tích), số liệu ở cuối trang.
- **Giải đấu** – lịch giải, điều lệ, kết quả. CLB đăng ký VĐV và HLV, **thẻ VĐV / thẻ HLV** (phôi riêng từng giải nếu liên đoàn tải lên), xuất danh sách, gửi danh sách có chữ ký. Liên đoàn xem số liệu trực tiếp.
- **Thi thăng đai** – CLB tự mở kỳ thi (chờ liên đoàn xác nhận), lập danh sách (Thi lên: vàng, cam, xanh lá, xanh dương, đỏ, nâu cấp 1), gửi đơn có chữ ký; sau khi được xác nhận, nút **Gửi file kết quả** mở tới hạn liên đoàn chọn.
- **Hồ sơ thành viên** – chức vụ (Trưởng CLB, HLV, Trợ giảng, Võ sinh, Khác), 14 cấp đai, tối đa 3 ảnh giấy chứng nhận khung A4 ngang, thành tích (chỉ thư ký giải / Master sửa).
- **Liên hệ** (công khai) – văn phòng liên đoàn và danh bạ câu lạc bộ.
- **Văn bản** – hộp thư giữa câu lạc bộ và liên đoàn, **xem trước** trước khi tải hoặc in (PDF, ảnh trong web; Word/Excel qua Office Online).
- **Quản trị viên** – các tab theo quyền: CLB & tài khoản (mã CLB 3 tài khoản, mã giải đấu, sửa tài khoản, đặt lại mật khẩu), Ban chấp hành, Giải đấu (điều lệ, phôi thẻ, lứa tuổi, đổi tên nội dung, kết quả 4 huy chương, màn hình 2 trao huy chương, cập nhật thành tích → Excel có mã QR), Thi thăng đai (xác nhận kỳ thi + hạn gửi kết quả, cập nhật vào hồ sơ → Excel có mã QR), Tin tức (link Facebook), Xuất dữ liệu (Excel, Word, PDF — xem trước và in), Tài khoản quản trị.
- **Trang xác nhận giấy chứng nhận** `/xac-nhan/<mã>` – mở khi quét mã QR; **màn hình 2** `/trao-huy/<giải>?nd=<nội dung>`.
- **Thông báo** – chuông báo dữ liệu mới cho đúng tài khoản có quyền (tự cập nhật mỗi phút).

## Phân quyền
| Vai trò | Cách có | Quyền |
|---|---|---|
| Khách | — | Trang chủ, tổng quan, lịch giải đấu và kỳ thi, liên hệ, xác nhận giấy chứng nhận |
| Trưởng CLB / HLV / Trợ giảng | Tự đăng ký bằng **mã câu lạc bộ** (mỗi mã 3 tài khoản, Edge Function `register-coach`) | Dữ liệu của câu lạc bộ mình |
| Tài khoản giải đấu | Tự đăng ký bằng **mã giải đấu** | Chỉ trang Giải đấu của câu lạc bộ mình |
| Ban chấp hành (`bch`) | Master tạo | Xem mọi hồ sơ, tổng quan; số liệu trực tiếp giải đấu, thi thăng đai |
| Kế toán (`ke_toan`) | Master tạo | Quyền Master ở giải đấu, thi thăng đai, xuất dữ liệu |
| Truyền thông (`truyen_thong`) | Master tạo | Quyền Master ở tin tức |
| Thư ký giải (`thu_ky_giai`) | Master tạo | Quyền Master ở giải đấu (kết quả, thành tích) |
| Tổng thư ký (`tong_thu_ky`) | Master tạo | Xem toàn bộ tổng quan, giải đấu, thi thăng đai, hồ sơ, văn bản (kể cả xem trước) |
| Master 1 / Master 2 | Bootstrap bằng SQL, tối đa 2 | Toàn quyền; đặt tên đăng nhập, mật khẩu, vai trò (Edge Function `manage-staff`). Mật khẩu không được lưu: quên thì đặt lại |

## Cài đặt máy chủ (Supabase)
1. Chạy lần lượt các migration trong `supabase/migrations/` (SQL editor hoặc `supabase db push`). Project Supabase mới không tự cấp quyền bảng cho `anon`/`authenticated`/`service_role`; các migration đã cấp sẵn.
2. Deploy hai Edge Function (đặt `verify_jwt = false`, hàm tự kiểm tra quyền):
   ```bash
   supabase functions deploy register-coach --no-verify-jwt
   supabase functions deploy manage-staff --no-verify-jwt
   ```
3. Authentication → Providers: bật **Email**.
4. Tạo tài khoản master đầu tiên (Authentication → Users → Add user, chọn auto-confirm), rồi chạy:
   ```sql
   insert into public.admins (user_id, role)
   select id, 'master' from auth.users where email = 'email-quan-tri@example.com'
   on conflict (user_id) do update set role = 'master';
   ```
   Các tài khoản quản trị khác tạo trong tab **Tài khoản quản trị**.
5. Lấy **Project URL** và **Publishable key** (Project Settings → API Keys).

## Chạy local
```bash
cat > env.json <<'JSON'
{ "SUPABASE_URL": "https://<project>.supabase.co", "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_..." }
JSON
flutter pub get
cd presentation && flutter run -d chrome --dart-define-from-file=../env.json
```
`env.json` đã nằm trong `.gitignore`. Camera chỉ chạy trên `https` hoặc `localhost`.

## Deploy
Push lên `main` → GitHub Actions kiểm tra, build và deploy lên Cloudflare Pages project `karatelamdong` (lần chạy đầu tự tạo project). Cần khai báo trong repo GitHub (Settings → Secrets and variables → Actions):
- Variables (hoặc Secrets): `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`
- Secret: `CLOUDFLARE_API_TOKEN` có quyền **Account → Cloudflare Pages → Edit** (dán đúng token, không kèm khoảng trắng, dấu nháy hay chữ `Bearer`)

## Kiểm tra
```bash
flutter analyze
(cd data && flutter test)
(cd presentation && flutter test)
(cd presentation && flutter build web --release --dart-define-from-file=../env.json)
```
