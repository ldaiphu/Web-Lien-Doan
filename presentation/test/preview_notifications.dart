// Local preview of "Xóa thông báo" in the bell, on made-up demo data: no Supabase, nothing leaves the
// browser. It starts signed in as the demo coach with six notifications, two of them read.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_notifications.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu\n'
    'Bấm chuông "Thông báo" → "Xóa thông báo" để chọn và xóa. Tải lại trang thì dữ liệu mẫu trở lại như cũ.';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  final now = DateTime.now();
  const items = [
    ('Kỳ thi thăng đai đã được xác nhận', 'CLB Karate Mẫu Một · thi ngày 28/12/2026.', 'exams'),
    ('Văn bản mới từ liên đoàn', 'Quyết định thành lập Ban giám khảo (bản tự tạo, chưa ký).', 'documents'),
    ('Kết quả giải đã cập nhật vào hồ sơ', 'Giải Karate mở rộng (giải mẫu).', 'tournaments'),
    ('Lệ phí đã được xác nhận', 'Giải Karate mở rộng (giải mẫu) · CLB Karate Mẫu Một.', 'tournaments'),
    ('Tin tức mới', 'Thông báo lịch thi thăng đai quý I.', 'home'),
    ('Đăng ký giải đã mở', 'Giải Karate mở rộng (giải mẫu) nhận đăng ký đến 20/01/2027.', 'tournaments'),
  ];
  repo.notificationList.addAll([
    for (var i = 0; i < items.length; i++)
      AppNotification(
          id: i + 1, createdAt: now.subtract(Duration(hours: i * 7)), title: items[i].$1, body: items[i].$2, page: items[i].$3),
  ]);
  repo.readIds.addAll([5, 6]);

  final state = AppState(repo);
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(children: [
      LienDoanApp(state: state, location: Uri.base),
      Positioned(
        left: 8,
        bottom: 8,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: UIColor.overlay, borderRadius: BorderRadius.circular(8)),
            child: Text(_note, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
}
