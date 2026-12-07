# Liên đoàn Karate Lâm Đồng — Web hồ sơ võ sinh, thi thăng đai & giải đấu

Flutter web + Supabase, deploy lên Cloudflare Pages (project `karatelamdong` → https://karatelamdong.pages.dev).

## Chức năng
Khách vào thẳng **Trang chủ**; chỉ những chỗ xem hồ sơ hoặc dữ liệu mới yêu cầu đăng nhập (popup hoặc khung đăng nhập ngay trên trang).

- **Trang chủ** – thông báo nhanh chạy tự động, bản tin theo chuyên mục (thông báo, sự kiện, thi thăng đai, giải đấu), lịch sắp tới, hướng dẫn và nút đăng ký tài khoản HLV.
- **Tổng quan** (công khai) – tổng hồ sơ, số câu lạc bộ, số hồ sơ có chứng nhận; số đơn vị và VĐV nam/nữ theo từng giải.
- **Giải đấu** – lịch giải công khai (số quyết định, địa điểm, hạn đăng ký). Sau khi đăng nhập: đăng ký VĐV kèm ảnh chân dung, **thẻ VĐV** (PNG 9,5 × 13,5 cm), xuất danh sách Word/Excel, gửi bản danh sách có chữ ký HLV. Hết hạn đăng ký thì trang tự khóa (RLS cũng chặn ở máy chủ).
- **Thi thăng đai** – lịch thi công khai. HLV chọn nhanh võ sinh từ hồ sơ (tự gợi ý đai kế tiếp), xuất danh sách, gửi đơn có chữ ký, nhận quyết định thăng đai; quản trị chấm kết quả Đạt/Không đạt.
- **Hồ sơ võ sinh** – thẻ hồ sơ có ảnh (chụp trực tiếp bằng camera hoặc chọn từ máy), màu đai, chứng nhận cấp đai, **thành tích thi đấu** (huy chương; thành tích do liên đoàn nhập được đánh dấu đã xác nhận).
- **Liên hệ** (công khai) – văn phòng liên đoàn (địa chỉ, điện thoại, email, giờ làm việc, bản đồ) và danh bạ câu lạc bộ: khu vực, địa chỉ tập, số điện thoại, người phụ trách, lịch tập; tìm kiếm, lọc theo khu vực, nút Gọi / Zalo / Chỉ đường. Quản trị sửa mọi câu lạc bộ (ẩn/hiện, xuất danh bạ Excel/Word), HLV tự cập nhật câu lạc bộ của mình.
- **Văn bản** – hộp thư giữa câu lạc bộ và liên đoàn (PDF, ảnh, Word, Excel ≤ 10 MB): quyết định, đơn đăng ký, danh sách có chữ ký.
- **Quản trị viên** – các tab: Câu lạc bộ & HLV (mã đăng ký, khóa/chuyển/gỡ tài khoản HLV), Giải đấu (hạn đăng ký, khóa ngay/mở lại), Thi thăng đai (tạo kỳ thi, cập nhật đai cho võ sinh đạt), Tin tức, Xuất dữ liệu (danh sách võ sinh CLB, danh sách thi đai, danh sách thi đấu — Excel `.xlsx` và Word `.docx` có quốc hiệu và ô chữ ký), Tài khoản quản trị.

## Phân quyền
| Vai trò | Cách có | Quyền |
|---|---|---|
| Khách | — | Trang chủ, tổng quan, lịch giải đấu và kỳ thi, trang Liên hệ |
| HLV | Tự đăng ký bằng email + **mã câu lạc bộ** do liên đoàn cấp (Edge Function `register-coach`) | Dữ liệu của câu lạc bộ mình: hồ sơ, đăng ký giải, danh sách thi đai, văn bản, thông tin liên hệ |
| Người xem (`viewer`) | Master tạo | Xem mọi câu lạc bộ và xuất danh sách, không sửa |
| Quản trị viên (`admin`) | Master tạo | Toàn quyền dữ liệu: xem, sửa, xóa hồ sơ; giải đấu; thi đai; tin tức; văn bản |
| Quản trị tối cao (`master`) | Bootstrap bằng SQL | Như admin + tạo/đổi vai trò/gỡ tài khoản quản trị (Edge Function `manage-staff`); luôn phải còn ít nhất một master |

Mã câu lạc bộ cũ (phiên ẩn danh nhập mã) vẫn hoạt động nhưng không còn cần thiết.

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
