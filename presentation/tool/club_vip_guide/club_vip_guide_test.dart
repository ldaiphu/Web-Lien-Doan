// Renders the guide to "Quản lý" of a VIP club: the training schedule, attendance, the monthly
// export, tuition rates, the receiving account, recording a payment with its QR code, what a student
// still owes, and the belt exam fees the club collects. The pages are drawn by tool/guide_kit/guide_kit.dart.
//
//   cd presentation
//   flutter test tool/club_vip_guide/club_vip_guide_test.dart --dart-define=VIP_GUIDE_OUT=<absolute folder>
//
// With --dart-define=GUIDE_VIDEO=desktop (or phone) it writes three video lessons instead
// (attendance, tuition, belt exam fees; see tool/guide_video/build_lesson.ps1).
//
// Without VIP_GUIDE_OUT the test is skipped. All data is made up: the club, the students, the phone
// and the bank account (no such account: never transfer to it).

import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/state/app_state.dart';

import '../../test/fake_repository.dart';
import '../guide_kit/guide_kit.dart';

const _out = String.fromEnvironment('VIP_GUIDE_OUT');

const _club = 'CLB Karate Mẫu';
const vipGuideLogin = 'tran.van.mau';

const _book = GuideBook(
  heading: 'HƯỚNG DẪN DÀNH CHO CÂU LẠC BỘ',
  coverTitle: 'HƯỚNG DẪN SỬ DỤNG WEBSITE',
  coverAudience: 'QUẢN LÝ CÂU LẠC BỘ (VIP)',
  fileName: 'Hướng dẫn quản lý CLB VIP',
  pdfTitle: 'Hướng dẫn quản lý câu lạc bộ (VIP): điểm danh, học phí, lệ phí thi đai',
  coverNote: 'Ảnh chụp từ website với dữ liệu mẫu: tên người, câu lạc bộ và tài khoản ngân hàng đều là ví dụ.',
  parts: [
    ('QUẢN LÝ CLB (VIP): ĐIỂM DANH, HỌC PHÍ, LỆ PHÍ THI ĐAI',
        'Lịch tập, điểm danh từng buổi, xuất bảng tháng; học phí và lệ phí thi đai: đặt mức thu, mã QR chuyển khoản, ghi nhận đóng tiền và số còn thiếu.'),
  ],
  partFiles: [
    ('Hướng dẫn quản lý CLB VIP - điểm danh, học phí, lệ phí thi đai', 'Hướng dẫn quản lý câu lạc bộ (VIP): điểm danh, học phí, lệ phí thi đai'),
  ],
);

/// Made-up students of the club: (id, name, birth year, gender, belt).
const _students = [
  ('s1', 'Nguyễn Gia Mẫu', 2014, 'Nam', 'Đai vàng'),
  ('s2', 'Trần Ngọc Mẫu', 2013, 'Nữ', 'Đai cam'),
  ('s3', 'Lê Minh Mẫu', 2015, 'Nam', 'Đai trắng'),
  ('s4', 'Phạm Bảo Mẫu', 2012, 'Nữ', 'Đai xanh lá'),
  ('s5', 'Võ Đức Mẫu', 2014, 'Nam', 'Đai vàng'),
];

/// The club's training days (Monday, Wednesday, Friday) from [from] to [to], both included.
List<DateTime> _trainingDays(DateTime from, DateTime to) => [
      for (var d = from; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1))
        if (const {1, 3, 5}.contains(d.weekday)) d,
    ];

/// A VIP club with five students: attendance, tuition and a belt exam to come.
FakeRepository vipGuideDemo() {
  final repo = FakeRepository();
  final now = DateTime.now();
  final month = monthOf(now);
  for (final (i, c) in repo.clubList.indexed.toList()) {
    if (c.id == 'c1') repo.clubList[i] = Club(id: 'c1', name: _club);
  }
  repo.contactList.removeWhere((c) => c.id == 'c1');
  repo.contactList.add(ClubContact(
    id: 'c1',
    name: _club,
    area: 'Phường Xuân Hương - Đà Lạt',
    address: 'Nhà tập mẫu, số 1 đường Mẫu',
    scheduleSlots: [TrainingSlot(days: const [1, 3, 5], start: 17 * 60 + 30, end: 19 * 60)],
    schedule: 'Thứ 2, 4, 6: 17:30–19:00',
  ));
  repo.addClubHead(vipGuideLogin, 'c1', 'Trần Văn Mẫu');
  repo.vips['u-${loginToEmail(vipGuideLogin)}'] = now.add(const Duration(days: 30));
  repo.athleteList.removeWhere((a) => a.clubId == 'c1');
  for (final (id, name, year, gender, belt) in _students) {
    repo.athleteList.add(Athlete(id: id, clubId: 'c1', fullName: name, birthYear: year, gender: gender, beltRank: belt));
  }
  // marks of the training days of last month and this one before today: most present, a few away
  final days = _trainingDays(addMonths(month, -1), DateTime(now.year, now.month, now.day - 1));
  for (final (i, d) in days.indexed) {
    for (final (j, s) in _students.indexed) {
      final mark = (i + j) % 7 == 3 ? AttendanceMark.excused : AttendanceMark.present;
      if ((i * 3 + j) % 11 == 5) continue; // absent without leave: no mark
      repo.attendanceRows.add(AttendanceEntry(clubId: 'c1', athleteId: s.$1, day: d, mark: mark));
    }
  }
  repo.rateRows.add(TuitionRate(clubId: 'c1', fromMonth: addMonths(month, -3), mode: TuitionMode.month, amount: 300000));
  for (final s in _students) {
    repo.termRows.add(StudentTerm(athleteId: s.$1, clubId: 'c1', startMonth: addMonths(month, -3)));
  }
  // most paid the quarter; one student owes
  for (final s in _students.take(4)) {
    repo.paymentRows.add(TuitionPayment(
      id: 'p-${s.$1}',
      clubId: 'c1',
      athleteId: s.$1,
      fromMonth: addMonths(month, -3),
      months: s.$1 == 's2' ? 3 : 4,
      amount: s.$1 == 's2' ? 900000 : 1200000,
      paidOn: addMonths(month, -3).add(const Duration(days: 4)),
    ));
  }
  repo.clubAccounts['c1'] = const PaymentAccount(bankBin: '970436', accountNo: '0000000000', accountName: 'TAI KHOAN MAU');
  // a belt exam to come with the five students: two have paid, one is reduced
  repo.examList.add(BeltExam(
    id: 'vip-exam',
    name: 'Kỳ thi thăng đai $_club',
    examDate: dayOf(now).add(const Duration(days: 20)),
    clubId: 'c1',
    status: ExamStatus.confirmed,
  ));
  for (final (id, name, year, gender, belt) in _students) {
    repo.entryList.add(BeltExamEntry(
      id: 'x-$id',
      examId: 'vip-exam',
      clubId: 'c1',
      athleteId: id,
      fullName: name,
      birthYear: year,
      gender: gender,
      currentBelt: belt,
      targetBelt: examTargetsAbove(belt).first,
    ));
  }
  repo.clubExamFeeRows[('c1', 'vip-exam')] = 150000;
  for (final (id, amount, paid) in [('x-s1', 150000, true), ('x-s3', 150000, true), ('x-s5', 75000, false)]) {
    repo.clubExamPaymentRows[id] = ClubExamPayment(entryId: id, clubId: 'c1', amount: amount, paidOn: paid ? dayOf(now) : null);
  }
  return repo;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_out.isEmpty) return;
    await loadGuideFonts();
  });

  testWidgets('Hướng dẫn quản lý CLB (VIP)', (tester) async {
    final repo = vipGuideDemo();
    final files = <String, Uint8List>{};
    final g = Guide(tester, repo, _book, files: files, login: vipGuideLogin, layout: guideVideoLayout());
    debugDisableShadows = false;
    try {
      await useLiveLook(tester, repo, files);
      await g.open();
      await g.signInAs(vipGuideLogin);
      await _attendance(g);
      await _tuition(g);
      await _examFees(g);
      g.video ? await g.saveVideo(_out) : await g.save(_out);
    } finally {
      debugNetworkImageHttpClientProvider = null;
      debugDisableShadows = true;
    }
  }, skip: _out.isEmpty, timeout: const Timeout(Duration(minutes: 10)));
}

Future<void> _attendance(Guide<FakeRepository> g) async {
  g.part(0);
  g.lesson(1, 'Điểm danh võ sinh', 'Câu lạc bộ VIP có mục **“Quản lý”**: đặt lịch tập, điểm danh từng buổi và xuất bảng điểm danh tháng.');
  g.state.go(AppPage.athletes);
  await g.settle();
  final manage = guideButton(find.text('Quản lý'));
  await g.reveal(manage);
  await g.shot(
    'Mở “Quản lý” câu lạc bộ',
    'Vào **“Hồ sơ thành viên”** và bấm **“Quản lý”**. Mục này dành cho câu lạc bộ **VIP**: Trưởng CLB, HLV và trợ giảng '
        'điểm danh; riêng **học phí** và **lệ phí thi đai** chỉ Trưởng CLB xem. Câu lạc bộ chưa VIP thấy nút **“Quản lý · VIP”** giải thích cách đăng ký.',
    boxes: [g.rect(manage)],
  );
  await g.tap(manage);

  // early in a month there is little to show: the pages are then taken on the month before
  final today = dayOf(DateTime.now());
  var days = _trainingDays(monthOf(today), today);
  if (days.length < 6) {
    days = _trainingDays(addMonths(monthOf(today), -1), monthOf(today).subtract(const Duration(days: 1)));
    final before = find.byTooltip('Trước').first;
    await g.reveal(before);
    await g.tap(before);
  }

  final schedule = find.byKey(const ValueKey('attendance-schedule'));
  await g.reveal(schedule, alignment: 0.2);
  await g.shot(
    'Lịch tập của câu lạc bộ',
    'Tab **“Điểm danh”** mở sẵn. Bấm **“Đặt lịch tập”** (hoặc **“Sửa lịch tập”**) để chọn các **ngày trong tuần** và **giờ tập**: '
        'các buổi tập tự hiện thành cột trong bảng. Buổi tập thêm ngoài lịch: **“Thêm buổi tập”**.',
    boxes: [g.rect(schedule), g.rect(guideButton(find.text('Thêm buổi tập')))],
  );

  // the last training day so far
  final cell = find.byKey(ValueKey('attendance:s3:${toSqlDate(days.last)}'));
  if (cell.evaluate().isNotEmpty) {
    await g.reveal(cell, alignment: 0.5);
    await g.tap(cell);
  }
  final grid = find.byKey(ValueKey('attendance-name:s1'));
  await g.reveal(grid, alignment: 0.3);
  await g.shot(
    'Điểm danh từng buổi',
    'Mỗi dòng là một võ sinh, mỗi cột một buổi tập. **Chạm vào ô** để đổi lần lượt: **v** có mặt, **x** vắng có phép, '
        '**o** vắng không phép. **Chạm vào ngày** ở đầu cột để điểm danh cả lớp có mặt, hoặc đánh dấu câu lạc bộ nghỉ hôm đó.',
    boxes: [if (cell.evaluate().isNotEmpty) g.rect(cell, pad: 4), g.rect(grid, pad: 4)],
  );

  await g.tap(find.byKey(const ValueKey('attendance-name:s2')));
  final image = find.byKey(const ValueKey('student-attendance-image'));
  await g.shot(
    'Xem điểm danh một võ sinh',
    'Bấm vào **tên võ sinh** để xem cả tháng của em đó. **“Xuất ảnh”** tải ảnh bảng điểm danh để gửi phụ huynh qua Zalo.',
    boxes: [if (image.evaluate().isNotEmpty) g.rect(image)],
  );
  await g.closeDialogs();

  await g.tap(find.byKey(const ValueKey('attendance-pick:s1')));
  await g.tap(find.byKey(const ValueKey('attendance-pick:s4')));
  final picked = find.byKey(const ValueKey('attendance-picked'));
  final excel = guideButton(find.text('Excel')).first;
  await g.reveal(excel, alignment: 0.2);
  await g.shot(
    'Xuất bảng điểm danh tháng',
    'Bấm **Excel**, **Word** hoặc **PDF** để tải bảng tổng hợp điểm danh của tháng (đổi tháng bằng hai mũi tên). '
        'Tick ô trước tên để chỉ xuất những võ sinh đã chọn; **“Bỏ chọn”** để xuất cả lớp.',
    boxes: [g.rect(excel), if (picked.evaluate().isNotEmpty) g.rect(picked)],
  );
  await g.tap(guideButton(find.text('Bỏ chọn')));
}

Future<void> _tuition(Guide<FakeRepository> g) async {
  g.lesson(2, 'Học phí và mã QR', 'Trưởng CLB đặt học phí, ghi nhận các lần đóng tiền, gửi mã QR chuyển khoản và theo dõi số còn nợ.');
  final tab = find.text('Học phí').first;
  await g.reveal(tab, alignment: 0.2);
  await g.tap(tab);
  final rate = guideButton(find.text('Đặt học phí'));
  await g.reveal(rate, alignment: 0.15);
  await g.shot(
    'Tab “Học phí”',
    'Bấm tab **“Học phí”** (chỉ Trưởng CLB thấy). Phía trên là **mức học phí** đang áp dụng, **tài khoản nhận học phí**, và ba số '
        '**Phải đóng · Đã thu · Còn nợ** của cả câu lạc bộ.',
    boxes: [g.rect(rate), g.rect(find.byKey(const ValueKey('payment-account-edit')))],
  );
  await g.tap(rate);
  await g.shot(
    'Đặt mức học phí',
    'Chọn **cách tính**: theo **tháng**, hoặc theo **buổi tập** (tính số buổi có mặt và vắng không phép). Nhập **số tiền** và '
        '**tháng bắt đầu áp dụng**: các tháng trước giữ mức cũ. Bấm **“Lưu học phí”**.',
    boxes: [g.rect(guideButton(find.text('Lưu học phí')))],
  );
  await g.closeDialogs();
  await g.tap(find.byKey(const ValueKey('payment-account-edit')));
  await g.shot(
    'Tài khoản nhận tiền',
    'Nhập **ngân hàng**, **số tài khoản** và **tên chủ tài khoản** một lần. Trang dùng tài khoản này để tạo **mã QR chuyển khoản** '
        'học phí và lệ phí thi đai, đúng số tiền và nội dung. Tài khoản không hiện công khai trên web.',
    boxes: [g.rect(guideButton(find.text('Lưu tài khoản')))],
  );
  await g.closeDialogs();

  // the first months of a year show only a few columns: the last ones of the year before are taken instead
  if (DateTime.now().month < 4) {
    final before = find.byTooltip('Trước').first;
    await g.reveal(before);
    await g.tap(before);
    await g.reveal(find.text('T12'));
  }
  final owing = find.byKey(const ValueKey('tuition-student:s5'));
  await g.reveal(owing, alignment: 0.4);
  await g.shot(
    'Bảng học phí từng tháng',
    'Mỗi dòng một võ sinh, mỗi cột một tháng: ô có **dấu tích xanh** là đã đóng, ô **đỏ** là còn nợ (ghi số tiền theo đơn giá), '
        'ô **“–”** là tháng không tính (chưa học hoặc đã nghỉ). Bấm vào **tên võ sinh** để xem chi tiết.',
    boxes: [g.rect(owing, pad: 4)],
  );
  await g.tap(owing);
  final debt = find.byKey(const ValueKey('tuition-qr-debt'));
  await g.shot(
    'Chi tiết học phí một võ sinh',
    'Cửa sổ ghi **các lần đóng**, **thời gian học** (bắt đầu, nghỉ học) và số còn nợ. **“Mã QR số còn nợ”** tạo mã chuyển khoản '
        'đúng số tiền đang nợ để gửi phụ huynh. Bấm **“Ghi nhận đóng học phí”** khi phụ huynh đóng tiền.',
    boxes: [if (debt.evaluate().isNotEmpty) g.rect(debt), g.rect(guideButton(find.text('Ghi nhận đóng học phí')).last)],
  );
  await g.tap(guideButton(find.text('Ghi nhận đóng học phí')).last);
  await g.tap(find.text('3 tháng').last);
  final qr = find.byKey(const ValueKey('tuition-qr'));
  await g.shot(
    'Ghi nhận đóng học phí',
    'Chọn **gói đóng** (1, 3 hoặc 6 tháng) và **tháng bắt đầu**; trang tính sẵn **số tiền** (sửa được khi giảm giá). '
        '**“Mã QR chuyển khoản”** cho phụ huynh quét đúng số tiền này. Nhận tiền xong bấm **“Lưu khoản đóng”**.',
    boxes: [g.rect(find.text('3 tháng').last, pad: 6), if (qr.evaluate().isNotEmpty) g.rect(qr)],
  );
  if (qr.evaluate().isNotEmpty) {
    await g.tap(qr);
    await g.shot(
      'Mã QR chuyển khoản',
      'Phụ huynh quét mã bằng ứng dụng ngân hàng: **số tiền** và **nội dung** (VD: “HP T9 T10 T11 tên võ sinh”) điền sẵn. '
          '**“Tải ảnh QR”** hoặc **“Sao chép tin nhắn”** để gửi qua Zalo. Trang **không tự biết** tiền đã vào: nhận tiền xong vẫn bấm lưu.',
      boxes: [g.rect(guideButton(find.text('Tải ảnh QR'))), g.rect(guideButton(find.text('Sao chép tin nhắn')))],
    );
  }
  await g.closeDialogs();
}

Future<void> _examFees(Guide<FakeRepository> g) async {
  g.lesson(3, 'Lệ phí thi đai', 'Trưởng CLB đặt lệ phí thu mỗi em, gửi mã QR cho phụ huynh và ghi nhận các em đã đóng.');
  final tab = find.text('Lệ phí thi đai').first;
  await g.reveal(tab, alignment: 0.2);
  await g.tap(tab);
  final exam = find.byKey(const ValueKey('club-exam'));
  final rate = find.byKey(const ValueKey('club-exam-fee-set'));
  await g.reveal(exam, alignment: 0.15);
  await g.shot(
    'Tab “Lệ phí thi đai”',
    'Bấm tab **“Lệ phí thi đai”** (chỉ Trưởng CLB thấy) và chọn **kỳ thi**. Danh sách bên dưới là các em câu lạc bộ đã thêm vào kỳ thi '
        'ở trang **Thi thăng đai**. Mã QR dùng chung **tài khoản nhận tiền** với học phí.',
    boxes: [g.rect(exam), g.rect(rate)],
  );
  await g.tap(rate);
  await g.shot(
    'Đặt lệ phí thi',
    'Bấm **“Đặt lệ phí”**, nhập số tiền **câu lạc bộ thu mỗi em** rồi bấm **“Lưu lệ phí”**. Lệ phí câu lạc bộ nộp Liên đoàn tính riêng, '
        'ở trang Thi thăng đai. Đổi lệ phí sau này, em **đã đóng** vẫn giữ số tiền đã ghi.',
    boxes: [g.rect(find.byKey(const ValueKey('club-exam-fee-save')))],
  );
  await g.closeDialogs();

  final owing = find.byKey(const ValueKey('club-exam-filter:owing'));
  await g.reveal(owing, alignment: 0.35);
  await g.shot(
    'Ai đã đóng, ai chưa',
    'Phía trên là ba số **Đã đóng · Đã thu · Còn thiếu**. Nút **đỏ** là em chưa đóng; bấm **“Chưa đóng”** để chỉ xem các em này. '
        '**Excel**, **Word** hoặc **PDF** tải danh sách lệ phí của kỳ thi.',
    boxes: [g.rect(owing), g.rect(guideButton(find.text('Excel')).first)],
  );
  final student = find.byKey(const ValueKey('club-exam-fee:x-s5'));
  await g.reveal(student, alignment: 0.5);
  await g.tap(student);
  await g.shot(
    'Mã QR và ghi nhận đã đóng',
    'Bấm nút của từng em. Em được **giảm** thì sửa số tiền, được **miễn** thì ghi **0**, rồi bấm **“Lưu lệ phí thi”**. Phụ huynh quét **mã QR** '
        'hoặc nhận tin nhắn chép sẵn. Nhận được tiền thì bấm **“Đã đóng”**.',
    boxes: [g.rect(find.byKey(const ValueKey('club-exam-pay-amount'))), g.rect(find.byKey(const ValueKey('club-exam-paid')))],
  );
  await g.closeDialogs();

  final owesBoth = find.byKey(const ValueKey('club-exam-fee:x-s2'));
  await g.reveal(owesBoth, alignment: 0.5);
  await g.tap(owesBoth);
  final withTuition = find.byKey(const ValueKey('club-exam-with-tuition'));
  await g.tap(withTuition);
  await g.shot(
    'Thu lệ phí thi cùng học phí',
    'Em còn nợ học phí có dòng chữ **đỏ** trong danh sách. Tick **“Cộng cả học phí để đóng cùng lúc”** và chọn **tháng**: mã QR và tin nhắn '
        'gộp cả hai khoản. Nhận được tiền thì bấm **“Đã đóng cả hai”**, học phí được ghi luôn vào tab **“Học phí”**.',
    boxes: [g.rect(withTuition), g.rect(find.byKey(const ValueKey('club-exam-paid')))],
  );
  await g.closeDialogs();
}
