// Renders the guide for a club's own pages: its contact card on "Liên hệ" (logo, background,
// commune, the person and phone suggested from the verified Trưởng CLB, schedule), the request to
// hold a tournament with the federation's decision, and the HLV filling their profile at the first
// sign-in. The pages are drawn by tool/guide_kit/guide_kit.dart.
//
//   cd presentation
//   flutter test tool/club_contact_guide/club_contact_guide_test.dart --dart-define=CONTACT_GUIDE_OUT=<absolute folder>
//
// Without CONTACT_GUIDE_OUT the test is skipped. All data is made up: the club, the people, the
// phones and the tournament.

import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/screen/tournaments/tournament_requests.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/preview_dialog.dart';

import '../../test/fake_repository.dart';
import '../guide_kit/guide_kit.dart';

const _out = String.fromEnvironment('CONTACT_GUIDE_OUT');

const _club = 'CLB Karate Mẫu';
const _login = 'tran.van.mau';
const _coach = 'hlv.mau';

const _book = GuideBook(
  heading: 'HƯỚNG DẪN DÀNH CHO CÂU LẠC BỘ',
  coverTitle: 'HƯỚNG DẪN SỬ DỤNG WEBSITE',
  coverAudience: 'LIÊN HỆ VÀ XIN TỔ CHỨC GIẢI',
  fileName: 'Huong dan lien he va xin to chuc giai',
  pdfTitle: 'Hướng dẫn câu lạc bộ: thông tin liên hệ, xin tổ chức giải, hồ sơ HLV',
  coverNote: 'Ảnh chụp từ website với dữ liệu mẫu: tên người, câu lạc bộ, số điện thoại và giải đấu đều là ví dụ.',
  parts: [
    ('LIÊN HỆ, XIN TỔ CHỨC GIẢI, HỒ SƠ HLV',
        'Cập nhật thông tin liên hệ của câu lạc bộ, gửi tờ trình xin tổ chức giải và xem quyết định, HLV và trợ giảng điền hồ sơ lần đầu.'),
  ],
  partFiles: [
    ('Huong dan CLB - lien he, xin to chuc giai, ho so HLV', 'Hướng dẫn câu lạc bộ: liên hệ, xin tổ chức giải, hồ sơ HLV'),
  ],
);

FakeRepository _demo() {
  final repo = FakeRepository()..requireProfiles = true;
  for (final (i, c) in repo.clubList.indexed.toList()) {
    if (c.id == 'c1') repo.clubList[i] = Club(id: 'c1', name: _club);
  }
  repo.contactList.removeWhere((c) => c.id == 'c1');
  repo.contactList.add(ClubContact(id: 'c1', name: _club, address: 'Nhà tập mẫu, số 1 đường Mẫu'));
  repo.addClubHead(_login, 'c1', 'Trần Văn Mẫu');
  final head = loginToEmail(_login);
  repo.profiles['u-$head'] = AccountProfile(
    userId: 'u-$head',
    fullName: 'Trần Văn Mẫu',
    birthYear: 1985,
    phone: '0123 456 789',
    files: {for (final f in ProfileFile.values) f: 'profiles/u-$head/${f.name}.jpg'},
    status: ProfileStatus.approved,
  );
  repo.users[loginToEmail(_coach)] = (null, 'c1', 'Lê Minh Mẫu');
  return repo;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_out.isEmpty) return;
    await loadGuideFonts();
  });

  testWidgets('Hướng dẫn liên hệ và xin tổ chức giải', (tester) async {
    final repo = _demo();
    final files = <String, Uint8List>{};
    final g = Guide(tester, repo, _book, files: files, login: _login);
    debugDisableShadows = false;
    try {
      await useLiveLook(tester, repo, files);
      await g.open();
      await g.signInAs(_login);
      g.part(0);
      await _contact(g);
      await _request(g);
      await _coachProfile(g);
      await g.save(_out);
    } finally {
      debugNetworkImageHttpClientProvider = null;
      debugDisableShadows = true;
    }
  }, skip: _out.isEmpty, timeout: const Timeout(Duration(minutes: 10)));
}

Future<void> _contact(Guide<FakeRepository> g) async {
  g.state.go(AppPage.contact);
  await g.settle();
  final edit = find.byTooltip('Cập nhật thông tin liên hệ').first;
  await g.reveal(edit, alignment: 0.3);
  await g.shot(
    'Thẻ liên hệ của câu lạc bộ',
    'Trang **“Liên hệ”** có một thẻ cho mỗi câu lạc bộ. Trưởng CLB, HLV và trợ giảng thấy **nút bút chì** trên thẻ của '
        'câu lạc bộ mình: bấm để cập nhật thông tin. Người phụ trách và số điện thoại chưa nhập thì thẻ tự hiện '
        '**tên và số của Trưởng CLB** đã được liên đoàn xác thực.',
    boxes: [g.rect(edit, pad: 8)],
  );
  await g.tap(edit);
  final logo = guideButton(find.text('Tải logo lên'));
  await g.shot(
    'Logo và ảnh nền của thẻ',
    '**“Tải logo lên”**: trang tự cắt logo thành hình tròn. **“Tải ảnh nền lên”**: ảnh hiện phía sau thẻ, chữ chuyển màu trắng '
        'cho dễ đọc. Đổi hoặc xóa lúc nào cũng được.',
    boxes: [g.rect(logo), g.rect(guideButton(find.text('Tải ảnh nền lên')))],
  );
  final commune = find.byKey(const ValueKey('contact-commune'));
  final person = find.byKey(const ValueKey('contact-person'));
  await g.reveal(commune, alignment: 0.3);
  await g.shot(
    'Phường, xã và người phụ trách',
    'Chọn **phường, xã, đặc khu** nơi câu lạc bộ tập (danh sách của tỉnh Lâm Đồng). Ô **người phụ trách** và **số điện thoại** '
        'để trống thì trang **tự lấy** tên và số của Trưởng CLB; muốn để số khác (VD: HLV trực câu lạc bộ) thì gõ vào. '
        'Thêm **địa chỉ tập luyện** và **email** nếu có.',
    boxes: [g.rect(commune), g.rect(person)],
  );
  final schedule = find.text('Lịch tập').first;
  await g.reveal(schedule, alignment: 0.3);
  await g.shot(
    'Lịch tập, bản đồ, Facebook',
    '**“Lịch tập”**: chọn các ngày trong tuần và giờ bắt đầu, giờ kết thúc (tối đa 5 khung giờ); lịch này cũng là các cột '
        'của bảng điểm danh. Dán thêm **link Google Maps** và **Facebook / Fanpage** nếu có, rồi bấm **“Lưu thông tin”**.',
    boxes: [g.rect(schedule, pad: 10), g.rect(guideButton(find.text('Lưu thông tin')))],
  );
  await g.closeDialogs();
}

Future<void> _request(Guide<FakeRepository> g) async {
  g.state.go(AppPage.tournaments);
  await g.settle();
  final open = find.byKey(const ValueKey('treq-new'));
  await g.reveal(open, alignment: 0.5);
  await g.shot(
    'Xin tổ chức giải đấu',
    'Câu lạc bộ muốn tự tổ chức một giải thì gửi **tờ trình** cho liên đoàn. Ở cuối trang **“Giải đấu”**, mục '
        '**“Xin tổ chức giải”**, bấm **“Gửi tờ trình xin tổ chức giải”**.',
    boxes: [g.rect(open)],
  );
  await g.tap(open);
  final start = DateTime.now().add(const Duration(days: 75));
  await g.typeKey('treq-name', 'Giải Karate các CLB mở rộng (giải mẫu)');
  await g.typeKey('treq-date', formatDate(start));
  await g.typeKey('treq-days', '2');
  await g.typeKey('treq-location', 'Nhà thi đấu mẫu');
  await g.typeKey('treq-athletes', '150');
  await g.typeKey('treq-categories', 'Kata cá nhân nam, nữ\nKumite cá nhân nam, nữ theo hạng cân');
  await g.shot(
    'Điền tờ trình',
    'Nhập **tên giải**, **ngày bắt đầu**, **số ngày**, **địa điểm**, phường, xã, **số vận động viên dự kiến** và các '
        '**nội dung thi đấu dự kiến** (mỗi dòng một nội dung), rồi bấm **“Gửi tờ trình”**. Văn phòng Liên đoàn nhận thông báo ngay.',
    boxes: [g.rect(find.byKey(const ValueKey('treq-categories'))), g.rect(find.byKey(const ValueKey('treq-save')))],
  );
  await g.tap(find.byKey(const ValueKey('treq-save')));
  await g.closeDialogs();

  final r = g.repo.tournamentRequestList.last;
  final letter = find.byKey(ValueKey('treq-letter:${r.id}'));
  await g.reveal(letter, alignment: 0.5);
  await g.shot(
    'Tờ trình đang chờ duyệt',
    'Tờ trình hiện với nhãn **“Chờ duyệt”**. Trong lúc chờ vẫn **“Sửa”** hoặc **“Xóa”** được. '
        '**“Xem tờ trình”** để xem, in hoặc tải bản Word, PDF theo mẫu văn bản.',
    boxes: [g.rect(find.byKey(ValueKey('treq-row:${r.id}')))],
  );
  final letterPage = await g.pdfPage((await g.tester.runAsync(() => letterPdf(requestLetterOf(g.state, r))))!);
  await g.tap(letter);
  await g.shot(
    'Xem và tải tờ trình',
    'Trang tự lập **tờ trình** theo thể thức văn bản, có tiêu đề câu lạc bộ. Bấm **“Tải Word”** hoặc **“Tải PDF”** để '
        'Trưởng CLB **ký, đóng dấu** khi cần bản giấy.',
    insets: [(guidePanel('_Frame'), letterPage)],
  );
  await g.closeDialogs();

  await g.asStaff(() async {
    await g.repo.decideTournamentRequest(r.id!, approve: true, date: DateTime.now());
  });
  final approved = g.repo.tournamentRequestList.firstWhere((x) => x.id == r.id);
  final decision = find.byKey(ValueKey('treq-decision:${r.id}'));
  await g.reveal(decision, alignment: 0.5);
  await g.shot(
    'Liên đoàn duyệt và cấp số quyết định',
    'Khi Văn phòng Liên đoàn **duyệt**, câu lạc bộ nhận **thông báo chuông** và tờ trình chuyển sang **“Đã duyệt”** kèm '
        '**số quyết định**. Không duyệt thì có ghi lý do. Thư ký giải của liên đoàn sẽ tạo giải trên trang từ quyết định này.',
    boxes: [g.rect(find.byKey(ValueKey('treq-row:${r.id}')))],
  );
  final decisionPage = await g.pdfPage((await g.tester.runAsync(() => letterPdf(approvalDecisionOf(g.state, approved))))!);
  await g.tap(decision);
  await g.shot(
    'Quyết định cho phép tổ chức giải',
    '**“Xem quyết định”** mở quyết định cho phép tổ chức giải, có số trong sổ quyết định của liên đoàn. '
        'Bản trên trang là bản tự lập, chưa ký; bản có chữ ký, con dấu liên đoàn gửi riêng.',
    insets: [(guidePanel('_Frame'), decisionPage)],
  );
  await g.closeDialogs();
}

Future<void> _coachProfile(Guide<FakeRepository> g) async {
  await g.state.signOut();
  await g.settle();
  await g.signInAs(_coach);
  final info = find.byKey(const ValueKey('profile-step:info'));
  await g.shot(
    'HLV, trợ giảng đăng nhập lần đầu',
    'Trưởng CLB tạo tài khoản **HLV** và **trợ giảng** trong **“Câu lạc bộ của tôi”**. Lần đầu đăng nhập, trang chỉ mở '
        '**“Hồ sơ của tôi”**: điền **thông tin cá nhân** (họ tên, năm sinh, điện thoại, nơi ở…), rồi bấm **“Tiếp tục”**.',
    boxes: [if (info.evaluate().isNotEmpty) g.rect(info)],
  );
  final review = find.byKey(const ValueKey('profile-step:review'));
  if (review.evaluate().isNotEmpty) {
    await g.tap(find.byKey(const ValueKey('profile-step:skills')));
    await g.shot(
      'Trình độ chuyên môn và ảnh chân dung',
      'Bước 2: **trình độ chuyên môn**, các **tệp chứng chỉ** và **ảnh chân dung** (chụp bằng camera được). '
          'Bước cuối **“Xem lại & gửi”** liệt kê mục còn thiếu; bấm **“Gửi hồ sơ”**. Hồ sơ HLV, trợ giảng **dùng được ngay**, '
          'không cần chờ duyệt.',
      boxes: [g.rect(find.byKey(const ValueKey('profile-step:skills'))), g.rect(review)],
    );
  }
}
