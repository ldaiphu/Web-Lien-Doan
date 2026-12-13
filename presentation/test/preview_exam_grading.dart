// Local preview of "Chấm kết quả" (belt exams) on made-up demo data: no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_exam_grading.dart
// Files sent in the preview live in this tab only (blob URLs) and are gone on reload.
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';

/// The test repository, with documents kept as blob URLs so they open and preview.
class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};
  var _n = 0;

  String _keep(Uint8List bytes, String mime, String name) {
    final path = 'documents/demo${++_n}-$name';
    _urls[path] = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));
    return path;
  }

  @override
  Future<void> sendDocument(ClubDocument meta, PickedFile file) async => documentList.insert(0, _document(meta, file));

  @override
  Future<void> deleteDocument(ClubDocument doc) async => documentList.removeWhere((d) => d.id == doc.id);

  @override
  Future<String?> documentUrl(String path) async => _urls[path];

  ClubDocument _document(ClubDocument meta, PickedFile file) => ClubDocument(
        id: 'doc${++_n}',
        clubId: meta.clubId,
        toFederation: meta.toFederation,
        kind: meta.kind,
        examId: meta.examId,
        title: meta.title,
        filePath: _keep(file.bytes, file.mimeType, file.name),
        fileName: file.name,
        mimeType: file.mimeType,
        sizeBytes: file.bytes.length,
        createdAt: DateTime.now(),
      );
}

const _clubs = {'c1': 'Quang Trung Karate', 'c2': 'Karate Center', 'c4': 'Võ đường Mẫu'};

/// Made-up candidates: (id, club, name, year, gender, current belt, target belt, result).
const _people = [
  ('n1', 'c1', 'Nguyễn Văn An', 2010, 'Nam', 'Đai vàng', 'Đai cam', ExamResult.pending),
  ('n2', 'c1', 'Trần Thị Bình', 2011, 'Nữ', 'Đai xanh lá', 'Đai xanh dương', ExamResult.pending),
  ('n3', 'c1', 'Lê Minh Châu', 2012, 'Nữ', 'Đai trắng', 'Đai vàng', ExamResult.pending),
  ('n4', 'c1', 'Phạm Quốc Dũng', 2009, 'Nam', 'Đai xanh dương', 'Đai đỏ', ExamResult.pending),
  ('n5', 'c2', 'Hoàng Gia Huy', 2013, 'Nam', 'Đai trắng', 'Đai vàng', ExamResult.pending),
  ('n6', 'c2', 'Vũ Ngọc Lan', 2012, 'Nữ', 'Đai vàng', 'Đai cam', ExamResult.pending),
  ('n7', 'c2', 'Đặng Hữu Phúc', 2010, 'Nam', 'Đai xanh lá', 'Đai xanh dương', ExamResult.pending),
  ('n8', 'c4', 'Bùi Thanh Tâm', 2011, 'Nữ', 'Đai trắng', 'Đai vàng', ExamResult.pending),
  ('n9', 'c4', 'Ngô Đức Thịnh', 2008, 'Nam', 'Đai đỏ', 'Đai nâu cấp 1', ExamResult.pending),
  // the club's own exam
  ('m1', 'c1', 'Đỗ Hải Yến', 2014, 'Nữ', 'Đai trắng', 'Đai vàng', ExamResult.pending),
  ('m2', 'c1', 'Trịnh Văn Khoa', 2013, 'Nam', 'Đai vàng', 'Đai cam', ExamResult.pending),
  ('m3', 'c1', 'Mai Thu Hà', 2012, 'Nữ', 'Đai vàng', 'Đai cam', ExamResult.pending),
];

_PreviewRepository _demo() {
  final repo = _PreviewRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.clubList.add(const Club(id: 'c4', name: 'Võ đường Mẫu'));
  repo.examList
    ..[0] = repo.examList[0].copyWith(decisionNo: '01/QĐ-MẪU', resultsDue: DateTime(2099, 3, 4, 23, 59))
    ..add(BeltExam(
      id: 'e2',
      name: 'Kỳ thi thăng đai CLB Quang Trung tháng 3/2099',
      examDate: DateTime(2099, 3, 15),
      location: 'Nhà tập CLB Quang Trung',
      clubId: 'c1',
      status: ExamStatus.confirmed,
      resultsDue: DateTime(2099, 3, 22, 23, 59),
    ));
  for (final (id, club, name, year, gender, current, target, result) in _people) {
    repo.entryList.add(BeltExamEntry(
      id: id,
      examId: id.startsWith('m') ? 'e2' : 'e1',
      clubId: club,
      fullName: name,
      birthYear: year,
      gender: gender,
      currentBelt: current,
      targetBelt: target,
      result: result,
    ));
  }
  return repo;
}

/// The result file a club sends from the exam venue: its list with the marks of the examiners,
/// made here as a PDF of the club's candidates.
Future<void> _sendResultFile(_PreviewRepository repo, String examId, String clubId) async {
  final exam = repo.examList.firstWhere((e) => e.id == examId);
  final people = repo.entryList.where((e) => e.examId == examId && e.clubId == clubId).toList();
  final table = ExportTable(
    issuer: [kFederationName, _clubs[clubId]!.toUpperCase()],
    title: 'Kết quả thi thăng đai',
    subtitle: '${exam.name} · bảng điểm của giám khảo (bản mẫu)',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 26),
      ExportColumn('Năm sinh', width: 10, center: true),
      ExportColumn('Đai dự thi', width: 18),
      ExportColumn('Kihon', width: 10, center: true),
      ExportColumn('Kata', width: 10, center: true),
      ExportColumn('Kumite', width: 10, center: true),
      ExportColumn('Kết luận', width: 14, center: true),
    ],
    rows: [
      for (final (i, e) in people.indexed)
        [i + 1, e.fullName, e.birthYear, e.targetBelt, 8 - i % 3, 7 + i % 2, 7, i == people.length - 1 && i > 1 ? 'Không đạt' : 'Đạt'],
    ],
    signers: const ['Giám khảo', 'Trưởng CLB'],
  );
  final pdf = await exportPdf(table);
  await repo.sendDocument(
    ClubDocument(
      clubId: clubId,
      toFederation: true,
      kind: DocumentKind.examResult,
      examId: examId,
      title: 'Kết quả thi thăng đai – ${exam.name}',
      fileName: '',
    ),
    PickedFile(pdf, 'ket-qua-${clubId == 'c1' ? 'quang-trung' : clubId == 'c2' ? 'karate-center' : 'vo-duong-mau'}.pdf', kPdfMime),
  );
}

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Kế toán: ketoan  ·  Master: ${FakeRepository.masterEmail}  ·  HLV CLB Quang Trung: ${FakeRepository.coachEmail}';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _demo();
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
  await _sendResultFile(repo, 'e1', 'c1');
  await _sendResultFile(repo, 'e1', 'c2');
  await _sendResultFile(repo, 'e2', 'c1');
  await state.init();
}
