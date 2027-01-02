import 'package:data/data.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';

/// Monthly attendance summary of a club's students ("Tải bảng tổng hợp").
/// [only]: the students ticked on the sheet (null = all of them).
ExportTable attendanceExport(AppState s, ClubBook book, DateTime month, {Set<String>? only}) {
  final students = [for (final a in s.studentsOf(book.clubId)) if (only == null || only.contains(a.id)) a];
  final days = [for (final d in book.sheetDays(month)) if (!d.isAfter(book.today) && !book.isOff(d)) d];
  final rows = <List<Object?>>[];
  var present = 0, excused = 0, unexcused = 0;
  for (final (i, a) in students.indexed) {
    final sum = book.summary(a.id!, month);
    present += sum.present;
    excused += sum.excused;
    unexcused += sum.unexcused;
    rows.add([i + 1, a.fullName, a.birthYear, a.beltRank ?? '', sum.sessions, sum.present, sum.excused, sum.unexcused]);
  }
  final schedule = book.slots.isEmpty ? 'chưa đặt lịch tập' : scheduleText(book.slots);
  return ExportTable(
    issuer: [kFederationName, s.clubName(book.clubId).toUpperCase()],
    title: 'Bảng tổng hợp điểm danh tháng ${monthLabel(month)}',
    subtitle: 'Lịch tập: $schedule · ${days.length} buổi tập tính đến ngày ${formatDate(book.today)}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 26),
      ExportColumn('Năm sinh', width: 9, center: true),
      ExportColumn('Cấp đai', width: 18),
      ExportColumn('Số buổi', width: 9, center: true),
      ExportColumn('Có mặt', width: 9, center: true),
      ExportColumn('Vắng có phép', width: 11, center: true),
      ExportColumn('Vắng không phép', width: 12, center: true),
    ],
    rows: rows,
    totalRow: ['', 'Cộng', '', '', '', present, excused, unexcused],
    unit: 'võ sinh',
    signers: const ['Người lập biểu', 'Trưởng câu lạc bộ'],
  );
}

/// Text of a tuition cell in the printed year table.
String tuitionCellText(ClubBook book, String athleteId, DateTime month) => switch (book.stateOf(athleteId, month)) {
      TuitionMonthState.paid => 'Đã đóng',
      TuitionMonthState.owed => groupThousands(book.chargeOf(athleteId, month) ?? 0),
      TuitionMonthState.upcoming || TuitionMonthState.none => '',
    };

/// What the club collects from [list], its candidates of [exam]: each one's fee and the day it was paid.
ExportTable clubExamFeeExport(AppState s, ClubBook book, BeltExam exam, List<BeltExamEntry> list) {
  final total = list.fold(0, (n, e) => n + book.examFeeOf(e));
  final missing = [for (final e in list) if (book.owesExamFee(e)) book.examFeeOf(e)].fold(0, (n, fee) => n + fee);
  return ExportTable(
    issuer: [kFederationName, s.clubName(book.clubId).toUpperCase()],
    title: 'Danh sách lệ phí thi thăng đai',
    subtitle: [
      '${exam.name} (${formatDate(exam.examDate)})',
      'Đã thu ${formatVnd(total - missing)}, còn thiếu ${formatVnd(missing)}',
      'Cập nhật ngày ${formatDate(book.today)}',
    ].join(' · '),
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 26),
      ExportColumn('Năm sinh', width: 9, center: true),
      ExportColumn('Đai hiện tại', width: 18),
      ExportColumn('Cấp đai thi', width: 18),
      ExportColumn('Lệ phí', width: 13, money: true),
      ExportColumn('Ngày đóng', width: 13, center: true),
    ],
    rows: [
      for (final (i, e) in list.indexed)
        [
          i + 1,
          e.fullName,
          e.birthYear,
          e.currentBelt ?? '',
          e.targetBelt,
          book.examFeeOf(e),
          switch (book.examPaidOn(e)) { final day? => formatDate(day), null => book.owesExamFee(e) ? 'Chưa đóng' : 'Miễn' },
        ],
    ],
    totalRow: ['', 'Tổng lệ phí', '', '', '', total, ''],
    unit: 'thí sinh',
    signers: const ['Người lập biểu', 'Trưởng câu lạc bộ'],
  );
}

/// Tuition of a club's students for one year: paid months, unpaid amounts and the debt.
ExportTable tuitionExport(AppState s, ClubBook book, int year) {
  final students = s.studentsOf(book.clubId);
  final rate = book.currentRate;
  var debt = 0;
  final rows = <List<Object?>>[];
  for (final (i, a) in students.indexed) {
    final d = book.debtOf(a.id!);
    debt += d;
    rows.add([
      i + 1,
      a.fullName,
      a.birthYear,
      for (var m = 1; m <= 12; m++) tuitionCellText(book, a.id!, DateTime(year, m)),
      d,
    ]);
  }
  return ExportTable(
    issuer: [kFederationName, s.clubName(book.clubId).toUpperCase()],
    title: 'Bảng theo dõi học phí năm $year',
    subtitle: [
      rate == null ? 'Chưa đặt học phí' : 'Học phí hiện tại: ${rate.label}',
      'Ô "Đã đóng": tháng đã thu; số tiền: tháng còn nợ',
      'Cập nhật ngày ${formatDate(book.today)}',
    ].join(' · '),
    columns: [
      const ExportColumn('STT', width: 5, center: true),
      const ExportColumn('Họ và tên', width: 24),
      const ExportColumn('Năm sinh', width: 8, center: true),
      for (var m = 1; m <= 12; m++) ExportColumn('T$m', width: 8, center: true),
      const ExportColumn('Còn nợ', width: 12, money: true),
    ],
    rows: rows,
    totalRow: ['', 'Tổng còn nợ', '', for (var m = 1; m <= 12; m++) '', debt],
    unit: 'võ sinh',
    signers: const ['Người lập biểu', 'Trưởng câu lạc bộ'],
  );
}
