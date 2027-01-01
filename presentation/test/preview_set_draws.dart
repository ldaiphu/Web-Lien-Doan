// Local preview of the draws taken over from SET: "Nhập sơ đồ từ SET", "Chiếu tất cả lên màn hình 2"
// (each draw on a sheet like SET's, then the brackets in turn with a QR code) and "In sơ đồ theo
// đơn vị". Made-up demo data: no Supabase, nothing leaves the browser. The file chooser is
// replaced by a made-up so-do-SET.csv built from the demo entries in a random order, as SET would
// have drawn them. It starts signed in as the master on "Quản trị viên" → "Giải đấu".
//   cd presentation && flutter run -d web-server --web-port 5602 -t test/preview_set_draws.dart
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/admin/set_draws_import.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;
import 'preview_schedule.dart' show seedScheduleDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đã đăng nhập Master\n'
    'Tab "Giải đấu" → nút "Bốc thăm" trên dòng "Giải mẫu nhiều lứa tuổi" → "Nhập sơ đồ từ SET" → "Chọn file so-do-SET.csv" (file mẫu có sẵn) → "Nhập"\n'
    '"Mở màn hình 2" → kéo cửa sổ sang màn hình khác → "Chiếu tất cả lên màn hình 2" (nút loa bật/tắt tiếng, nút ⏭ sang nội dung sau)\n'
    '"In sơ đồ theo đơn vị" → chọn đơn vị → PDF có mã QR. "Công bố sơ đồ cho đơn vị", rồi đăng nhập ${FakeRepository.coachEmail} / ${FakeRepository.password}';

/// so-do-SET.csv as the tool writes it, for the demo tournament's entries in a random order.
String _demoSetFile(AppState state) {
  final rng = Random();
  final t = state.tournamentById('t9')!;
  String cell(Object? v) => '"${'$v'.replaceAll('"', '""')}"';
  final out = StringBuffer('"event";"category";"team";"pool";"pos";"person";"birth";"club";"team_name"\r\n');
  for (final c in t.categories) {
    final regs = [for (final r in state.registrations) if (r.tournamentId == 't9' && r.category == c && !r.isCoach) r];
    final team = t.isTeam(c);
    final entrants = team ? {for (final r in regs) r.teamKey: r}.values.toList() : regs;
    if (entrants.length < 2) continue;
    entrants.shuffle(rng);
    for (final (pos, r) in entrants.indexed) {
      final club = SetEntryExport.clubName(state.unitName('t9', r.clubId));
      final (first, last) = SetEntryExport.splitName(r.fullName);
      out.write([
        cell(t.name),
        cell(SetEntryExport.categoryName(c)),
        cell(team ? 't' : ''),
        cell(1),
        cell(pos),
        cell(team ? '' : '${last.replaceAll(' ', '_')} $first'),
        cell(team ? '' : '${r.birthYear}-01-01'),
        cell('$club($club)'),
        cell(''),
      ].join(';'));
      out.write('\r\n');
    }
  }
  return out.toString();
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  seedResultsExportDemo(repo);
  seedScheduleDemo(repo);
  final state = AppState(repo);
  SetDrawsImportDialog.debugPick = () async => PickedFile(Uint8List.fromList(utf8.encode(_demoSetFile(state))), 'so-do-SET.csv', 'text/csv');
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
  // the draw screen window is the same app at /boc-tham/man-hinh: it needs no sign-in
  if (Uri.base.path.startsWith('/boc-tham')) return;
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.go(AppPage.admin);
  state.pickAdminTab('Giải đấu');
}
