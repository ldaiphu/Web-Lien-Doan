// Local preview of "Bản liên đoàn lưu": the federation's own copy of each Trưởng CLB's papers,
// next to the ones the person sent with the profile. Made-up demo data: no Supabase, nothing
// leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_head_papers.dart
// Files picked in the preview live in this tab only (blob URLs) and are gone on reload.
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';

/// The test repository, with papers kept as blob URLs so they show and open.
class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};
  var _n = 0;

  String _keep(String folder, Uint8List bytes, String mime, String name) {
    final path = '$folder/demo${++_n}-$name';
    _urls[path] = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));
    return path;
  }

  @override
  Future<String> uploadHeadPaperCopyFile(String userId, PickedFile file) async {
    await super.uploadHeadPaperCopyFile(userId, file); // the same rights check
    return _keep('head-records/heads/$userId', file.bytes, file.mimeType, file.name);
  }

  @override
  Future<String> uploadProfileFile(PickedFile file) async {
    await super.uploadProfileFile(file);
    return _keep('profiles/demo', file.bytes, file.mimeType, file.name);
  }

  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {for (final p in paths) p: ?_urls[p]};

  @override
  Future<String?> documentUrl(String path) async => _urls[path];
}

/// A made-up paper drawn as a PNG, stamped "BẢN MẪU" so it can't pass for a real one.
Future<Uint8List> _paper(Size size, Color frame, List<(String, TextStyle)> lines) async {
  final w = size.width, h = size.height;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = UIColor.white);
  c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(12, 12, w - 24, h - 24), const Radius.circular(18)),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = frame,
  );
  var y = h * 0.1;
  for (final (text, style) in lines) {
    final tp = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textAlign: TextAlign.center)
      ..layout(maxWidth: w - 80);
    tp.paint(c, Offset((w - tp.width) / 2, y));
    y += tp.height + h * 0.04;
  }
  c.save();
  c.translate(w / 2, h / 2);
  c.rotate(-0.4);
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

final _head = AppTextStyle.bodyStrong.copyWith(fontSize: 22, color: UIColor.text);
final _title = AppTextStyle.h1.copyWith(fontSize: 38, color: UIColor.redText);
final _line = AppTextStyle.body.copyWith(fontSize: 24, color: UIColor.textBody);

/// The four papers of [name], drawn with [frame] (a different colour for the federation's copy).
Future<Map<ProfileFile, String>> _papers(_PreviewRepository repo, String folder, String name, String copy, Color frame) async {
  const card = Size(856, 540), a4 = Size(700, 990);
  final drawn = {
    ProfileFile.idFront: await _paper(card, frame, [('CĂN CƯỚC · MẶT TRƯỚC', _head), (name, _title), ('Số: 000 000 000 000', _line), (copy, _line)]),
    ProfileFile.idBack: await _paper(card, frame, [('CĂN CƯỚC · MẶT SAU', _head), ('Nơi cư trú: dữ liệu mẫu', _line), (copy, _line)]),
    ProfileFile.application: await _paper(a4, frame, [('ĐƠN XIN THÀNH LẬP', _head), ('CÂU LẠC BỘ KARATE', _title), (name, _line), (copy, _line)]),
    ProfileFile.decision: await _paper(a4, frame, [('QUYẾT ĐỊNH', _title), ('Thành lập câu lạc bộ (mẫu)', _line), (name, _head), (copy, _line)]),
  };
  return {for (final MapEntry(key: f, value: png) in drawn.entries) f: repo._keep(folder, png, 'image/png', '${f.name}.png')};
}

Future<_PreviewRepository> _demo() async {
  final repo = _PreviewRepository()..requireProfiles = true;
  repo.users[loginToEmail('ketoan')] = (StaffRole.accountant, null, null);

  // truong.cho: no club yet, profile waiting for the federation; no copy kept yet
  final waiting = loginToEmail('truong.cho');
  repo.users[waiting] = (null, null, 'Trần Thị Chờ');
  repo.positions[waiting] = MemberPosition.clubHead;
  repo.profiles['u-$waiting'] = AccountProfile(
    userId: 'u-$waiting',
    fullName: 'Trần Thị Chờ',
    birthYear: 1985,
    phone: '0123 456 786',
    files: await _papers(repo, 'profiles/u-$waiting', 'Trần Thị Chờ', 'Bản Trưởng CLB gửi', UIColor.beltBlue),
    status: ProfileStatus.pending,
    updatedAt: DateTime.now(),
  );

  // truong.clb: verified Trưởng CLB of c1; the federation already keeps two of its papers
  repo.addClubHead('truong.clb', 'c1', 'Nguyễn Văn Mẫu');
  final head = loginToEmail('truong.clb');
  repo.profiles['u-$head'] = AccountProfile(
    userId: 'u-$head',
    fullName: 'Nguyễn Văn Mẫu',
    birthYear: 1979,
    phone: '0123 456 789',
    files: await _papers(repo, 'profiles/u-$head', 'Nguyễn Văn Mẫu', 'Bản Trưởng CLB gửi', UIColor.beltBlue),
    status: ProfileStatus.approved,
  );
  final kept = await _papers(repo, 'head-records/heads/u-$head', 'Nguyễn Văn Mẫu', 'Bản liên đoàn lưu', UIColor.boardGold);
  repo.headPaperCopyMap['u-$head'] = HeadPaperCopy(
    userId: 'u-$head',
    files: {ProfileFile.idFront: kept[ProfileFile.idFront]!, ProfileFile.decision: kept[ProfileFile.decision]!},
    note: 'Đã đối chiếu CCCD mặt trước và quyết định thành lập (ghi chú mẫu).',
    updatedAt: DateTime.now().subtract(const Duration(days: 2)),
  );
  return repo;
}

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Kế toán: ketoan  ·  Tổng thư ký: ${FakeRepository.viewerEmail}  ·  Chủ tịch: ${FakeRepository.presidentLogin}  ·  '
    'Master: ${FakeRepository.masterEmail}';

Future<void> main() async {
  usePathUrlStrategy();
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
