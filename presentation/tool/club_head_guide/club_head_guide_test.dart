// Renders the picture guide for heads of clubs (Trưởng CLB): creating the account, getting the
// profile and the club verified, entering members, and holding a belt exam. Every step is a
// 1920 × 1080 PNG: the instructions on the left, the real site on a phone on the right with the
// place to tap circled. One folder per part, and a PDF of every page (A4 landscape).
//
//   cd presentation
//   flutter test tool/club_head_guide/club_head_guide_test.dart --dart-define=HEAD_GUIDE_OUT=<absolute folder>
//
// Without HEAD_GUIDE_OUT the test is skipped. All data is made up: the club, the people, the
// phone (a retired prefix) and the papers, which are drawings stamped "BẢN MẪU". No real person,
// club or account appears. The federation's side (verifying, confirming, grading) is done
// through the demo repository between the shots. The drawings use plain colours, not UIColor.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart' hide PickedFile;
// ignore: depend_on_referenced_packages
import 'package:pdf/pdf.dart' as pdf;
// ignore: depend_on_referenced_packages
import 'package:pdf/widgets.dart' as pw;
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

import '../../test/fake_repository.dart';

const _out = String.fromEnvironment('HEAD_GUIDE_OUT');

/// Screens are taken at 390 × 844 (a phone) at 2×; pages are 1920 × 1080.
const _phone = Size(390, 844);
const _page = Size(1920, 1080);

// The demo club and its head.
const _club = 'CLB Karate Mẫu';
const _head = 'Trần Văn Mẫu';
const _headPhone = '0123 456 789';
const _login = 'tran.van.mau';
const _site = 'karatelamdong.com';

const _parts = [
  ('TẠO TÀI KHOẢN', 'Trưởng CLB tự tạo tài khoản bằng họ tên và số điện thoại đã báo cho liên đoàn.'),
  ('XÁC THỰC THÔNG TIN', 'Điền hồ sơ Trưởng CLB, gửi giấy tờ, thêm câu lạc bộ và tạo tài khoản HLV, trợ giảng.'),
  ('NHẬP HỒ SƠ THÀNH VIÊN', 'Mỗi võ sinh, HLV có một hồ sơ: ảnh chân dung, năm sinh, cấp đai, giấy chứng nhận.'),
  ('THI THĂNG ĐAI', 'Câu lạc bộ mở kỳ thi, lập danh sách, gửi tờ trình; liên đoàn xác nhận, chấm và cấp giấy chứng nhận.'),
];

late final Map<String, Uint8List> _art;

/// Names of the demo papers, as a phone would name them.
const _fileNames = {
  'idFront': 'cccd-mat-truoc.jpg',
  'idBack': 'cccd-mat-sau.jpg',
  'application': 'don-thanh-lap-clb.jpg',
  'decision': 'quyet-dinh-thanh-lap.jpg',
};
final _picker = _Picker();

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_out.isEmpty) return;
    await _loadFonts();
    _art = await _drawArt();
    ImagePickerPlatform.instance = _picker;
  });

  testWidgets('Hướng dẫn Trưởng CLB', (tester) async {
    final repo = _DemoRepository();
    final g = _Guide(tester, repo);
    debugDisableShadows = false;
    try {
      await g.open();
      await _partAccount(g);
      await _partProfile(g);
      await _partMembers(g);
      await _partExam(g);
      await g.save();
    } finally {
      debugNetworkImageHttpClientProvider = null;
      debugDisableShadows = true;
      debugPickFile = null;
    }
  }, skip: _out.isEmpty, timeout: const Timeout(Duration(minutes: 12)));
}

// ------------------------------------------------------------------ part 1: the account

Future<void> _partAccount(_Guide g) async {
  g.part(0);
  await g.shot(
    'Báo họ tên và số điện thoại cho liên đoàn',
    'Liên đoàn lập sẵn **danh sách Trưởng CLB**. Trước khi đăng ký, hãy báo **họ tên và số điện thoại** của bạn cho liên đoàn. '
        'Chưa báo thì bấm **“Liên hệ liên đoàn”** ở góc dưới trang chủ: có Zalo, fanpage và số điện thoại.',
    boxes: [g.rect(_panel('ContactFederationButton'))],
  );
  final signUp = find.widgetWithText(AppOutlineButton, 'Đăng ký tài khoản').first;
  await g.reveal(signUp);
  await g.shot(
    'Mở trang và bấm “Đăng ký tài khoản”',
    'Vào **$_site** trên điện thoại hoặc máy tính, rồi bấm **“Đăng ký tài khoản”** trên trang chủ.',
    boxes: [g.rect(signUp)],
  );
  await g.tap(signUp);

  await g.shot(
    'Chọn “Trưởng CLB”',
    'Cửa sổ đăng ký mở ra. Giữ lựa chọn **“Trưởng CLB”**. Tài khoản HLV và trợ giảng không đăng ký ở đây: '
        'Trưởng CLB tạo cho họ sau khi câu lạc bộ được xác thực.',
    boxes: [g.rect(find.byKey(const ValueKey('signup-kind:head')))],
  );
  await g.typeKey('signup-head-name', _head);
  await g.typeKey('signup-head-phone', _headPhone);
  await g.shot(
    'Nhập họ tên và số điện thoại',
    'Nhập **đúng họ tên và số điện thoại** đã báo cho liên đoàn. Có dấu hay không dấu, viết hoa hay thường đều được. '
        'Rồi bấm **“Kiểm tra”**.',
    boxes: [g.union([find.byKey(const ValueKey('signup-head-name')), find.byKey(const ValueKey('signup-check-head'))])],
  );
  await g.tap(find.byKey(const ValueKey('signup-check-head')));
  await g.shot(
    'Liên đoàn đã có tên bạn',
    'Trang báo **“Có trong danh sách Trưởng CLB của liên đoàn”** với họ tên liên đoàn đã ghi. '
        'Nếu báo không tìm thấy: kiểm tra lại số điện thoại, hoặc liên hệ liên đoàn để được thêm vào danh sách.',
    boxes: [g.rect(find.byKey(const ValueKey('signup-checked-head')))],
  );

  await g.type('Mật khẩu * (ít nhất 8 ký tự)', FakeRepository.password);
  await g.type('Nhập lại mật khẩu *', FakeRepository.password);
  await g.reveal(_field('Tên tài khoản * (dùng để đăng nhập)'), alignment: 0.1);
  await g.shot(
    'Đặt tên tài khoản và mật khẩu',
    'Trang **gợi ý tên tài khoản** từ họ tên (ví dụ $_login); bạn đổi được, chỉ dùng chữ không dấu, số và dấu chấm. '
        'Đặt **mật khẩu ít nhất 8 ký tự**, nhập lại lần nữa. Email không bắt buộc. Ghi lại tên tài khoản và mật khẩu, rồi bấm **“Tạo tài khoản”**.',
    boxes: [g.union([_field('Tên tài khoản * (dùng để đăng nhập)'), _button(find.text('Tạo tài khoản'))])],
  );
  await g.tap(_button(find.text('Tạo tài khoản')));
  await g.shot(
    'Đã tạo tài khoản',
    'Trang chuyển sang **“Hồ sơ của tôi”**. Cho tới khi hồ sơ và câu lạc bộ được liên đoàn xác thực, '
        'tài khoản chỉ mở trang này. Cách điền hồ sơ ở **Phần 2**.',
  );

  // Signing in again later.
  await g.state.signOut();
  await g.settle();
  final login = find.byTooltip('Đăng nhập');
  await g.shot(
    'Lần sau: đăng nhập',
    'Lần sau vào trang, bấm **biểu tượng đăng nhập** ở góc trên bên phải (trên máy tính là nút **“Đăng nhập · Đăng ký”** '
        'ở cuối thanh bên trái).',
    boxes: [g.rect(login)],
  );
  await g.tap(login);
  await g.type('Tên tài khoản hoặc email', _login);
  await g.type('Mật khẩu', FakeRepository.password);
  await g.shot(
    'Nhập tên tài khoản và mật khẩu',
    'Nhập **tên tài khoản** (không cần phần sau dấu @) và **mật khẩu**, rồi bấm **“Đăng nhập”**. '
        'Quên mật khẩu: bấm **“Quên mật khẩu?”** để nhắn Zalo admin liên đoàn đặt lại. '
        'Để yên 30 phút, trang tự đăng xuất để bảo vệ dữ liệu.',
    boxes: [
      g.union([_field('Tên tài khoản hoặc email'), _field('Mật khẩu')]),
      g.rect(find.text('Quên mật khẩu?')),
    ],
  );
  await g.tap(find.descendant(of: find.byType(Dialog), matching: _button(find.text('Đăng nhập'))));
}

// ------------------------------------------------------------------ part 2: profile and club

Future<void> _partProfile(_Guide g) async {
  g.part(1);
  final steps = [for (final s in ['info', 'skills', 'papers', 'review']) find.byKey(ValueKey('profile-step:$s'))];
  await g.shot(
    'Hồ sơ Trưởng CLB có 4 mục',
    'Hồ sơ chia 4 mục: **thông tin cá nhân**, **chuyên môn và ảnh chân dung**, **giấy tờ**, rồi **xem lại và gửi**. '
        'Bấm vào mục nào cũng mở được; mục đã đủ có dấu tích xanh.',
    boxes: [g.union(steps)],
  );
  await g.type('Năm sinh *', '1980');
  await g.type('Dân tộc', 'Kinh');
  await g.type('Tôn giáo', 'Không');
  await g.type('Trình độ văn hóa', '12/12');
  await g.reveal(_field('Họ và tên *'), alignment: 0.05);
  await g.shot(
    'Mục 1: thông tin cá nhân',
    'Họ tên và số điện thoại đã có sẵn từ lúc đăng ký. Điền **năm sinh** (bắt buộc), rồi dân tộc, tôn giáo, trình độ văn hóa, '
        'quê quán, nơi ở, nghề nghiệp, nơi công tác nếu có. Xong bấm **“Tiếp tục”**.',
    boxes: [g.rect(_field('Năm sinh *'))],
  );
  await g.tap(_button(find.text('Tiếp tục')));

  await g.type('Trình độ chuyên môn', 'HLV Karate; Huyền đai Tam đẳng');
  _picker.next = _art['head'];
  await g.tap(_button(find.text('Chọn từ máy')));
  await g.reveal(find.widgetWithText(ImagePickField, 'Ảnh chân dung (3×4) *'));
  await g.shot(
    'Mục 2: chuyên môn và ảnh chân dung',
    'Ghi **trình độ chuyên môn** và tải tệp văn bằng nếu có. **Ảnh chân dung 3×4** là bắt buộc: bấm **“Chụp ảnh”** '
        '(trang mở camera có khung canh mặt) hoặc **“Chọn từ máy”**.',
    boxes: [g.rect(find.widgetWithText(ImagePickField, 'Ảnh chân dung (3×4) *'))],
  );
  await g.tap(_button(find.text('Tiếp tục')));

  for (final (label, art) in [
    ('CCCD mặt trước *', 'idFront'),
    ('CCCD mặt sau *', 'idBack'),
    ('Đơn thành lập CLB *', 'application'),
    ('Quyết định thành lập CLB *', 'decision'),
  ]) {
    final field = find.widgetWithText(PaperPickField, label);
    expect(field, findsOneWidget, reason: 'no paper field "$label"');
    debugPickFile = () async => PickedFile(_art[art]!, _fileNames[art]!, 'image/png');
    await g.tap(find.descendant(of: field, matching: _button(find.textContaining('Chọn'))));
  }
  debugPickFile = null;
  await g.reveal(find.text('Giấy tờ gửi liên đoàn'), alignment: 0.05);
  await g.shot(
    'Mục 3: giấy tờ gửi liên đoàn',
    'Tải **CCCD hai mặt**, **đơn thành lập CLB** và **quyết định thành lập CLB**: bấm **“Chụp ảnh”** hoặc **“Chọn ảnh / Chọn tệp”**. '
        'Chụp rõ, đủ 4 góc. Chưa đủ giấy tờ thì bấm **“Lưu tạm”** ở cuối trang, lần sau điền tiếp.',
    boxes: [g.rect(find.widgetWithText(PaperPickField, 'CCCD mặt trước *')), g.rect(find.widgetWithText(PaperPickField, 'CCCD mặt sau *'))],
  );
  await g.tap(_button(find.text('Tiếp tục')));
  final send = _button(find.text('Gửi hồ sơ'));
  await g.reveal(find.text('Đã đủ để gửi'), alignment: 0.05);
  await g.shot(
    'Mục 4: xem lại và gửi',
    'Trang liệt kê các mục bắt buộc. Mục nào thiếu có nút **“Điền”** để quay lại. Đủ rồi thì bấm **“Gửi hồ sơ”**.',
    boxes: [g.rect(find.text('Đã đủ để gửi')), g.rect(send)],
  );
  await g.tap(send);
  final waiting = find.textContaining('Hồ sơ đang chờ');
  await g.reveal(waiting);
  await g.shot(
    'Chờ liên đoàn xác thực',
    'Hồ sơ chuyển sang **“Chờ xác thực”**. Kế toán hoặc Master liên đoàn đối chiếu giấy tờ rồi xác thực. '
        'Mở lại trang hoặc bấm **“Kiểm tra lại”** để xem kết quả.',
    boxes: [g.rect(waiting)],
  );

  // The federation verifies the profile.
  await g.asStaff(() async => g.repo.reviewProfile(g.repo.headId, approve: true));
  final name = find.descendant(of: _addClub, matching: find.byType(EditableText));
  expect(name, findsOneWidget, reason: 'no form for the first club');
  await g.tester.enterText(name.first, _club);
  await g.reveal(_addClub);
  await g.shot(
    'Hồ sơ đã xác thực: thêm câu lạc bộ',
    'Khi hồ sơ được xác thực, phần **“Câu lạc bộ của tôi”** cho thêm câu lạc bộ: nhập **tên câu lạc bộ** đúng theo quyết định thành lập. '
        'Quyết định đã gửi trong hồ sơ được dùng sẵn; câu lạc bộ khác thì bỏ tích để tải quyết định của câu lạc bộ đó. '
        'Rồi bấm **“Gửi xác thực”**.',
    boxes: [g.rect(_addClub)],
  );
  await g.tap(_button(find.text('Gửi xác thực')));
  await g.shot(
    'Câu lạc bộ chờ xác thực',
    'Câu lạc bộ hiện **“Chờ xác thực”**. Liên đoàn đối chiếu quyết định thành lập rồi xác nhận. '
        'Làm Trưởng CLB của nhiều câu lạc bộ thì thêm từng câu lạc bộ, mỗi câu lạc bộ một quyết định.',
    boxes: [g.rect(find.text(_club).last, pad: 30)],
  );

  // The federation approves the club; its pages open.
  await g.asStaff(() async {
    final link = (await g.repo.headClubRequests()).firstWhere((h) => h.pending);
    await g.repo.reviewHeadClub(link.id, approve: true, name: _club);
  });
  g.repo.seedMembers();
  await g.state.refresh();
  await g.settle();
  await g.openDrawer();
  await g.shot(
    'Câu lạc bộ đã được xác thực',
    'Câu lạc bộ được xác thực thì tài khoản mở đủ các trang: **Hồ sơ thành viên**, **Giải đấu**, **Thi thăng đai**, **Văn bản**… '
        'Trên điện thoại, bấm **nút ba gạch** ở góc trên bên trái để mở danh sách trang.',
    boxes: [g.rect(find.descendant(of: find.byType(Drawer), matching: find.text('Hồ sơ thành viên')), pad: 10)],
  );
  final mine = find.descendant(of: find.byType(Drawer), matching: find.text('Câu lạc bộ của tôi'));
  await g.tap(mine);
  final coachButton = _button(find.text('Tạo tài khoản HLV'));
  await g.reveal(coachButton);
  await g.shot(
    'Tạo tài khoản HLV và trợ giảng',
    'Mở **“Câu lạc bộ của tôi”** (trong danh sách trang). Mỗi câu lạc bộ có **một tài khoản HLV** và **một tài khoản trợ giảng**: '
        'bấm **“Tạo tài khoản HLV”** hoặc **“Tạo tài khoản Trợ giảng”**.',
    boxes: [g.union([coachButton, _button(find.text('Tạo tài khoản Trợ giảng'))])],
  );
  await g.tap(coachButton);
  final fields = find.descendant(of: find.byType(AppDialog).last, matching: find.byType(EditableText));
  for (final (i, text) in ['Lê Minh Tuấn', '0123 456 790', 'hlv.mau', 'matkhau-hlv'].indexed) {
    await g.tester.enterText(fields.at(i), text);
  }
  await g.settle();
  await g.shot(
    'Nhập thông tin HLV',
    'Nhập **họ tên**, **số điện thoại**, đặt **tên đăng nhập** và **mật khẩu** cho HLV, rồi bấm **“Tạo tài khoản”**. '
        'Gửi tên đăng nhập và mật khẩu cho HLV; lần đầu đăng nhập, HLV điền hồ sơ của mình. '
        'HLV quên mật khẩu thì Trưởng CLB đặt lại ở đây.',
    boxes: [g.union([find.descendant(of: find.byType(AppDialog).last, matching: find.byType(AppField)).first, find.descendant(of: find.byType(AppDialog).last, matching: _button(find.text('Tạo tài khoản')))])],
  );
  await g.tap(find.descendant(of: find.byType(AppDialog).last, matching: _button(find.text('Tạo tài khoản'))));
  await g.closeDialogs();
}

// ------------------------------------------------------------------ part 3: members

Future<void> _partMembers(_Guide g) async {
  g.part(2);
  g.state.go(AppPage.athletes);
  await g.settle();
  final add = _button(find.text('Thêm hồ sơ'));
  await g.shot(
    'Mở “Hồ sơ thành viên”',
    'Trang **“Hồ sơ thành viên”** liệt kê mọi người của câu lạc bộ: cán bộ trước, rồi võ sinh theo cấp đai. '
        'Ô tìm kiếm không cần gõ dấu. Bấm **“Thêm hồ sơ”** để thêm người mới.',
    boxes: [g.rect(add)],
  );
  await g.tap(add);
  await g.type('Họ và tên *', 'Nguyễn Gia Bảo');
  await g.type('Năm sinh *', '2014');
  await g.shot(
    'Họ tên, năm sinh, chức vụ',
    'Nhập **họ và tên**, **năm sinh** và chọn **chức vụ** (võ sinh, HLV, trợ giảng…). Hồ sơ của HLV và trợ giảng có thêm '
        'các mục cá nhân và trình độ.',
    boxes: [g.union([_field('Họ và tên *'), _field('Chức vụ *')])],
  );
  await g.pick('Giới tính', 'Nam');
  await g.pick('Cấp đai hiện tại', 'Đai vàng');
  await g.reveal(_field('Cấp đai hiện tại'));
  await g.shot(
    'Giới tính và cấp đai',
    'Chọn **giới tính** và **cấp đai hiện tại**. Cấp đai dùng để lập danh sách thi thăng đai: '
        'kỳ thi chỉ cho thi lên các đai cao hơn.',
    boxes: [g.union([_field('Giới tính'), _field('Cấp đai hiện tại')])],
  );
  final portrait = find.widgetWithText(ImagePickField, 'Ảnh chân dung');
  _picker.next = _art['giabao'];
  await g.tap(find.descendant(of: portrait, matching: _button(find.text('Chọn từ máy'))));
  await g.reveal(portrait);
  await g.shot(
    'Ảnh chân dung',
    'Bấm **“Chụp ảnh”** để chụp ngay bằng camera (có khung canh mặt; chụp cho võ sinh thì chọn **camera sau**), '
        'hoặc **“Chọn từ máy”** để lấy ảnh có sẵn. Ảnh dùng cho thẻ thi đấu và giấy chứng nhận.',
    boxes: [g.rect(portrait)],
  );
  final certs = find.textContaining('Giấy chứng nhận cấp đai (tối đa');
  if (certs.evaluate().isNotEmpty) {
    await g.reveal(certs, alignment: 0.2);
    await g.shot(
      'Giấy chứng nhận cấp đai (nếu có)',
      'Đai đã thi trước đây thì tải **ảnh giấy chứng nhận** (tối đa 3), ghi cấp đai, số và ngày cấp. '
          'Đai thi qua website được cấp giấy chứng nhận tự động, không cần tải.',
      boxes: [g.union([certs, _field('Số chứng nhận')])],
    );
  }
  final save = find.descendant(of: find.byType(AppDialog).last, matching: find.byType(AppButton)).last;
  await g.reveal(save);
  await g.tap(save);
  await g.closeDialogs();
  final card = find.text('Nguyễn Gia Bảo');
  await g.reveal(card);
  await g.shot(
    'Hồ sơ đã lưu',
    'Hồ sơ mới hiện trong danh sách. **Bấm vào tên** để xem đầy đủ, **sửa** thông tin, thêm thành tích hay xem giấy chứng nhận.',
    boxes: [g.rect(card, pad: 40)],
  );
  await g.tap(card);
  await g.shot(
    'Xem và sửa hồ sơ',
    'Cửa sổ hồ sơ hiện ảnh, cấp đai, giấy chứng nhận và thành tích. Bấm **“Chỉnh sửa”** để sửa. '
        'HLV và trợ giảng của câu lạc bộ cũng thêm, sửa được hồ sơ.',
    boxes: [g.rect(_button(find.text('Chỉnh sửa')))],
  );
  await g.closeDialogs();
}

// ------------------------------------------------------------------ part 4: belt exams

Future<void> _partExam(_Guide g) async {
  g.part(3);
  g.state.go(AppPage.exams);
  await g.settle();
  final open = _button(find.text('Mở kỳ thi thăng đai'));
  await g.shot(
    'Mở “Thi thăng đai”',
    'Vào trang **“Thi thăng đai”** và bấm **“Mở kỳ thi thăng đai”**. Câu lạc bộ tự mở kỳ thi của mình; '
        'kỳ thi chung của liên đoàn cũng hiện ở đây.',
    boxes: [g.rect(open)],
  );
  await g.tap(open);
  await g.type('Tên kỳ thi *', 'Kỳ thi thăng đai quý I/2099');
  await g.type('Ngày thi *', '15/03/2099');
  await g.type('Hạn chốt danh sách (hết ngày)', '08/03/2099');
  await g.typeKey('exam-time', '07:30');
  await g.shot(
    'Tên, ngày, giờ thi',
    'Nhập **tên kỳ thi**, **ngày thi**, **hạn chốt danh sách** và **giờ thi** (gõ tay hoặc bấm biểu tượng đồng hồ để cuộn chọn giờ).',
    boxes: [g.union([_field('Tên kỳ thi *'), find.byKey(const ValueKey('exam-time'))])],
  );
  await g.tap(find.byKey(const ValueKey('exam-commune')));
  final search = find.descendant(of: find.byType(Dialog).last, matching: find.byType(EditableText));
  await g.tester.enterText(search.first, 'xuan huong');
  await g.settle();
  await g.tap(find.textContaining('Xuân Hương').last);
  await g.type('Địa điểm thi', 'Nhà tập CLB Karate Mẫu, số 1 đường Mẫu');
  await g.reveal(find.byKey(const ValueKey('exam-guest-add')));
  await g.shot(
    'Nơi thi và CLB cùng tham gia',
    'Chọn **xã, phường, đặc khu** (gõ vài chữ để tìm) và ghi **địa điểm thi**. Muốn mời câu lạc bộ khác cùng thi, bấm '
        '**“CLB cùng tham gia”**: câu lạc bộ được mời tự thêm thí sinh của họ tới hạn chốt.',
    boxes: [g.union([find.byKey(const ValueKey('exam-commune')), find.byKey(const ValueKey('exam-guest-add'))])],
  );
  final create = find.descendant(of: find.byType(AppDialog).last, matching: _button(find.text('Mở kỳ thi')));
  await g.reveal(create);
  await g.tap(create);
  final list = _button(find.text('Lập danh sách dự thi'));
  await g.reveal(list);
  await g.shot(
    'Kỳ thi chờ liên đoàn xác nhận',
    'Kỳ thi hiện **“Chờ xác nhận”**. Trong lúc chờ, câu lạc bộ vẫn sửa được kỳ thi và danh sách. Bấm **“Lập danh sách dự thi”**.',
    boxes: [g.rect(list)],
  );
  await g.tap(list);
  final quick = _button(find.text('Chọn nhanh từ hồ sơ'));
  await g.reveal(quick);
  await g.tap(quick);
  Finder tick(String name) =>
      find.ancestor(of: find.descendant(of: find.byType(AppDialog).last, matching: find.text(name)), matching: find.byType(CheckboxListTile));
  const candidates = ['Nguyễn Gia Bảo', 'Phạm Ngọc Anh', 'Võ Đức Minh', 'Hoàng Bảo Ngọc'];
  for (final name in candidates) {
    await g.tap(tick(name));
  }
  // the row of a candidate shown on screen: the tick and the belt to reach
  final row = find.ancestor(of: tick(candidates[1]), matching: find.byType(Wrap)).first;
  await g.reveal(find.descendant(of: find.byType(AppDialog).last, matching: find.byType(EditableText)), alignment: 0);
  await g.shot(
    'Chọn thí sinh từ hồ sơ',
    'Bấm **“Chọn nhanh từ hồ sơ”**, tích các võ sinh dự thi; trang tự chọn **đai thi lên** kế tiếp, đổi được ở ô bên dưới tên. '
        'Người chưa có hồ sơ thì bấm **“Nhập thí sinh khác”**.',
    boxes: [g.rect(row, pad: 4)],
  );
  await g.tap(find.descendant(of: find.byType(AppDialog).last, matching: find.byType(AppButton)).last);
  await g.closeDialogs();

  final request = find.byKey(const ValueKey('exam-request'));
  await g.reveal(request, alignment: 0.2);
  await g.shot(
    'Tờ trình tổ chức thi tự lập',
    'Ở **bước 1**, trang tự lập **tờ trình tổ chức thi lên đai** theo mẫu của liên đoàn, kèm **danh sách đăng ký thi đai**; '
        'số thí sinh cập nhật theo danh sách. Bấm **“Xem & gửi tờ trình”**.',
    boxes: [g.rect(request)],
  );
  final exam = g.repo.examList.firstWhere((e) => e.clubId == g.repo.clubId);
  final page = await g.pdfPage((await g.tester.runAsync(() => requestPdf(examRequest(g.state, exam))))!);
  await g.tap(find.byKey(const ValueKey('exam-request-open')));
  final sendRequest = find.byKey(const ValueKey('exam-request-send'));
  await g.shot(
    'Gửi tờ trình và danh sách',
    'Xem lại tờ trình, tải Word hoặc PDF nếu cần, rồi bấm **“Gửi tờ trình & danh sách”**. Có ảnh chữ ký trong '
        '“Hồ sơ của tôi” thì bật **“Chèn chữ ký của tôi”**. Danh sách thay đổi thì gửi lại bản mới.',
    boxes: [g.rect(sendRequest)],
    insets: [(_panel('_Frame'), page)],
  );
  await g.tap(sendRequest);
  await g.closeDialogs();

  // The federation confirms the exam and sends its decision.
  await g.asStaff(() async {
    final exam = g.repo.examList.firstWhere((e) => e.clubId == g.repo.clubId);
    await g.repo.confirmExam(exam);
  });
  await g.state.refresh();
  await g.settle();
  final plan = _panel('_FederationDecisionPanel').first;
  if (plan.evaluate().isNotEmpty) await g.reveal(plan, alignment: 0.1);
  await g.shot(
    'Liên đoàn xác nhận kỳ thi',
    'Liên đoàn xác nhận kỳ thi và gửi **quyết định tổ chức kỳ thi**, **quyết định thành lập Ban giám khảo** ở **bước 2**. '
        'Câu lạc bộ nhận thông báo ở **chuông** trên đầu trang và tải văn bản về.',
    boxes: [if (plan.evaluate().isNotEmpty) g.rect(plan)],
  );

  final results = find.byKey(const ValueKey('exam-results'));
  await g.reveal(results, alignment: 0.1);
  await g.shot(
    'Sau buổi thi: gửi file kết quả',
    'Thi xong, ở **bước 3** bấm **“Gửi file kết quả”** để gửi bảng kết quả chấm tại chỗ (ảnh hoặc PDF) cho liên đoàn, '
        'trước hạn liên đoàn ghi khi xác nhận.',
    boxes: [g.rect(results)],
  );

  // The federation grades the exam and writes the results into the profiles.
  await g.asStaff(() async => g.repo.gradeExam());
  await g.state.refresh();
  await g.settle();
  final decision = _panel('_FederationDecisionPanel').last;
  if (decision.evaluate().isNotEmpty) await g.reveal(decision, alignment: 0.1);
  await g.shot(
    'Kết quả và quyết định công nhận',
    'Liên đoàn chấm kết quả và gửi **quyết định công nhận** ở **bước 4**. Danh sách dự thi hiện **Đạt**, **Thủ khoa**, **Á khoa**.',
    boxes: [if (decision.evaluate().isNotEmpty) g.rect(decision)],
  );
  g.state.go(AppPage.athletes);
  await g.settle();
  await g.tap(find.text('Nguyễn Gia Bảo'));
  final cert = find.textContaining('Giấy chứng nhận cấp đai');
  if (cert.evaluate().isNotEmpty) await g.reveal(cert, alignment: 0.2);
  await g.shot(
    'Đai mới vào hồ sơ',
    'Hồ sơ võ sinh đạt **tự lên đai mới** và có **giấy chứng nhận cấp đai** với mã QR: ai quét mã cũng xác minh được '
        'giấy chứng nhận là thật.',
    boxes: [if (cert.evaluate().isNotEmpty) g.rect(cert, pad: 12)],
  );
  await g.closeDialogs();
}

// ------------------------------------------------------------------ finders

Finder _field(String label) => find.widgetWithText(AppField, label);

/// The button (filled, outlined or text) around [label].
Finder _button(Finder label) => find.ancestor(of: label, matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

// ------------------------------------------------------------------ recorder

class _Page {
  _Page(this.part, this.png);
  final int part;
  final Uint8List png;
}

class _Guide {
  _Guide(this.tester, this.repo);

  final WidgetTester tester;
  final _DemoRepository repo;
  final _shotKey = GlobalKey();
  late AppState state;
  final _pages = <_Page>[];

  /// Step titles per part, for the part's cover.
  final _titles = <int, List<String>>{};
  int _part = 0;

  void part(int i) => _part = i;

  Future<void> open() async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = _phone * 2;
    addTearDown(tester.view.reset);
    debugNetworkImageHttpClientProvider = () => _DemoHttp(repo.files);
    state = AppState(repo);
    await tester.pumpWidget(RepaintBoundary(key: _shotKey, child: LienDoanApp(state: state)));
    await state.init();
    await settle();
  }

  /// Lets animations finish and every visible picture load (pictures decode outside fake time).
  Future<void> settle() async {
    for (var round = 0; round < 2; round++) {
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate().toList()) {
          final provider = (e.widget as Image).image;
          await precacheImage(provider, e, onError: (_, _) {}).timeout(const Duration(seconds: 4), onTimeout: () {});
        }
      });
    }
    await tester.pump(const Duration(milliseconds: 60));
  }

  Rect rect(Finder f, {double pad = 6}) {
    expect(f, findsWidgets);
    return tester.getRect(f.first).inflate(pad);
  }

  Rect union(List<Finder> fs, {double pad = 6}) => fs.map((f) => rect(f, pad: 0)).reduce((a, b) => a.expandToInclude(b)).inflate(pad);

  /// Scrolls [f] into view: 0 = top of its scroll area, 0.5 = middle, 1 = bottom.
  Future<void> reveal(Finder f, {double alignment = 0.5}) async {
    expect(f, findsWidgets);
    final context = tester.element(f.first);
    if (Scrollable.maybeOf(context) != null) await Scrollable.ensureVisible(context, alignment: alignment);
    await settle();
  }

  Future<void> _show(Finder f) async {
    final r = tester.getRect(f.first);
    var view = Offset.zero & _phone;
    final scrollable = Scrollable.maybeOf(tester.element(f.first));
    if (scrollable != null) {
      final box = scrollable.context.findRenderObject()! as RenderBox;
      view = view.intersect(box.localToGlobal(Offset.zero) & box.size);
    }
    if (r.top < view.top || r.bottom > view.bottom || r.left < view.left || r.right > view.right) await reveal(f);
  }

  Future<void> tap(Finder f) async {
    await settle();
    expect(f, findsWidgets);
    await _show(f);
    await tester.tap(f.first, warnIfMissed: false);
    await settle();
  }

  Future<void> type(String label, String text) => _enter(find.descendant(of: _field(label), matching: find.byType(EditableText)), text);

  Future<void> typeKey(String key, String text) =>
      _enter(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)), text);

  Future<void> _enter(Finder input, String text) async {
    expect(input, findsWidgets);
    await _show(input);
    await tester.enterText(input.first, text);
    await settle();
  }

  /// Picks [value] in the dropdown [label].
  Future<void> pick(String label, String value) async {
    final dropdown = find.descendant(of: _field(label), matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField));
    await tap(dropdown);
    await tap(find.text(value).last);
  }

  Future<void> openDrawer() async {
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await settle();
  }

  /// Closes dialogs, menus and the drawer.
  Future<void> closeDialogs() async {
    await settle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
    while (nav.canPop()) {
      nav.pop();
      await settle();
    }
  }

  /// Runs [work] as the federation's master, then signs the head in again.
  Future<void> asStaff(Future<void> Function() work) async {
    await repo.signIn(FakeRepository.masterEmail, FakeRepository.password);
    try {
      await work();
    } finally {
      await repo.signIn(_login, FakeRepository.password);
    }
    await state.refresh();
    await settle();
  }

  /// One page: [title] and [text] on the left, the phone on the right with [boxes] circled.
  /// [insets] paint a picture (PNG) over a widget the test cannot show, such as a PDF preview.
  Future<void> shot(String title, String text, {List<Rect> boxes = const [], List<(Finder, Uint8List)> insets = const []}) async {
    await settle();
    final boundary = _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final screen = (await tester.runAsync(() => boundary.toImage(pixelRatio: 2)))!;
    final over = [for (final (f, png) in insets) (rect(f, pad: 0), png)];
    final steps = _titles.putIfAbsent(_part, () => []);
    steps.add(title);
    final png = (await tester.runAsync(() async {
      final pictures = [for (final (r, bytes) in over) (r, await _decode(bytes))];
      return _stepPage(_part, steps.length, title, text, screen, boxes, pictures);
    }))!;
    screen.dispose();
    _pages.add(_Page(_part, png));
  }

  /// The first page of [pdfBytes] as a PNG, drawn by Windows' own PDF renderer.
  Future<Uint8List> pdfPage(Uint8List pdfBytes) async {
    final png = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('head-guide-');
      try {
        final pdfFile = File('${dir.path}/page.pdf')..writeAsBytesSync(pdfBytes);
        final pngFile = File('${dir.path}/page.png');
        final script = File('tool/club_head_guide/render_pdf_page.ps1').absolute.path;
        final run = await Process.run('powershell', [
          '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, '-Pdf', pdfFile.path, '-Png', pngFile.path, '-Width', '1240',
        ]);
        if (run.exitCode != 0 || !pngFile.existsSync()) throw StateError('The PDF page was not drawn: ${run.stderr}');
        return pngFile.readAsBytesSync();
      } finally {
        dir.deleteSync(recursive: true);
      }
    });
    return png!;
  }

  Future<void> save() async {
    final root = Directory(_out)..createSync(recursive: true);
    final all = <Uint8List>[(await tester.runAsync(_coverPage))!];
    File('${root.path}/00 - Bia.png').writeAsBytesSync(all.first);
    for (var p = 0; p < _parts.length; p++) {
      final dir = Directory('${root.path}/Phan ${p + 1} - ${_ascii(_parts[p].$1)}')..createSync(recursive: true);
      final cover = (await tester.runAsync(() => _partPage(p, _titles[p] ?? const [])))!;
      File('${dir.path}/00 - Gioi thieu.png').writeAsBytesSync(cover);
      all.add(cover);
      var n = 0;
      for (final page in _pages.where((x) => x.part == p)) {
        n++;
        final name = '${n.toString().padLeft(2, '0')} - ${_ascii(_titles[p]![n - 1])}.png';
        File('${dir.path}/$name').writeAsBytesSync(page.png);
        all.add(page.png);
      }
    }
    final doc = pw.Document(title: 'Hướng dẫn sử dụng website dành cho Trưởng CLB');
    for (final png in all) {
      doc.addPage(pw.Page(
        pageFormat: pdf.PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(14),
        build: (_) => pw.Center(child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain)),
      ));
    }
    final bytes = (await tester.runAsync(doc.save))!;
    File('${root.path}/Huong dan Truong CLB.pdf').writeAsBytesSync(bytes);
  }
}

/// A file name without accents or characters Windows refuses.
String _ascii(String s) {
  var t = composeVi(s).toLowerCase();
  const from = 'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ';
  const to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final b = StringBuffer();
  for (final ch in t.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  t = b.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  return t.isEmpty ? 'trang' : t[0].toUpperCase() + t.substring(1);
}

// ------------------------------------------------------------------ pages

TextStyle _t(double size, {FontWeight weight = FontWeight.w400, Color color = UIColor.ink, double height = 1.45}) =>
    AppTextStyle.body.copyWith(fontSize: size, fontWeight: weight, color: color, height: height);

/// Lays out [text], where **…** is bold, in [width].
TextPainter _rich(String text, double width, {double size = 32, Color color = UIColor.textBody, Color strong = UIColor.ink}) {
  final parts = text.split('**');
  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(children: [
      for (var i = 0; i < parts.length; i++)
        TextSpan(text: parts[i], style: i.isOdd ? _t(size, weight: FontWeight.w700, color: strong) : _t(size, color: color)),
    ]),
  )..layout(maxWidth: width);
  return painter;
}

TextPainter _line(String text, TextStyle style, {double width = 2000}) =>
    TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: text, style: style))..layout(maxWidth: width);

/// "HƯỚNG DẪN TRƯỞNG CLB", the part's pill and the footer, shared by the step pages.
void _frame(Canvas c, int part) {
  c.drawRect(Offset.zero & _page, Paint()..color = UIColor.white);
  _line('HƯỚNG DẪN DÀNH CHO TRƯỞNG CLB', _t(22, weight: FontWeight.w700, color: UIColor.redText).copyWith(letterSpacing: 3))
      .paint(c, const Offset(110, 78));
  final pill = _line('PHẦN ${part + 1}  ·  ${_parts[part].$1}', _t(22, weight: FontWeight.w700, color: UIColor.white));
  final box = Rect.fromLTWH(110, 124, pill.width + 40, pill.height + 18);
  c.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(10)), Paint()..color = UIColor.boardBlack);
  pill.paint(c, Offset(box.left + 20, box.top + 9));
  _line(_site, _t(22, weight: FontWeight.w700, color: UIColor.redText)).paint(c, const Offset(110, 1004));
  _line('Liên đoàn Karate tỉnh Lâm Đồng  ·  ảnh chụp với dữ liệu mẫu', _t(22, color: UIColor.textMuted))
      .paint(c, Offset(110 + _line(_site, _t(22, weight: FontWeight.w700)).width + 20, 1004));
}

Future<Uint8List> _stepPage(
  int part,
  int step,
  String title,
  String text,
  ui.Image screen,
  List<Rect> boxes,
  List<(Rect, ui.Image)> insets,
) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  _frame(c, part);

  // the phone, on a soft panel at the right
  const panel = Rect.fromLTWH(1160, 0, 760, 1080);
  c.drawRect(panel, Paint()..color = UIColor.page);
  const height = 940.0;
  final width = height * _phone.width / _phone.height;
  final glass = Rect.fromLTWH(panel.center.dx - width / 2, (_page.height - height) / 2, width, height);
  final body = RRect.fromRectAndRadius(glass.inflate(14), const Radius.circular(54));
  c.drawRRect(body.shift(const Offset(0, 16)), Paint()
    ..color = UIColor.shadow
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28));
  c.drawRRect(body, Paint()..color = UIColor.boardBlack);
  c.save();
  c.clipRRect(RRect.fromRectAndRadius(glass, const Radius.circular(40)));
  c.drawImageRect(screen, Offset.zero & Size(screen.width.toDouble(), screen.height.toDouble()), glass,
      Paint()..filterQuality = FilterQuality.high);
  final k = width / _phone.width;
  // a picture over its widget: as wide as the widget, from the top of the page
  for (final (r, picture) in insets) {
    final at = Rect.fromLTWH(glass.left + r.left * k, glass.top + r.top * k, r.width * k, r.height * k);
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(at.deflate(1), const Radius.circular(8)));
    c.drawRect(at, Paint()..color = UIColor.white);
    final scale = at.width / picture.width;
    c.drawImageRect(
      picture,
      Rect.fromLTWH(0, 0, picture.width.toDouble(), math.min(picture.height.toDouble(), at.height / scale)),
      Rect.fromLTWH(at.left, at.top, at.width, math.min(at.height, picture.height * scale)),
      Paint()..filterQuality = FilterQuality.high,
    );
    c.restore();
    picture.dispose();
  }
  c.restore();
  for (final b in boxes) {
    final r = Rect.fromLTRB(
      glass.left + math.max(b.left, 2) * k,
      glass.top + math.max(b.top, 2) * k,
      glass.left + math.min(b.right, _phone.width - 2) * k,
      glass.top + math.min(b.bottom, _phone.height - 2) * k,
    );
    if (r.width <= 0 || r.height <= 0) continue;
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(12));
    c.drawRRect(rr, Paint()
      ..color = UIColor.red.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawRRect(rr, Paint()
      ..color = UIColor.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5);
  }

  // the step number, the title and the text
  const left = 110.0, textWidth = 960.0;
  c.drawCircle(const Offset(left + 52, 300), 52, Paint()..color = UIColor.red);
  final number = _line('$step', AppTextStyle.display(56, UIColor.white));
  number.paint(c, Offset(left + 52 - number.width / 2, 300 - number.height / 2));
  final head = _line(title, _t(50, weight: FontWeight.w700, height: 1.25), width: textWidth);
  head.paint(c, const Offset(left, 390));
  final bodyText = _rich(text, textWidth, size: 31);
  bodyText.paint(c, Offset(left, 390 + head.height + 30));

  final image = await rec.endRecording().toImage(_page.width.round(), _page.height.round());
  return _encode(image);
}

/// The part's first page: its number, its name, what it is about and its steps.
Future<Uint8List> _partPage(int part, List<String> steps) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Offset.zero & _page, Paint()..color = UIColor.white);
  c.drawRect(const Rect.fromLTWH(0, 0, 720, 1080), Paint()..color = UIColor.boardBlack);
  _line('HƯỚNG DẪN DÀNH CHO TRƯỞNG CLB', _t(22, weight: FontWeight.w700, color: UIColor.boardGold).copyWith(letterSpacing: 3))
      .paint(c, const Offset(90, 96));
  _line('PHẦN', AppTextStyle.display(60, UIColor.white)).paint(c, const Offset(90, 250));
  _line('${part + 1}'.padLeft(2, '0'), AppTextStyle.display(260, UIColor.red)).paint(c, const Offset(80, 310));
  final name = _line(_parts[part].$1, AppTextStyle.display(64, UIColor.white).copyWith(height: 1.15), width: 560);
  name.paint(c, const Offset(90, 690));
  _line(_site, _t(22, weight: FontWeight.w700, color: UIColor.boardGold)).paint(c, const Offset(90, 1004));

  const x = 820.0, w = 1000.0;
  final about = _rich(_parts[part].$2, w, size: 34, color: UIColor.ink);
  about.paint(c, const Offset(x, 110));
  var y = 110 + about.height + 50;
  _line('CÁC BƯỚC', _t(22, weight: FontWeight.w700, color: UIColor.redText).copyWith(letterSpacing: 3)).paint(c, Offset(x, y));
  y += 48;
  final size = steps.length > 9 ? 25.0 : 28.0;
  for (final (i, s) in steps.indexed) {
    c.drawCircle(Offset(x + 20, y + size * 0.75), 20, Paint()..color = UIColor.red);
    final n = _line('${i + 1}', _t(20, weight: FontWeight.w700, color: UIColor.white));
    n.paint(c, Offset(x + 20 - n.width / 2, y + size * 0.75 - n.height / 2));
    final line = _line(s, _t(size, weight: FontWeight.w600), width: w - 70);
    line.paint(c, Offset(x + 60, y));
    y += math.max(line.height, 44) + 14;
  }
  final image = await rec.endRecording().toImage(_page.width.round(), _page.height.round());
  return _encode(image);
}

Future<Uint8List> _coverPage() async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Offset.zero & _page, Paint()..color = UIColor.boardBlack);
  _line('LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG', _t(26, weight: FontWeight.w700, color: UIColor.boardGold).copyWith(letterSpacing: 4))
      .paint(c, const Offset(110, 110));
  _line('HƯỚNG DẪN SỬ DỤNG WEBSITE', AppTextStyle.display(92, UIColor.white)).paint(c, const Offset(110, 180));
  _line('DÀNH CHO TRƯỞNG CLB', AppTextStyle.display(92, UIColor.red)).paint(c, const Offset(110, 300));
  _line(_site, _t(36, weight: FontWeight.w700, color: UIColor.white)).paint(c, const Offset(110, 440));
  var y = 570.0;
  for (final (i, (name, about)) in _parts.indexed) {
    final x = i.isEven ? 110.0 : 960.0;
    if (i == 2) y += 190;
    final top = i < 2 ? 570.0 : y;
    _line('${i + 1}'.padLeft(2, '0'), AppTextStyle.display(64, UIColor.red)).paint(c, Offset(x, top - 8));
    _line(name, _t(30, weight: FontWeight.w700, color: UIColor.white)).paint(c, Offset(x + 110, top));
    _rich(about, 700, size: 22, color: UIColor.sidebarText, strong: UIColor.white).paint(c, Offset(x + 110, top + 50));
  }
  _line('Ảnh chụp từ website với dữ liệu mẫu: tên người, câu lạc bộ, số điện thoại và giấy tờ đều là ví dụ.',
          _t(22, color: UIColor.sidebarText))
      .paint(c, const Offset(110, 1000));
  final image = await rec.endRecording().toImage(_page.width.round(), _page.height.round());
  return _encode(image);
}

Future<Uint8List> _encode(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

// ------------------------------------------------------------------ demo data

class _DemoRepository extends FakeRepository {
  _DemoRepository() {
    requireProfiles = true;
    examList.clear();
    entryList.clear();
    headInviteList.add(HeadInvite(id: 'i-demo', fullName: _head, phone: _headPhone, code: 'TRMAU2099'));
  }

  /// Storage path → picture, served by [_DemoHttp].
  final files = <String, Uint8List>{};

  String get headId => 'u-${loginToEmail(_login)}';

  /// The demo club, once the federation approved it.
  String get clubId => clubList.firstWhere((c) => c.name == _club).id;

  /// Members of the demo club, added once it is approved.
  void seedMembers() {
    for (final (key, name, year, gender, belt, position) in const [
      ('tuan', 'Lê Minh Tuấn', 1994, 'Nam', 'Huyền đai Nhất đẳng', MemberPosition.coach),
      ('huy', 'Nguyễn Gia Huy', 2012, 'Nam', 'Đai xanh dương', MemberPosition.student),
      ('anh', 'Phạm Ngọc Anh', 2013, 'Nữ', 'Đai xanh lá', MemberPosition.student),
      ('minh', 'Võ Đức Minh', 2014, 'Nam', 'Đai cam', MemberPosition.student),
      ('ngoc', 'Hoàng Bảo Ngọc', 2015, 'Nữ', 'Đai vàng', MemberPosition.student),
    ]) {
      final path = '$clubId/$key.png';
      files[path] = _art[key]!;
      athleteList.add(Athlete(
        id: 'm-$key',
        clubId: clubId,
        fullName: name,
        birthYear: year,
        gender: gender,
        beltRank: belt,
        position: position,
        portraitPath: path,
      ));
    }
  }

  /// The federation confirms the club's exam and sends the decision forming it.
  Future<void> confirmExam(BeltExam exam) async {
    examList[examList.indexOf(exam)] = exam.copyWith(status: ExamStatus.confirmed, decisionNo: '12/QĐ-LĐKRT');
    _send(exam, DocumentKind.examPlan, 'Quyết định tổ chức kỳ thi thăng đai', 'quyet-dinh-to-chuc.pdf');
    _send(exam, DocumentKind.examPlan, 'Quyết định thành lập Ban giám khảo', 'quyet-dinh-ban-giam-khao.pdf');
  }

  /// The federation grades every entry of the club's exam (one Thủ khoa) and publishes them.
  Future<void> gradeExam() async {
    final exam = examList.firstWhere((e) => e.clubId == clubId);
    _send(exam, DocumentKind.examDecision, 'Quyết định công nhận kết quả thi', 'quyet-dinh-cong-nhan.pdf');
    final mine = entryList.where((e) => e.examId == exam.id).toList();
    for (final (i, e) in mine.indexed) {
      entryList[entryList.indexOf(e)] = e.copyWith(result: i == 0 ? ExamResult.top : ExamResult.passed);
    }
    await publishExamResults(exam.id!);
  }

  void _send(BeltExam exam, DocumentKind kind, String title, String file) => documentList.add(ClubDocument(
        id: 'd-${documentList.length}',
        clubId: clubId,
        toFederation: false,
        kind: kind,
        examId: exam.id,
        title: '$title – ${exam.name}',
        filePath: 'documents/$file',
        fileName: file,
        mimeType: 'application/pdf',
        createdAt: DateTime.now(),
      ));

  /// Keeps every field (through JSON, like the server), the portrait included.
  @override
  Future<Athlete> saveAthlete(Athlete athlete) async {
    final saved = Athlete.fromJson({...athlete.toJson(), 'id': athlete.id ?? 'm-new-${athleteList.length}'});
    athleteList
      ..removeWhere((a) => a.id == saved.id)
      ..add(saved);
    return saved;
  }

  @override
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType}) async {
    final path = '$clubId/upload-${files.length}.png';
    files[path] = bytes;
    return path;
  }

  @override
  Future<String> uploadProfileFile(PickedFile file) async {
    final path = await super.uploadProfileFile(file);
    files[path] = file.bytes;
    return path;
  }

  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {
        for (final p in paths)
          if (files.containsKey(p)) p: 'https://demo.invalid/$p',
      };

  @override
  Future<String?> documentUrl(String path) async => files.containsKey(path) ? 'https://demo.invalid/$path' : null;
}

/// Image picker that returns [next] for both the camera and the file chooser.
class _Picker extends ImagePickerPlatform {
  Uint8List? next;

  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async {
    final bytes = next;
    return bytes == null ? null : XFile.fromData(bytes, mimeType: 'image/png', name: 'anh.png');
  }
}

/// Serves the demo pictures to Image.network.
class _DemoHttp implements HttpClient {
  _DemoHttp(this.files);

  final Map<String, Uint8List> files;

  @override
  bool autoUncompress = false;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _DemoRequest(files[url.path.substring(1)]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DemoRequest implements HttpClientRequest {
  _DemoRequest(this.bytes);

  final Uint8List? bytes;

  @override
  Future<HttpClientResponse> close() async => _DemoResponse(bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DemoResponse extends Stream<List<int>> implements HttpClientResponse {
  _DemoResponse(this.bytes);

  final Uint8List? bytes;

  @override
  int get statusCode => bytes == null ? HttpStatus.notFound : HttpStatus.ok;

  @override
  int get contentLength => bytes?.length ?? 0;

  @override
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      Stream<List<int>>.fromIterable([?bytes]).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ------------------------------------------------------------------ drawings

Future<void> _loadFonts() async {
  final manifest = (json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>).cast<Map<String, dynamic>>();
  for (final entry in manifest) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

typedef _Look = ({Color skin, Color hair, int style, Color bg});

/// Cartoon portraits in a white karate gi. Style 0: short hair, 1: long hair, 2: bun.
const _looks = <String, _Look>{
  'head': (skin: Color(0xFFE3B48E), hair: Color(0xFF2A211D), style: 0, bg: Color(0xFFD9E4EC)),
  'tuan': (skin: Color(0xFFD9A47C), hair: Color(0xFF1E1A18), style: 0, bg: Color(0xFFE7E1D3)),
  'huy': (skin: Color(0xFFE8BC97), hair: Color(0xFF2D2420), style: 0, bg: Color(0xFFDDE9DF)),
  'anh': (skin: Color(0xFFF2CDB0), hair: Color(0xFF2B1F1B), style: 2, bg: Color(0xFFE4E0F0)),
  'minh': (skin: Color(0xFFDDAA83), hair: Color(0xFF231C19), style: 0, bg: Color(0xFFF0E3D4)),
  'ngoc': (skin: Color(0xFFF1C9AA), hair: Color(0xFF34251F), style: 1, bg: Color(0xFFDCE8EE)),
  'giabao': (skin: Color(0xFFEBC09C), hair: Color(0xFF2A201C), style: 0, bg: Color(0xFFE2E6EA)),
};

Future<Map<String, Uint8List>> _drawArt() async => {
      for (final MapEntry(:key, :value) in _looks.entries) key: await _png(const Size(300, 400), (c, s) => _portrait(c, s, value)),
      'idFront': await _png(const Size(856, 540), (c, s) => _idCard(c, s, front: true)),
      'idBack': await _png(const Size(856, 540), (c, s) => _idCard(c, s, front: false)),
      'application': await _png(const Size(420, 594), (c, s) => _paper(c, s, 'ĐƠN THÀNH LẬP CLB')),
      'decision': await _png(const Size(420, 594), (c, s) => _paper(c, s, 'QUYẾT ĐỊNH THÀNH LẬP')),
    };

Future<Uint8List> _png(Size size, void Function(Canvas canvas, Size size) draw) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder), size);
  final image = await recorder.endRecording().toImage(size.width.round(), size.height.round());
  return _encode(image);
}

void _sample(Canvas c, Size s) {
  final p = _line('BẢN MẪU', AppTextStyle.display(s.width * 0.16, const Color(0x55D0342C)));
  c.save();
  c.translate(s.width / 2, s.height / 2);
  c.rotate(-0.35);
  p.paint(c, Offset(-p.width / 2, -p.height / 2));
  c.restore();
}

void _greyLine(Canvas c, double x, double y, double width, {double height = 8}) => c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, width, height), const Radius.circular(4)), Paint()..color = const Color(0xFFC9CDD1));

/// A made-up identity card: a photo box and grey lines, stamped "BẢN MẪU".
void _idCard(Canvas c, Size s, {required bool front}) {
  final w = s.width, h = s.height;
  c.drawRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(28)), Paint()..color = const Color(0xFFDCEBF2));
  c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h * 0.2), const Radius.circular(28)),
    Paint()..color = const Color(0xFF8DB7CB),
  );
  if (front) {
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.06, h * 0.3, w * 0.24, h * 0.5), const Radius.circular(10)),
      Paint()..color = const Color(0xFFB9C9D2),
    );
    for (var i = 0; i < 6; i++) {
      _greyLine(c, w * 0.36, h * (0.32 + i * 0.09), w * (i.isEven ? 0.52 : 0.4), height: 14);
    }
  } else {
    for (var i = 0; i < 4; i++) {
      _greyLine(c, w * 0.08, h * (0.32 + i * 0.1), w * 0.5, height: 14);
    }
    c.drawRect(Rect.fromLTWH(w * 0.08, h * 0.78, w * 0.84, h * 0.12), Paint()..color = const Color(0xFFB9C9D2));
  }
  _sample(c, s);
}

/// A made-up paper on A4: a title and grey lines, stamped "BẢN MẪU". No seal, no signature.
void _paper(Canvas c, Size s, String title) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFFFFFFF));
  _greyLine(c, w * 0.08, h * 0.06, w * 0.3);
  _greyLine(c, w * 0.56, h * 0.06, w * 0.36);
  final t = _line(title, _t(w * 0.055, weight: FontWeight.w700, color: const Color(0xFF3D464D)));
  t.paint(c, Offset((w - t.width) / 2, h * 0.15));
  for (var i = 0; i < 16; i++) {
    _greyLine(c, w * 0.1, h * 0.26 + i * h * 0.033, w * (i % 4 == 3 ? 0.55 : 0.8));
  }
  _greyLine(c, w * 0.58, h * 0.86, w * 0.3);
  _sample(c, s);
}

void _portrait(Canvas c, Size s, _Look look) {
  final w = s.width, h = s.height, cx = w / 2;
  final shade = Color.lerp(look.skin, const Color(0xFF6B3B22), 0.22)!;
  c.drawRect(
    Offset.zero & s,
    Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [look.bg, Color.lerp(look.bg, const Color(0xFF8A96A0), 0.25)!]),
  );
  final head = Rect.fromCenter(center: Offset(cx, h * 0.4), width: w * 0.4, height: h * 0.37);
  if (look.style == 1) {
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(head.left - w * 0.05, head.top, head.right + w * 0.05, h * 0.78), Radius.circular(w * 0.18)),
      Paint()..color = look.hair,
    );
  }
  c.drawRect(Rect.fromLTWH(cx - w * 0.075, h * 0.52, w * 0.15, h * 0.2), Paint()..color = shade);
  final gi = Path()
    ..moveTo(w * 0.03, h)
    ..quadraticBezierTo(w * 0.06, h * 0.73, cx, h * 0.69)
    ..quadraticBezierTo(w * 0.94, h * 0.73, w * 0.97, h)
    ..close();
  c.drawPath(gi, Paint()..color = const Color(0xFFF7F7F4));
  c.drawPath(
    Path()
      ..moveTo(cx - w * 0.11, h * 0.695)
      ..lineTo(cx + w * 0.02, h * 0.86)
      ..lineTo(cx + w * 0.11, h * 0.695)
      ..close(),
    Paint()..color = shade,
  );
  final lapel = Paint()
    ..color = const Color(0xFFD5D6D0)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.03;
  c.drawLine(Offset(cx - w * 0.13, h * 0.69), Offset(cx + w * 0.06, h), lapel);
  c.drawLine(Offset(cx + w * 0.13, h * 0.69), Offset(cx + w * 0.02, h * 0.87), lapel);
  for (final side in [-1.0, 1.0]) {
    c.drawOval(Rect.fromCenter(center: Offset(cx + side * w * 0.2, h * 0.42), width: w * 0.07, height: h * 0.075), Paint()..color = shade);
  }
  c.drawOval(head, Paint()..color = look.skin);
  final hair = Path()
    ..moveTo(head.left - w * 0.01, head.center.dy - h * 0.005)
    ..arcTo(head.inflate(w * 0.012), math.pi, math.pi, false)
    ..quadraticBezierTo(head.right - w * 0.02, head.top + h * 0.1, cx + w * 0.04, head.top + h * 0.085)
    ..quadraticBezierTo(cx - w * 0.1, head.top + h * 0.075, head.left - w * 0.01, head.center.dy - h * 0.005)
    ..close();
  c.drawPath(hair, Paint()..color = look.hair);
  if (look.style == 2) c.drawCircle(Offset(cx, head.top - h * 0.015), w * 0.075, Paint()..color = look.hair);
  final ink = Paint()..color = const Color(0xFF2B2522);
  for (final side in [-1.0, 1.0]) {
    final eye = Offset(cx + side * w * 0.075, h * 0.425);
    c.drawCircle(eye, w * 0.016, ink);
    c.drawLine(
      eye.translate(-w * 0.035, -h * 0.035),
      eye.translate(w * 0.035, -h * 0.04),
      Paint()
        ..color = look.hair
        ..strokeWidth = w * 0.014
        ..strokeCap = StrokeCap.round,
    );
    c.drawCircle(eye.translate(side * w * 0.03, h * 0.05), w * 0.03, Paint()..color = const Color(0x33E2574C));
  }
  c.drawArc(
    Rect.fromCenter(center: Offset(cx, h * 0.47), width: w * 0.12, height: h * 0.06),
    0.15 * math.pi,
    0.7 * math.pi,
    false,
    Paint()
      ..color = const Color(0xFF8C3B32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.014
      ..strokeCap = StrokeCap.round,
  );
}

/// The form for a Trưởng CLB's next club.
final _addClub = _panel('AddHeadClubForm');

/// Widgets of a (private) type, by its name.
Finder _panel(String type) => find.byWidgetPredicate((w) => w.runtimeType.toString() == type);

Future<ui.Image> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  return (await codec.getNextFrame()).image;
}
