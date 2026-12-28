// Local preview of the sponsors' banners, on made-up brands: no Supabase, nothing leaves the
// browser. It starts signed in as the master on "Trang chủ". Pictures picked here live in this tab only.
//   cd presentation && flutter run -d web-server --web-port 5604 -t test/preview_sponsors.dart
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';
import 'sponsor_demo.dart';

const _note = 'BẢN XEM TRƯỚC · thương hiệu và ảnh đều là mẫu\n'
    'Trang chủ → nút "Nhà tài trợ" để thêm, sửa.';

/// The test repository, with public pictures kept as blob URLs so they show.
class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};
  var _n = 0;

  void keep(String path, Uint8List bytes, String mime) =>
      _urls[path] = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));

  @override
  Future<String> uploadPublicImage(Uint8List bytes, String mimeType, {String folder = 'posts'}) async {
    final path = '$folder/demo${++_n}.${mimeType == 'image/png' ? 'png' : 'jpg'}';
    keep(path, bytes, mimeType);
    return path;
  }

  @override
  String publicImageUrl(String path) => _urls[path] ?? super.publicImageUrl(path);
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _PreviewRepository();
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
  // drawn once the app runs: before its first frame the browser never finishes a picture
  await WidgetsBinding.instance.endOfFrame;
  repo
    ..keep('sponsors/gi.png', await demoGi(), 'image/png')
    ..keep('sponsors/tall.png', await demoTall(), 'image/png')
    ..sponsorList.addAll(demoSponsors);
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.go(AppPage.home);
}
