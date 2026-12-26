/// Reading a belt exam's results from the grading sheet a club sends back ("Kết quả thi đai"):
/// the Excel file of "Danh sách thi đai" (or the club's own form with the same headings) with the
/// judges' marks and notes. The note gives the result: "Không đạt" (or "Rớt", "Trượt", "Hỏng",
/// "Vắng") fails, "Thủ khoa" / "Á khoa" are the honours, anything else passes. Nothing is saved
/// here: the grading window shows the results as unsaved picks for the federation to check.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'club_people.dart' show nameKey;
import 'federation_models.dart';
import 'vi_text.dart';

/// One candidate's row of a grading sheet.
class GradingRow {
  /// Row number in the sheet, as Excel shows it.
  final int row;
  final String name;
  final int? birthYear;
  final String club;
  final String note;
  final ExamResult result;

  const GradingRow({required this.row, required this.name, this.birthYear, this.club = '', this.note = '', required this.result});

  String get label => '$name${birthYear == null ? '' : ' ($birthYear)'} · dòng $row';
}

/// The result a judges' note gives. [graded] is false for a row with neither marks nor a note on
/// a sheet that has mark columns: it stays "Chờ kết quả".
ExamResult resultFromNote(String note, {bool graded = true}) {
  final text = composeVi(note.toLowerCase()).trim();
  final f = _fold(text);
  if (RegExp(r'\b(khong|ko|k|chua) dat\b').hasMatch(f) || RegExp('rớt|trượt|hỏng|vắng|bỏ thi').hasMatch(text)) {
    return ExamResult.failed;
  }
  if (RegExp(r'\bthu khoa\b').hasMatch(f)) return ExamResult.top;
  if (RegExp(r'\ba khoa\b').hasMatch(f)) return ExamResult.runnerUp;
  if (text.isEmpty && !graded) return ExamResult.pending;
  return ExamResult.passed;
}

/// The candidates of the first worksheet of an .xlsx file, from the row under the heading that
/// names "Họ và tên" and "Năm sinh". Null when the file is not an .xlsx workbook or has no such
/// heading.
List<GradingRow>? readGradingSheet(Uint8List bytes) {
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
    final year = find((h) => h.contains('nam sinh'));
    if (name == null || year == null) continue;
    final note = find((h) => h.contains('ghi chu'));
    final result = find((h) => h.contains('ket qua') || h == 'xep loai');
    final club = find((h) => h.contains('cau lac bo') || h == 'clb' || h.contains('don vi'));
    // every other heading except these is a mark (Kata, Kumite, Thể lực ...)
    final known = {
      name, year, note, result, club,
      find((h) => h == 'stt' || h == 'tt'),
      find((h) => h.contains('noi sinh') || h.contains('que quan')),
      find((h) => h.contains('cap dai') || h.contains('dai thi') || h.contains('dai du thi') || h.contains('dai hien tai')),
    };
    final marks = [for (final c in heads.keys) if (!known.contains(c) && heads[c]!.isNotEmpty) c];
    final out = <GradingRow>[];
    for (final n in rows.where((n) => n > r)) {
      final row = cells[n]!;
      final who = (row[name] ?? '').trim();
      if (who.isEmpty || _fold(who).contains('giam khao') || _fold(who).startsWith('tong')) continue;
      final text = [row[note], row[result]].whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty).join(' · ');
      final graded = marks.isEmpty || text.isNotEmpty || marks.any((c) => (row[c] ?? '').trim().isNotEmpty);
      final y = RegExp(r'(19|20)\d\d').firstMatch(row[year] ?? '')?.group(0);
      out.add(GradingRow(
        row: n,
        name: who,
        birthYear: y == null ? null : int.parse(y),
        club: club == null ? '' : (row[club] ?? '').trim(),
        note: text,
        result: resultFromNote(text, graded: graded),
      ));
    }
    return out;
  }
  return null;
}

/// What a grading sheet gave for an exam: a result per entry id, and the rows it could not place.
class GradingMatch {
  final Map<String, ExamResult> results;

  /// Rows whose name (and birth year) is on no entry.
  final List<GradingRow> unknown;

  /// Rows that fit more than one entry, or an entry another row already took.
  final List<GradingRow> doubtful;

  /// Entries no row named.
  final List<BeltExamEntry> missing;

  const GradingMatch({required this.results, required this.unknown, required this.doubtful, required this.missing});
}

/// Places [rows] on [entries]: by name (accents, case and spaces ignored), then birth year, then the
/// club's name when the sheet has a club column ([clubName] gives an entry's club).
GradingMatch matchGradingRows(List<GradingRow> rows, List<BeltExamEntry> entries, {String Function(String clubId)? clubName}) {
  final results = <String, ExamResult>{};
  final unknown = <GradingRow>[], doubtful = <GradingRow>[];
  for (final row in rows) {
    var fit = entries.where((e) => e.id != null && nameKey(e.fullName) == nameKey(row.name)).toList();
    if (fit.isEmpty) {
      unknown.add(row);
      continue;
    }
    if (fit.length > 1 && row.birthYear != null) {
      final same = fit.where((e) => e.birthYear == row.birthYear).toList();
      if (same.isNotEmpty) fit = same;
    } else if (fit.length == 1 && row.birthYear != null && fit.single.birthYear != row.birthYear) {
      // same name, another year: not this candidate
      unknown.add(row);
      continue;
    }
    if (fit.length > 1 && row.club.isNotEmpty && clubName != null) {
      final same = fit.where((e) => nameKey(clubName(e.clubId)) == nameKey(row.club)).toList();
      if (same.isNotEmpty) fit = same;
    }
    if (fit.length != 1 || results.containsKey(fit.single.id)) {
      doubtful.add(row);
      continue;
    }
    results[fit.single.id!] = row.result;
  }
  final missing = [for (final e in entries) if (e.id != null && !results.containsKey(e.id)) e];
  return GradingMatch(results: results, unknown: unknown, doubtful: doubtful, missing: missing);
}

/// Lower case without accents, words separated by one space.
String _fold(String s) {
  const accents = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  const plain = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final buf = StringBuffer();
  for (final ch in s.toLowerCase().replaceAll(RegExp('[\u0300-\u036f]'), '').split('')) {
    final i = accents.indexOf(ch);
    buf.write(i >= 0 ? plain[i] : ch);
  }
  return buf.toString().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();
}

/// Cells of the workbook's first sheet: row number to column index (0 = A) to text; numbers and
/// dates as Excel stores them (a date is its serial number). Throws when the bytes are not an .xlsx
/// workbook. Shared with the member import (`readMemberSheet`).
Map<int, Map<int, String>> xlsxFirstSheet(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  String? read(String path) {
    final f = zip.findFile(path);
    return f == null ? null : utf8.decode(f.content as List<int>, allowMalformed: true);
  }

  final sheetPath = xlsxFirstSheetPath(zip);
  final sheet = read(sheetPath);
  if (sheet == null) throw const FormatException('no worksheet');
  final shared = <String>[];
  final strings = read('xl/sharedStrings.xml');
  if (strings != null) {
    for (final m in RegExp(r'<si>(.*?)</si>', dotAll: true).allMatches(strings)) {
      shared.add(_texts(m.group(1)!));
    }
  }
  final out = <int, Map<int, String>>{};
  for (final m in RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true).allMatches(sheet)) {
    final attrs = m.group(1)!;
    final ref = RegExp(r'\br="([A-Z]+)(\d+)"').firstMatch(attrs);
    if (ref == null) continue;
    final body = m.group(2) ?? '';
    final type = RegExp(r'\bt="([^"]+)"').firstMatch(attrs)?.group(1);
    final v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body)?.group(1);
    String text;
    if (type == 'inlineStr') {
      text = _texts(body);
    } else if (type == 's') {
      final i = int.tryParse(v ?? '');
      text = i != null && i < shared.length ? shared[i] : '';
    } else {
      text = _unescape(v ?? '');
      // whole numbers read as numbers ("2015.0") print as typed
      if (type == null || type == 'n') {
        final d = double.tryParse(text);
        if (d != null && d == d.roundToDouble() && d.abs() < 1e15) text = d.toInt().toString();
      }
    }
    var col = 0;
    for (final c in ref.group(1)!.codeUnits) {
      col = col * 26 + (c - 64);
    }
    (out[int.parse(ref.group(2)!)] ??= {})[col - 1] = text;
  }
  return out;
}

/// The path of the workbook's first worksheet inside its zip.
String xlsxFirstSheetPath(Archive zip) {
  String? read(String path) {
    final f = zip.findFile(path);
    return f == null ? null : utf8.decode(f.content as List<int>, allowMalformed: true);
  }

  const usual = 'xl/worksheets/sheet1.xml';
  final workbook = read('xl/workbook.xml');
  final rels = read('xl/_rels/workbook.xml.rels');
  final firstId = workbook == null ? null : RegExp(r'<sheet\b[^>]*\br:id="([^"]+)"').firstMatch(workbook)?.group(1);
  if (firstId != null && rels != null) {
    for (final m in RegExp(r'<Relationship\b[^>]*>').allMatches(rels)) {
      final tag = m.group(0)!;
      if (RegExp('\\bId="${RegExp.escape(firstId)}"').hasMatch(tag)) {
        final target = RegExp(r'\bTarget="([^"]+)"').firstMatch(tag)?.group(1);
        if (target != null) {
          final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
          if (zip.findFile(path) != null) return path;
        }
      }
    }
  }
  return usual;
}

/// The text of a shared or inline string, without phonetic runs.
String _texts(String xml) => _unescape([
      for (final m in RegExp(r'<t(?:\s[^>]*)?>(.*?)</t>', dotAll: true).allMatches(xml.replaceAll(RegExp(r'<rPh\b.*?</rPh>', dotAll: true), '')))
        m.group(1)!,
    ].join());

String _unescape(String s) => s
    .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)))
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');
