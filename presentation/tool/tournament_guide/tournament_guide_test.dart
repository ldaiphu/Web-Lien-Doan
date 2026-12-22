// Renders the picture guide for tournaments: the tournament account of a unit outside the
// federation, entering athletes and teams, officials, the signed list, fees and cards, then what a
// federation club does differently (its profiles, "Đăng ký theo bảng") and the results. The pages
// are drawn by tool/guide_kit/guide_kit.dart.
//
//   cd presentation
//   flutter test tool/tournament_guide/tournament_guide_test.dart --dart-define=TOURNAMENT_GUIDE_OUT=<absolute folder>
//
// With --dart-define=GUIDE_VIDEO=phone (or desktop) it writes three of the guide videos instead: a
// federation club entering athletes from its profiles ("Đăng ký theo bảng") and its officials, the
// results, and the account of a unit outside the federation (see tool/guide_video/make_videos.ps1).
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
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/common.dart';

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
  fileName: 'Huong dan dang ky giai dau',
  pdfTitle: 'Hướng dẫn đăng ký giải đấu trên website',
  coverNote: 'Ảnh chụp từ website với dữ liệu mẫu: tên giải, đơn vị, người và số điện thoại đều là ví dụ.',
  parts: [
    ('TÀI KHOẢN GIẢI ĐẤU', 'Đơn vị **ngoài liên đoàn** tự tạo tài khoản giải đấu. Câu lạc bộ của liên đoàn dùng tài khoản đã có.'),
    ('ĐĂNG KÝ VẬN ĐỘNG VIÊN', 'Nhập vận động viên, ảnh chân dung, chọn nhiều nội dung một lần; lập đội cho nội dung đồng đội.'),
    ('CÁN BỘ, LỆ PHÍ VÀ THẺ', 'Đăng ký trưởng đoàn, HLV; gửi danh sách có chữ ký; lệ phí được xác nhận thì thẻ có mã QR hợp lệ.'),
    ('CLB LIÊN ĐOÀN VÀ KẾT QUẢ', 'Câu lạc bộ của liên đoàn đăng ký từ hồ sơ thành viên, theo bảng; xem kết quả và tổng sắp huy chương.'),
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
      await _partAccount(g);
      if (g.video) {
        await _videoClubEntries(g);
        await _videoResults(g);
      } else {
        await _partAthletes(g);
        await _partOfficials(g);
        await _partClubAndResults(g);
      }
      g.video ? await g.saveVideo(_out) : await g.save(_out);
    } finally {
      debugNetworkImageHttpClientProvider = null;
      debugDisableShadows = true;
      debugPickFile = null;
    }
  }, skip: _out.isEmpty, timeout: const Timeout(Duration(minutes: 12)));
}

// ------------------------------------------------------------------ part 1: the account

Future<void> _partAccount(Guide<_DemoRepository> g) async {
  g.part(0);
  g.lesson(
    7,
    'Tài khoản giải đấu cho đơn vị ngoài liên đoàn',
    'Đơn vị **ngoài liên đoàn** tự tạo **tài khoản giải đấu** để đăng ký một giải. '
        'Câu lạc bộ của liên đoàn không cần: dùng tài khoản Trưởng CLB hoặc HLV đã có.',
  );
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
    'Tài khoản đơn vị chỉ mở trang **“Giải đấu”**. Khung trên cùng ghi **tên đơn vị**; '
        'mọi đăng ký, thẻ và danh sách ở dưới đều là của đơn vị này.',
    boxes: [g.rect(bar)],
  );
}

// ------------------------------------------------------------------ part 2: athletes and teams

Future<void> _partAthletes(Guide<_DemoRepository> g) async {
  g.part(1);
  final unitName = find.byKey(const ValueKey('unit-name'));
  await g.reveal(guideField('Giải đấu *'), alignment: 0.05);
  await g.shot(
    'Mở form đăng ký',
    'Trên thẻ giải bấm **“Đăng ký”**: form đăng ký mở với **giải đã chọn sẵn**. Dòng **“Tên đơn vị tham gia giải”** '
        'là tên in trên thẻ và kết quả; bấm **“Đổi tên đơn vị”** nếu cần sửa.',
    boxes: [g.union([guideField('Giải đấu *'), unitName])],
  );

  await g.type('Họ và tên *', 'Đặng Minh Khoa');
  await g.type('Năm sinh *', '2013');
  await g.pick('Giới tính *', 'Nam');
  await g.reveal(guideField('Họ và tên *'), alignment: 0.1);
  await g.shot(
    'Họ tên, năm sinh, giới tính',
    'Nhập **họ và tên**, **năm sinh** và **giới tính** của vận động viên. Đơn vị ngoài liên đoàn nhập tay; '
        'câu lạc bộ của liên đoàn chọn từ **hồ sơ có sẵn** (Phần 4).',
    boxes: [g.union([guideField('Họ và tên *'), guideField('Giới tính *')])],
  );

  final portrait = find.widgetWithText(ImagePickField, 'Ảnh chân dung khổ 3×4');
  _picker.next = _art['khoa'];
  await g.tap(find.descendant(of: portrait, matching: guideButton(find.text('Chọn từ máy'))));
  await g.reveal(portrait);
  await g.shot(
    'Ảnh chân dung 3×4',
    'Bấm **“Chụp ảnh”** hoặc **“Chọn từ máy”** để thêm **ảnh chân dung** rõ mặt. Ảnh in lên **thẻ vận động viên**.',
    boxes: [g.rect(portrait)],
  );

  final chips = find.byKey(const ValueKey('reg-categories'));
  await g.tap(find.byKey(const ValueKey('reg-category:$_kata1315m')));
  await g.tap(find.byKey(const ValueKey('reg-category:$_kumite1315m')));
  await g.reveal(chips, alignment: 0.15);
  await g.shot(
    'Chọn nội dung thi đấu',
    'Cuối form là các **nội dung thi đấu**: trang chỉ hiện nội dung **hợp giới tính và lứa tuổi** (được vượt lên 1 nhóm tuổi nếu điều lệ cho). '
        'Bấm chọn **nhiều nội dung cá nhân** một lần, rồi bấm **“Đăng ký”**.',
    boxes: [g.rect(chips)],
  );
  await g.tap(guideButton(find.text('Đăng ký')).last);
  await _regTab(g, 'list');
  final person = find.ancestor(of: find.text('Đặng Minh Khoa'), matching: guidePanel('_PersonRow'));
  await g.reveal(find.byKey(const ValueKey('registration-tabs')), alignment: 0.02);
  await g.shot(
    'Danh sách đã đăng ký',
    'Bấm thẻ **“Đã đăng ký”**: người vừa đăng ký hiện ở đây với các nội dung và **lệ phí**. '
        'Mỗi nội dung là một lượt đăng ký; bấm **“Sửa”** hoặc **“Xóa”** dưới từng nội dung (trước hạn chót).',
    boxes: [g.rect(_tabKey('list')), g.rect(person, pad: 4)],
  );

  // A team: the members are typed in, since a unit outside the federation has no profiles.
  await _regTab(g, 'form');
  await g.tap(find.byKey(const ValueKey('reg-category:$_kataTeam')));
  final addPerson = guideButton(find.text('Thêm người'));
  for (final (i, (name, year)) in const [('Đặng Minh Khoa', '2013'), ('Lý Gia Long', '2012'), ('Tô Hoàng Phúc', '2014')].indexed) {
    await g.tap(addPerson);
    final row = guidePanel('_NewMemberRow').at(i);
    final inputs = find.descendant(of: row, matching: find.byType(EditableText));
    await g.enter(inputs.at(0), name);
    await g.enter(inputs.at(1), year);
    await g.pickIn(row, 'Nam');
  }
  final newPeople = find.text('Thêm người mới (chưa có hồ sơ)');
  await g.reveal(newPeople, alignment: 0.05);
  await g.shot(
    'Lập đội cho nội dung đồng đội',
    'Chọn một **nội dung đồng đội**: form chuyển sang **lập đội**. Bấm **“Thêm người”** và nhập họ tên, năm sinh, giới tính '
        'từng thành viên (câu lạc bộ của liên đoàn tích chọn từ hồ sơ). Rồi bấm **“Đăng ký cho đội”**.',
    boxes: [g.union([newPeople, guidePanel('_NewMemberRow').at(1)])],
  );
  await g.tap(guideButton(find.text('Đăng ký cho đội')));
  await _regTab(g, 'list');
  final long = find.ancestor(of: find.text('Lý Gia Long'), matching: guidePanel('_PersonRow'));
  await g.reveal(long, alignment: 0.3);
  await g.shot(
    'Đội đã đăng ký',
    'Mỗi thành viên của đội là một dòng trong danh sách, ghi **nội dung đồng đội** và số đội. '
        'Lệ phí đồng đội tính một lần cho cả đội.',
    boxes: [g.rect(long, pad: 4)],
  );
}

// ------------------------------------------------------------------ part 3: officials, list, fee, cards

Future<void> _partOfficials(Guide<_DemoRepository> g) async {
  g.part(2);
  await _regTab(g, 'form');
  final official = find.text('Cán bộ đơn vị').first;
  await g.reveal(official, alignment: 0.2);
  await g.tap(official);
  await g.pick('Chức danh trong đoàn *', 'Trưởng đoàn');
  await g.type('Họ và tên *', _unitLead);
  await g.type('Năm sinh *', '1990');
  await g.pick('Giới tính *', 'Nữ');
  final portrait = find.widgetWithText(ImagePickField, 'Ảnh chân dung khổ 3×4');
  _picker.next = _art['lead'];
  await g.tap(find.descendant(of: portrait, matching: guideButton(find.text('Chọn từ máy'))));
  await g.reveal(guideField('Chức danh trong đoàn *'), alignment: 0.1);
  await g.shot(
    'Đăng ký cán bộ đơn vị',
    'Bấm **“Cán bộ đơn vị”**, chọn **chức danh** (trưởng đoàn, huấn luyện viên, săn sóc viên), nhập họ tên, năm sinh, '
        'giới tính và ảnh chân dung, rồi bấm **“Đăng ký”**. Cán bộ cũng có thẻ.',
    boxes: [g.union([find.text('Cán bộ đơn vị').first, guideField('Giới tính *')])],
  );
  await g.tap(guideButton(find.text('Đăng ký')).last);

  await _regTab(g, 'list');
  final fee = find.textContaining('Lệ phí thi đấu của đơn vị');
  await g.reveal(fee, alignment: 0.3);
  await g.shot(
    'Lệ phí của đơn vị',
    'Ở thẻ **“Đã đăng ký”**, trang tự cộng **lệ phí** theo điều lệ: nội dung thứ nhất, nội dung thứ hai trở đi, mỗi đội. '
        'Nộp lệ phí theo hướng dẫn của ban tổ chức; khi **thư ký giải xác nhận**, dòng này chuyển màu xanh.',
    boxes: [g.rect(fee, pad: 14)],
  );

  await _regTab(g, 'signed');
  final signed = find.text('Danh sách có chữ ký HLV');
  await g.reveal(signed, alignment: 0.2);
  await g.shot(
    'Xuất danh sách và ký',
    'Bấm thẻ **“Danh sách có chữ ký”**: **1.** xuất danh sách vận động viên, cán bộ (Excel, Word, PDF) · **2.** in ra, HLV hoặc '
        'người phụ trách **ký tên** · **3.** chụp hoặc quét bản đã ký.',
    boxes: [g.rect(_tabKey('signed')), g.union([signed, find.text('Cán bộ đơn vị').last])],
  );
  debugPickFile = () async => PickedFile(_art['list']!, 'danh-sach-da-ky.jpg', 'image/png');
  final send = guideButton(find.text('Gửi danh sách đã ký'));
  await g.tap(send);
  debugPickFile = null;
  final sent = find.textContaining('Danh sách thi đấu –');
  await g.reveal(sent, alignment: 0.6);
  await g.shot(
    'Gửi danh sách đã ký',
    'Bấm **“Gửi danh sách đã ký”** và chọn ảnh hoặc file vừa chụp, quét. Bản đã gửi hiện ngay bên dưới; '
        'ban tổ chức xem được, đơn vị gửi lại được nếu cần.',
    boxes: [g.union([send, sent])],
  );

  await g.asStaff(g.repo.confirmUnitFee);
  await _regTab(g, 'list');
  await g.reveal(fee, alignment: 0.3);
  await g.shot(
    'Lệ phí đã được xác nhận',
    'Sau khi ban tổ chức nhận đủ lệ phí, **thư ký giải xác nhận** trên trang: dòng lệ phí chuyển **màu xanh** '
        'và mã QR trên thẻ của đơn vị trở nên **hợp lệ**.',
    boxes: [g.rect(fee, pad: 14)],
  );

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
    'Bấm **“Xem / tải tất cả thẻ”**: mỗi người một **thẻ khổ A6** có ảnh, nội dung thi và **mã QR**. '
        'Tải về, in và ép plastic để mang tới giải; quét mã QR để kiểm tra thẻ.',
  );
  await g.closeDialogs();
}

// ------------------------------------------------------------------ part 4: a federation club, results

Future<void> _partClubAndResults(Guide<_DemoRepository> g) async {
  g.part(3);
  await g.state.signOut();
  await g.signInAs(_headLogin);
  g.state.go(AppPage.tournaments);
  await g.settle();
  await g.tap(guideButton(find.text('Đăng ký')).first);
  final picker = guideField('Chọn hồ sơ có sẵn (không bắt buộc)');
  await g.reveal(picker, alignment: 0.2);
  await g.shot(
    'Câu lạc bộ của liên đoàn: chọn từ hồ sơ',
    'Trưởng CLB, HLV đăng nhập bằng **tài khoản của mình** và chọn đúng câu lạc bộ ở thanh trên. '
        'Ở ô **“Chọn hồ sơ có sẵn”**, chọn võ sinh: họ tên, năm sinh, giới tính và ảnh tự điền.',
    boxes: [g.rect(picker)],
  );

  final gridButton = find.byKey(const ValueKey('registration-grid'));
  await g.reveal(gridButton, alignment: 0.2);
  await g.shot(
    'Đăng ký theo bảng',
    'Muốn đăng ký nhiều võ sinh một lúc, bấm **“Đăng ký theo bảng”**.',
    boxes: [g.rect(gridButton)],
  );
  await g.tap(gridButton);
  for (final key in ['grid:m-huy:$_kata1315m', 'grid:m-anh:$_kata1315f', 'grid:m-anh:$_kumite1315f', 'grid:m-minh:$_kumite1315m']) {
    final box = find.byKey(ValueKey(key));
    if (box.evaluate().isNotEmpty) await g.tap(box);
  }
  await g.shot(
    'Tích nội dung cho từng người',
    'Mỗi dòng là một hồ sơ của câu lạc bộ, chỉ kèm các nội dung **hợp giới tính và lứa tuổi**. Tích các nội dung muốn thi, '
        'rồi bấm **“Đăng ký n lượt”** ở cuối. Nội dung đồng đội vẫn lập đội ở form.',
    boxes: [g.rect(find.byKey(const ValueKey('grid-save')))],
  );
  await g.tap(find.byKey(const ValueKey('grid-save')));
  await g.closeDialogs();

  await g.asStaff(() => g.repo.enterResults());
  final tally = find.byKey(const ValueKey('medal-tally'));
  await g.reveal(tally, alignment: 0.05);
  await g.shot(
    'Tổng sắp huy chương',
    'Sau mỗi nội dung, ban tổ chức nhập kết quả. Trang **“Giải đấu”** hiện **tổng sắp huy chương** theo đơn vị: '
        'xếp theo số huy chương vàng, rồi bạc, rồi đồng. Ai cũng xem được, không cần đăng nhập.',
    boxes: [g.rect(tally)],
  );
  final results = guideButton(find.text('Kết quả'));
  await g.reveal(results);
  await g.tap(results);
  final byCategory = find.byKey(const ValueKey('results-view:categories'));
  if (byCategory.evaluate().isNotEmpty) await g.tap(byCategory);
  await g.shot(
    'Kết quả theo nội dung',
    'Trên thẻ giải bấm **“Kết quả”**, rồi **“Theo nội dung”** để xem huy chương vàng, bạc, đồng của từng nội dung. '
        'Thành tích của võ sinh câu lạc bộ liên đoàn được ghi vào **hồ sơ thành viên**, kèm giấy chứng nhận có mã QR.',
  );
  await g.closeDialogs();
}

// ------------------------------------------------------------------ videos: a federation club

/// The video on a federation club's entries: athletes from its profiles ("Đăng ký theo bảng"), a
/// team from profiles, its officials, the fee, the signed list and the cards.
Future<void> _videoClubEntries(Guide<_DemoRepository> g) async {
  g.lesson(
    5,
    'Đăng ký vận động viên theo bảng và cán bộ CLB',
    'Câu lạc bộ của liên đoàn đăng ký **vận động viên** từ **hồ sơ có sẵn** bằng **“Đăng ký theo bảng”**, lập đội từ hồ sơ, '
        'đăng ký **cán bộ CLB**, rồi gửi danh sách có chữ ký và tải **thẻ A6**.',
  );
  await g.state.signOut();
  await g.signInAs(_headLogin);
  g.state.go(AppPage.tournaments);
  await g.settle();
  final bar = guidePanel('ClubBar');
  final register = guideButton(find.text('Đăng ký')).first;
  await g.reveal(register, alignment: 0.4);
  await g.shot(
    'Mở trang “Giải đấu”',
    'Đăng nhập bằng tài khoản **Trưởng CLB** hoặc **HLV** rồi mở trang **“Giải đấu”**. Khung trên cùng ghi **câu lạc bộ đang làm việc**. '
        'Trên thẻ giải, bấm **“Đăng ký”**.',
    boxes: [g.rect(bar), g.rect(register)],
  );
  await g.tap(register);

  final gridButton = find.byKey(const ValueKey('registration-grid'));
  await g.reveal(gridButton, alignment: 0.2);
  await g.shot(
    'Đăng ký theo bảng',
    'Form đăng ký mở, giải đã được chọn sẵn. Muốn đăng ký nhiều võ sinh một lúc, bấm **“Đăng ký theo bảng”**.',
    boxes: [g.rect(gridButton)],
  );
  await g.tap(gridButton);
  for (final key in ['grid:m-huy:$_kata1315m', 'grid:m-anh:$_kata1315f', 'grid:m-anh:$_kumite1315f', 'grid:m-minh:$_kumite1315m', 'grid:m-ngoc:$_kata1112f']) {
    final box = find.byKey(ValueKey(key));
    if (box.evaluate().isNotEmpty) await g.tap(box);
  }
  await g.shot(
    'Tích nội dung cho từng võ sinh',
    'Mỗi dòng là một **hồ sơ** của câu lạc bộ, chỉ kèm các nội dung **hợp giới tính và lứa tuổi**. Tích các nội dung muốn thi, '
        'rồi bấm **“Đăng ký n lượt”** ở cuối. Hồ sơ chưa đăng ký được (thiếu giới tính, không có nội dung hợp tuổi) nằm cuối bảng, có ghi lý do.',
    boxes: [g.rect(find.byKey(const ValueKey('grid-save')))],
  );
  await g.tap(find.byKey(const ValueKey('grid-save')));
  await g.closeDialogs();
  await _regTab(g, 'list');
  final huy = find.ancestor(of: find.text('Nguyễn Gia Huy'), matching: guidePanel('_PersonRow'));
  await g.reveal(find.byKey(const ValueKey('registration-tabs')), alignment: 0.02);
  await g.shot(
    'Danh sách đã đăng ký',
    'Bấm thẻ **“Đã đăng ký”**: các lượt vừa đăng ký hiện ở đây, mỗi người một dòng với nội dung và **lệ phí**. '
        'Bấm **“Sửa”** hoặc **“Xóa”** dưới từng nội dung (trước hạn chót).',
    boxes: [g.rect(_tabKey('list')), g.rect(huy, pad: 4)],
  );

  // a team, ticked from the profiles
  await _regTab(g, 'form');
  final teamChip = find.byKey(const ValueKey('reg-category:$_kataTeam'));
  await g.reveal(teamChip, alignment: 0.3);
  await g.tap(teamChip);
  for (final name in ['Nguyễn Gia Huy', 'Lê Minh Khang', 'Võ Đức Minh']) {
    await g.tap(find.ancestor(of: find.textContaining('$name · '), matching: find.byType(FilterChip)));
  }
  final fromProfiles = find.text('Chọn từ hồ sơ thành viên');
  final chips = find.ancestor(of: find.textContaining('Võ Đức Minh · '), matching: find.byType(Wrap)).first;
  await g.reveal(fromProfiles, alignment: 0.2);
  await g.shot(
    'Lập đội từ hồ sơ',
    'Nội dung **đồng đội** lập đội ở form: chọn nội dung đồng đội, rồi **tích các võ sinh** trong **“Chọn từ hồ sơ thành viên”**. '
        'Bấm **“Đăng ký cho đội”**. Lệ phí đồng đội tính một lần cho cả đội.',
    boxes: [g.union([fromProfiles, chips])],
  );
  await g.tap(guideButton(find.text('Đăng ký cho đội')));

  // an official, from the coach's profile
  final official = find.text('Cán bộ đơn vị').first;
  await g.reveal(official, alignment: 0.2);
  await g.tap(official);
  await g.pick('Chức danh trong đoàn *', 'Huấn luyện viên');
  await g.pick('Chọn hồ sơ có sẵn (không bắt buộc)', '$_coach · Huấn luyện viên');
  await g.reveal(official, alignment: 0.05);
  await g.shot(
    'Đăng ký cán bộ CLB',
    'Bấm **“Cán bộ đơn vị”**, chọn **chức danh** (trưởng đoàn, huấn luyện viên, săn sóc viên), rồi chọn **hồ sơ có sẵn** của cán bộ: '
        'họ tên, năm sinh, giới tính và ảnh tự điền. Bấm **“Đăng ký”**. Mỗi cán bộ cũng có thẻ.',
    boxes: [g.union([official, guideField('Chọn hồ sơ có sẵn (không bắt buộc)')])],
  );
  await g.tap(guideButton(find.text('Đăng ký')).last);

  await _regTab(g, 'list');
  final fee = find.textContaining('Lệ phí thi đấu của đơn vị');
  await g.reveal(fee, alignment: 0.3);
  await g.shot(
    'Lệ phí của câu lạc bộ',
    'Ở thẻ **“Đã đăng ký”**, trang tự cộng **lệ phí** theo điều lệ: nội dung thứ nhất, nội dung thứ hai trở đi, mỗi đội. '
        'Nộp lệ phí theo hướng dẫn của ban tổ chức; khi **thư ký giải xác nhận**, dòng này chuyển màu xanh.',
    boxes: [g.rect(fee, pad: 14)],
  );

  await _regTab(g, 'signed');
  final signed = find.text('Danh sách có chữ ký HLV');
  debugPickFile = () async => PickedFile(_art['list']!, 'danh-sach-da-ky.jpg', 'image/png');
  final send = guideButton(find.text('Gửi danh sách đã ký'));
  await g.tap(send);
  debugPickFile = null;
  await g.reveal(signed, alignment: 0.2);
  await g.shot(
    'Danh sách có chữ ký HLV',
    'Bấm thẻ **“Danh sách có chữ ký”**: xuất danh sách vận động viên, cán bộ (Excel, Word, PDF), in ra để **HLV ký tên**, '
        'rồi bấm **“Gửi danh sách đã ký”** và chọn ảnh chụp hoặc bản quét. Bản đã gửi hiện ngay bên dưới.',
    boxes: [g.rect(_tabKey('signed')), g.union([signed, send])],
  );

  await g.asStaff(() => g.repo.confirmFeeOf('c-mau'));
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
    'Khi lệ phí được xác nhận, mã QR trên thẻ **hợp lệ**. Bấm **“Xem / tải tất cả thẻ”**: mỗi người một **thẻ khổ A6** '
        'có ảnh, nội dung thi và mã QR. Tải về, in và ép plastic để mang tới giải.',
  );
  await g.closeDialogs();
}

/// The video on the results: the medal standings, the results of each category, and the medal in
/// the athlete's profile.
Future<void> _videoResults(Guide<_DemoRepository> g) async {
  g.lesson(
    6,
    'Xem kết quả',
    'Sau mỗi nội dung, ban tổ chức nhập kết quả. Xem **tổng sắp huy chương**, **kết quả từng nội dung**, '
        'và thành tích của võ sinh trong **hồ sơ thành viên**.',
  );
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
    'Trang **“Giải đấu”** hiện **tổng sắp huy chương** theo đơn vị: xếp theo số huy chương vàng, rồi bạc, rồi đồng. '
        'Ai cũng xem được, không cần đăng nhập.',
    boxes: [g.rect(tally)],
  );
  final results = guideButton(find.text('Kết quả'));
  await g.reveal(results);
  await g.shot(
    'Nút “Kết quả” trên thẻ giải',
    'Trên thẻ giải, bấm **“Kết quả”** để mở bảng kết quả của giải.',
    boxes: [g.rect(results)],
  );
  await g.tap(results);
  final byCategory = find.byKey(const ValueKey('results-view:categories'));
  await g.tap(byCategory);
  await g.shot(
    'Kết quả theo nội dung',
    'Bấm **“Theo nội dung”** để xem huy chương vàng, bạc, đồng của từng nội dung, với tên vận động viên và đơn vị.',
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
    'Khi ban tổ chức cập nhật kết quả vào hồ sơ, huy chương hiện trong **hồ sơ thành viên** của võ sinh, '
        'với nội dung, ngày thi và dấu tích xanh **“đã xác nhận”**. Bấm vào tên võ sinh ở trang “Hồ sơ thành viên” để xem.',
    boxes: [g.union([medal.last, medalLine.last], pad: 10)],
  );
  await g.closeDialogs();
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

  String get _unitId => clubList.firstWhere((c) => c.name == _unit).id;

  /// The organisers confirm the unit's fee.
  Future<void> confirmUnitFee() => confirmFeeOf(_unitId);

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
      (_kata1315m, 1, 'Đặng Minh Khoa', _unitId, null),
      (_kata1315m, 2, 'Nguyễn Gia Huy', 'c-mau', 'm-huy'),
      (_kumite1315m, 1, 'Võ Đức Minh', 'c-mau', 'm-minh'),
      (_kumite1315m, 2, 'Đặng Minh Khoa', _unitId, null),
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
};

Future<Map<String, Uint8List>> _drawArt() async => {
      for (final MapEntry(:key, :value) in _looks.entries) key: await drawPortrait(value),
      'list': await guidePng(const Size(594, 420), _signedList),
    };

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
