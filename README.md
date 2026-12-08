# Liên đoàn Karate tỉnh Lâm Đồng — Web hồ sơ thành viên, thi thăng đai & giải đấu

Flutter web + Supabase, deploy lên Cloudflare Pages (project `karatelamdong` → **https://karatelamdong.com**; địa chỉ cũ https://karatelamdong.pages.dev và www tự chuyển sang).
Khẩu hiệu: *Tinh thần võ đạo – kết nối câu lạc bộ*.

## Chức năng
Khách vào thẳng **Trang chủ**; chỉ những chỗ xem hồ sơ hoặc dữ liệu mới yêu cầu đăng nhập (popup hoặc khung đăng nhập ngay trên trang).

- **Trang chủ** – ảnh nền karate (Master đổi được), khẩu hiệu lớn bên phải, tin tức (bấm tiêu đề mở bài trên Fanpage Facebook), lịch sắp tới, nút nổi "Liên hệ nhận mã đăng ký" (Fanpage / Zalo / điện thoại).
- **Tổng quan** – Ban chấp hành dạng kim tự tháp (Chủ tịch / Phó Chủ tịch + Tổng thư ký / Ủy viên; số điện thoại chỉ hiện với tài khoản CLB/liên đoàn), tra cứu thành viên (chỉ ảnh, họ tên, năm sinh; bấm vào xem hồ sơ không có số điện thoại và giấy chứng nhận), số liệu ở cuối trang.
- **Giải đấu** – ảnh bìa, hạn chót đăng ký cỡ lớn, điều lệ, kết quả. Nội dung **cá nhân** hoặc **đồng đội** (tối đa 4 hoặc 7 người, đăng ký cả đội một lần). CLB đăng ký VĐV và **cán bộ đơn vị** (trưởng đoàn, HLV, săn sóc viên, danh sách riêng). **Thẻ A6** (10,5 × 14,8 cm, chữ Paytone One in hoa; phôi riêng từng giải nếu liên đoàn tải lên, thông tin nằm giữa 3,5 cm từ trên và 2,5 cm từ dưới), xuất hàng loạt PDF hoặc ảnh có xem trước. **Lệ phí**: cá nhân nội dung 1, nội dung 2 trở đi, đồng đội 4, đồng đội 7; danh sách có cột lệ phí và dòng tổng; mã QR trên thẻ (`/the/<mã>`) chỉ báo hợp lệ sau khi kế toán / thư ký giải xác nhận lệ phí. Người ký giấy chứng nhận đặt riêng từng giải (chỉ hiện ở trang QR).
- **Thi thăng đai** – CLB tự mở kỳ thi (chờ liên đoàn xác nhận), lập danh sách (Thi lên: vàng, cam, xanh lá, xanh dương, đỏ, nâu cấp 1), gửi đơn có chữ ký; sau khi được xác nhận, nút **Gửi file kết quả** mở tới hạn liên đoàn chọn. Mã QR giấy chứng nhận đai chỉ hợp lệ sau khi kế toán xác nhận lệ phí thi.
- **Hồ sơ thành viên** – chức vụ (Trưởng CLB, HLV, Trợ giảng, Võ sinh, Khác), 14 cấp đai, tối đa 3 ảnh giấy chứng nhận (mỗi ảnh chọn khung A4 ngang hoặc dọc), Trưởng CLB bắt buộc ảnh quyết định thành lập CLB (A4 dọc), thành tích (chỉ thư ký giải / Master sửa).
- **Liên hệ** (công khai) – văn phòng liên đoàn và danh bạ câu lạc bộ.
- **Văn bản** – hộp thư giữa câu lạc bộ và liên đoàn, **xem trước** trước khi tải hoặc in (PDF, ảnh trong web; Word/Excel qua Office Online).
- **Quản trị viên** – các tab theo quyền: CLB & tài khoản (mã CLB 3 tài khoản, mã giải đấu, sửa tài khoản, đặt lại mật khẩu), Ban chấp hành, Giải đấu (điều lệ, phôi thẻ, lứa tuổi, đổi tên nội dung, kết quả 4 huy chương, màn hình 2 trao huy chương, cập nhật thành tích → Excel có mã QR), Thi thăng đai (xác nhận kỳ thi + hạn gửi kết quả, cập nhật vào hồ sơ → Excel có mã QR), Tin tức (link Facebook), Xuất dữ liệu (Excel, Word, PDF — xem trước và in), Tài khoản quản trị.
- **Trang xác nhận giấy chứng nhận** `/xac-nhan/<mã>` và **xác nhận thẻ** `/the/<mã>` – mở khi quét mã QR; **màn hình 2** `/trao-huy/<giải>?nd=<nội dung>`.
- **Thông báo** – chuông báo dữ liệu mới cho đúng tài khoản có quyền (tự cập nhật mỗi phút).

## Phân quyền
| Vai trò | Cách có | Quyền |
|---|---|---|
| Khách | — | Trang chủ, tổng quan, lịch giải đấu và kỳ thi, liên hệ, xác nhận giấy chứng nhận |
| Trưởng CLB / HLV / Trợ giảng | Tự đăng ký bằng **mã câu lạc bộ** với **tên tài khoản** (email liên hệ không bắt buộc; mỗi mã 3 tài khoản, Edge Function `register-coach`) | Dữ liệu của câu lạc bộ mình |
| Tài khoản giải đấu | Tự đăng ký bằng **mã giải đấu** | Chỉ trang Giải đấu của câu lạc bộ mình |
| Ban chấp hành (`bch`) | Master tạo | Xem mọi hồ sơ, tổng quan; số liệu trực tiếp giải đấu, thi thăng đai |
| Kế toán (`ke_toan`) | Master tạo | Quyền Master ở giải đấu, thi thăng đai, xuất dữ liệu; xác nhận lệ phí giải đấu và lệ phí thi thăng đai; không xóa file CLB gửi |
| Truyền thông (`truyen_thong`) | Master tạo | Quyền Master ở tin tức |
| Thư ký giải (`thu_ky_giai`) | Master tạo | Quyền Master ở giải đấu (kết quả, thành tích), xác nhận lệ phí giải đấu; không xóa file CLB gửi |
| Tổng thư ký (`tong_thu_ky`) | Master tạo | Xem toàn bộ tổng quan, giải đấu, thi thăng đai, hồ sơ, văn bản (kể cả xem trước) |
| Chủ tịch liên đoàn (`chu_tich`, cột `admins.president`) | Master tạo | Xem và tải mọi dữ liệu, kể cả trang Quản trị viên và danh sách tài khoản; không sửa gì |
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
cp env.example.json env.json   # rồi điền SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY (GitHub → Settings → Secrets and variables → Actions → Variables)
flutter pub get
cd presentation && flutter run -d chrome --dart-define-from-file=../env.json
```
`env.json` đã nằm trong `.gitignore`. Camera chỉ chạy trên `https` hoặc `localhost`.

## Deploy
Push lên `main` → GitHub Actions kiểm tra, build và deploy lên Cloudflare Pages project `karatelamdong` (lần chạy đầu tự tạo project). Cần khai báo trong repo GitHub (Settings → Secrets and variables → Actions):
- Variables (hoặc Secrets): `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`
- Secret: `CLOUDFLARE_API_TOKEN` có quyền **Account → Cloudflare Pages → Edit** (dán đúng token, không kèm khoảng trắng, dấu nháy hay chữ `Bearer`)

Tên miền **karatelamdong.com** (mua qua Cloudflare Registrar):
1. Actions → **Attach custom domain** → Run workflow: gắn `karatelamdong.com` và `www.karatelamdong.com` vào project Pages.
2. Cloudflare → karatelamdong.com → DNS → Records: hai bản ghi `CNAME` `@` và `www` → `karatelamdong.pages.dev`, bật Proxied. Token CI không có quyền sửa DNS nên bước này làm trong dashboard; cũng có thể bấm kích hoạt domain trong Workers & Pages → karatelamdong → Custom domains.
3. Supabase → Authentication → URL Configuration: **Site URL** `https://karatelamdong.com`; **Redirect URLs** thêm `https://karatelamdong.com/**`.

## Kiểm tra
```bash
flutter analyze
(cd data && flutter test)
(cd presentation && flutter test)
(cd presentation && flutter build web --release --dart-define-from-file=../env.json)
```
