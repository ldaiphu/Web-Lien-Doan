// Local preview of the belt certificates on member profiles (number and date next to each paper,
// Thủ khoa / Á khoa, decisions of belts earned elsewhere) and of "Hủy cập nhật vào hồ sơ".
// Made-up demo data: no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_profile_certs.dart
// Pictures and files picked in the preview live in this tab only (blob URLs) and are gone on reload.
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';

/// The test repository, with pictures and documents kept as blob URLs so they show and open.
class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};
  var _n = 0;

  String _keep(String folder, Uint8List bytes, String mime, String name) {
    final path = '$folder/demo${++_n}-$name';
    _urls[path] = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));
    return path;
  }

  @override
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType}) async =>
      _keep(clubId, bytes, mimeType, 'anh.${mimeType.endsWith('png') ? 'png' : 'jpg'}');

  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {for (final p in paths) p: ?_urls[p]};

  @override
  Future<void> sendDocument(ClubDocument meta, PickedFile file) async => documentList.insert(
        0,
        ClubDocument(
          id: 'doc${++_n}',
          clubId: meta.clubId,
          toFederation: meta.toFederation,
          kind: meta.kind,
          examId: meta.examId,
          title: meta.title,
          filePath: _keep('documents', file.bytes, file.mimeType, file.name),
          fileName: file.name,
          mimeType: file.mimeType,
          sizeBytes: file.bytes.length,
          createdAt: DateTime.now(),
        ),
      );

  @override
  Future<void> deleteDocument(ClubDocument doc) async => documentList.removeWhere((d) => d.id == doc.id);

  @override
  Future<String?> documentUrl(String path) async => _urls[path];
}

/// A made-up paper (certificate or decision) drawn as a PNG, stamped "BẢN MẪU" so it can't pass for a real one.
Future<Uint8List> _paper({required bool portrait, required Color frame, required List<(String, TextStyle)> lines}) async {
  final w = portrait ? 700.0 : 990.0, h = portrait ? 990.0 : 700.0;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = UIColor.white);
  c.drawRect(Rect.fromLTWH(16, 16, w - 32, h - 32), Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 8
    ..color = frame);
  c.drawRect(Rect.fromLTWH(30, 30, w - 60, h - 60), Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = frame);
  var y = h * 0.12;
  for (final (text, style) in lines) {
    final tp = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textAlign: TextAlign.center)
      ..layout(maxWidth: w - 100);
    tp.paint(c, Offset((w - tp.width) / 2, y));
    y += tp.height + h * 0.035;
  }
  c.save();
  c.translate(w / 2, h / 2);
  c.rotate(-0.45);
  final mark = TextPainter(
    text: TextSpan(text: 'BẢN MẪU', style: AppTextStyle.h1.copyWith(fontSize: w * 0.14, color: UIColor.redLine)),
    textDirection: TextDirection.ltr,
  )..layout();
  mark.paint(c, Offset(-mark.width / 2, -mark.height / 2));
  c.restore();
  final image = await rec.endRecording().toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

final _head = AppTextStyle.bodyStrong.copyWith(fontSize: 18, color: UIColor.text);
final _title = AppTextStyle.h1.copyWith(fontSize: 40, color: UIColor.redText);
final _name = AppTextStyle.h2.copyWith(fontSize: 30, color: UIColor.text);
final _line = AppTextStyle.body.copyWith(fontSize: 20, color: UIColor.textBody);

Future<String> _image(_PreviewRepository repo, String clubId, Future<Uint8List> png) async =>
    repo.uploadImage(clubId: clubId, bytes: await png, mimeType: 'image/png');

/// Profiles with certificates of every kind, a federation exam already put into the profiles
/// (Thủ khoa, Á khoa) with its decision, and an exam still to grade.
Future<_PreviewRepository> _demo() async {
  final repo = _PreviewRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);

  final scanUp = await _image(repo, 'c1', _paper(portrait: false, frame: UIColor.red, lines: [
    ('LIÊN ĐOÀN KARATE (BẢN MẪU)', _head),
    ('GIẤY CHỨNG NHẬN', _title),
    ('Nguyễn Văn An', _name),
    ('Đạt Đai xanh dương', _line),
    ('Số: 125/2098 (mẫu)', _line),
  ]));
  final scanOut = await _image(repo, 'c1', _paper(portrait: true, frame: UIColor.beltBlue, lines: [
    ('CLB KARATE NGOÀI TỈNH (MẪU)', _head),
    ('CHỨNG NHẬN ĐAI', _title),
    ('Nguyễn Văn An', _name),
    ('Đai xanh lá', _line),
  ]));
  final decisionOut = await _image(repo, 'c1', _paper(portrait: true, frame: UIColor.textMuted, lines: [
    ('CLB KARATE NGOÀI TỈNH (MẪU)', _head),
    ('QUYẾT ĐỊNH', _title),
    ('Công nhận kết quả thi lên đai', _line),
    ('Nguyễn Văn An – Đai xanh lá', _name),
    ('Số: 12/QĐ-MẪU', _line),
  ]));
  final federation = await _image(repo, 'c1', _paper(portrait: false, frame: UIColor.boardGold, lines: [
    ('LIÊN ĐOÀN KARATE (BẢN MẪU)', _head),
    ('GIẤY CHỨNG NHẬN', _title),
    ('Nguyễn Văn An', _name),
    ('Hội viên Liên đoàn', _line),
  ]));

  repo.athleteList
    ..[0] = Athlete(
      id: 'a1',
      clubId: 'c1',
      fullName: 'Nguyễn Văn An',
      birthYear: 2010,
      gender: 'Nam',
      beltRank: 'Đai xanh dương',
      certificatePaths: [scanUp, scanOut],
      certificatePortrait: const [false, true],
      certificateDetails: [
        CertificateDetail(belt: 'Đai xanh dương', number: '125/2098/LĐK', date: DateTime(2098, 12, 20)),
        CertificateDetail(belt: 'Đai xanh lá', number: 'NT-0457', date: DateTime(2097, 6, 10), decisionPath: decisionOut),
      ],
      federationCertNo: 'LĐ-015/2099',
      federationCertDate: DateTime(2099, 1, 5),
      federationCertPath: federation,
    )
    // a profile saved before the per-paper details: only the old number, no scan
    ..[1] = const Athlete(id: 'a2', clubId: 'c1', fullName: 'Trần Thị Bình', birthYear: 2012, gender: 'Nữ', beltRank: 'Đai vàng', beltCertificateNo: 'CN-01')
    ..[2] = const Athlete(id: 'a3', clubId: 'c2', fullName: 'Lê Văn Cường', birthYear: 2009, gender: 'Nam', beltRank: 'Đai cam');

  repo.examList
    ..[0] = repo.examList[0].copyWith(decisionNo: '01/QĐ-MẪU')
    ..add(BeltExam(
      id: 'e3',
      name: 'Kỳ thi thăng đai tháng 1/2099',
      examDate: DateTime(2099, 1, 18),
      location: 'Nhà thi đấu Đà Lạt',
      status: ExamStatus.confirmed,
      decisionNo: '05/QĐ-MẪU',
    ));
  repo.entryList.addAll(const [
    BeltExamEntry(id: 'g1', examId: 'e3', clubId: 'c1', athleteId: 'a1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam',
        currentBelt: 'Đai xanh dương', targetBelt: 'Đai đỏ', result: ExamResult.top),
    BeltExamEntry(id: 'g2', examId: 'e3', clubId: 'c1', athleteId: 'a2', fullName: 'Trần Thị Bình', birthYear: 2012, gender: 'Nữ',
        currentBelt: 'Đai vàng', targetBelt: 'Đai cam', result: ExamResult.runnerUp),
    BeltExamEntry(id: 'g3', examId: 'e3', clubId: 'c2', athleteId: 'a3', fullName: 'Lê Văn Cường', birthYear: 2009, gender: 'Nam',
        currentBelt: 'Đai cam', targetBelt: 'Đai xanh lá', result: ExamResult.passed),
    BeltExamEntry(id: 'g4', examId: 'e3', clubId: 'c2', fullName: 'Phan Thị Diệu', birthYear: 2011, gender: 'Nữ',
        currentBelt: 'Đai trắng', targetBelt: 'Đai vàng', result: ExamResult.failed),
    // still to grade: try "Chấm kết quả", "Cập nhật thành tích vào hồ sơ" and the undo here too
    BeltExamEntry(id: 'g5', examId: 'e1', clubId: 'c2', athleteId: 'a3', fullName: 'Lê Văn Cường', birthYear: 2009, gender: 'Nam',
        currentBelt: 'Đai xanh lá', targetBelt: 'Đai xanh dương'),
    BeltExamEntry(id: 'g6', examId: 'e1', clubId: 'c1', fullName: 'Đỗ Hải Yến', birthYear: 2014, gender: 'Nữ',
        currentBelt: 'Đai trắng', targetBelt: 'Đai vàng'),
  ]);
  await repo.publishExamResults('e3');

  // the recognition decision the kế toán sent for e3
  final pdf = await exportPdf(ExportTable(
    issuer: const [kFederationName, 'BẢN MẪU'],
    title: 'Quyết định công nhận kết quả thi (bản mẫu)',
    subtitle: 'Kỳ thi thăng đai tháng 1/2099 · dữ liệu giả',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 28),
      ExportColumn('Năm sinh', width: 10, center: true),
      ExportColumn('Cấp đai', width: 18),
      ExportColumn('Ghi chú', width: 14),
    ],
    rows: const [
      [1, 'Nguyễn Văn An', 2010, 'Đai đỏ', 'Thủ khoa'],
      [2, 'Trần Thị Bình', 2012, 'Đai cam', 'Á khoa'],
      [3, 'Lê Văn Cường', 2009, 'Đai xanh lá', ''],
    ],
    signers: const ['Chủ tịch'],
  ));
  await repo.sendDocument(
    const ClubDocument(
      toFederation: false,
      kind: DocumentKind.examDecision,
      examId: 'e3',
      title: 'Quyết định công nhận kết quả thi – Kỳ thi thăng đai tháng 1/2099',
      fileName: '',
    ),
    PickedFile(pdf, 'quyet-dinh-cong-nhan-thang-1-2099.pdf', kPdfMime),
  );
  return repo;
}

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Kế toán: ketoan  ·  Master: ${FakeRepository.masterEmail}  ·  HLV CLB Quang Trung: ${FakeRepository.coachEmail}';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = await _demo();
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
            child: Text(_accounts, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
}
