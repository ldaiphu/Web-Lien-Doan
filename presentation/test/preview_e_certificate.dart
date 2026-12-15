// Local preview of "Tải giấy chứng nhận (bản điện tử)" in member profiles, on made-up demo data: no
// Supabase, nothing leaves the browser. It starts signed in as the kế toán on "Hồ sơ thành viên":
// open a profile → "Giấy chứng nhận cấp đai" → the download button next to the QR one. The copy is
// drawn on the federation's blank form: pick its picture with "Tải ảnh phôi" in that window, then
// "Lưu cho liên đoàn". A picture picked here lives in this tab only (blob URL) and is gone on reload.
//   cd presentation && flutter run -d web-server --web-port 5605 -t test/preview_e_certificate.dart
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
    'Đã đăng nhập Kế toán (ketoan): mở hồ sơ → "Giấy chứng nhận cấp đai" → nút tải cạnh nút QR.\n'
    'Lần đầu: "Tải ảnh phôi" → chọn ảnh phôi trống → "Lưu cho liên đoàn" (làm cho cả hai loại giấy).\n'
    'Nguyễn Văn An: Thủ khoa, có số giấy · Trần Thị Bình: Á khoa, chưa in số · Lê Văn Cường: Đạt.\n'
    'Không thấy nút tải: HLV ${FakeRepository.coachEmail}  ·  Thấy: Master ${FakeRepository.masterEmail}, chutich, tongthuky';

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

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _PreviewRepository();
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);
  repo.users[loginToEmail('chutich')] = (StaffRole.president, null, null);
  repo.users[loginToEmail('tongthuky')] = (StaffRole.generalSecretary, null, null);
  repo.examList
    ..clear()
    ..add(BeltExam(
      id: 'x1',
      name: 'Kỳ thi thăng đai mẫu tháng 11/2026',
      examDate: DateTime(2026, 11, 15),
      location: 'Nhà thi đấu mẫu',
      decisionNo: '01/QĐ-MẪU',
      status: ExamStatus.confirmed,
    ));
  repo.entryList
    ..clear()
    ..addAll(const [
      BeltExamEntry(id: 'g1', examId: 'x1', clubId: 'c1', athleteId: 'a1', fullName: 'Nguyễn Văn An', birthYear: 2010, gender: 'Nam',
          currentBelt: 'Đai xanh dương', targetBelt: 'Đai đỏ', result: ExamResult.top),
      BeltExamEntry(id: 'g2', examId: 'x1', clubId: 'c1', athleteId: 'a2', fullName: 'Trần Thị Bình', birthYear: 2012, gender: 'Nữ',
          currentBelt: 'Đai vàng', targetBelt: 'Đai cam', result: ExamResult.runnerUp),
      BeltExamEntry(id: 'g3', examId: 'x1', clubId: 'c2', athleteId: 'a3', fullName: 'Lê Văn Cường', birthYear: 2009, gender: 'Nam',
          currentBelt: 'Đai cam', targetBelt: 'Đai xanh lá', result: ExamResult.passed),
    ]);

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
  // the results are in the profiles, the recognition decision is recorded, and the Thủ khoa's
  // certificate was printed on the form (so it has its number)
  await state.publishExamResults('x1');
  final exam = state.examById('x1')!;
  await state.saveExamRecognition(exam, '125', DateTime(2026, 12, 5));
  await state.setCertificateSeries(2026, 41);
  final first = state.certificateFor(forBelt: true, sourceId: 'g1');
  if (first != null) await state.numberBeltCertificates([first.code], 2026);
  await state.refresh();
  state.go(AppPage.athletes);
}
