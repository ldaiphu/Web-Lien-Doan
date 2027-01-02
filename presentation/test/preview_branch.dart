// The site on made-up demo data, built for every branch pushed to GitHub (.github/workflows/preview.yml)
// and served at https://<branch>.karatelamdong.pages.dev, so a change can be tried on a phone before it
// goes live. No Supabase, nothing leaves the browser, and a reload starts over.
// A branch that changes one screen may seed more demo data here or open that screen first.
//   cd presentation && flutter run -d web-server --web-port 5602 -t test/preview_branch.dart
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;
import 'preview_schedule.dart' show seedScheduleDemo;
import 'weigh_station_demo.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu, không phải web thật · tải lại trang là về như cũ\n'
    'Admin Liên đoàn: ${FakeRepository.masterEmail} · Trưởng CLB: ${FakeRepository.coachEmail} · mật khẩu ${FakeRepository.password}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  seedScheduleDemo(repo);
  seedWeighStationDemo(repo);
  offerDemoCards(repo);
  final state = AppState(repo);
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(children: [
      LienDoanApp(state: state, location: Uri.base),
      Positioned(
        left: 8,
        right: 8,
        bottom: 8,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: UIColor.ink, borderRadius: BorderRadius.circular(8)),
            child: Text(_note, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
}
