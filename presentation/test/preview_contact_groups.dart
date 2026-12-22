// Local preview of "Liên hệ" with the clubs of one Trưởng CLB next to each other, on made-up demo
// data: no Supabase, nothing leaves the browser. It opens as a visitor on "Liên hệ".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_contact_groups.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu\n'
    '"CLB Karate Mẫu Một", "Võ đường Mẫu Hai" và "Karate Mẫu Ba" cùng một Trưởng CLB: chúng đứng liền nhau, mỗi CLB một thẻ.';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.contactList
    ..clear()
    ..addAll(const [
      ClubContact(id: 'd1', name: 'CLB Karate Đồi Thông', area: 'Đà Lạt', address: '1 Đường Mẫu, phường Mẫu', phone: '0123 456 701'),
      ClubContact(id: 'g1', name: 'CLB Karate Mẫu Một', area: 'Đà Lạt', address: '2 Đường Mẫu, phường Mẫu', phone: '0123 456 702', headGroup: 'g1'),
      ClubContact(id: 'g2', name: 'Võ đường Mẫu Hai', area: 'Bảo Lộc', address: '3 Đường Mẫu, phường Mẫu', phone: '0123 456 703', headGroup: 'g1'),
      ClubContact(id: 'g3', name: 'Karate Mẫu Ba', area: 'Đà Lạt', address: '4 Đường Mẫu, phường Mẫu', headGroup: 'g1'),
      ClubContact(id: 'd2', name: 'CLB Karate Hồ Xanh', area: 'Bảo Lộc', phone: '0123 456 704'),
      ClubContact(id: 'd3', name: 'CLB Karate Thung Lũng', area: 'Đức Trọng'),
    ]);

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
  state.go(AppPage.contact);
}
