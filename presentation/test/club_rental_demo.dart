// "Sổ Võ Đường": a try-out of the member, attendance, tuition and tournament pages rented by the month to clubs
// outside the federation. Made-up data in memory only: no Supabase, nothing is saved or sent.
//   cd presentation && flutter run -d chrome -t test/club_rental_demo.dart
import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/shell/app_shell.dart';
import 'package:presentation/screen/verify/certificate_page.dart' show VerifyingUnitScope;
import 'package:web/web.dart' as web;

import 'club_rental/pages.dart';
import 'club_rental/store.dart';
import 'fake_repository.dart';
import 'weigh_station_demo.dart' show offerDemoCards;

const _verifyKey = 'rental-verify';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  // scoreboard, draw, podium, weigh-in and card pages open in windows of their own, by address
  final window = homeFor(Uri.base) is! AppShell;
  final repo = demoRepository(_SharedBrackets(fresh: !window));
  offerDemoCards(repo);
  final store = RentalStore();
  final state = RentalState(repo, store);
  // what the unit changes here shows in the windows its QR codes open, in this browser only
  final saved = window ? web.window.localStorage.getItem(_verifyKey) : null;
  if (saved != null) unpackVerify(saved, store, repo);
  if (!window) {
    void save() => web.window.localStorage.setItem(_verifyKey, packVerify(store, repo));
    store.addListener(save);
    state.addListener(save);
    save();
  }
  runApp(window
      ? VerifyingUnitScope(unit: store.unit, child: LienDoanApp(state: state, location: Uri.base))
      : RentalApp(state: state, store: store));
  await state.init();
  if (!window) {
    await state.signIn(kOwnerLogin, 'secret123');
  } else if (Uri.base.path.startsWith('/bang-diem')) {
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  }
}

/// The demo's brackets kept in the browser's localStorage, so the scoreboard window (a new app
/// with its own demo data) reads the bout it was opened for and writes its result back.
/// Opening the main page again starts from no draws, as before.
class _SharedBrackets extends FakeRepository {
  static const _key = 'rental-brackets';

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
