// Renders the picture guide for heads of clubs (Trưởng CLB): creating the account, getting the
// profile and the club verified, entering members, and holding a belt exam. The pages are drawn
// by tool/guide_kit/guide_kit.dart.
//
//   cd presentation
//   flutter test tool/club_head_guide/club_head_guide_test.dart --dart-define=HEAD_GUIDE_OUT=<absolute folder>
//
// With --dart-define=GUIDE_VIDEO=phone (or desktop) it writes four of the guide videos instead
// (the account and profile, the HLV and trợ giảng accounts, members, belt exams; see
// tool/guide_video/make_videos.ps1).
//
// Without HEAD_GUIDE_OUT the test is skipped. All data is made up: the club, the people, the
// phone (a retired prefix) and the papers, which are drawings stamped "BẢN MẪU". No real person,
// club or account appears. The federation's side (verifying, confirming, grading) is done
// through the demo repository between the shots. The drawings use plain colours, not UIColor.

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart' hide PickedFile;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

import '../../test/fake_repository.dart';
import '../guide_kit/guide_kit.dart';

const _out = String.fromEnvironment('HEAD_GUIDE_OUT');

// The demo club and its head.
const _club = 'CLB Karate Mẫu';
const _head = 'Trần Văn Mẫu';
const _headPhone = '0123 456 789';
const _login = 'tran.van.mau';

const _book = GuideBook(
  heading: 'HƯỚNG DẪN DÀNH CHO TRƯỞNG CLB',
  coverTitle: 'HƯỚNG DẪN SỬ DỤNG WEBSITE',
  coverAudience: 'DÀNH CHO TRƯỞNG CLB',
  fileName: 'Huong dan Truong CLB',
  pdfTitle: 'Hướng dẫn sử dụng website dành cho Trưởng CLB',
  coverNote: 'Ảnh chụp từ website với dữ liệu mẫu: tên người, câu lạc bộ, số điện thoại và giấy tờ đều là ví dụ.',
  parts: [
    ('TẠO TÀI KHOẢN VÀ XÁC THỰC', 'Tạo tài khoản, điền hồ sơ, khai câu lạc bộ và gửi giấy tờ, chờ liên đoàn xác thực, rồi tạo tài khoản HLV, trợ giảng.'),
    ('NHẬP HỒ SƠ THÀNH VIÊN', 'Mỗi võ sinh, HLV có một hồ sơ: ảnh chân dung, năm sinh, cấp đai, giấy chứng nhận.'),
    ('THI THĂNG ĐAI', 'Câu lạc bộ mở kỳ thi, lập danh sách, gửi tờ trình, nộp lệ phí, nhập **bảng chấm thi**; liên đoàn xác nhận, '
        'công nhận và cấp giấy chứng nhận.'),
  ],
  partFiles: [
    ('Huong dan tao tai khoan va xac thuc Truong CLB', 'Hướng dẫn Trưởng CLB tạo tài khoản và xác thực'),
    ('Huong dan nhap ho so thanh vien', 'Hướng dẫn nhập hồ sơ thành viên'),
    ('Huong dan thi thang dai', 'Hướng dẫn thi thăng đai'),
  ],
);

late final Map<String, Uint8List> _art;

/// Names of the demo papers, as a phone would name them.
const _fileNames = {
  'idFront': 'cccd-mat-truoc.jpg',
  'idBack': 'cccd-mat-sau.jpg',
  'application': 'don-thanh-lap-clb.jpg',
  'decision': 'quyet-dinh-thanh-lap.jpg',
};
final _picker = GuidePicker();

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_out.isEmpty) return;
    await loadGuideFonts();
    _art = await _drawArt();
    ImagePickerPlatform.instance = _picker;
  });

  testWidgets('Hướng dẫn Trưởng CLB', (tester) async {
    final repo = _DemoRepository();
    final g = Guide(tester, repo, _book, files: repo.files, login: _login, layout: guideVideoLayout());
    debugDisableShadows = false;
    try {
      await useLiveLook(tester, repo, repo.files);
      await g.open();
      await _partAccount(g);
      await _partProfile(g);
      await _partMembers(g);
      await _partExam(g);
      g.video ? await g.saveVideo(_out) : await g.save(_out);
    } finally {
      debugNetworkImageHttpClientProvider = null;
      debugDisableShadows = true;
      debugPickFile = null;
    }
  }, skip: _out.isEmpty, timeout: const Timeout(Duration(minutes: 12)));
}

// ------------------------------------------------------------------ part 1: the account, profile and club

Future<void> _partAccount(Guide<_DemoRepository> g) async {
  g.part(0);
  g.lesson(
    1,
    'Tạo tài khoản và hồ sơ Trưởng CLB',
    'Đăng ký tài khoản Trưởng CLB bằng họ tên và số điện thoại đã báo cho liên đoàn, điền **hồ sơ** và gửi **giấy tờ** '
        'để liên đoàn xác thực.',
  );
  await g.shot(
    'Báo họ tên và số điện thoại cho liên đoàn',
    'Liên đoàn lập sẵn **danh sách Trưởng CLB**. Trước khi đăng ký, hãy báo **họ tên và số điện thoại** của bạn cho liên đoàn. '
        'Chưa báo thì bấm **“Liên hệ liên đoàn”** ở góc dưới trang chủ: có Zalo, fanpage và số điện thoại.',
    boxes: [g.rect(guidePanel('ContactFederationButton'))],
  );
  final signUp = find.widgetWithText(AppOutlineButton, 'Đăng ký tài khoản').first;
  await g.reveal(signUp);
  await g.shot(
    'Mở trang và bấm “Đăng ký tài khoản”',
    'Vào **$guideSite** trên điện thoại hoặc máy tính, rồi bấm **“Đăng ký tài khoản”** trên trang chủ.',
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
  await g.reveal(guideField('Tên tài khoản * (dùng để đăng nhập)'), alignment: 0.1);
  await g.shot(
    'Đặt tên tài khoản và mật khẩu',
    'Trang **gợi ý tên tài khoản** từ họ tên (ví dụ $_login); bạn đổi được, chỉ dùng chữ không dấu, số và dấu chấm. '
        'Đặt **mật khẩu ít nhất 8 ký tự**, nhập lại lần nữa. Email không bắt buộc. Ghi lại tên tài khoản và mật khẩu, rồi bấm **“Tạo tài khoản”**.',
    boxes: [g.union([guideField('Tên tài khoản * (dùng để đăng nhập)'), guideButton(find.text('Tạo tài khoản'))])],
  );
  await g.tap(guideButton(find.text('Tạo tài khoản')));
  await g.shot(
    'Đã tạo tài khoản',
    'Trang chuyển sang **“Hồ sơ của tôi”**. Cho tới khi hồ sơ và câu lạc bộ được liên đoàn xác thực, '
        'tài khoản chỉ mở trang này. Điền hồ sơ ngay theo các bước sau.',
  );
}

/// Signing in again later, once the account is set up.
Future<void> _signInAgain(Guide<_DemoRepository> g) async {
  await g.state.signOut();
  await g.settle();
  final login = g.signInButton;
  await g.shot(
    'Lần sau: đăng nhập',
    g.phone
        ? 'Lần sau vào trang, bấm **biểu tượng đăng nhập** ở góc trên bên phải (trên máy tính là nút **“Đăng nhập · Đăng ký”** '
            'ở cuối thanh bên trái).'
        : 'Lần sau vào trang, bấm nút **“Đăng nhập · Đăng ký”** ở cuối thanh bên trái (trên điện thoại là **biểu tượng đăng nhập** '
            'ở góc trên bên phải).',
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
      g.union([guideField('Tên tài khoản hoặc email'), guideField('Mật khẩu')]),
      g.rect(find.text('Quên mật khẩu?')),
    ],
  );
  await g.tap(find.descendant(of: find.byType(Dialog), matching: guideButton(find.text('Đăng nhập'))));
}

// profile, papers and club: the same part, in the order the work happens

Future<void> _partProfile(Guide<_DemoRepository> g) async {
  final steps = [for (final s in ['info', 'skills', 'papers', 'review']) find.byKey(ValueKey('profile-step:$s'))];
  await g.shot(
    'Hồ sơ Trưởng CLB có 4 mục',
    'Hồ sơ chia 4 mục: **thông tin cá nhân**, **chuyên môn và ảnh chân dung**, **câu lạc bộ và giấy tờ**, rồi **xem lại và gửi**. '
        'Bấm vào mục nào cũng mở được; mục đã đủ có dấu tích xanh.',
    boxes: [g.union(steps)],
  );
  await g.type('Năm sinh *', '1980');
  final required = guidePanel('RequiredBox');
  await g.reveal(guideField('Họ và tên *'), alignment: 0.15);
  await g.shot(
    'Mục 1: thông tin cá nhân',
    'Họ tên và số điện thoại đã có sẵn từ lúc đăng ký, chỉ cần điền thêm **năm sinh**. Khung vàng ghi **“Cần điền: …”**; '
        'đủ rồi thì khung chuyển xanh. Dân tộc, quê quán, nơi ở, nghề nghiệp nằm trong **“Thông tin thêm”**, bổ sung sau cũng được. '
        'Xong bấm **“Tiếp tục”**.',
    boxes: [g.rect(required.first)],
  );
  await g.tap(guideButton(find.text('Tiếp tục')));

  _picker.next = _art['head'];
  await g.tap(guideButton(find.text('Chọn từ máy')));
  await g.reveal(find.widgetWithText(ImagePickField, 'Ảnh chân dung (3×4) *'));
  await g.shot(
    'Mục 2: chuyên môn và ảnh chân dung',
    '**Ảnh chân dung 3×4** là bắt buộc: bấm **“Chụp ảnh”** (trang mở camera có khung canh mặt) hoặc **“Chọn từ máy”**. '
        '**Trình độ chuyên môn** và tệp văn bằng ở bên dưới, không bắt buộc.',
    boxes: [g.rect(find.widgetWithText(ImagePickField, 'Ảnh chân dung (3×4) *'))],
  );
  await g.tap(guideButton(find.text('Tiếp tục')));

  await g.type('Tên câu lạc bộ *', _club);
  await g.tap(find.byKey(const ValueKey('profile-club-commune')));
  await g.tap(find.text(kLamDongCommunes.first).last);
  await g.reveal(find.text('Câu lạc bộ của bạn'), alignment: 0.15);
  await g.shot(
    'Mục 3: khai câu lạc bộ',
    'Nhập **tên câu lạc bộ** đúng theo quyết định thành lập và chọn **phường, xã** nơi câu lạc bộ tập. '
        'Câu lạc bộ được gửi cùng hồ sơ, liên đoàn xác thực cả hai một lần.',
    boxes: [g.union([guideField('Tên câu lạc bộ *'), find.byKey(const ValueKey('profile-club-commune'))])],
  );
  final lost = find.byKey(const ValueKey('paper-lost:decision'));
  await g.reveal(lost, alignment: 0.75);
  await g.shot(
    'Đơn hoặc quyết định bị thất lạc',
    'Không còn **đơn thành lập CLB** hoặc **quyết định thành lập CLB** thì bấm **“Báo thất lạc giấy này”** dưới giấy đó, '
        'liên đoàn sẽ xem xét. Bấm nhầm thì bấm “Tôi có giấy này”. Riêng **CCCD** bắt buộc phải gửi.',
    boxes: [g.rect(lost)],
  );
  for (final (label, art) in [
    ('CCCD mặt trước *', 'idFront'),
    ('CCCD mặt sau *', 'idBack'),
    ('Đơn thành lập CLB *', 'application'),
    ('Quyết định thành lập CLB *', 'decision'),
  ]) {
    final field = find.widgetWithText(PaperPickField, label);
    expect(field, findsOneWidget, reason: 'no paper field "$label"');
    debugPickFile = () async => PickedFile(_art[art]!, _fileNames[art]!, 'image/png');
    await g.tap(find.descendant(of: field, matching: guideButton(find.textContaining('Chọn'))));
  }
  debugPickFile = null;
  await g.reveal(find.text('Giấy tờ gửi liên đoàn'), alignment: 0.05);
  await g.shot(
    'Mục 3: giấy tờ gửi liên đoàn',
    'Tải **CCCD hai mặt**, **đơn thành lập CLB** (tờ trình) và **quyết định thành lập CLB**: bấm **“Chụp ảnh”** hoặc **“Chọn ảnh / Chọn tệp”**. '
        'Chụp rõ, đủ 4 góc. Chưa đủ giấy tờ thì bấm **“Lưu tạm”** ở cuối trang, lần sau điền tiếp.',
    boxes: [g.rect(find.widgetWithText(PaperPickField, 'CCCD mặt trước *')), g.rect(find.widgetWithText(PaperPickField, 'CCCD mặt sau *'))],
  );
  await g.tap(guideButton(find.text('Tiếp tục')));
  final send = guideButton(find.text('Gửi hồ sơ'));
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
    'Hồ sơ và câu lạc bộ cùng chuyển sang **“Chờ xác thực”**. Văn phòng Liên đoàn hoặc admin Liên đoàn đối chiếu giấy tờ rồi '
        'xác thực cả hai cùng lúc. Trang tự cập nhật khi có kết quả, hoặc bấm **“Kiểm tra lại”**.',
    boxes: [g.rect(waiting)],
  );

  // The signature: not required, but worth having for the exam request.
  final signature = find.byKey(const ValueKey('signature-section'));
  debugPickFile = () async => PickedFile(_art['signature']!, 'chu-ky.jpg', 'image/png');
  await g.reveal(signature, alignment: 0.1);
  await g.tap(find.byKey(const ValueKey('signature-upload')));
  debugPickFile = null;
  await g.reveal(signature, alignment: 0.1);
  await g.shot(
    'Tải ảnh chữ ký (nên có)',
    'Dưới hồ sơ có mục **“Chữ ký”**. Không bắt buộc, nhưng **nên tải**: ký bằng bút đậm trên giấy trắng, rồi bấm '
        '**“Tải ảnh chữ ký”** hoặc **“Chụp chữ ký”**. Trang tự bỏ nền giấy, chỉ giữ nét mực. '
        'Khi gửi **tờ trình tổ chức thi**, bạn chèn được chữ ký này; chỉ tài khoản Trưởng CLB dùng được.',
    boxes: [g.rect(signature, pad: 10)],
  );

  g.lesson(
    2,
    'Tạo tài khoản HLV, trợ giảng',
    'Hồ sơ và câu lạc bộ được xác thực thì tạo tài khoản cho **HLV** và **trợ giảng** của câu lạc bộ. '
        'Cuối video: cách đăng nhập lần sau.',
  );
  // The federation approves the profile and the club at once; the club's pages open.
  await g.asStaff(() async {
    await g.repo.reviewProfile(g.repo.headId, approve: true);
    final link = (await g.repo.headClubRequests()).firstWhere((h) => h.pending);
    await g.repo.reviewHeadClub(link.id, approve: true, name: _club);
  });
  g.repo.seedMembers();
  await g.state.refresh();
  await g.settle();
  await g.openDrawer();
  await g.shot(
    'Hồ sơ và câu lạc bộ đã được xác thực',
    'Được xác thực rồi thì tài khoản mở đủ các trang: **Hồ sơ thành viên**, **Giải đấu**, **Thi thăng đai**, **Văn bản**… '
        '${g.phone ? 'Trên điện thoại, bấm **nút ba gạch** ở góc trên bên trái để mở danh sách trang.' : 'Các trang nằm ở **thanh bên trái**.'}',
    boxes: [g.rect(find.descendant(of: g.nav, matching: find.text('Hồ sơ thành viên')), pad: 10)],
  );
  final mine = find.descendant(of: g.nav, matching: find.text('Câu lạc bộ của tôi'));
  await g.tap(mine);
  final coachButton = guideButton(find.text('Tạo tài khoản HLV'));
  await g.reveal(coachButton);
  await g.shot(
    'Tạo tài khoản HLV và trợ giảng',
    'Mở **“Câu lạc bộ của tôi”** (${g.phone ? 'trong danh sách trang' : 'cuối thanh bên trái'}). Mỗi câu lạc bộ có **một tài khoản HLV** và **một tài khoản trợ giảng**: '
        'bấm **“Tạo tài khoản HLV”** hoặc **“Tạo tài khoản Trợ giảng”**. '
        'Làm Trưởng CLB của nhiều câu lạc bộ thì cũng thêm câu lạc bộ khác ở trang này.',
    boxes: [g.union([coachButton, guideButton(find.text('Tạo tài khoản Trợ giảng'))])],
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
    boxes: [g.union([find.descendant(of: find.byType(AppDialog).last, matching: find.byType(AppField)).first, find.descendant(of: find.byType(AppDialog).last, matching: guideButton(find.text('Tạo tài khoản')))])],
  );
  await g.tap(find.descendant(of: find.byType(AppDialog).last, matching: guideButton(find.text('Tạo tài khoản'))));
  await g.closeDialogs();
  await _signInAgain(g);
}

// ------------------------------------------------------------------ part 2: members

Future<void> _partMembers(Guide<_DemoRepository> g) async {
  g.part(1);
  g.lesson(
    3,
    'Nhập hồ sơ thành viên',
    'Mỗi võ sinh, HLV có một **hồ sơ**: họ tên, năm sinh, cấp đai, **ảnh chân dung** và giấy chứng nhận. '
        'Hồ sơ dùng để đăng ký giải và thi thăng đai.',
  );
  g.state.go(AppPage.athletes);
  await g.settle();
  final add = guideButton(find.text('Thêm hồ sơ'));
  final sort = find.byKey(const ValueKey('athletes-sort'));
  await g.shot(
    'Mở “Hồ sơ thành viên”',
    'Trang **“Hồ sơ thành viên”** liệt kê mọi người của câu lạc bộ: cán bộ trước, rồi võ sinh. Ô **sắp xếp** đổi thứ tự '
        '**theo cấp đai** (cao xuống thấp hoặc ngược lại) hay **theo năm sinh**; ô tìm kiếm không cần gõ dấu. '
        'Bấm **“Thêm hồ sơ”** để thêm người mới.',
    boxes: [g.rect(add), if (sort.evaluate().isNotEmpty) g.rect(sort)],
  );
  await g.tap(add);
  await g.type('Họ và tên *', 'Nguyễn Gia Bảo');
  await g.type('Năm sinh *', '15/03/2014');
  await g.pick('Giới tính *', 'Nam');
  await g.pick('Cấp đai hiện tại', 'Đai vàng');
  await g.reveal(guideField('Họ và tên *'), alignment: 0.15);
  await g.shot(
    'Điền phần bắt buộc',
    'Nhập **họ và tên**, **năm sinh** (biết đủ thì gõ cả ngày, ví dụ **15/03/2014**) và chọn **giới tính**: khung vàng nhắc phần còn thiếu, đủ thì chuyển xanh. '
        'Chọn thêm **cấp đai hiện tại**: kỳ thi thăng đai chỉ cho thi lên các đai cao hơn.',
    boxes: [g.rect(guidePanel('RequiredBox').last)],
  );
  final portrait = find.widgetWithText(ImagePickField, 'Ảnh chân dung (nên có: dùng cho thẻ thi đấu và giấy chứng nhận)');
  _picker.next = _art['giabao'];
  await g.tap(find.descendant(of: portrait, matching: guideButton(find.text('Chọn từ máy'))));
  await g.reveal(portrait);
  await g.shot(
    'Ảnh chân dung',
    'Bấm **“Chụp ảnh”** để chụp ngay bằng camera (có khung canh mặt; chụp cho võ sinh thì chọn **camera sau**), '
        'hoặc **“Chọn từ máy”** để lấy ảnh có sẵn. Ảnh dùng cho thẻ thi đấu và giấy chứng nhận.',
    boxes: [g.rect(portrait)],
  );
  final position = guideField('Chức vụ *');
  await g.reveal(position);
  await g.shot(
    'Chức vụ',
    'Người mới mặc định là **võ sinh**. HLV, trợ giảng thì đổi ở ô **“Chức vụ”**; hồ sơ của họ có thêm các mục cá nhân và trình độ.',
    boxes: [g.rect(position)],
  );
  await g.tap(find.byKey(const ValueKey('athlete-papers')));
  final certs = find.textContaining('Giấy chứng nhận cấp đai (tối đa');
  if (certs.evaluate().isNotEmpty) {
    await g.reveal(certs, alignment: 0.2);
    await g.shot(
      'Giấy chứng nhận cấp đai (nếu có)',
      'Bấm mở phần **“Giấy chứng nhận (không bắt buộc)”**. Đai đã thi trước đây thì tải **ảnh giấy chứng nhận** (tối đa 3), ghi cấp đai, số và ngày cấp. '
          'Đai thi qua website được cấp giấy chứng nhận tự động, không cần tải.',
      boxes: [g.union([certs, guideField('Số chứng nhận')])],
    );
  }
  final save = find.descendant(of: find.byType(AppDialog).last, matching: find.byType(AppButton)).last;
  final next = find.byKey(const ValueKey('athlete-save-next'));
  await g.reveal(save);
  await g.shot(
    'Lưu hồ sơ',
    'Bấm **“Lưu hồ sơ”** khi xong. Nhập nhiều người liền nhau thì bấm **“Lưu & thêm người tiếp”**: trang lưu rồi mở ngay phiếu trống. '
        'Trùng họ tên và năm sinh với người đã có, trang sẽ báo trước.',
    boxes: [g.rect(next), g.rect(save)],
  );
  await g.tap(save);
  await g.closeDialogs();
  final card = find.text('Nguyễn Gia Bảo');
  await g.reveal(card);
  await g.shot(
    'Hồ sơ đã lưu',
    'Hồ sơ mới hiện trong danh sách. **Bấm vào tên** để xem đầy đủ, **sửa** thông tin, thêm thành tích hay xem giấy chứng nhận. '
        'Dòng **“Hồ sơ cần bổ sung”** phía trên lọc ra người còn thiếu giới tính, ảnh hoặc cấp đai.',
    boxes: [g.rect(card, pad: 40)],
  );
  await g.tap(card);
  await g.shot(
    'Xem và sửa hồ sơ',
    'Cửa sổ hồ sơ hiện ảnh, cấp đai, giấy chứng nhận và thành tích. Bấm **“Chỉnh sửa”** để sửa. '
        'HLV và trợ giảng của câu lạc bộ cũng thêm, sửa được hồ sơ.',
    boxes: [g.rect(guideButton(find.text('Chỉnh sửa')))],
  );
  await g.closeDialogs();
}

// ------------------------------------------------------------------ part 3: belt exams

Future<void> _partExam(Guide<_DemoRepository> g) async {
  g.part(2);
  g.lesson(
    4,
    'Thi thăng đai',
    'Câu lạc bộ **mở kỳ thi**, lập **danh sách dự thi** và gửi **tờ trình**; liên đoàn xác nhận, chấm kết quả '
        'và cấp **giấy chứng nhận** vào hồ sơ.',
  );
  g.state.go(AppPage.exams);
  await g.settle();
  final open = guideButton(find.text('Mở kỳ thi thăng đai'));
  await g.shot(
    'Mở “Thi thăng đai”',
    'Vào trang **“Thi thăng đai”** và bấm **“Mở kỳ thi thăng đai”**. Câu lạc bộ tự mở kỳ thi của mình; '
        'kỳ thi chung của liên đoàn cũng hiện ở đây.',
    boxes: [g.rect(open)],
  );
  await g.tap(open);
  await g.type('Tên kỳ thi *', 'Kỳ thi thăng đai CLB Karate Mẫu');
  // held today, so the exam-day additions show once the federation confirms it
  final today = formatDate(DateTime.now());
  await g.type('Ngày thi *', today);
  await g.type('Hạn chốt danh sách (hết ngày)', today);
  await g.typeKey('exam-time', '07:30');
  await g.shot(
    'Tên, ngày, giờ thi',
    'Nhập **tên kỳ thi**, **ngày thi**, **hạn chốt danh sách** và **giờ thi** (gõ tay hoặc bấm biểu tượng đồng hồ để cuộn chọn giờ).',
    boxes: [g.union([guideField('Tên kỳ thi *'), find.byKey(const ValueKey('exam-time'))])],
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
  // the board the club proposes, apart from its note
  for (final (i, name, position) in [(0, 'Lê Văn Mẫu', 'HLV CLB Karate Mẫu'), (1, 'Đỗ Thị Mẫu', 'Ủy viên BCH Liên đoàn')]) {
    await g.tap(find.byKey(const ValueKey('exam-propose-add')));
    await g.tester.enterText(find.descendant(of: find.byKey(ValueKey('exam-propose-name:$i')), matching: find.byType(EditableText)), name);
    await g.tester.enterText(find.descendant(of: find.byKey(ValueKey('exam-propose-position:$i')), matching: find.byType(EditableText)), position);
    await g.settle();
  }
  await g.tap(find.byKey(const ValueKey('exam-propose-salutation:1')));
  await g.tap(find.text('Bà').last);
  final propose = find.byKey(const ValueKey('exam-propose-add'));
  await g.reveal(propose, alignment: 0.7);
  await g.shot(
    'Đề xuất Ban giám khảo',
    'Phần **“Đề xuất Ban giám khảo”** (không bắt buộc): bấm **“Thêm thành viên”** để ghi người câu lạc bộ đề xuất, '
        'hoặc **“Chọn từ BCH”**. Chỉ câu lạc bộ và liên đoàn thấy; liên đoàn xem đề xuất rồi ra **quyết định thành lập Ban giám khảo**.',
    boxes: [g.union([find.byKey(const ValueKey('exam-propose-name:0')), propose])],
  );
  final create = find.descendant(of: find.byType(AppDialog).last, matching: guideButton(find.text('Mở kỳ thi')));
  await g.reveal(create);
  await g.tap(create);
  final list = guideButton(find.text('Lập danh sách dự thi'));
  await g.reveal(list);
  await g.shot(
    'Kỳ thi chờ liên đoàn xác nhận',
    'Kỳ thi hiện **“Chờ xác nhận”**. Trong lúc chờ, câu lạc bộ vẫn sửa được kỳ thi và danh sách. Bấm **“Lập danh sách dự thi”**.',
    boxes: [g.rect(list)],
  );
  await g.tap(list);
  final quick = guideButton(find.text('Chọn nhanh từ hồ sơ'));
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
    'Bấm **“Chọn nhanh từ hồ sơ”**, tích các võ sinh dự thi, hoặc bấm **“Chọn tất cả”** (không gồm hồ sơ từ Huyền đai Nhất đẳng '
        'trở lên và hồ sơ chưa ghi cấp đai). Trang tự chọn **đai thi lên** kế tiếp, đổi được ở ô bên dưới tên. '
        'Người chưa có hồ sơ thì bấm **“Nhập thí sinh khác”**.',
    boxes: [g.rect(find.byKey(const ValueKey('bulk-add-all'))), g.rect(row, pad: 4)],
  );
  await g.tap(find.descendant(of: find.byType(AppDialog).last, matching: find.byType(AppButton)).last);
  await g.closeDialogs();

  final examSort = find.byKey(const ValueKey('exam-sort'));
  final sheet = find.byKey(const ValueKey('exam-grading-sheet'));
  await g.reveal(sheet, alignment: 0.6);
  await g.shot(
    'Danh sách dự thi và bảng chấm',
    'Thí sinh hiện trong **“Danh sách dự thi”**, xếp theo câu lạc bộ rồi cấp đai thi (đổi được ở ô **sắp xếp**); '
        'trên 10 người thì chia trang, có ô tìm. '
        'Dòng **“Danh sách thi đai”** xuất **bảng chấm** (Excel, Word, PDF) xếp từ đai thấp lên, có cột Kata, Waza, Kumite, Kihon, '
        'Thể lực, Ghi chú và chỗ ký của giám khảo: in ra cho giám khảo chấm tại buổi thi.',
    boxes: [if (examSort.evaluate().isNotEmpty) g.rect(examSort), g.rect(sheet)],
  );

  // adding and removing candidates at every stage, on one page
  final another = guideButton(find.text('Nhập thí sinh khác'));
  await g.reveal(quick, alignment: 0.12);
  final bins = find.byTooltip('Xóa');
  await g.shot(
    'Bổ sung hoặc hủy võ sinh dự thi',
    '**Bổ sung:** bấm “Chọn nhanh từ hồ sơ” hoặc “Nhập thí sinh khác”.\n'
        '**Hủy:** bấm **thùng rác** cạnh tên võ sinh, rồi xác nhận.\n'
        '**Trước khi Liên đoàn xác nhận:** tự thêm, tự hủy thoải mái. Đã gửi tờ trình thì gửi lại bản mới.\n'
        '**Sau khi xác nhận:** cần đổi thì báo Văn phòng Liên đoàn.\n'
        '**Trong ngày thi:** tự bổ sung em mới, hủy được em vừa bổ sung.\n'
        '**Tiện lợi:** tên, năm sinh, cấp đai lấy sẵn từ hồ sơ. Tờ trình, bảng chấm, lệ phí tự tính lại, '
        'không phải viết lại.',
    boxes: [g.union([quick, another]), g.rect(bins.first), g.rect(bins.at(1))],
  );

  final request = find.byKey(const ValueKey('exam-request'));
  await g.reveal(request, alignment: 0.2);
  await g.shot(
    'Tờ trình tổ chức thi tự lập',
    'Ở **bước 1**, trang tự lập **tờ trình tổ chức thi lên đai** theo mẫu của liên đoàn, kèm **danh sách đăng ký thi đai**; '
        'số thí sinh cập nhật theo danh sách. **Chốt xong danh sách** rồi mới bấm **“Xem & gửi tờ trình”**.',
    boxes: [g.rect(request)],
  );
  final exam = g.repo.examList.firstWhere((e) => e.clubId == g.repo.clubId);
  final signed = await g.repo.mySignature();
  final page = await g.pdfPage((await g.tester.runAsync(() => requestPdf(examRequest(g.state, exam, signature: signed))))!);
  await g.tap(find.byKey(const ValueKey('exam-request-open')));
  final toggle = find.byKey(const ValueKey('exam-request-toggle'));
  await g.tap(toggle);
  final sendRequest = find.byKey(const ValueKey('exam-request-send'));
  await g.shot(
    'Gửi tờ trình và danh sách',
    '**Nên gửi sau khi đã chốt danh sách**: số thí sinh trên tờ trình lấy theo danh sách lúc gửi, nên chốt xong mới gửi để '
        'tờ trình chính xác nhất. Liên đoàn chờ tờ trình rồi mới xác nhận kỳ thi. Bật **“Chèn chữ ký của tôi”** nếu đã tải chữ ký, '
        'xem lại rồi bấm **“Gửi tờ trình & danh sách”**. Lỡ đổi danh sách thì gửi lại bản mới.',
    boxes: [g.rect(toggle), g.rect(sendRequest)],
    insets: [(guidePanel('_Frame'), page)],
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
  final plan = guidePanel('_FederationDecisionPanel').first;
  if (plan.evaluate().isNotEmpty) await g.reveal(plan, alignment: 0.1);
  await g.shot(
    'Liên đoàn xác nhận kỳ thi',
    'Liên đoàn xác nhận kỳ thi và gửi **quyết định tổ chức kỳ thi**, **quyết định thành lập Ban giám khảo** ở **bước 2**. '
        'Câu lạc bộ nhận thông báo ở **chuông** trên đầu trang và tải văn bản về.',
    boxes: [if (plan.evaluate().isNotEmpty) g.rect(plan)],
  );

  final fee = find.byKey(const ValueKey('exam-fee-panel'));
  await g.reveal(fee, alignment: 0.05);
  await g.shot(
    'Lệ phí thi và mã QR chuyển khoản',
    'Khung **“Lệ phí thi thăng đai”** tính sẵn: **số thí sinh × lệ phí**. Sau khi liên đoàn xác nhận, khung có **mã QR chuyển khoản** '
        'với đúng số tiền và nội dung: quét bằng ứng dụng ngân hàng, hoặc bấm **“Tải ảnh QR”**. '
        'Văn phòng Liên đoàn nhận tiền rồi **xác nhận** trên trang.',
    boxes: [g.rect(fee)],
  );

  // on the exam day the club still adds a candidate, marked "Bổ sung"
  final lateNote = find.byKey(const ValueKey('exam-late-note'));
  if (lateNote.evaluate().isNotEmpty) {
    final examNow = g.repo.examList.firstWhere((e) => e.clubId == g.repo.clubId);
    final entered = {for (final e in g.repo.entryList) if (e.examId == examNow.id) e.fullName};
    final extra = g.repo.athleteList.firstWhere((a) => a.clubId == g.repo.clubId && !entered.contains(a.fullName) && a.birthYear > 2000);
    await g.state.saveExamEntry(BeltExamEntry(
      examId: examNow.id!,
      clubId: g.repo.clubId,
      athleteId: extra.id,
      fullName: extra.fullName,
      birthYear: extra.birthYear,
      gender: extra.gender,
      currentBelt: extra.beltRank,
      targetBelt: examTargetsAbove(extra.beltRank).first,
    ));
    await g.settle();
    final added = g.repo.entryList.firstWhere((e) => e.examId == examNow.id && e.fullName == extra.fullName);
    final pill = find.byKey(ValueKey('exam-entry-late:${added.id}'));
    await g.reveal(lateNote, alignment: 0.15);
    await g.shot(
      'Bổ sung võ sinh trong ngày thi',
      'Sau khi liên đoàn xác nhận, danh sách khóa lại. Riêng **trong ngày thi**, câu lạc bộ vẫn **bổ sung** được võ sinh của mình '
          '(“Chọn nhanh từ hồ sơ” hoặc “Nhập thí sinh khác”). Em bổ sung có nhãn **“Bổ sung”**, Văn phòng Liên đoàn được báo, '
          'lệ phí tính thêm cho em đó. Hết ngày thi, hoặc khi đã gửi bảng chấm, thì không bổ sung được nữa.',
      boxes: [g.rect(lateNote), if (pill.evaluate().isNotEmpty) g.rect(pill, pad: 6)],
    );
    // the rest of the guide grades the four candidates entered before
    await g.state.deleteExamEntry(added.id!);
    await g.settle();
  }

  // the judges' marks, typed in from the signed paper sheet
  g.repo.seedMarks();
  final results = find.byKey(const ValueKey('exam-results'));
  final marks = find.byKey(const ValueKey('exam-marks'));
  await g.reveal(results, alignment: 0.1);
  await g.shot(
    'Sau buổi thi: “Bảng chấm thi”',
    'Thi xong, ở **bước 3** bấm **“Bảng chấm thi”** để nhập điểm theo **bảng giấy có chữ ký giám khảo**, '
        'trước hạn liên đoàn ghi khi xác nhận. Không nhập điểm thì có thể chỉ bấm **“Gửi file kết quả”** để gửi ảnh bảng giấy.',
    boxes: [g.rect(marks), g.rect(results)],
  );
  await g.tap(marks);
  final cells = find.byKey(ValueKey('mark-row:${g.repo.firstEntryId}'));
  await g.reveal(cells, alignment: 0.45);
  await g.shot(
    'Nhập điểm từng phần',
    'Mỗi thí sinh một dòng, chia theo cấp đai thi: **Kata, Waza, Kumite, Kihon, Thể lực**. Gõ điểm (từ **5 trở lên là đạt**), '
        'hoặc bấm **“Cách ghi”** để đổi một phần sang **Đạt / Không đạt**. Kết quả tự tính, vẫn chọn lại được (Thủ khoa, Á khoa…). '
        'Bấm **“Lưu tạm”** để làm tiếp sau.',
    boxes: [g.rect(cells)],
  );
  await g.tap(find.byKey(const ValueKey('mark-send')));
  debugPickFile = () async => PickedFile(_art['application']!, 'bang-cham-da-ky.jpg', 'image/png');
  await g.tap(find.byKey(const ValueKey('mark-paper')));
  debugPickFile = null;
  await g.shot(
    'Gửi bảng chấm cho Liên đoàn',
    'Chấm đủ mọi thí sinh thì bấm **“Gửi Liên đoàn”**, chọn **ảnh chụp bảng giấy có chữ ký giám khảo**, rồi bấm '
        '**“Gửi Liên đoàn”** lần nữa. Sau khi gửi, bảng chấm **bị khóa**; cần sửa thì nhờ Văn phòng Liên đoàn mở lại.',
    boxes: [g.rect(find.byKey(const ValueKey('mark-paper'))), g.rect(find.byKey(const ValueKey('mark-send-confirm')))],
  );
  await g.tap(find.byKey(const ValueKey('mark-send-confirm')));
  await g.closeDialogs();

  // The federation grades the exam and writes the results into the profiles.
  await g.asStaff(() async => g.repo.gradeExam());
  await g.state.refresh();
  await g.settle();
  final decision = guidePanel('_FederationDecisionPanel').last;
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
class _DemoRepository extends FakeRepository {
  _DemoRepository() {
    requireProfiles = true;
    examList.clear();
    entryList.clear();
    headInviteList.add(HeadInvite(id: 'i-demo', fullName: _head, phone: _headPhone, code: 'TRMAU2099'));
    // the office's account for exam fees: a made-up number
    accountList.add(const PaymentAccount(bankBin: '970405', accountNo: '0000123456', accountName: 'TAI KHOAN MAU'));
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
    examList[examList.indexOf(exam)] = exam.copyWith(
      status: ExamStatus.confirmed,
      decisionNo: '12/QĐ-LĐKRT',
      resultsDue: exam.examDate.add(const Duration(days: 7)),
    );
    _send(exam, DocumentKind.examPlan, 'Quyết định tổ chức kỳ thi thăng đai', 'quyet-dinh-to-chuc.pdf');
    _send(exam, DocumentKind.examPlan, 'Quyết định thành lập Ban giám khảo', 'quyet-dinh-ban-giam-khao.pdf');
  }

  /// The first candidate of the club's exam, in the sheet's order (lowest belt first).
  String get firstEntryId {
    final exam = examList.firstWhere((e) => e.clubId == clubId);
    return examSheetOrder([for (final e in entryList) if (e.examId == exam.id) e]).first.id!;
  }

  /// The judges' marks of every candidate but the last, as the club would type them from the paper sheet.
  void seedMarks() {
    final exam = examList.firstWhere((e) => e.clubId == clubId);
    const scores = [(8.5, 7.5, 8.0, 7.0), (7.0, 6.5, 7.5, 8.0), (9.0, 8.5, 8.0, 8.5), (6.5, 7.0, 6.0, 7.5)];
    for (final (i, e) in entryList.where((e) => e.examId == exam.id).indexed) {
      final (kata, waza, kumite, kihon) = scores[i % scores.length];
      markRows[e.id!] = ExamMarks(entryId: e.id!, examId: exam.id!, marks: {
        ExamPart.kata: ExamMark.score(kata),
        ExamPart.waza: ExamMark.score(waza),
        ExamPart.kumite: ExamMark.score(kumite),
        ExamPart.kihon: ExamMark.score(kihon),
        ExamPart.fitness: const ExamMark.verdict(true),
      }, chosen: i == 2 ? ExamResult.top : null);
    }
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

// ------------------------------------------------------------------ drawings

/// Cartoon portraits in a white karate gi. Style 0: short hair, 1: long hair, 2: bun.
const _looks = <String, GuideLook>{
  'head': (skin: Color(0xFFE3B48E), hair: Color(0xFF2A211D), style: 0, bg: Color(0xFFD9E4EC)),
  'tuan': (skin: Color(0xFFD9A47C), hair: Color(0xFF1E1A18), style: 0, bg: Color(0xFFE7E1D3)),
  'huy': (skin: Color(0xFFE8BC97), hair: Color(0xFF2D2420), style: 0, bg: Color(0xFFDDE9DF)),
  'anh': (skin: Color(0xFFF2CDB0), hair: Color(0xFF2B1F1B), style: 2, bg: Color(0xFFE4E0F0)),
  'minh': (skin: Color(0xFFDDAA83), hair: Color(0xFF231C19), style: 0, bg: Color(0xFFF0E3D4)),
  'ngoc': (skin: Color(0xFFF1C9AA), hair: Color(0xFF34251F), style: 1, bg: Color(0xFFDCE8EE)),
  'giabao': (skin: Color(0xFFEBC09C), hair: Color(0xFF2A201C), style: 0, bg: Color(0xFFE2E6EA)),
};

Future<Map<String, Uint8List>> _drawArt() async => {
      for (final MapEntry(:key, :value) in _looks.entries) key: await drawPortrait(value),
      'idFront': await guidePng(const Size(856, 540), (c, s) => _idCard(c, s, front: true)),
      'idBack': await guidePng(const Size(856, 540), (c, s) => _idCard(c, s, front: false)),
      'application': await guidePng(const Size(420, 594), (c, s) => _paper(c, s, 'ĐƠN THÀNH LẬP CLB')),
      'decision': await guidePng(const Size(420, 594), (c, s) => _paper(c, s, 'QUYẾT ĐỊNH THÀNH LẬP')),
      'signature': await guidePng(const Size(900, 320), _signature),
    };

/// A made-up scribble in blue ink on off-white paper, standing for a photo of a signature.
void _signature(Canvas c, Size s) {
  c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFF4F1EA));
  final ink = Paint()
    ..color = const Color(0xFF1F3A8A)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 9
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final path = Path()
    ..moveTo(150, 210)
    ..cubicTo(170, 80, 260, 60, 250, 170)
    ..cubicTo(240, 260, 300, 240, 340, 150)
    ..cubicTo(370, 90, 400, 230, 450, 170)
    ..cubicTo(490, 120, 520, 200, 560, 160)
    ..cubicTo(610, 110, 640, 210, 700, 150)
    ..cubicTo(740, 110, 760, 150, 780, 130);
  c.drawPath(path, ink);
  c.drawPath(Path()..moveTo(120, 250)..quadraticBezierTo(450, 290, 760, 230), ink..strokeWidth = 6);
}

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
      greyLine(c, w * 0.36, h * (0.32 + i * 0.09), w * (i.isEven ? 0.52 : 0.4), height: 14);
    }
  } else {
    for (var i = 0; i < 4; i++) {
      greyLine(c, w * 0.08, h * (0.32 + i * 0.1), w * 0.5, height: 14);
    }
    c.drawRect(Rect.fromLTWH(w * 0.08, h * 0.78, w * 0.84, h * 0.12), Paint()..color = const Color(0xFFB9C9D2));
  }
  stampSample(c, s);
}

/// A made-up paper on A4: a title and grey lines, stamped "BẢN MẪU". No seal, no signature.
void _paper(Canvas c, Size s, String title) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFFFFFFF));
  greyLine(c, w * 0.08, h * 0.06, w * 0.3);
  greyLine(c, w * 0.56, h * 0.06, w * 0.36);
  final t = guideLine(title, guideStyle(w * 0.055, weight: FontWeight.w700, color: const Color(0xFF3D464D)));
  t.paint(c, Offset((w - t.width) / 2, h * 0.15));
  for (var i = 0; i < 16; i++) {
    greyLine(c, w * 0.1, h * 0.26 + i * h * 0.033, w * (i % 4 == 3 ? 0.55 : 0.8));
  }
  greyLine(c, w * 0.58, h * 0.86, w * 0.3);
  stampSample(c, s);
}


