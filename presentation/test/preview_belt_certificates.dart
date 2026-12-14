// Local preview of the federation's belt certificates and certificates of merit for Thủ khoa,
// printed onto its pre-printed forms, on made-up demo data: no Supabase, nothing leaves the browser.
// It starts signed in as the kế toán on "Quản trị viên"; open "Thi thăng đai" → "Chấm kết quả" of
// the demo exam → "5. In giấy chứng nhận" or "In giấy khen thủ khoa".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_belt_certificates.dart
// A form picture picked in the preview lives in this tab only (blob URL) and is gone on reload.
import 'dart:js_interop';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';

const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập Kế toán (ketoan): tab "Thi thăng đai" → "Chấm kết quả" của kỳ thi mẫu → "5. In giấy chứng nhận".\n'
    '"Căn chỉnh vị trí in" → "Tải ảnh phôi": chọn ảnh phôi trên máy để làm nền. Master: ${FakeRepository.masterEmail}';

/// The test repository, with the form pictures kept as blob URLs so they show.
class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};
  var _n = 0;

  @override
  Future<String> uploadFederationCertificateForm(CertificateFormKind kind, PickedFile file) async {
    final path = '${kind.folder}/demo${++_n}.${file.mimeType == 'image/png' ? 'png' : 'jpg'}';
    _urls[path] = web.URL.createObjectURL(web.Blob([file.bytes.toJS].toJS, web.BlobPropertyBag(type: file.mimeType)));
    return path;
  }

  @override
  Future<String?> documentUrl(String path) async => _urls[path];
}

/// Made-up candidates: (id, club, name, year, gender, current belt, target belt, result).
const _people = [
  ('b1', 'c1', 'Nguyễn Văn Mẫu Một', 2004, 'Nam', 'Đai nâu cấp 1', 'Huyền đai Nhất đẳng', ExamResult.top),
  ('b2', 'c2', 'Trần Thị Mẫu Hai', 2005, 'Nữ', 'Đai nâu cấp 1', 'Huyền đai Nhất đẳng', ExamResult.passed),
  ('b3', 'c1', 'Lê Văn Mẫu Ba', 2009, 'Nam', 'Đai xanh dương', 'Đai đỏ', ExamResult.top),
  ('b4', 'c2', 'Phạm Thị Mẫu Bốn', 2010, 'Nữ', 'Đai xanh dương', 'Đai đỏ', ExamResult.runnerUp),
  ('b5', 'c1', 'Hoàng Văn Mẫu Năm', 2012, 'Nam', 'Đai vàng', 'Đai cam', ExamResult.passed),
  ('b6', 'c3', 'Vũ Thị Mẫu Sáu', 2013, 'Nữ', 'Đai vàng', 'Đai cam', ExamResult.passed),
  ('b7', 'c3', 'Đặng Văn Mẫu Bảy', 2014, 'Nam', 'Đai trắng', 'Đai vàng', ExamResult.passed),
  // a check level passes with no certificate, a failure gets nothing
  ('b8', 'c2', 'Bùi Văn Mẫu Tám', 2008, 'Nam', 'Đai xanh dương', 'Kiểm tra đai đỏ', ExamResult.passed),
  ('b9', 'c3', 'Ngô Thị Mẫu Chín', 2014, 'Nữ', 'Đai trắng', 'Đai vàng', ExamResult.failed),
];

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _PreviewRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.clubList
    ..clear()
    ..addAll(const [
      Club(id: 'c1', name: 'CLB Karate Mẫu'),
      Club(id: 'c2', name: 'Võ đường Mẫu'),
      Club(id: 'c3', name: 'CLB Karate Thử Nghiệm'),
    ]);
  repo.examList
    ..clear()
    ..add(BeltExam(
      id: 'x1',
      name: 'Kỳ thi thăng đai mẫu tháng 12/2026',
      examDate: DateTime(2026, 12, 6),
      location: 'Nhà thi đấu mẫu',
      decisionNo: '01/QĐ-MẪU',
      status: ExamStatus.confirmed,
      resultsDue: DateTime(2026, 12, 13, 23, 59),
    ));
  repo.entryList.clear();
  for (final (id, club, name, year, gender, current, target, result) in _people) {
    repo.entryList.add(BeltExamEntry(
      id: id,
      examId: 'x1',
      clubId: club,
      fullName: name,
      birthYear: year,
      gender: gender,
      currentBelt: current,
      targetBelt: target,
      result: result,
    ));
  }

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
  await state.signIn('ketoan', FakeRepository.password);
  // the results are already in the profiles: every pass has its certificate with a QR code
  await state.publishExamResults('x1');
  state.go(AppPage.admin);
}
