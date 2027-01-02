// "Võ Đường Số": a try-out of the member, attendance, tuition and tournament pages rented by the month to clubs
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
  static const _examKey = 'rental-exam-judges';

  _SharedBrackets({required bool fresh}) {
    if (fresh) {
      web.window.localStorage
        ..removeItem(_key)
        ..removeItem(_examKey);
    }
  }

  // The judges' links open in windows of their own: the exam they mark goes along, their marks come back.

  void _saveExams() {
    final ids = {for (final l in judgeLinkList) l.examId};
    web.window.localStorage.setItem(_examKey, jsonEncode({
      'exams': [for (final e in examList) if (ids.contains(e.id)) {...e.toJson(), 'id': e.id}],
      'entries': [
        for (final e in entryList)
          if (ids.contains(e.examId))
            {
              'id': e.id, 'exam_id': e.examId, 'club_id': e.clubId, 'athlete_id': e.athleteId, 'full_name': e.fullName,
              'birth_year': e.birthYear, 'gender': e.gender, 'current_belt': e.currentBelt, 'target_belt': e.targetBelt, //
            },
      ],
      'links': [
        for (final l in judgeLinkList)
          {'exam_id': l.examId, 'judge': l.judge, 'judge_name': l.judgeName, 'token': l.token, 'expires_at': l.expiresAt.toUtc().toIso8601String()},
      ],
      'groups': {for (final MapEntry(:key, :value) in groupings.entries) key: value.toJson()},
      'verdicts': {
        for (final MapEntry(key: entry, value: byJudge) in judgeVerdictRows.entries)
          entry: {for (final MapEntry(key: judge, value: v) in byJudge.entries) '$judge': v},
      },
      'marks': {
        for (final MapEntry(key: entry, value: byJudge) in judgeMarkRows.entries)
          entry: {for (final MapEntry(key: judge, value: m) in byJudge.entries) '$judge': examMarksToJson(m)},
      },
    }));
  }

  /// [marksOnly] on the club's own page, which knows the rest better than what it saved.
  void _loadExams({required bool marksOnly}) {
    final raw = web.window.localStorage.getItem(_examKey);
    if (raw == null) return;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    List<Map<String, dynamic>> list(String key) => [for (final x in j[key] as List) (x as Map).cast<String, dynamic>()];
    judgeMarkRows
      ..clear()
      ..addAll({
        for (final MapEntry(key: entry, value: byJudge) in (j['marks'] as Map).entries)
          entry as String: {for (final MapEntry(key: judge, value: m) in (byJudge as Map).entries) int.parse(judge as String): examMarksFromJson(m)},
      });
    judgeVerdictRows
      ..clear()
      ..addAll({
        for (final MapEntry(key: entry, value: byJudge) in ((j['verdicts'] as Map?) ?? const {}).entries)
          entry as String: {for (final MapEntry(key: judge, value: v) in (byJudge as Map).entries) int.parse(judge as String): v as bool},
      });
    if (marksOnly) return;
    groupings.addAll({for (final MapEntry(:key, :value) in ((j['groups'] as Map?) ?? const {}).entries) key as String: ExamGrouping.fromJson(value)});
    final exams = list('exams').map(BeltExam.fromJson).toList(), ids = {for (final e in exams) e.id};
    examList
      ..removeWhere((e) => ids.contains(e.id))
      ..addAll(exams);
    entryList
      ..removeWhere((e) => ids.contains(e.examId))
      ..addAll(list('entries').map(BeltExamEntry.fromJson));
    judgeLinkList
      ..clear()
      ..addAll(list('links').map(ExamJudgeLink.fromJson));
  }

  @override
  Future<List<ExamJudgeLink>> openExamJudgeLinks(String examId, List<String> names, int days) async {
    _loadExams(marksOnly: true);
    final links = await super.openExamJudgeLinks(examId, names, days);
    _saveExams();
    return links;
  }

  @override
  Future<void> closeExamJudgeLinks(String examId) async {
    _loadExams(marksOnly: true);
    await super.closeExamJudgeLinks(examId);
    _saveExams();
  }

  @override
  Future<Map<String, Map<int, Map<ExamPart, ExamMark>>>> examJudgeMarks(String examId) {
    _loadExams(marksOnly: true);
    return super.examJudgeMarks(examId);
  }

  @override
  Future<Map<String, Map<int, bool>>> examJudgeVerdicts(String examId) {
    _loadExams(marksOnly: true);
    return super.examJudgeVerdicts(examId);
  }

  @override
  Future<ExamJudgeSheet?> examJudgeSheet(String token) {
    _loadExams(marksOnly: false);
    return super.examJudgeSheet(token);
  }

  @override
  Future<void> saveExamJudgeMarks(String token, String entryId, Map<ExamPart, ExamMark> marks, {bool? verdict}) async {
    _loadExams(marksOnly: false);
    await super.saveExamJudgeMarks(token, entryId, marks, verdict: verdict);
    _saveExams();
  }

  @override
  Future<void> saveExamGrouping(String examId, ExamGrouping groups) async {
    await super.saveExamGrouping(examId, groups);
    _entriesChanged(examId);
  }

  @override
  Future<void> saveBeltExamEntry(BeltExamEntry entry) async {
    await super.saveBeltExamEntry(entry);
    _entriesChanged(entry.examId);
  }

  @override
  Future<void> deleteBeltExamEntry(String id) async {
    final exam = entryList.where((e) => e.id == id).firstOrNull?.examId;
    await super.deleteBeltExamEntry(id);
    if (exam != null) _entriesChanged(exam);
  }

  void _entriesChanged(String examId) {
    if (!judgeLinkList.any((l) => l.examId == examId)) return;
    _loadExams(marksOnly: true);
    _saveExams();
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
