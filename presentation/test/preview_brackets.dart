// Local preview of "Bốc thăm & sơ đồ": draws per category, the sheets printed like SET's, bout
// results, and publishing to the units. Made-up demo data: no Supabase, nothing leaves the browser.
// It starts signed in as the master on "Quản trị viên" → "Giải đấu".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_brackets.dart
import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';
import 'preview_results_export.dart' show seedResultsExportDemo;
import 'preview_schedule.dart' show seedScheduleDemo;

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · đã đăng nhập Master\n'
    'Tab "Giải đấu" → nút "Bốc thăm" trên dòng "Giải mẫu nhiều lứa tuổi" → "Bốc thăm … nội dung chưa bốc" → "Xem / in" hoặc "In tất cả sơ đồ"\n'
    'Nội dung từ 5 VĐV có seed mẫu: in ra thấy "(*1)", "(*2)"… như SET; "Gắn số seed" để đổi rồi bốc lại\n'
    '"Mở màn hình 2 (hoạt ảnh bốc thăm)" → kéo cửa sổ sang màn hình khác → "Chiếu lên màn hình 2" (nút loa bật/tắt tiếng)\n'
    '"Sơ đồ điều khiển": bấm vào một trận → "Mở bảng điểm" (chấm xong bấm "Ghi kết quả vào sơ đồ", sơ đồ tự cập nhật) hoặc "AKA/AO thắng"; "Trận kế tiếp"\n'
    '"Công bố sơ đồ cho đơn vị", rồi Đăng xuất và đăng nhập ${FakeRepository.coachEmail} / ${FakeRepository.password}: trang Giải đấu → "Sơ đồ thi đấu"\n'
    'Thư ký sàn: "Lịch thi đấu" → "Tài khoản thư ký sàn"; tài khoản mẫu $_matLogin / $_matPassword (Thảm 1) chỉ thấy các nội dung của thảm 1';

const _matLogin = 'san1-t9';
const _matPassword = 'thumat01';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _SharedBrackets(fresh: !Uri.base.path.startsWith('/bang-diem'));
  seedResultsExportDemo(repo);
  seedScheduleDemo(repo);
  // made-up seeds: the first entrants of each individual category with at least 5 people
  // drawn on the site, so the preview can draw and fight without SET
  final i9 = repo.tournamentList.indexWhere((t) => t.id == 't9');
  repo.tournamentList[i9] = repo.tournamentList[i9].copyWith(drawsInSet: false);
  final t = repo.tournamentList[i9];
  for (final c in t.categories.where((c) => !t.isTeam(c))) {
    final regs = repo.registrationList.where((r) => r.tournamentId == 't9' && r.category == c).toList();
    if (regs.length < 5) continue;
    for (var i = 0; i < regs.length ~/ 3; i++) {
      repo.entrySeedList.add(EntrySeed(registrationId: regs[i].id!, tournamentId: 't9', category: c, seed: i + 1));
    }
  }
  // a saved schedule: the categories with entries over 3 mats, and the account of mat 1
  final scheduled = t.inCategoryOrder(t.categories).where((c) => repo.registrationList.any((r) => r.tournamentId == 't9' && r.category == c)).toList();
  repo.schedules['t9'] = TournamentSchedule(
    tournamentId: 't9',
    settings: const ScheduleSettings(mats: 3),
    slots: [for (final (i, c) in scheduled.indexed) ScheduleSlot(category: c, mat: i % 3 + 1, order: i ~/ 3)],
  );
  repo.matAccountList.add(const MatAccount(userId: 'mat-demo', tournamentId: 't9', mat: 1, login: _matLogin));
  repo.matPasswords['mat-demo'] = _matPassword;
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
  state.go(AppPage.admin);
  state.pickAdminTab('Giải đấu');
}

/// The demo's brackets kept in the browser's localStorage, so the scoreboard window (a new app
/// with its own demo data) reads the bout it was opened for and writes its result back.
/// Opening the main page again starts from no draws, as before.
class _SharedBrackets extends FakeRepository {
  static const _key = 'preview-brackets';

  _SharedBrackets({required bool fresh}) {
    if (fresh) web.window.localStorage.removeItem(_key);
  }

  void _load() {
    final raw = web.window.localStorage.getItem(_key);
    if (raw == null) return;
    bracketList
      ..clear()
      ..addAll([for (final j in jsonDecode(raw) as List) TournamentBracket.fromJson(j as Map<String, dynamic>)]);
  }

  Future<T> _save<T>(Future<T> Function() write) async {
    _load();
    final r = await write();
    web.window.localStorage.setItem(_key, jsonEncode([
      for (final b in bracketList)
        {
          'id': b.id,
          'tournament_id': b.tournamentId,
          'category': b.category,
          'mode': b.mode.value,
          'entrants': [for (final e in b.entrants) e.toJson()],
          'seed': b.seed,
          'slots': b.slots,
          'results': {for (final e in b.results.entries) e.key: e.value.toJson()},
          'draw_no': b.drawNo,
          'drawn_at': b.drawnAt?.toIso8601String(),
          'arranged_at': b.arrangedAt?.toIso8601String(),
          'updated_at': b.updatedAt?.toIso8601String(),
          'published_at': b.publishedAt?.toIso8601String(),
          'drawn_in': b.fromSet ? 'set' : 'web',
        },
    ]));
    return r;
  }

  @override
  Future<List<BracketInfo>> bracketInfos() {
    _load();
    return super.bracketInfos();
  }

  @override
  Future<List<TournamentBracket>> tournamentBrackets(String tournamentId) {
    _load();
    return super.tournamentBrackets(tournamentId);
  }

  @override
  Future<String> drawBracket(String tournamentId, String category, BracketMode mode) =>
      _save(() => super.drawBracket(tournamentId, category, mode));

  @override
  Future<String> importSetBracket(String tournamentId, String category, List<String?> registrationIds) =>
      _save(() => super.importSetBracket(tournamentId, category, registrationIds));

  @override
  Future<void> arrangeBracket(String bracketId, List<int?>? slots) => _save(() => super.arrangeBracket(bracketId, slots));

  @override
  Future<void> setBracketBout(String bracketId, String bout, BoutResult? result) =>
      _save(() => super.setBracketBout(bracketId, bout, result));

  @override
  Future<void> setBracketMode(String bracketId, BracketMode mode) => _save(() => super.setBracketMode(bracketId, mode));

  @override
  Future<void> deleteBracket(String bracketId) => _save(() => super.deleteBracket(bracketId));

  @override
  Future<void> setBracketsPublished(String tournamentId, bool published) =>
      _save(() => super.setBracketsPublished(tournamentId, published));
}
