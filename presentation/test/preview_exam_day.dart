// Local preview of candidates added on the exam day, on made-up demo data: no Supabase, nothing leaves
// the browser. Both exams are confirmed and held today: the club's own (which invites Karate Center) and
// one of Karate Center that invites the club. It starts signed in as the club on its exam.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_exam_day.dart
// Files sent in the preview live in this tab only (blob URLs) and are gone on reload.
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';

/// The test repository, with documents kept as blob URLs so they open and preview.
class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};
  var _n = 0;

  @override
  Future<void> sendDocument(ClubDocument meta, PickedFile file) async {
    final path = 'documents/demo${++_n}-${file.name}';
    _urls[path] = web.URL.createObjectURL(web.Blob([file.bytes.toJS].toJS, web.BlobPropertyBag(type: file.mimeType)));
    documentList.insert(
      0,
      ClubDocument(
        id: 'doc$_n',
        clubId: meta.clubId,
        toFederation: meta.toFederation,
        kind: meta.kind,
        examId: meta.examId,
        title: meta.title,
        filePath: path,
        fileName: file.name,
        mimeType: file.mimeType,
        sizeBytes: Uint8List.fromList(file.bytes).length,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> deleteDocument(ClubDocument doc) async => documentList.removeWhere((d) => d.id == doc.id);

  @override
  Future<String?> documentUrl(String path) async => _urls[path];
}

/// Made-up candidates of the club's exam: (name, year, gender, current belt, target belt).
const _people = [
  ('Đỗ Hải Yến', 2014, 'Nữ', 'Đai trắng', 'Đai vàng'),
  ('Trịnh Văn Khoa', 2013, 'Nam', 'Đai vàng', 'Đai cam'),
  ('Mai Thu Hà', 2012, 'Nữ', 'Đai vàng', 'Đai cam'),
  ('Lý Minh Quân', 2011, 'Nam', 'Đai cam', 'Đai xanh lá'),
  ('Tô Ngọc Ánh', 2012, 'Nữ', 'Đai trắng', 'Đai vàng'),
  ('Kiều Văn Sơn', 2010, 'Nam', 'Đai xanh lá', 'Đai xanh dương'),
  ('Lâm Thị Thảo', 2009, 'Nữ', 'Đai xanh dương', 'Kiểm tra đai đỏ'),
  ('Quách Gia Bảo', 2015, 'Nam', 'Đai trắng', 'Đai vàng'),
];

final _today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

_PreviewRepository _demo() {
  final repo = _PreviewRepository();
  repo.athleteList.add(const Athlete(
    id: 'head1',
    clubId: 'c1',
    fullName: 'Nguyễn Văn Mẫu',
    birthYear: 1985,
    gender: 'Nam',
    position: MemberPosition.clubHead,
  ));
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB Quang Trung tháng 3/2099',
    examDate: _today,
    examTime: '07:30',
    commune: 'Phường Xuân Hương - Đà Lạt',
    location: 'Nhà tập CLB Quang Trung, 12 Quang Trung',
    clubId: 'c1',
    guestClubIds: const ['c2'],
    status: ExamStatus.confirmed,
  ));
  // an exam of Karate Center that invites Quang Trung
  repo.examList.add(BeltExam(
    id: 'e3',
    name: 'Kỳ thi thăng đai Karate Center tháng 6/2099',
    examDate: _today,
    examTime: '08:00',
    commune: 'Phường 1 Bảo Lộc',
    location: 'Nhà tập Karate Center',
    clubId: 'c2',
    guestClubIds: const ['c1'],
    registrationDeadline: _today.subtract(const Duration(days: 3)),
    status: ExamStatus.confirmed,
  ));
  for (final (i, (name, year, gender, current, target)) in _people.indexed) {
    repo.entryList.add(BeltExamEntry(
      id: 'm$i',
      examId: i < 7 ? 'e2' : 'e3',
      clubId: i < 5 ? 'c1' : 'c2',
      fullName: name,
      birthYear: year,
      gender: gender,
      currentBelt: current,
      targetBelt: target,
      createdAt: DateTime(2099, 3, 1, 8, i),
    ));
  }
  return repo;
}

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'CLB Quang Trung: ${FakeRepository.coachEmail}  ·  Master: ${FakeRepository.masterEmail}  ·  Kế toán: ketoan';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _demo();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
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
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  state.openExam('e2');
}
