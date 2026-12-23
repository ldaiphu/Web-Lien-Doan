// Local preview of the "Liên hệ" button with its two Zalo lines, on made-up demo
// data: no Supabase, nothing leaves the browser. It starts signed in as the master on "Liên hệ".
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_contact_zalo.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu, số Zalo không có thật\n'
    'Trang Liên hệ → bấm "Liên hệ"; nhập số ở "Sửa thông tin".';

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

  // made-up numbers (retired prefix)
  repo.federation = const FederationInfo(
    address: '1 Đường Mẫu, phường Mẫu, tỉnh Lâm Đồng',
    facebookUrl: 'https://example.com',
    zalo: '0123456789',
    zaloOffice: '0123456780',
  );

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
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.go(AppPage.contact);
}
