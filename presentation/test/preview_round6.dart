// Local preview of brief round 6 on made-up demo data: no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d chrome --web-port 5600 -t test/preview_round6.dart
// Pictures and videos picked in the preview live in this tab only (blob URLs) and are gone on reload.
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';

/// The test repository, plus files kept as blob URLs so uploaded photos and clips show.
class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};
  var _n = 0;

  static String _ext(String mime, [String? name]) {
    final dot = name?.lastIndexOf('.') ?? -1;
    if (name != null && dot > 0) return name.substring(dot + 1).toLowerCase();
    return switch (mime) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      'video/webm' => 'webm',
      'video/quicktime' => 'mov',
      'video/mp4' => 'mp4',
      _ => 'jpg',
    };
  }

  String _keep(String folder, Uint8List bytes, String mime, [String? name]) {
    final path = '${folder.isEmpty ? '' : '$folder/'}demo${++_n}.${_ext(mime, name)}';
    _urls[path] = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));
    return path;
  }

  @override
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType}) async =>
      _keep(clubId, bytes, mimeType);

  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {
        for (final p in paths)
          if (_urls[p] != null) p: _urls[p]!,
      };

  @override
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType, {String folder = 'posts'}) async => _keep(folder, bytes, mimeType);

  @override
  String publicImageUrl(String path) => _urls[path] ?? super.publicImageUrl(path);

  @override
  Future<String> uploadGuideVideo(PickedFile file) async => _keep('', file.bytes, file.mimeType, file.name);

  @override
  String guideVideoUrl(String path) => _urls[path] ?? super.guideVideoUrl(path);

  // Documents sent in the preview are listed and open from this tab, like the real ones.
  @override
  Future<void> sendDocument(ClubDocument meta, PickedFile file) async {
    final path = _keep('documents', file.bytes, file.mimeType, file.name);
    documentList.insert(0, _document(meta, path, file.name, file.mimeType, file.bytes.length));
  }

  @override
  Future<void> deleteDocument(ClubDocument doc) async => documentList.removeWhere((d) => d.id == doc.id);

  @override
  Future<String?> documentUrl(String path) async => _urls[path];

  ClubDocument _document(ClubDocument meta, String path, String name, String mime, int size) => ClubDocument(
        id: 'doc${++_n}',
        clubId: meta.clubId,
        toFederation: meta.toFederation,
        kind: meta.kind,
        examId: meta.examId,
        tournamentId: meta.tournamentId,
        title: meta.title,
        filePath: path,
        fileName: name,
        mimeType: mime,
        sizeBytes: size,
        createdAt: DateTime.now(),
      );

  /// A short text file standing in for a decision the kế toán sent.
  void sendDemoDecision(ClubDocument meta) {
    final text = utf8.encode('${meta.title}\n\nTệp mẫu của bản xem trước.');
    final path = _keep('documents', text, 'text/plain;charset=utf-8', 'quyet-dinh-mau.txt');
    documentList.add(_document(meta, path, 'quyet-dinh-mau.txt', 'text/plain;charset=utf-8', text.length));
  }
}

/// Made-up data for the new parts: a VIP Trưởng CLB with a schedule and some attendance, a
/// tournament with individual and team categories, and a guest unit's athlete with a medal.
_PreviewRepository _demo() {
  final repo = _PreviewRepository();
  repo.addClubHead('truong.clb', 'c1', 'Lê Văn Trưởng');
  repo.vips['u-${loginToEmail('truong.clb')}'] = DateTime.now().add(const Duration(days: 30));
  repo.contactList[0] = repo.contactList[0].copyWith(scheduleSlots: [TrainingSlot(days: const [1, 3, 5], start: 1050, end: 1140)]);
  final now = DateTime.now();
  for (var d = DateTime(now.year, now.month); !d.isAfter(now); d = d.add(const Duration(days: 1))) {
    if (![1, 3, 5].contains(d.weekday)) continue;
    if (d.day % 4 != 0) repo.attendanceRows.add(AttendanceEntry(clubId: 'c1', athleteId: 'a1', day: d, mark: AttendanceMark.present));
    if (d.day % 3 == 0) repo.attendanceRows.add(AttendanceEntry(clubId: 'c1', athleteId: 'a2', day: d, mark: AttendanceMark.excused));
    if (d.day % 3 == 1) repo.attendanceRows.add(AttendanceEntry(clubId: 'c1', athleteId: 'a2', day: d, mark: AttendanceMark.present));
  }
  repo.tournamentList[0] = Tournament(
    id: 't1',
    name: 'Giải vô địch các CLB năm 2099',
    startDate: DateTime(2099, 3, 12),
    days: 2,
    categories: const [
      'Kata cá nhân nam',
      'Kata cá nhân nữ',
      'Kumite cá nhân nam -45kg',
      'Kumite cá nhân nam -55kg',
      'Kumite cá nhân nữ -50kg',
      'Kata đồng đội nam',
    ],
    categoryKinds: const {'Kata đồng đội nam': CategoryKind.team4},
    categoryGenders: const {'Kata cá nhân nữ': 'Nữ', 'Kumite cá nhân nữ -50kg': 'Nữ'},
  );
  repo.clubList.add(const Club(id: 'g1', name: 'Võ đường Mẫu', guest: true, guestTournamentId: 't1'));
  repo.registrationList.addAll(const [
    Registration(id: 'r1', tournamentId: 't1', clubId: 'g1', fullName: 'Hoàng Văn Mẫu', birthYear: 2011, gender: 'Nam', category: 'Kata cá nhân nam'),
    Registration(id: 'r2', tournamentId: 't1', clubId: 'g1', fullName: 'Hoàng Văn Mẫu', birthYear: 2011, gender: 'Nam', category: 'Kumite cá nhân nam -45kg'),
  ]);
  repo.resultList.add(const TournamentResult(
      id: 'x1', tournamentId: 't1', category: 'Kata cá nhân nam', place: 1, registrationId: 'r1', clubId: 'g1', fullName: 'Hoàng Văn Mẫu'));
  repo.entryList.add(const BeltExamEntry(
      id: 'n1', examId: 'e1', clubId: 'c1', fullName: 'Trần Thị Bình', birthYear: 2011, targetBelt: 'Đai đỏ', result: ExamResult.passed));
  // The kế toán already sent the decision to hold the exam; the recognition comes after marking.
  repo.sendDemoDecision(const ClubDocument(
    clubId: 'c1',
    toFederation: false,
    kind: DocumentKind.examPlan,
    examId: 'e1',
    title: 'Quyết định tổ chức kỳ thi – Kỳ thi thăng đai quý I/2099',
    fileName: '',
  ));
  return repo;
}

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Master: ${FakeRepository.masterEmail}  ·  Trưởng CLB VIP: truong.clb  ·  HLV: ${FakeRepository.coachEmail}';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(_demo());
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
            child: Text(_accounts, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
}
