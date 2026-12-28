/// Reading a belt exam's candidate list from an Excel file, for clubs that sent their request on
/// paper: the Văn phòng Liên đoàn types it in once from the club's own list ("Nhập danh sách từ
/// Excel" in "Danh sách dự thi"). Nothing is saved here: the dialog shows the rows to check first.
library;

import 'dart:typed_data';

import 'belts.dart';
import 'club_people.dart' show nameKey;
import 'exam_result_import.dart' show xlsxFirstSheet;
import 'federation_models.dart';
import 'member_import.dart' show beltFromText, dateFromCell, genderFromText;
import 'models.dart';
import 'vi_text.dart';

/// The headings of the template, in order; the site's own "Danh sách thi đai" reads back too.
const List<String> kExamEntryImportColumns = ['STT', 'Họ và tên', 'Năm sinh', 'Giới tính', 'Đai hiện tại', 'Cấp đai thi'];

/// At most this many rows are read from one file.
const int kMaxExamEntryImportRows = 500;

/// One candidate of the file.
class ExamEntryImportRow {
  /// Row number in the sheet, as Excel shows it.
  final int row;
  final String name;
  final int? birthYear;
  final String? gender;
  final String? currentBelt;
  final String? targetBelt;

  /// The club's member profile with this name and birth year, when there is exactly one.
  final String? athleteId;

  /// Why the row cannot be added; null when it can.
  final String? error;

  /// What was left out or filled in from the profile.
  final List<String> notes;

  const ExamEntryImportRow({
    required this.row,
    required this.name,
    this.birthYear,
    this.gender,
    this.currentBelt,
    this.targetBelt,
    this.athleteId,
    this.error,
    this.notes = const [],
  });

  bool get ok => error == null;

  BeltExamEntry toEntry(String examId, String clubId) => BeltExamEntry(
        examId: examId,
        clubId: clubId,
        athleteId: athleteId,
        fullName: name,
        birthYear: birthYear!,
        gender: gender,
        currentBelt: currentBelt,
        targetBelt: targetBelt!,
      );
}

/// An exam level of [kExamTargetBelts] from what people type: "Đai vàng", "vang", "Đai đen",
/// "1 đẳng", "Kiểm tra đai đỏ", "KT nâu lần 2".
String? examLevelFromText(String text) {
  final t = composeVi(text).trim();
  if (t.isEmpty) return null;
  final f = _fold(t);
  for (final level in kExamTargetBelts) {
    if (f == _fold(level) || f == _fold(examLevelName(level)) || f == _fold(examLevelLabel(level))) return level;
  }
  if (f.startsWith('kiem tra') || f.startsWith('kt ')) {
    if (f.contains('nau')) return 'Kiểm tra đai nâu lần 2';
    if (RegExp(r'\bdo\b').hasMatch(f)) return 'Kiểm tra đai đỏ';
    return null;
  }
  final belt = beltFromText(t);
  return kExamTargetBelts.contains(belt) ? belt : null;
}

/// The candidates of the first worksheet of an .xlsx file, from the row under the heading that
/// names "Họ và tên" and "Năm sinh" (or "Ngày sinh"). [profiles] are the club's member profiles,
/// [existing] the club's entries already in the exam. Null when the file is not an .xlsx workbook
/// or has no such heading.
List<ExamEntryImportRow>? readExamEntrySheet(
  Uint8List bytes, {
  List<Athlete> profiles = const [],
  List<BeltExamEntry> existing = const [],
}) {
  final Map<int, Map<int, String>> cells;
  try {
    cells = xlsxFirstSheet(bytes);
  } catch (_) {
    return null;
  }
  final rows = cells.keys.toList()..sort();
  for (final r in rows) {
    final heads = {for (final MapEntry(:key, :value) in cells[r]!.entries) key: _fold(value)};
    int? find(bool Function(String h) test) => heads.entries.where((e) => test(e.value)).map((e) => e.key).firstOrNull;
    final name = find((h) => h.contains('ho va ten') || h.contains('ho ten') || h == 'ten');
    final year = find((h) => h.contains('nam sinh') || h.contains('ngay sinh'));
    if (name == null || year == null) continue;
    final gender = find((h) => h.contains('gioi tinh') || h == 'phai');
    final current = find((h) => h.contains('dai hien tai') || h.contains('cap dai hien tai') || h == 'cap dai' || h == 'dai');
    final target = find((h) =>
        h.contains('cap dai thi') || h.contains('dai thi') || h.contains('thi len') || h.contains('dai du thi') || h.contains('cap thi'));

    String cell(Map<int, String> row, int? c) => c == null ? '' : composeVi(row[c] ?? '').trim();
    final byKey = <String, List<Athlete>>{};
    for (final a in profiles) {
      byKey.putIfAbsent('${nameKey(a.fullName)}|${a.birthYear}', () => []).add(a);
    }
    final already = {for (final e in existing) '${nameKey(e.fullName)}|${e.birthYear}'};
    final seen = <String>{};
    final out = <ExamEntryImportRow>[];
    for (final n in rows.where((n) => n > r)) {
      if (out.length >= kMaxExamEntryImportRows) break;
      final row = cells[n]!;
      final who = cell(row, name).replaceAll(RegExp(r'\s+'), ' ');
      final f = _fold(who);
      if (who.isEmpty || f.contains('giam khao') || f.startsWith('tong') || f.startsWith('nguoi lap')) continue;
      final yearText = cell(row, year);
      final y = RegExp(r'^(19|20)\d\d$').hasMatch(yearText)
          ? int.parse(yearText)
          : dateFromCell(yearText)?.year ?? int.tryParse(RegExp(r'(19|20)\d\d').firstMatch(yearText)?.group(0) ?? '');
      final notes = <String>[];
      final genderText = cell(row, gender);
      var g = genderFromText(genderText);
      if (g == null && genderText.isNotEmpty) notes.add('Không đọc được giới tính "$genderText".');
      final currentText = cell(row, current);
      var belt = beltFromText(currentText);
      if (belt == null && currentText.isNotEmpty) notes.add('Không đọc được đai hiện tại "$currentText".');
      final targetText = cell(row, target);
      final level = examLevelFromText(targetText);
      final key = '${nameKey(who)}|$y';
      final matches = y == null ? const <Athlete>[] : byKey[key] ?? const <Athlete>[];
      final profile = matches.length == 1 ? matches.single : null;
      if (profile != null) {
        if (g == null && profile.gender != null) {
          g = profile.gender;
          notes.add('Giới tính lấy từ hồ sơ.');
        }
        if (belt == null && profile.beltRank != null) {
          belt = normalizeBelt(profile.beltRank) ?? profile.beltRank;
          notes.add('Đai hiện tại lấy từ hồ sơ.');
        }
      } else if (matches.length > 1) {
        notes.add('Câu lạc bộ có ${matches.length} hồ sơ trùng tên và năm sinh: không gắn hồ sơ nào.');
      }
      String? problem() {
        if (y == null || y < 1900 || y > DateTime.now().year) {
          return yearText.isEmpty ? 'Thiếu năm sinh.' : 'Năm sinh "$yearText" không đúng.';
        }
        if (level == null) return targetText.isEmpty ? 'Thiếu cấp đai thi.' : 'Không đọc được cấp đai thi "$targetText".';
        if (already.contains(key)) return 'Đã có trong danh sách dự thi.';
        if (!seen.add(key)) return 'Trùng với một dòng phía trên.';
        if (belt != null && !examTargetsAbove(belt).contains(level)) return 'Cấp đai thi ${examLevelName(level)} không cao hơn $belt.';
        return null;
      }

      final error = problem();
      out.add(ExamEntryImportRow(
        row: n,
        name: who,
        birthYear: y,
        gender: g,
        currentBelt: belt,
        targetBelt: level,
        athleteId: profile?.id,
        error: error,
        notes: notes,
      ));
    }
    return out;
  }
  return null;
}

/// Lower case without accents, words separated by one space.
String _fold(String s) {
  const accents = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  const plain = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final buf = StringBuffer();
  for (final ch in composeVi(s.toLowerCase()).split('')) {
    final i = accents.indexOf(ch);
    buf.write(i >= 0 ? plain[i] : ch);
  }
  return buf.toString().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();
}
