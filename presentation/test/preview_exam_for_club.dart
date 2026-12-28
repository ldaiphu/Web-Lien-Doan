// Local preview of "Tạo kỳ thi" for clubs that sent their belt exam request on paper, on made-up demo
// data: no Supabase, nothing leaves the browser. It starts signed in as the kế toán on "Quản trị viên →
// Thi thăng đai". "Tạo kỳ thi" picks the organizing club and "Đã có quyết định, xác nhận ngay"; on the
// exam page the office uploads the paper request and adds the list with "Nhập danh sách từ Excel"
// (download the template there, fill it in, pick it). "Lấy thông tin từ quyết định (PDF)" in the form
// reads a decision with text (not a scan) and fills in the club, number, date, time and place.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_exam_for_club.dart
// Files sent in the preview live in this tab only (blob URLs) and are gone on reload.
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/admin_tabs.dart';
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

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Kế toán: ketoan  ·  Master: ${FakeRepository.masterEmail}  ·  CLB Quang Trung: ${FakeRepository.coachEmail}';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _PreviewRepository();
  // a club named like the one in the office's real decisions, so a real file finds its club
  repo.clubList.add(Club(id: 'c-qt', name: 'CLB Karate xã Quảng Tín'));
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
  state.go(AppPage.admin);
  state.pickAdminTab(kAdminTabExams);
}
