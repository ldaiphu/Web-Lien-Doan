// Local preview of the federation's Trưởng CLB records (request of 2026-12-14): the kế toán adds a
// Trưởng CLB with name, phone and papers instead of a personal code; the person signs up with the
// same name and phone, and the record becomes the account's "Bản liên đoàn lưu" for comparison.
// Made-up demo data: no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5605 -t test/preview_head_records.dart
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
  Future<String> uploadHeadInviteFile(PickedFile file) async {
    await super.uploadHeadInviteFile(file); // the same rights check
    return _keep('head-records/invites', file.bytes, file.mimeType, file.name);
  }

  @override
  Future<String> uploadHeadPaperCopyFile(String userId, PickedFile file) async {
    await super.uploadHeadPaperCopyFile(userId, file);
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

/// The four papers of [name], drawn with [frame] (gold for the federation's copy, blue for the person's).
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
  final now = DateTime.now();

  // Free records: one with its four papers, one with none yet, one from the codes era without a phone.
  repo.headInviteList
    ..add(HeadInvite(
      id: 'r-mau',
      fullName: 'Trần Thị Mẫu',
      phone: '0123 456 789',
      code: 'TRDEMO26',
      createdAt: now,
      updatedAt: now,
      files: await _papers(repo, 'head-records/invites', 'Trần Thị Mẫu', 'Bản liên đoàn lưu', UIColor.boardGold),
      note: 'Nhận bản giấy tại văn phòng (ghi chú mẫu).',
    ))
    ..add(HeadInvite(id: 'r-thu', fullName: 'Nguyễn Văn Thử', phone: '0123 456 788', code: 'TRDEMO27', createdAt: now))
    ..add(HeadInvite(id: 'r-cu', fullName: 'Lê Văn Cũ', code: 'TRDEMO28', createdAt: now));

  // truong.roi signed up with a record and sent a profile: both sets of papers wait for comparison.
  final roi = loginToEmail('truong.roi');
  repo.users[roi] = (null, null, 'Phạm Văn Rồi');
  repo.positions[roi] = MemberPosition.clubHead;
  repo.signUpPhones[roi] = '0123 456 787';
  repo.profiles['u-$roi'] = AccountProfile(
    userId: 'u-$roi',
    fullName: 'Phạm Văn Rồi',
    birthYear: 1982,
    phone: '0123 456 787',
    files: await _papers(repo, 'profiles/u-$roi', 'Phạm Văn Rồi', 'Bản Trưởng CLB gửi', UIColor.beltBlue),
    status: ProfileStatus.pending,
    updatedAt: now,
  );
  repo.headInviteList.add(HeadInvite(
    id: 'r-roi',
    fullName: 'Phạm Văn Rồi',
    phone: '0123 456 787',
    code: 'TRDEMO29',
    createdAt: now.subtract(const Duration(days: 3)),
    files: await _papers(repo, 'head-records/invites', 'Phạm Văn Rồi', 'Bản liên đoàn lưu', UIColor.boardGold),
    usedBy: 'u-$roi',
    usedAt: now.subtract(const Duration(days: 1)),
    usedEmail: roi,
  ));

  // truong.clb: an older Trưởng CLB account (made with a club code), no record yet. A record with its
  // name and phone is linked to it at once.
  repo.addClubHead('truong.clb', 'c1', 'Đỗ Văn Khách');
  repo.signUpPhones[loginToEmail('truong.clb')] = '0123 456 780';
  return repo;
}

/// Demo sign-ins and records, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Kế toán: ketoan  ·  Master: ${FakeRepository.masterEmail}  ·  Chủ tịch: ${FakeRepository.presidentLogin}  ·  '
    'Trưởng CLB đã đăng ký: truong.roi\n'
    'Đăng ký thử: Trần Thị Mẫu / 0123 456 789 (có giấy tờ)  ·  Nguyễn Văn Thử / 0123 456 788  ·  Phạm Văn Rồi / 0123 456 787 (đã dùng)\n'
    'Kế toán thêm hồ sơ "Đỗ Văn Khách / 0123 456 780": tự gắn vào tài khoản truong.clb đã có';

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
