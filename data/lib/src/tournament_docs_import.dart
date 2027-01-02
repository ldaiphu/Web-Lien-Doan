/// Reading a tournament's details from its papers, for a tournament that already has them: the
/// regulation ("Điều lệ giải": name, date, place, fees, deadline, the categories) and the federation's
/// decision or letter allowing it ("Quyết định" / "V/v tổ chức giải …": its number, the name). The
/// form is filled in for the thư ký giải to check. Only the text of the files is read: a scanned page
/// without text gives nothing.
library;

import 'category_import.dart';
import 'vi_text.dart';

/// What the papers say. Every field is null when they do not say it.
class TournamentDocsInfo {
  final String? name;
  final DateTime? startDate;
  final int? days;
  final String? location;

  /// The number of the decision (or letter) allowing the tournament: "17/LĐKRT-VP".
  final String? decisionNo;
  final DateTime? decisionDate;

  /// The last day of registration (the day before "trước ngày …").
  final DateTime? registrationDeadline;
  final int? feeIndividual1;
  final int? feeIndividual2;
  final int? feeTeam;
  final int? feeLate;

  /// "Mỗi nội dung thi đấu phải có từ 04 VĐV trở lên mới tổ chức thi đấu."
  final int? minCategoryEntries;

  /// "Cho thừa hoặc thiếu tối đa 0,2kg đối với vận động viên nam và 0,5kg đối với vận động viên
  /// nữ": the weigh-in tolerance for men and for women (one value given for both fills both).
  final double? weighToleranceMale;
  final double? weighToleranceFemale;
  final List<ImportedCategory> categories;

  const TournamentDocsInfo({
    this.name,
    this.startDate,
    this.days,
    this.location,
    this.decisionNo,
    this.decisionDate,
    this.registrationDeadline,
    this.feeIndividual1,
    this.feeIndividual2,
    this.feeTeam,
    this.feeLate,
    this.minCategoryEntries,
    this.weighToleranceMale,
    this.weighToleranceFemale,
    this.categories = const [],
  });

  bool get isEmpty =>
      name == null && startDate == null && location == null && decisionNo == null && feeIndividual1 == null && categories.isEmpty;
}

String _flat(String text) => composeVi(text).replaceAll(RegExp(r'[ \t\u00a0]+'), ' ').replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();

DateTime? _date(String y, String m, String d) {
  final year = int.parse(y), month = int.parse(m), day = int.parse(d);
  if (month < 1 || month > 12 || day < 1 || day > 31 || year < 2000 || year > 2100) return null;
  final date = DateTime(year, month, day);
  return date.month == month ? date : null;
}

/// "250.000", "700,000", "1.500.000 đồng" → 250000 …
int? _money(String? s) {
  if (s == null) return null;
  final digits = s.replaceAll(RegExp(r'[.,\s]'), '');
  final n = int.tryParse(digits);
  return n == null || n < 1000 || n > 100000000 ? null : n;
}

/// The paper's number: "Số: 17 /LĐKRT-VP", "Số: 120/QĐ-LĐKRT" (scans read "S6:" for "Số:").
String? _number(String flat) {
  final m = RegExp(r'(?:Số|S6|Sô|So)\s*:\s*([0-9]+\s*/\s*[A-ZĐ][A-ZĐ0-9\-–]*)', caseSensitive: false).firstMatch(flat);
  return m?.group(1)?.replaceAll(RegExp(r'\s+'), '').replaceAll('–', '-');
}

DateTime? _signed(String flat) {
  final m = RegExp(r'ngày\s+(\d{1,2})\s+tháng\s+(\d{1,2})\s+năm\s+(\d{4})', caseSensitive: false).firstMatch(flat);
  return m == null ? null : _date(m[3]!, m[2]!, m[1]!);
}

/// "giải Karate xã … năm 2026" → "Giải Karate xã … năm 2026".
String _title(String s) {
  final t = s.trim().replaceAll(RegExp(r'[.;,]+$'), '');
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

/// Reads the regulation's text and the decision's text (either may be null).
TournamentDocsInfo readTournamentDocs({String? regulation, String? decision}) {
  final r = regulation == null ? '' : _flat(regulation);
  final d = decision == null ? '' : _flat(decision);

  // the name: the decision's subject ("V/v tổ chức giải …"), typed by the federation, else the
  // regulation's title (the lines under "ĐIỀU LỆ")
  String? name;
  final subject = RegExp(r'V/v\s+(?:tổ chức|cho phép tổ chức|về việc tổ chức)?\s*(giải\s.+?năm\s+\d{4})', caseSensitive: false).firstMatch(d);
  if (subject != null) name = _title(subject.group(1)!);
  if (name == null) {
    final head = RegExp(r'ĐIỀU LỆ\s+(.+?năm\s+\d{4})', caseSensitive: false).firstMatch(r);
    if (head != null) name = _title(head.group(1)!);
  }

  // "Khai mạc và Thi đấu: Lúc 7h30 ngày 20/12/2026 tại …", or "Thời gian thi đấu: từ ngày 20/12 đến 21/12/2026"
  DateTime? start;
  int? days;
  String? location;
  final range = RegExp(
    r'(?:thi đấu|thi đầu)[^.]{0,60}?từ ngày\s*(\d{1,2})\s*/\s*(\d{1,2})(?:\s*/\s*(\d{4}))?\s*đến(?: ngày)?\s*(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})',
    caseSensitive: false,
  ).firstMatch(r);
  if (range != null) {
    final end = _date(range[6]!, range[5]!, range[4]!);
    start = _date(range[3] ?? range[6]!, range[2]!, range[1]!);
    if (start != null && end != null && !end.isBefore(start)) days = end.difference(start).inDays + 1;
  }
  final opening = RegExp(
    r'(?:Khai mạc|Thi đấu|thi đầu)[^:.0-9]{0,30}:\s*(?:Vào\s+)?(?:lúc\s*)?(?:\d{1,2}\s*(?:h|giờ)\s*\d{0,2}\s*)?(?:,\s*)?ngày\s*(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})(?:\s*tại\s+(.+?))?(?=\s*(?:\d+\s*\.\s*[A-ZĐÂ]|[IVX]+\s*\.|$)|\.\s+[A-ZĐ])',
    caseSensitive: false,
  ).firstMatch(r);
  if (opening != null) {
    start ??= _date(opening[3]!, opening[2]!, opening[1]!);
    final place = opening[4]?.trim().replaceAll(RegExp(r'[.;,]+$'), '');
    if (place != null && place.isNotEmpty) location = place;
  }
  if (start != null) days ??= 1;
  location ??= RegExp(r'Địa điểm(?: thi đấu)?\s*:\s*(.+?)(?=\s*(?:\d+\s*\.\s*[A-ZĐÂ]|[IVX]+\s*\.|$)|\.\s+[A-ZĐ])', caseSensitive: false)
      .firstMatch(r)
      ?.group(1)
      ?.trim()
      .replaceAll(RegExp(r'[.;,]+$'), '');

  // "gửi 01 bản đăng ký chính thức trước ngày 15/12/2026" → the 14th; "hạn chót … ngày 15/12/2026" → the 15th
  DateTime? deadline;
  final before = RegExp(r'trước ngày\s*(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})', caseSensitive: false).firstMatch(r);
  if (before != null) {
    deadline = _date(before[3]!, before[2]!, before[1]!)?.subtract(const Duration(days: 1));
  } else {
    final until = RegExp(r'(?:hạn chót|hạn đăng ký|chậm nhất)[^0-9]{0,40}?(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})', caseSensitive: false).firstMatch(r);
    if (until != null) deadline = _date(until[3]!, until[2]!, until[1]!);
  }

  final money = r'([0-9]{1,3}(?:[.,\s][0-9]{3})+|[0-9]{4,9})';
  final fee1 = _money(RegExp('(?:Lệ phí|Lê phí)? ?thi đấu cá nhân\\s*:?\\s*$money', caseSensitive: false).firstMatch(r)?.group(1));
  final fee2 = _money(RegExp('nội dung cá nhân thứ 2[^0-9]{0,30}$money', caseSensitive: false).firstMatch(r)?.group(1));
  final team = _money(RegExp('(?:Lệ phí|Lê phí)? ?thi đấu đồng đội\\s*:?\\s*$money', caseSensitive: false).firstMatch(r)?.group(1));
  final late = _money(RegExp('sau hạn chót[^0-9]{0,80}?$money', caseSensitive: false).firstMatch(r)?.group(1));
  final min = RegExp(r'mỗi nội dung[^.]{0,40}?từ\s*0?(\d{1,2})\s*(?:VĐV|vận động viên)', caseSensitive: false).firstMatch(r);
  final (male, female) = _tolerances(r);

  return TournamentDocsInfo(
    name: name,
    startDate: start,
    days: days,
    location: location,
    decisionNo: d.isEmpty ? null : _number(d),
    decisionDate: d.isEmpty ? null : _signed(d),
    registrationDeadline: deadline,
    feeIndividual1: fee1,
    feeIndividual2: fee2,
    feeTeam: team,
    feeLate: late,
    minCategoryEntries: min == null ? null : int.parse(min.group(1)!),
    weighToleranceMale: male,
    weighToleranceFemale: female,
    categories: regulation == null ? const [] : readRegulationCategories(regulation),
  );
}

/// The weigh-in tolerances in the sentence about "thừa / thiếu / dung sai … kg": a value followed
/// by "nam" or "nữ" (in "đối với (vận động viên) nam") goes to that gender, a value without one to
/// both. Kept within 0–2 kg and to one decimal, as the site keeps them.
(double?, double?) _tolerances(String r) {
  final sentence = RegExp(r'[^.]*(?:thừa hoặc thiếu|thừa, thiếu|dung sai|sai số)[^.]*(?:\.\d[^.]*)*', caseSensitive: false).firstMatch(r)?.group(0);
  if (sentence == null) return (null, null);
  double? kg(String v) {
    final x = double.tryParse(v.replaceAll(',', '.'));
    return x == null || x < 0 || x > 2 ? null : (x * 10).round() / 10;
  }

  double? male, female, both;
  for (final m in RegExp(r'(\d+(?:[.,]\d+)?)\s*kg((?:\s*(?:đối với|với|cho))?(?:\s*(?:vận động viên|VĐV))?\s*(nam|nữ))?', caseSensitive: false)
      .allMatches(sentence)) {
    final v = kg(m.group(1)!);
    if (v == null) continue;
    switch (m.group(3)?.toLowerCase()) {
      case 'nam':
        male ??= v;
      case 'nữ':
        female ??= v;
      default:
        both ??= v;
    }
  }
  return (male ?? both, female ?? both);
}
