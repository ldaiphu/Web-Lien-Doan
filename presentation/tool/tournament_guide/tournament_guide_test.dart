// Renders the picture guides for tournaments, one PDF each: a federation club (entries from its
// profiles with "Đăng ký theo bảng", officials, the fee and its QR code, the list on the organisers'
// form signed with the head's picture, cards, results), and a unit outside the federation (its
// tournament account, its profiles first, then the same entries, the list signed by hand). The
// pages are drawn by tool/guide_kit/guide_kit.dart.
//
//   cd presentation
//   flutter test tool/tournament_guide/tournament_guide_test.dart --dart-define=TOURNAMENT_GUIDE_OUT=<absolute folder>
//
// With --dart-define=GUIDE_VIDEO=phone (or desktop) it writes the same two as guide videos instead
// (see tool/guide_video/make_videos.ps1).
//
// Without TOURNAMENT_GUIDE_OUT the test is skipped. All data is made up: the tournament, the
// units, the people, the phones (a retired prefix) and the signed list, a drawing stamped
// "BẢN MẪU". No real person, club or account appears. The organisers' side (confirming the fee,
// entering results) is done through the demo repository between the shots.
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart' hide PickedFile;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

import '../../test/fake_repository.dart';
import '../guide_kit/guide_kit.dart';

const _out = String.fromEnvironment('TOURNAMENT_GUIDE_OUT');

// The demo tournament, a unit outside the federation and a federation club.
const _tournament = 'Giải Karate mở rộng (giải mẫu)';
const _unit = 'Võ đường Karate Mẫu';
const _unitLead = 'Phan Thị Mẫu';
const _unitPhone = '0123 456 788';
const _unitLogin = 'vo.duong.mau';
const _club = 'CLB Karate Mẫu';
const _head = 'Trần Văn Mẫu';
const _headLogin = 'tran.van.mau';
const _coach = 'Lê Văn Mẫu';

// Categories of the demo tournament.
const _kata1112m = 'Kata cá nhân nam 11-12 tuổi';
const _kata1112f = 'Kata cá nhân nữ 11-12 tuổi';
const _kata1315m = 'Kata cá nhân nam 13-15 tuổi';
const _kata1315f = 'Kata cá nhân nữ 13-15 tuổi';
const _kumite1315m = 'Kumite cá nhân nam 13-15 tuổi -45kg';
const _kumite1315f = 'Kumite cá nhân nữ 13-15 tuổi -42kg';
const _kataTeam = 'Kata đồng đội nam 11-15 tuổi';

const _book = GuideBook(
  heading: 'HƯỚNG DẪN ĐĂNG KÝ GIẢI ĐẤU',
  coverTitle: 'HƯỚNG DẪN ĐĂNG KÝ',
  coverAudience: 'GIẢI ĐẤU KARATE',
  fileName: 'Hướng dẫn đăng ký giải đấu',
  pdfTitle: 'Hướng dẫn đăng ký giải đấu trên website',
  coverNote: 'Ảnh chụp từ website với dữ liệu mẫu: tên giải, đơn vị, người và số điện thoại đều là ví dụ.',
  parts: [
    ('GIẢI ĐẤU CHO CLB LIÊN ĐOÀN', 'Câu lạc bộ của liên đoàn đăng ký từ **hồ sơ thành viên** bằng **“Đăng ký theo bảng”**, lập đội, '
        'đăng ký cán bộ; nộp lệ phí bằng **mã QR**, gửi **danh sách theo mẫu có chữ ký**, tải thẻ A6 và xem kết quả.'),
    ('GIẢI ĐẤU CHO ĐƠN VỊ NGOÀI LIÊN ĐOÀN', 'Đơn vị **ngoài liên đoàn** tự tạo **tài khoản giải đấu**, **nhập hồ sơ thành viên trước** '
        'rồi đăng ký theo bảng; nộp lệ phí bằng mã QR, in danh sách ký tên gửi lại, tải thẻ A6.'),
  ],
  partFiles: [
    ('Hướng dẫn giải đấu cho CLB liên đoàn', 'Hướng dẫn đăng ký giải đấu cho CLB liên đoàn'),
    ('Hướng dẫn giải đấu cho đơn vị ngoài liên đoàn', 'Hướng dẫn đăng ký giải đấu cho đơn vị ngoài liên đoàn'),
  ],
);

late final Map<String, Uint8List> _art;
final _picker = GuidePicker();

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_out.isEmpty) return;
    await loadGuideFonts();
    _art = await _drawArt();
    ImagePickerPlatform.instance = _picker;
  });

  testWidgets('Hướng dẫn đăng ký giải đấu', (tester) async {
    final repo = _DemoRepository();
    final g = Guide(tester, repo, _book, files: repo.files, login: _unitLogin, layout: guideVideoLayout());
    debugDisableShadows = false;
    try {
      await useLiveLook(tester, repo, repo.files);
      await g.open();
      // the unit outside the federation first: the visitor's sign-up starts from a fresh page
      g.part(1);
      g.lesson(
        6,
        'Đăng ký giải đấu cho đơn vị ngoài liên đoàn',
        'Đơn vị **ngoài liên đoàn** tự tạo **tài khoản giải đấu**, **nhập hồ sơ thành viên trước** rồi đăng ký theo bảng, '
            'nộp lệ phí, gửi danh sách đã ký và tải thẻ.',
      );
      await _partAccount(g);
      await _partGuestEntries(g);
      g.part(0);
      g.lesson(
        5,
        'Đăng ký giải đấu cho CLB liên đoàn',
        'Câu lạc bộ của liên đoàn đăng ký **vận động viên** và **cán bộ** từ **hồ sơ có sẵn**, nộp lệ phí bằng mã QR, '
            'gửi danh sách theo mẫu có chữ ký, tải thẻ A6 và xem kết quả.',
      );
      await _partClub(g);
      g.video ? await g.saveVideo(_out) : await g.save(_out);
    } finally {
      debugNetworkImageHttpClientProvider = null;
      debugDisableShadows = true;
      debugPickFile = null;
    }
  }, skip: _out.isEmpty, timeout: const Timeout(Duration(minutes: 12)));
}

// ------------------------------------------------------------------ the tournament account of a unit outside the federation

Future<void> _partAccount(Guide<_DemoRepository> g) async {
  g.state.go(AppPage.tournaments);
  await g.settle();
  final card = find.byWidgetPredicate((w) => w.runtimeType.toString() == 'TournamentCard');
  await g.reveal(card, alignment: 0.1);
  await g.shot(
    'Xem giải đấu trên trang “Giải đấu”',
    'Vào **$guideSite**, mở trang **“Giải đấu”**. Mỗi giải có ngày thi, địa điểm, **hạn chót đăng ký** và điều lệ. '
        'Hết hạn, trang đăng ký tự khóa.',
    boxes: [g.rect(card)],
  );

  final signIn = g.signInButton;
  await g.shot(
    'Đăng nhập hoặc đăng ký',
    g.phone
        ? 'Muốn đăng ký thi đấu thì cần tài khoản. Bấm **biểu tượng đăng nhập** ở góc trên bên phải '
            '(trên máy tính là nút **“Đăng nhập · Đăng ký”** ở cuối thanh bên trái).'
        : 'Muốn đăng ký thi đấu thì cần tài khoản. Bấm nút **“Đăng nhập · Đăng ký”** ở cuối thanh bên trái '
            '(trên điện thoại là **biểu tượng đăng nhập** ở góc trên bên phải).',
    boxes: [g.rect(signIn)],
  );
  await g.tap(signIn);
  await g.tap(find.text('Đăng ký tài khoản').last);
  await g.shot(
    'Chọn loại tài khoản',
    '**Câu lạc bộ của liên đoàn**: không tạo mới, đăng nhập bằng tài khoản Trưởng CLB hoặc HLV đã có. '
        '**Đơn vị ngoài liên đoàn**: chọn **“Tài khoản giải đấu”**.',
    boxes: [
      g.union([find.byKey(const ValueKey('signup-kind:head')), find.byKey(const ValueKey('signup-kind:guest'))]),
    ],
  );

  await g.tap(find.byKey(const ValueKey('signup-kind:guest')));
  await g.pick('Giải đấu tham gia *', _tournament);
  await g.type('Tên đơn vị / câu lạc bộ *', _unit);
  await g.reveal(guideField('Giải đấu tham gia *'), alignment: 0.15);
  await g.shot(
    'Chọn giải và ghi tên đơn vị',
    'Chọn **giải đấu tham gia** (chỉ hiện giải đang mở đăng ký) và ghi **tên đơn vị** đúng như muốn in trên thẻ, kết quả. '
        'Tài khoản này **chỉ dùng cho giải đã chọn** và tự xóa 7 ngày sau khi giải kết thúc.',
    boxes: [g.union([guideField('Giải đấu tham gia *'), guideField('Tên đơn vị / câu lạc bộ *')])],
  );

  await g.type('Họ và tên người phụ trách *', _unitLead);
  await g.type('Số điện thoại *', _unitPhone);
  await g.type('Tên tài khoản * (dùng để đăng nhập)', _unitLogin);
  await g.type('Mật khẩu * (ít nhất 8 ký tự)', FakeRepository.password);
  await g.type('Nhập lại mật khẩu *', FakeRepository.password);
  await g.reveal(guideField('Họ và tên người phụ trách *'), alignment: 0.05);
  await g.shot(
    'Người phụ trách, tên tài khoản, mật khẩu',
    'Ghi **họ tên và số điện thoại người phụ trách** để ban tổ chức liên hệ. Đặt **tên tài khoản** (chữ không dấu, số, dấu chấm) '
        'và **mật khẩu ít nhất 8 ký tự**, ghi lại để đăng nhập lần sau. Bấm **“Tạo tài khoản”**.',
    boxes: [g.union([guideField('Họ và tên người phụ trách *'), guideButton(find.text('Tạo tài khoản'))])],
  );
  await g.tap(guideButton(find.text('Tạo tài khoản')));
  await g.closeDialogs();
  g.state.go(AppPage.tournaments);
  await g.settle();
  final bar = guidePanel('ClubBar');
  await g.reveal(bar, alignment: 0.05);
  await g.shot(
    'Đã vào tài khoản của đơn vị',
    'Tài khoản đơn vị mở trang **“Giải đấu”** và **“Hồ sơ thành viên”**. Khung trên cùng ghi **tên đơn vị**; '
        'mọi hồ sơ, đăng ký, thẻ và danh sách đều là của đơn vị này.',
    boxes: [g.rect(bar)],
  );
}

// ------------------------------------------------------------------ a unit outside the federation

/// The unit's own profiles first ("Hồ sơ thành viên", the short form), then its entries from them,
/// its officials, the fee, the list it signs by hand and the cards.
Future<void> _partGuestEntries(Guide<_DemoRepository> g) async {
  g.state.go(AppPage.athletes);
  await g.settle();
  final note = find.byKey(const ValueKey('guest-profiles-note'));
  final add = guideButton(find.text('Thêm hồ sơ'));
  await g.shot(
    'Nhập hồ sơ thành viên trước',
    'Trước khi đăng ký, mở trang **“Hồ sơ thành viên”** và nhập **hồ sơ** cho từng vận động viên, cán bộ của đơn vị. '
        'Có hồ sơ rồi thì đăng ký, sửa nội dung thi đấu chỉ cần **tích chọn**. Hồ sơ **tự xóa 7 ngày sau khi giải kết thúc**.',
    boxes: [g.rect(note), g.rect(add)],
  );
  await g.tap(add);
  _picker.next = _art['khoa'];
  final portrait = find.widgetWithText(ImagePickField, 'Ảnh chân dung (nên có: dùng cho thẻ thi đấu và giấy chứng nhận)');
  await g.tap(find.descendant(of: portrait, matching: guideButton(find.text('Chọn từ máy'))));
  await g.type('Họ và tên *', 'Đặng Minh Khoa');
  await g.type('Năm sinh *', '2013');
  await g.pick('Giới tính *', 'Nam');
  await g.pick('Cấp đai hiện tại', 'Đai xanh lá');
  await g.reveal(guideField('Họ và tên *'), alignment: 0.15);
  await g.shot(
    'Hồ sơ gọn cho thi đấu',
    'Bắt buộc có **họ tên**, **năm sinh** (hoặc đủ ngày/tháng/năm sinh) và **giới tính**: khung vàng nhắc phần còn thiếu, đủ thì chuyển xanh. '
        'Thêm **cấp đai**, **ảnh chân dung** để in lên thẻ thi đấu, **chức vụ** nếu là cán bộ. Bấm **“Lưu hồ sơ”**.',
    boxes: [g.rect(guidePanel('RequiredBox').last)],
  );
  final save = find.descendant(of: find.byType(AppDialog).last, matching: find.byType(AppButton)).last;
  await g.reveal(save);
  await g.tap(save);
  await g.closeDialogs();
  g.repo.seedUnitProfiles();
  await g.state.refresh();
  await g.settle();
  final list = find.text('Lý Gia Long');
  await g.reveal(list, alignment: 0.5);
  await g.shot(
    'Danh sách hồ sơ của đơn vị',
    'Mọi hồ sơ hiện ở đây; **bấm vào tên** để xem, sửa. Ô **sắp xếp** đổi thứ tự theo cấp đai hoặc năm sinh. '
        'Nhập đủ hồ sơ vận động viên và cán bộ rồi sang trang **“Giải đấu”**.',
    boxes: [g.rect(list, pad: 40)],
  );

  g.state.go(AppPage.tournaments);
  await g.settle();
  await _registerFromProfiles(
    g,
    ticks: [
      ('Đặng Minh Khoa', _kata1315m),
      ('Đặng Minh Khoa', _kumite1315m),
      ('Lý Gia Long', _kata1315m),
      ('Trần Bảo Châu', _kata1315f),
      ('Trần Bảo Châu', _kumite1315f),
    ],
    listed: 'Đặng Minh Khoa',
    team: ['Đặng Minh Khoa', 'Lý Gia Long', 'Tô Hoàng Phúc'],
    official: (_unitLead, 'Trưởng đoàn'),
  );
  await _feeAndQr(g, g.repo.unitId);

  // the list on the organisers' form, printed and signed by hand
  await _regTab(g, 'signed');
  final form = find.byKey(const ValueKey('entry-list'));
  await g.reveal(form, alignment: 0.15);
  await g.shot(
    'Danh sách đăng ký theo mẫu của giải',
    'Bấm thẻ **“Danh sách có chữ ký”**. Khung **“Danh sách đăng ký thi đấu (theo mẫu của giải)”**: web tự điền theo danh sách đã đăng ký. '
        'Bấm **“Tạo danh sách”** để xem trước.',
    boxes: [g.rect(_tabKey('signed')), g.rect(form)],
  );
  final page = await _entryListPage(g, g.repo.unitId);
  await g.tap(find.byKey(const ValueKey('entry-list-open')));
  await g.shot(
    'In, ký tên và đóng dấu (nếu có)',
    'Danh sách chia **nam, nữ** theo nhóm tuổi, đội đồng đội một dòng, **tổng số vận động viên** ở cuối. '
        'Bấm **“Tải PDF”** hoặc **“In”**, rồi **đại diện đơn vị ký tên** dưới danh sách.',
    insets: [(guidePanel('_Frame'), page)],
  );
  await g.closeDialogs();
  debugPickFile = () async => PickedFile(_art['list']!, 'danh-sach-da-ky.jpg', 'image/png');
  final send = guideButton(find.text('Gửi danh sách đã ký'));
  await g.reveal(send, alignment: 0.5);
  await g.tap(send);
  debugPickFile = null;
  final sent = find.textContaining('Danh sách thi đấu –');
  await g.reveal(sent, alignment: 0.6);
  await g.shot(
    'Gửi danh sách đã ký',
    'Chụp hoặc quét bản đã ký, bấm **“Gửi danh sách đã ký”** và chọn ảnh. Bản đã gửi hiện ngay bên dưới; '
        'ban tổ chức xem được, đơn vị gửi lại được nếu cần.',
    boxes: [g.union([send, sent])],
  );
  await _cards(g, g.repo.unitId);
}

// ------------------------------------------------------------------ a federation club

/// A federation club: its entries from its profiles, its officials, the fee, the list on the
/// organisers' form signed with the head's picture, the cards and the results.
Future<void> _partClub(Guide<_DemoRepository> g) async {
  await g.state.signOut();
  await g.signInAs(_headLogin);
  g.state.go(AppPage.tournaments);
  await g.settle();
  final bar = guidePanel('ClubBar');
  await g.reveal(bar, alignment: 0.05);
  await g.shot(
    'Đăng nhập và mở “Giải đấu”',
    'Câu lạc bộ của liên đoàn **không tạo tài khoản mới**: đăng nhập bằng tài khoản **Trưởng CLB** hoặc **HLV** rồi mở trang **“Giải đấu”**. '
        'Khung trên cùng ghi **câu lạc bộ đang làm việc**; Trưởng CLB nhiều câu lạc bộ thì chọn đúng câu lạc bộ ở đây.',
    boxes: [g.rect(bar)],
  );
  await _registerFromProfiles(
    g,
    ticks: [
      ('Nguyễn Gia Huy', _kata1315m),
      ('Phạm Ngọc Anh', _kata1315f),
      ('Phạm Ngọc Anh', _kumite1315f),
      ('Võ Đức Minh', _kumite1315m),
      ('Hoàng Bảo Ngọc', _kata1112f),
    ],
    listed: 'Hoàng Bảo Ngọc',
    team: ['Nguyễn Gia Huy', 'Lê Minh Khang', 'Võ Đức Minh'],
    official: (_coach, 'Huấn luyện viên'),
    reminders: true,
  );
  await _feeAndQr(g, 'c-mau');

  // the list on the organisers' form, signed with the head's picture and sent from the page
  await _regTab(g, 'signed');
  final form = find.byKey(const ValueKey('entry-list'));
  await g.reveal(form, alignment: 0.15);
  final page = await _entryListPage(g, 'c-mau', signed: true);
  await g.tap(find.byKey(const ValueKey('entry-list-open')));
  final toggle = find.byKey(const ValueKey('entry-list-toggle'));
  await g.tap(toggle);
  final sendList = find.byKey(const ValueKey('entry-list-send'));
  await g.shot(
    'Danh sách theo mẫu, chèn chữ ký',
    'Ở thẻ **“Danh sách có chữ ký”** bấm **“Tạo danh sách”**: web điền danh sách theo mẫu của giải, chia nam, nữ theo nhóm tuổi. '
        'Trưởng CLB đã tải **ảnh chữ ký** trong “Hồ sơ của tôi” thì bật **“Chèn chữ ký của tôi”** rồi bấm **“Gửi danh sách có chữ ký”**. '
        'HLV thì tải về, in, nhờ Trưởng CLB ký rồi bấm **“Gửi danh sách đã ký”**.',
    boxes: [g.rect(toggle), g.rect(sendList)],
    insets: [(guidePanel('_Frame'), page)],
  );
  await g.tap(sendList);
  await g.closeDialogs();
  await _cards(g, 'c-mau');

  // the results
  await g.asStaff(() async {
    await g.repo.enterResults();
    await g.repo.publishTournamentResults('t-demo');
  });
  g.state.go(AppPage.tournaments);
  await g.settle();
  final tally = find.byKey(const ValueKey('medal-tally'));
  await g.reveal(tally, alignment: 0.05);
  await g.shot(
    'Tổng sắp huy chương',
    'Sau mỗi nội dung, ban tổ chức nhập kết quả. Trang **“Giải đấu”** hiện **tổng sắp huy chương** theo đơn vị: '
        'xếp theo số huy chương vàng, rồi bạc, rồi đồng.',
    boxes: [g.rect(tally)],
  );
  final results = guideButton(find.text('Kết quả'));
  await g.reveal(results);
  await g.tap(results);
  final byCategory = find.byKey(const ValueKey('results-view:categories'));
  await g.tap(byCategory);
  await g.shot(
    'Kết quả theo nội dung',
    'Trên thẻ giải bấm **“Kết quả”**, rồi **“Theo nội dung”** để xem huy chương vàng, bạc, đồng của từng nội dung, '
        'với tên vận động viên và đơn vị.',
    boxes: [g.rect(byCategory)],
  );
  await g.closeDialogs();
  g.state.go(AppPage.athletes);
  await g.settle();
  final huy = find.text('Nguyễn Gia Huy');
  await g.reveal(huy);
  await g.tap(huy);
  final medal = find.textContaining(_tournament);
  final medalLine = find.textContaining('Kata cá nhân nam 13');
  await g.reveal(medal.last, alignment: 0.3);
  await g.shot(
    'Thành tích trong hồ sơ thành viên',
    'Khi ban tổ chức cập nhật kết quả vào hồ sơ, huy chương hiện trong **hồ sơ thành viên** của võ sinh, với nội dung, ngày thi '
        'và giấy chứng nhận có **mã QR**.',
    boxes: [g.union([medal.last, medalLine.last], pad: 10)],
  );
  await g.closeDialogs();
}

// ------------------------------------------------------------------ steps both share

/// The to-dos, entries ticked on "Đăng ký theo bảng", a team and an official, all from profiles.
Future<void> _registerFromProfiles(
  Guide<_DemoRepository> g, {
  required List<(String name, String category)> ticks,
  required String listed,
  required List<String> team,
  required (String, String) official,
  bool reminders = false,
}) async {
  final todo = find.byKey(const ValueKey('club-reminders'));
  if (todo.evaluate().isNotEmpty) {
    await g.reveal(todo, alignment: 0.05);
    await g.shot(
      'Việc cần làm cho giải này',
      'Khung **“Việc cần làm cho giải này”** nhắc **còn bao nhiêu ngày** tới hạn chót, việc đã xong (màu xanh) và việc còn thiếu: '
          'đăng ký vận động viên, **danh sách có chữ ký**, **lệ phí**. Bấm nút bên cạnh mỗi dòng để làm ngay.',
      boxes: [g.rect(todo)],
    );
  }
  final register = guideButton(find.text('Đăng ký')).first;
  await g.reveal(register, alignment: 0.4);
  await g.tap(register);
  // the form may still be on its officials' side
  await g.tap(find.descendant(of: find.byType(SegmentedButton<bool>), matching: find.text('Vận động viên')));
  final gridButton = find.byKey(const ValueKey('registration-grid'));
  await g.reveal(gridButton, alignment: 0.2);
  await g.shot(
    'Đăng ký theo bảng',
    'Trên thẻ giải bấm **“Đăng ký”**: thẻ **“Đăng ký”** mở với giải đã chọn sẵn. Bấm **“Đăng ký theo bảng”** '
        'để đăng ký nhiều người một lúc từ hồ sơ.',
    boxes: [g.rect(gridButton)],
  );
  await g.tap(gridButton);
  final club = g.state.activeClubId;
  for (final (name, category) in ticks) {
    final id = g.repo.athleteList.firstWhere((a) => a.clubId == club && a.fullName == name).id;
    final box = find.byKey(ValueKey('grid:$id:$category'));
    expect(box, findsOneWidget, reason: '$name: $category');
    await g.tap(box);
  }
  await g.shot(
    'Tích nội dung cho từng người',
    'Mỗi dòng là một **hồ sơ**, chỉ kèm các nội dung **hợp giới tính và lứa tuổi**. Tích các nội dung muốn thi, '
        'rồi bấm **“Đăng ký n lượt”** ở cuối. Hồ sơ chưa đăng ký được (thiếu giới tính, không có nội dung hợp tuổi) nằm cuối bảng, có ghi lý do.',
    boxes: [g.rect(find.byKey(const ValueKey('grid-save')))],
  );
  await g.tap(find.byKey(const ValueKey('grid-save')));
  await g.closeDialogs();
  await _regTab(g, 'list');
  // the list opens on the officials when the form last entered one
  final athletes = find.byKey(const ValueKey('registered-view:athletes'));
  if (athletes.evaluate().isNotEmpty) await g.tap(athletes);
  final person = find.ancestor(of: find.text(listed), matching: guidePanel('_PersonRow'));
  await g.reveal(find.byKey(const ValueKey('registration-tabs')), alignment: 0.02);
  await g.shot(
    'Danh sách đã đăng ký',
    'Bấm thẻ **“Đã đăng ký”**: mỗi người một dòng với các nội dung và **lệ phí**. '
        'Bấm **“Sửa”** hoặc **“Xóa”** dưới từng nội dung để đổi nội dung thi đấu (trước hạn chót).',
    boxes: [g.rect(_tabKey('list')), g.rect(person, pad: 4)],
  );

  // a team, ticked from the profiles (the form may still be on its officials' side)
  await _regTab(g, 'form');
  await g.tap(find.descendant(of: find.byType(SegmentedButton<bool>), matching: find.text('Vận động viên')));
  final teamChip = find.byKey(const ValueKey('reg-category:$_kataTeam'));
  await g.reveal(teamChip, alignment: 0.3);
  await g.tap(teamChip);
  for (final name in team) {
    await g.tap(find.ancestor(of: find.textContaining('$name · '), matching: find.byType(FilterChip)));
  }
  final fromProfiles = find.text('Chọn từ hồ sơ thành viên');
  final chips = find.ancestor(of: find.textContaining('${team.last} · '), matching: find.byType(Wrap)).first;
  await g.reveal(fromProfiles, alignment: 0.2);
  await g.shot(
    'Lập đội từ hồ sơ',
    'Nội dung **đồng đội** lập ở form: chọn nội dung đồng đội, rồi **tích các thành viên** trong **“Chọn từ hồ sơ thành viên”**. '
        'Bấm **“Đăng ký cho đội”**. Lệ phí đồng đội tính một lần cho cả đội.',
    boxes: [g.union([fromProfiles, chips])],
  );
  await g.tap(guideButton(find.text('Đăng ký cho đội')));

  // an official, from a profile
  final (name, role) = official;
  final officialTab = find.text('Cán bộ đơn vị').first;
  await g.reveal(officialTab, alignment: 0.2);
  await g.tap(officialTab);
  await g.pick('Chức danh trong đoàn *', role);
  await g.pick('Chọn hồ sơ có sẵn (không bắt buộc)', '$name · Huấn luyện viên');
  await g.reveal(officialTab, alignment: 0.05);
  await g.shot(
    'Đăng ký cán bộ đơn vị',
    'Bấm **“Cán bộ đơn vị”**, chọn **chức danh** (trưởng đoàn, huấn luyện viên, săn sóc viên), rồi chọn **hồ sơ có sẵn**: '
        'họ tên, năm sinh, giới tính và ảnh tự điền. Bấm **“Đăng ký”**. Mỗi cán bộ cũng có thẻ.',
    boxes: [g.union([officialTab, guideField('Chọn hồ sơ có sẵn (không bắt buộc)')])],
  );
  await g.tap(guideButton(find.text('Đăng ký')).last);
}

/// The fee line on "Đã đăng ký" and its transfer QR code.
Future<void> _feeAndQr(Guide<_DemoRepository> g, String clubId) async {
  await _regTab(g, 'list');
  final qr = find.byKey(const ValueKey('tournament-fee-qr'));
  await g.reveal(qr, alignment: 0.4);
  await g.tap(qr);
  await g.shot(
    'Lệ phí và mã QR chuyển khoản',
    'Ở thẻ **“Đã đăng ký”**, trang tự cộng **lệ phí** theo điều lệ. Bấm **“Mã QR chuyển khoản”**: mã có sẵn **số tiền và nội dung**, '
        'quét bằng ứng dụng ngân hàng hoặc **“Tải ảnh QR”**. Khi thư ký giải **xác nhận** đã nhận, dòng lệ phí chuyển màu xanh.',
    boxes: [g.rect(guidePanel('TransferQrView'))],
  );
  await g.closeDialogs();
}

/// The cards, once the organisers confirmed the fee.
Future<void> _cards(Guide<_DemoRepository> g, String clubId) async {
  await g.asStaff(() => g.repo.confirmFeeOf(clubId));
  await _regTab(g, 'list');
  final cards = guideButton(find.text('Xem / tải tất cả thẻ'));
  await g.reveal(cards, alignment: 0.3);
  await g.tap(cards);
  // the cards are drawn off the frame clock (pictures, QR codes): give them real time
  for (var i = 0; i < 20 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
    await g.tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await g.settle();
  }
  await g.shot(
    'Thẻ vận động viên và cán bộ',
    'Lệ phí được xác nhận thì mã QR trên thẻ **hợp lệ**. Bấm **“Xem / tải tất cả thẻ”**: mỗi người một **thẻ khổ A6** '
        'có ảnh, nội dung thi và mã QR. Tải về, in và ép plastic để mang tới giải.',
  );
  await g.closeDialogs();
}

/// The first page of the unit's entry list, as the preview shows it (the test cannot show a PDF).
Future<Uint8List> _entryListPage(Guide<_DemoRepository> g, String clubId, {bool signed = false}) async {
  final t = g.state.tournaments.single;
  final pdf = await g.tester.runAsync(
    () async => tournamentEntryList(g.state, t, clubId, signature: signed ? _art['signature'] : null).toPdf(await decisionFonts()),
  );
  return g.pdfPage(pdf!);
}

// ------------------------------------------------------------------ demo data

class _DemoRepository extends FakeRepository {
  _DemoRepository() {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day).add(const Duration(days: 90));
    tournamentList
      ..clear()
      ..add(Tournament(
        id: 't-demo',
        name: _tournament,
        startDate: start,
        days: 2,
        location: 'Nhà thi đấu (địa điểm mẫu)',
        decisionNo: '00/QĐ-MẪU',
        registrationDeadline: start.subtract(const Duration(days: 14)),
        categories: const [_kata1112m, _kata1112f, _kata1315m, _kata1315f, _kumite1315m, _kumite1315f, _kataTeam],
        categoryAges: const {
          _kata1112m: AgeGroup('11-12 tuổi', minAge: 11, maxAge: 12),
          _kata1112f: AgeGroup('11-12 tuổi', minAge: 11, maxAge: 12),
          _kata1315m: AgeGroup('13-15 tuổi', minAge: 13, maxAge: 15),
          _kata1315f: AgeGroup('13-15 tuổi', minAge: 13, maxAge: 15),
          _kumite1315m: AgeGroup('13-15 tuổi', minAge: 13, maxAge: 15),
          _kumite1315f: AgeGroup('13-15 tuổi', minAge: 13, maxAge: 15),
          _kataTeam: AgeGroup('11-15 tuổi', minAge: 11, maxAge: 15),
        },
        categoryGenders: const {
          _kata1112m: 'Nam',
          _kata1112f: 'Nữ',
          _kata1315m: 'Nam',
          _kata1315f: 'Nữ',
          _kumite1315m: 'Nam',
          _kumite1315f: 'Nữ',
          _kataTeam: 'Nam',
        },
        categoryKinds: const {_kataTeam: CategoryKind.team4},
        feeIndividual1: 200000,
        feeIndividual2: 100000,
        feeTeam4: 300000,
      ));
    // the organisers' account for the fees, and the head's signature: both made up
    accountList.add(const PaymentAccount(tournamentId: 't-demo', bankBin: '970405', accountNo: '0000654321', accountName: 'TAI KHOAN MAU'));
    signatures['u-${loginToEmail(_headLogin)}'] = _art['signature']!;
    // a federation club with its head and members
    clubList.add(const Club(id: 'c-mau', name: _club));
    users[loginToEmail(_headLogin)] = (null, 'c-mau', _head);
    positions[loginToEmail(_headLogin)] = MemberPosition.clubHead;
    for (final (key, name, year, gender, belt, position) in const [
      ('huy', 'Nguyễn Gia Huy', 2012, 'Nam', 'Đai xanh dương', MemberPosition.student),
      ('anh', 'Phạm Ngọc Anh', 2013, 'Nữ', 'Đai xanh lá', MemberPosition.student),
      ('khang', 'Lê Minh Khang', 2013, 'Nam', 'Đai vàng', MemberPosition.student),
      ('minh', 'Võ Đức Minh', 2014, 'Nam', 'Đai cam', MemberPosition.student),
      ('ngoc', 'Hoàng Bảo Ngọc', 2015, 'Nữ', 'Đai vàng', MemberPosition.student),
      ('head', _head, 1985, 'Nam', 'Huyền đai Nhị đẳng', MemberPosition.clubHead),
      ('coach', _coach, 1992, 'Nam', 'Huyền đai Nhất đẳng', MemberPosition.coach),
    ]) {
      final path = 'c-mau/$key.png';
      files[path] = _art[key]!;
      athleteList.add(Athlete(
        id: 'm-$key',
        clubId: 'c-mau',
        fullName: name,
        birthYear: year,
        gender: gender,
        beltRank: belt,
        position: position,
        portraitPath: path,
      ));
    }
  }

  /// Storage path → picture, served by GuideHttp.
  final files = <String, Uint8List>{};

  /// The unit outside the federation, once it signed up.
  String get unitId => clubList.firstWhere((c) => c.name == _unit).id;

  /// The rest of the unit's profiles, as it would type them in before entering the tournament.
  void seedUnitProfiles() {
    for (final (key, name, year, gender, belt, position) in const [
      ('long', 'Lý Gia Long', 2012, 'Nam', 'Đai vàng', MemberPosition.student),
      ('phuc', 'Tô Hoàng Phúc', 2014, 'Nam', 'Đai cam', MemberPosition.student),
      ('chau', 'Trần Bảo Châu', 2013, 'Nữ', 'Đai xanh lá', MemberPosition.student),
      ('lead', _unitLead, 1990, 'Nữ', 'Huyền đai Nhất đẳng', MemberPosition.coach),
    ]) {
      final path = '$unitId/$key.png';
      files[path] = _art[key]!;
      athleteList.add(Athlete(
        id: 'g-$key',
        clubId: unitId,
        fullName: name,
        birthYear: year,
        gender: gender,
        beltRank: belt,
        position: position,
        portraitPath: path,
      ));
    }
  }

  /// Keeps every field (through JSON, like the server), the portrait included.
  @override
  Future<Athlete> saveAthlete(Athlete athlete) async {
    final saved = Athlete.fromJson({...athlete.toJson(), 'id': athlete.id ?? 'g-new-${athleteList.length}'});
    athleteList
      ..removeWhere((a) => a.id == saved.id)
      ..add(saved);
    return saved;
  }

  /// The organisers confirm the fee of [clubId].
  Future<void> confirmFeeOf(String clubId) async {
    final t = tournamentList.single;
    final fees = TournamentFees.compute(t, registrationList);
    await confirmFee(FeeConfirmation(kind: FeeKind.tournament, eventId: t.id!, clubId: clubId, amount: fees.of(clubId).total));
  }

  /// The organisers enter the medals of three categories.
  Future<void> enterResults() async {
    const t = 't-demo';
    // the club's medallists are its profiles, so their medals reach the profiles
    for (final (category, place, name, club, athlete) in [
      (_kata1315m, 1, 'Đặng Minh Khoa', unitId, null),
      (_kata1315m, 2, 'Nguyễn Gia Huy', 'c-mau', 'm-huy'),
      (_kumite1315m, 1, 'Võ Đức Minh', 'c-mau', 'm-minh'),
      (_kumite1315m, 2, 'Đặng Minh Khoa', unitId, null),
      (_kata1315f, 1, 'Phạm Ngọc Anh', 'c-mau', 'm-anh'),
    ]) {
      await saveTournamentResult(
        TournamentResult(tournamentId: t, category: category, place: place, clubId: club, athleteId: athlete, fullName: name),
      );
    }
  }

  /// Keeps the result's profile, which the plain fake leaves out (the database takes it from the entry).
  @override
  Future<void> saveTournamentResult(TournamentResult r, {String? id}) async {
    await super.saveTournamentResult(r, id: id);
    final s = resultList.removeLast();
    resultList.add(TournamentResult(
      id: s.id,
      tournamentId: s.tournamentId,
      category: s.category,
      place: s.place,
      registrationId: s.registrationId,
      clubId: s.clubId,
      athleteId: r.athleteId,
      fullName: s.fullName,
      clubName: s.clubName,
      enteredAt: s.enteredAt,
    ));
  }

  /// Keeps the portrait and the time of entry, which the plain fake leaves out.
  @override
  Future<void> saveRegistration(Registration r) async {
    await super.saveRegistration(r);
    final s = registrationList.removeLast();
    registrationList.add(Registration(
      id: s.id,
      tournamentId: s.tournamentId,
      clubId: s.clubId,
      athleteId: s.athleteId,
      fullName: s.fullName,
      birthYear: s.birthYear,
      gender: s.gender,
      category: s.category,
      createdAt: DateTime.now(),
      isCoach: s.isCoach,
      teamNo: s.teamNo,
      cardCode: s.cardCode,
      portraitPath: r.portraitPath,
    ));
  }

  @override
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType}) async {
    final path = '$clubId/upload-${files.length}.png';
    files[path] = bytes;
    return path;
  }

  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {
        for (final p in paths)
          if (files.containsKey(p)) p: 'https://demo.invalid/$p',
      };
}

// ------------------------------------------------------------------ drawings

/// Cartoon portraits in a white karate gi.
const _looks = <String, GuideLook>{
  'khoa': (skin: Color(0xFFE6B994), hair: Color(0xFF2A211D), style: 0, bg: Color(0xFFDCE6EE)),
  'lead': (skin: Color(0xFFEFC6A6), hair: Color(0xFF2E221E), style: 1, bg: Color(0xFFE9E2D6)),
  'huy': (skin: Color(0xFFE8BC97), hair: Color(0xFF2D2420), style: 0, bg: Color(0xFFDDE9DF)),
  'anh': (skin: Color(0xFFF2CDB0), hair: Color(0xFF2B1F1B), style: 2, bg: Color(0xFFE4E0F0)),
  'minh': (skin: Color(0xFFDDAA83), hair: Color(0xFF231C19), style: 0, bg: Color(0xFFF0E3D4)),
  'ngoc': (skin: Color(0xFFF1C9AA), hair: Color(0xFF34251F), style: 1, bg: Color(0xFFDCE8EE)),
  'khang': (skin: Color(0xFFE3B48E), hair: Color(0xFF261E1A), style: 0, bg: Color(0xFFE6E9D8)),
  'head': (skin: Color(0xFFDDAF8A), hair: Color(0xFF221B18), style: 0, bg: Color(0xFFE2E6EC)),
  'coach': (skin: Color(0xFFE9BE9A), hair: Color(0xFF2A201C), style: 0, bg: Color(0xFFEDE4D9)),
  'long': (skin: Color(0xFFE6B48C), hair: Color(0xFF241D1A), style: 0, bg: Color(0xFFE0E8EF)),
  'phuc': (skin: Color(0xFFDFAE88), hair: Color(0xFF2B221E), style: 0, bg: Color(0xFFEEE6DA)),
  'chau': (skin: Color(0xFFF0C8A8), hair: Color(0xFF30231E), style: 1, bg: Color(0xFFE6E1EF)),
};

Future<Map<String, Uint8List>> _drawArt() async => {
      for (final MapEntry(:key, :value) in _looks.entries) key: await drawPortrait(value),
      'list': await guidePng(const Size(594, 420), _signedList),
      'signature': await guidePng(const Size(900, 320), _signatureInk),
    };

/// A made-up scribble in blue ink on a transparent background, standing for a kept signature.
void _signatureInk(Canvas c, Size s) {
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
    ..cubicTo(610, 110, 640, 210, 700, 150);
  c.drawPath(path, ink);
  c.drawPath(Path()..moveTo(120, 250)..quadraticBezierTo(450, 290, 760, 230), ink..strokeWidth = 6);
}

/// A made-up signed list on A4 landscape: a title, a table of grey lines, stamped "BẢN MẪU".
void _signedList(Canvas c, Size s) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFFFFFFF));
  final t = guideLine('DANH SÁCH THI ĐẤU', guideStyle(w * 0.04, weight: FontWeight.w700, color: const Color(0xFF3D464D)));
  t.paint(c, Offset((w - t.width) / 2, h * 0.08));
  final grid = Paint()
    ..color = const Color(0xFFB9C0C6)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final table = Rect.fromLTWH(w * 0.06, h * 0.22, w * 0.88, h * 0.5);
  c.drawRect(table, grid);
  for (var i = 1; i < 7; i++) {
    c.drawLine(Offset(table.left, table.top + table.height * i / 7), Offset(table.right, table.top + table.height * i / 7), grid);
  }
  for (final x in [0.08, 0.42, 0.55, 0.72]) {
    c.drawLine(Offset(table.left + table.width * x, table.top), Offset(table.left + table.width * x, table.bottom), grid);
  }
  for (var i = 1; i < 7; i++) {
    greyLine(c, table.left + table.width * 0.1, table.top + table.height * (i + 0.35) / 7, table.width * 0.26);
  }
  greyLine(c, w * 0.66, h * 0.8, w * 0.24);
  stampSample(c, s);
}

/// The registration panel's tab [tab] on "Giải đấu": form, list, signed or loans.
Finder _tabKey(String tab) => find.byKey(ValueKey('reg-tab:$tab'));

/// Opens the registration panel's tab [tab].
Future<void> _regTab(Guide<_DemoRepository> g, String tab) => g.tap(_tabKey(tab));
