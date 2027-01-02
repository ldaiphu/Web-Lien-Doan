// Local preview of "Quyết định thành lập Ban giám khảo" for belt exams, on made-up demo data: no
// Supabase, nothing leaves the browser. It starts signed in as the kế toán on the club exam of CLB Quang
// Trung (which invites Karate Center); the club already sent its request. Step 2 "Quyết định tổ chức
// kỳ thi" has the button that opens the judging board.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_exam_board.dart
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
    examDate: DateTime(2099, 3, 15),
    examTime: '07:30',
    commune: 'Phường Xuân Hương - Đà Lạt',
    location: 'Nhà tập CLB Quang Trung, 12 Quang Trung',
    clubId: 'c1',
    guestClubIds: const ['c2'],
    status: ExamStatus.proposed,
    note: 'Võ sinh mặc võ phục trắng, có mặt trước 07:00.',
    proposedJudges: const [
      ExamJudge(name: 'Giám Khảo Mẫu Một', position: 'Phó Chủ tịch Liên đoàn', role: 'Trưởng ban'),
      ExamJudge(name: 'Giám Khảo Mẫu Hai', position: 'HLV Karate', role: 'Phó ban'),
      ExamJudge(salutation: 'Bà', name: 'Giám Khảo Mẫu Ba', position: 'HLV Karate'),
    ],
  ));
  // an exam of Karate Center that invites Quang Trung
  repo.examList.add(BeltExam(
    id: 'e3',
    name: 'Kỳ thi thăng đai Karate Center tháng 6/2099',
    examDate: DateTime(2099, 6, 20),
    examTime: '08:00',
    commune: 'Phường 1 Bảo Lộc',
    location: 'Nhà tập Karate Center',
    clubId: 'c2',
    guestClubIds: const ['c1'],
    registrationDeadline: DateTime(2099, 6, 10, 23, 59),
  ));
  // the request the club sent, quoted by the decision
  repo.documentList.add(ClubDocument(
    id: 'req1',
    clubId: 'c1',
    toFederation: true,
    kind: DocumentKind.examApplication,
    examId: 'e2',
    title: 'Tờ trình tổ chức thi lên đai (bản tự tạo, 7 võ sinh) – Kỳ thi thăng đai CLB Quang Trung tháng 3/2099',
    filePath: 'documents/to-trinh.pdf',
    fileName: 'to-trinh.pdf',
    createdAt: DateTime(2099, 3, 2, 9),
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
    'Kế toán: ketoan  ·  Master: ${FakeRepository.masterEmail}  ·  CLB Quang Trung: ${FakeRepository.coachEmail}';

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
  await state.signIn(loginToEmail('ketoan'), FakeRepository.password);
  state.openExam('e2');
}
