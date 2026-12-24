// Local preview of "Tài liệu hướng dẫn sử dụng website" (PDF documents and videos) on made-up demo
// data: no Supabase, nothing leaves the browser. It starts signed in as the master on "Tổng quan";
// the PDF picked or listed opens from this tab (a blob URL) and is gone on reload.
//   cd presentation && flutter run -d web-server --web-port 5602 -t test/preview_guide_documents.dart
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
// ignore: depend_on_referenced_packages
import 'package:pdf/widgets.dart' as pw;
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';

const _note = 'BẢN XEM TRƯỚC · dữ liệu mẫu\n'
    'Tổng quan → "Tài liệu hướng dẫn sử dụng website"; Giải đấu → "Tài liệu hướng dẫn cho đơn vị ngoài liên đoàn".';

/// The test repository, with uploaded guide files kept as blob URLs so a PDF opens in a new tab.
class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};
  var _n = 0;

  String keep(Uint8List bytes, String name) {
    final pdf = name.toLowerCase().endsWith('.pdf');
    final path = 'demo${++_n}.${pdf ? 'pdf' : 'mp4'}';
    _urls[path] = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: pdf ? 'application/pdf' : 'video/mp4')));
    return path;
  }

  @override
  Future<String> uploadGuideVideo(PickedFile file) async => keep(file.bytes, file.name);

  @override
  String guideVideoUrl(String path) => _urls[path] ?? super.guideVideoUrl(path);
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _PreviewRepository();
  final sample = pw.Document()..addPage(pw.Page(build: (_) => pw.Center(child: pw.Text('Tai lieu huong dan (ban mau)'))));
  final pdf = repo.keep(await sample.save(), 'mau.pdf');
  repo.guideVideoList.addAll([
    GuideVideo(
      id: 'v1',
      title: 'Hướng dẫn nhập hồ sơ thành viên',
      note: 'Bộ ảnh hướng dẫn từng bước (PDF)',
      videoPath: pdf,
      fileName: 'Huong dan nhap ho so thanh vien.pdf',
      sortOrder: 1,
      createdAt: DateTime(2026, 12, 24),
    ),
    GuideVideo(
      id: 'v2',
      title: 'Video: nhập hồ sơ thành viên',
      videoUrl: 'https://youtu.be/dQw4w9WgXcQ',
      sortOrder: 2,
      createdAt: DateTime(2026, 12, 24),
    ),
    GuideVideo(
      id: 'v3',
      title: 'Hướng dẫn đăng ký giải đấu cho đơn vị ngoài liên đoàn',
      videoPath: pdf,
      fileName: 'Huong dan giai dau cho don vi ngoai lien doan.pdf',
      sortOrder: 1,
      createdAt: DateTime(2026, 12, 24),
      placement: GuideVideoPlacement.tournamentGuest,
    ),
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
            child: Text(_note, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.openSection(AppPage.overview, AppState.guideVideosSection);
}
