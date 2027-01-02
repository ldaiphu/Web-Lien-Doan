/// Reading member profiles from an Excel file ("Nhập từ Excel" on "Hồ sơ thành viên"): the first
/// worksheet, from the heading that names "Họ và tên" and "Năm sinh", with the columns of the site's
/// own member list (`athletesExport`) in any order, and the portraits placed on the rows. Each row is
/// checked and named; nothing is saved here. A row whose name and birth year match a profile of the club is left out ("Đã có hồ sơ", the
/// user's choice: no duplicates, no overwriting); only its portrait and its full birth date are added
/// when that profile has none.
library;

import 'dart:typed_data';

import 'belts.dart';
import 'club_people.dart' show nameKey;
import 'exam_result_import.dart' show xlsxFirstSheet;
import 'models.dart';
import 'vi_text.dart';
import 'xlsx_pictures.dart';

/// The headings of the template, in its order (the site's member list without STT and club).
const kMemberImportColumns = [
  'Họ và tên',
  'Năm sinh',
  'Giới tính',
  'Chức vụ',
  'Cấp đai',
  'Số chứng nhận',
  'Ngày cấp',
  'Số GCN Liên đoàn',
  'Ngày cấp GCN',
  'Điện thoại',
  'Họ tên phụ huynh',
  'Số điện thoại phụ huynh',
  'Ảnh chân dung',
];

/// Rows a file may bring at once.
const kMaxMemberImport = 500;

enum MemberImportStatus {
  /// Saved when the import runs.
  ready,

  /// A profile of the club has this name and birth year.
  existing,

  /// Something required is missing or wrong: [MemberImportRow.problems] says what.
  invalid,
}

/// One row of the file, read and checked.
class MemberImportRow {
  /// Row number in the sheet, as Excel shows it.
  final int row;
  final String fullName;
  final int? birthYear;

  /// The full birth date, when the cell gives one (else only [birthYear]).
  final DateTime? birthDate;
  final String? gender;
  final MemberPosition position;
  final String? positionOther;
  final String? beltRank;
  final String? beltCertificateNo;
  final DateTime? beltCertificateDate;
  final String? federationCertNo;
  final DateTime? federationCertDate;
  final String? phone;
  final String? parentName;
  final String? parentPhone;

  /// The portrait placed on this row, when there is exactly one.
  final SheetPicture? picture;

  /// The club's profile with this name and birth year that has no portrait yet: [picture] goes there.
  final String? portraitFor;

  /// The club's profile with this name and birth year that has no full birth date yet: [birthDate] goes there.
  final String? birthDateFor;

  /// Why the row cannot be saved (empty when it can).
  final List<String> problems;

  /// What was read loosely or left out, the row is still saved.
  final List<String> notes;
  final MemberImportStatus status;

  const MemberImportRow({
    required this.row,
    required this.fullName,
    this.birthYear,
    this.birthDate,
    this.gender,
    this.position = MemberPosition.student,
    this.positionOther,
    this.beltRank,
    this.beltCertificateNo,
    this.beltCertificateDate,
    this.federationCertNo,
    this.federationCertDate,
    this.phone,
    this.parentName,
    this.parentPhone,
    this.picture,
    this.portraitFor,
    this.birthDateFor,
    this.problems = const [],
    this.notes = const [],
    required this.status,
  });

  bool get ready => status == MemberImportStatus.ready;

  /// Its profile exists and only gets the portrait of the file.
  bool get addsPortrait => status == MemberImportStatus.existing && picture != null && portraitFor != null;

  /// Its profile exists and only gets the full birth date of the file.
  bool get addsBirthDate => status == MemberImportStatus.existing && birthDate != null && birthDateFor != null;

  /// The profile to save for [clubId].
  Athlete toAthlete(String clubId, {String? portraitPath}) => Athlete(
        clubId: clubId,
        fullName: fullName,
        birthYear: birthYear!,
        birthDate: birthDate,
        phone: phone,
        parentName: parentName,
        parentPhone: parentPhone,
        portraitPath: portraitPath,
        gender: gender,
        beltRank: beltRank,
        beltCertificateNo: beltCertificateNo,
        beltCertificateDate: beltCertificateDate,
        position: position,
        positionOther: positionOther,
        federationCertNo: federationCertNo,
        federationCertDate: federationCertDate,
      );
}

/// What a file gave: its rows, or why it could not be read.
class MemberSheet {
  final List<MemberImportRow> rows;
  final String? error;

  /// Pictures under the heading that sit on no person's row.
  final int strayPictures;

  const MemberSheet(this.rows, {this.error, this.strayPictures = 0});

  int get readyCount => rows.where((r) => r.ready).length;
}

/// Reads [bytes] as an .xlsx workbook. [existing] are the club's profiles (name and birth year are
/// compared, accents, case and spaces ignored). [compact] is a unit outside the federation, whose
/// short profile keeps no certificates. [now] gives the latest birth year allowed.
MemberSheet readMemberSheet(Uint8List bytes, {Iterable<Athlete> existing = const [], bool compact = false, DateTime? now}) {
  final Map<int, Map<int, String>> cells;
  try {
    cells = xlsxFirstSheet(bytes);
  } catch (_) {
    return const MemberSheet([], error: 'Không đọc được tệp. Hãy chọn tệp Excel .xlsx (Excel 2007 trở lên, hoặc lưu lại thành .xlsx).');
  }
  final rowNumbers = cells.keys.toList()..sort();
  for (final r in rowNumbers) {
    final heads = {for (final MapEntry(:key, :value) in cells[r]!.entries) key: _fold(value)};
    // "Họ tên phụ huynh" and "Số điện thoại phụ huynh" are not the member's own
    bool ofParent(String h) => h.contains('phu huynh');
    bool isPhone(String h) => h.contains('dien thoai') || h == 'sdt' || h.startsWith('sdt ') || h.contains('so dt');
    int? find(bool Function(String h) test, {bool parent = false}) =>
        heads.entries.where((e) => ofParent(e.value) == parent && test(e.value)).map((e) => e.key).firstOrNull;
    final name = find((h) => h.contains('ho va ten') || h.contains('ho ten') || h == 'ten');
    final year = find((h) => h.contains('nam sinh') || h.contains('ngay sinh'));
    if (name == null || year == null) continue;
    // "Ngày cấp GCN" before "Ngày cấp", "Số GCN" before "Số chứng nhận"
    final fedDate = find((h) => h.contains('ngay cap gcn') || (h.contains('ngay cap') && h.contains('lien doan')));
    final fedNo = find((h) => h.contains('gcn') && !h.contains('ngay') || h.contains('lien doan') && h.startsWith('so'));
    final cols = (
      name: name,
      year: year,
      gender: find((h) => h.contains('gioi tinh') || h == 'phai'),
      position: find((h) => h.contains('chuc vu') || h.contains('vai tro')),
      belt: find((h) => h.contains('cap dai') || h == 'dai' || h.contains('dai hien tai')),
      certNo: find((h) => (h.contains('so chung nhan') || h.contains('so giay') || h.contains('so cn')) && !h.contains('lien doan')),
      certDate: find((h) => h.contains('ngay cap') && h != heads[fedDate]),
      fedNo: fedNo,
      fedDate: fedDate,
      photo: find((h) => h == 'anh' || h == 'hinh' || h.startsWith('anh ') || h.startsWith('hinh ')),
      phone: find(isPhone),
      parentName: find((h) => !isPhone(h), parent: true),
      parentPhone: find(isPhone, parent: true),
    );
    final out = <MemberImportRow>[];
    final seen = <String>{};
    final have = <String, List<Athlete>>{};
    for (final a in existing) {
      (have['${nameKey(a.fullName)}|${a.birthYear}'] ??= []).add(a);
    }
    final pictures = <int, List<SheetPicture>>{};
    try {
      for (final p in xlsxSheetPictures(bytes)) {
        if (p.row > r) (pictures[p.row] ??= []).add(p);
      }
    } catch (_) {
      // the rows still count without their pictures
    }
    // the first row showing each picture file
    final shownOn = <String, int>{};
    final latest = (now ?? DateTime.now()).year;
    for (final n in rowNumbers.where((n) => n > r)) {
      final row = cells[n]!;
      String cell(int? c) => c == null ? '' : composeVi(row[c] ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      final who = cell(cols.name);
      if (who.isEmpty) {
        if ([cols.year, cols.gender, cols.belt, cols.phone].any((c) => cell(c).isNotEmpty)) {
          out.add(MemberImportRow(row: n, fullName: '', problems: const ['Thiếu họ và tên.'], status: MemberImportStatus.invalid));
        }
        continue;
      }
      final folded = _fold(who);
      // signatures and totals under the table
      if (folded.startsWith('tong') || folded.contains('nguoi lap') || folded.contains('xac nhan') || RegExp(r'^\d+$').hasMatch(folded)) continue;
      if (out.length >= kMaxMemberImport) break;
      final problems = <String>[], notes = <String>[];
      if (who.length < 2 || who.length > 120) problems.add('Họ và tên phải từ 2 đến 120 ký tự.');
      final yearText = cell(cols.year);
      final (birthYear, birthDate) = birthFromCell(yearText);
      if (birthYear == null) {
        problems.add(yearText.isEmpty ? 'Thiếu năm sinh.' : 'Năm sinh không đọc được: "$yearText".');
      } else if (birthYear < 1900 || birthYear > latest) {
        problems.add('Năm sinh không hợp lệ: $birthYear.');
      } else if (birthDate == null && RegExp(r'\d').allMatches(yearText).length > 4) {
        notes.add('Ngày sinh không đọc được: "$yearText", chỉ lấy năm $birthYear.');
      }
      final genderText = cell(cols.gender);
      final gender = genderFromText(genderText);
      if (genderText.isNotEmpty && gender == null) notes.add('Bỏ giới tính không đọc được: "$genderText".');
      final positionText = cell(cols.position);
      var (position, other) = positionFromText(positionText);
      if (position == MemberPosition.clubHead) {
        if (compact) {
          // the short profile of a unit outside the federation has no Trưởng CLB
          (position, other) = (MemberPosition.other, positionText);
        } else {
          problems.add('Trưởng CLB cần ảnh quyết định thành lập: thêm bằng nút "Thêm hồ sơ".');
        }
      }
      final beltText = cell(cols.belt);
      final belt = beltFromText(beltText);
      if (beltText.isNotEmpty && belt == null) notes.add('Bỏ cấp đai không đọc được: "$beltText".');
      DateTime? date(int? c, String label) {
        final text = cell(c);
        if (text.isEmpty) return null;
        final d = dateFromCell(text);
        if (d == null) notes.add('Bỏ $label không đọc được: "$text".');
        return d;
      }

      String? text(int? c, int max) {
        final t = cell(c);
        return t.isEmpty ? null : (t.length > max ? t.substring(0, max) : t);
      }

      var certNo = text(cols.certNo, 60), fedNo = text(cols.fedNo, 60);
      var certDate = date(cols.certDate, 'ngày cấp'), fedDate = date(cols.fedDate, 'ngày cấp GCN');
      if (compact && (certNo != null || certDate != null || fedNo != null || fedDate != null)) {
        notes.add('Hồ sơ đơn vị ngoài liên đoàn không lưu giấy chứng nhận.');
        certNo = fedNo = null;
        certDate = fedDate = null;
      }
      String? phoneAt(int? c, String label) {
        final digits = cell(c).replaceAll(RegExp(r'\D'), '');
        if (digits.isEmpty) return null;
        // Excel drops the leading 0 of a number typed as a number
        final p = digits.length == 9 && !digits.startsWith('0') ? '0$digits' : digits;
        if (p.length >= 8 && p.length <= 12) return p;
        notes.add('Bỏ $label không hợp lệ: "${cell(c)}".');
        return null;
      }

      final phone = phoneAt(cols.phone, 'số điện thoại');
      final key = '${nameKey(who)}|$birthYear';
      var status = problems.isEmpty ? MemberImportStatus.ready : MemberImportStatus.invalid;
      var (picture, pictureNote) = _portraitOf(pictures.remove(n) ?? const [], cols.photo);
      if (pictureNote != null) notes.add(pictureNote);
      String? portraitFor, birthDateFor;
      if (status == MemberImportStatus.ready && have.containsKey(key)) {
        status = MemberImportStatus.existing;
        final same = have[key]!;
        if (picture != null || birthDate != null) {
          if (same.length > 1) {
            notes.add('Có ${same.length} hồ sơ trùng tên và năm sinh: bổ sung trong từng hồ sơ.');
          } else if (!seen.add(key)) {
            notes.add('Trùng với một dòng phía trên, không bổ sung gì.');
          } else {
            final profile = same.single;
            if (picture != null) {
              if ((profile.portraitPath ?? '').isNotEmpty) {
                notes.add('Hồ sơ đã có ảnh chân dung, giữ ảnh đang có.');
              } else {
                portraitFor = profile.id;
              }
            }
            if (birthDate != null) {
              if (profile.birthDate == null) {
                birthDateFor = profile.id;
              } else if (profile.birthDate != birthDate) {
                notes.add('Hồ sơ đang ghi ngày sinh ${profile.birthLabel}, giữ ngày đang có.');
              }
            }
          }
          if (portraitFor == null) picture = null;
        }
      } else if (status == MemberImportStatus.ready && !seen.add(key)) {
        problems.add('Trùng với một dòng phía trên.');
        status = MemberImportStatus.invalid;
      }
      if (picture != null) {
        final first = shownOn.putIfAbsent(picture.source, () => n);
        if (first != n) notes.add('Ảnh giống hệt ảnh ở dòng $first, hãy kiểm tra lại.');
        if (picture.bytes == null) {
          notes.add('Ảnh không đọc được, hãy thêm ảnh trong hồ sơ.');
          picture = null;
          portraitFor = null;
        } else if (picture.small) {
          notes.add('Ảnh nhỏ, in thẻ có thể bị mờ.');
        }
      }
      out.add(MemberImportRow(
        row: n,
        fullName: who,
        birthYear: birthYear,
        birthDate: birthDate,
        gender: gender,
        position: position,
        positionOther: position == MemberPosition.other ? other : null,
        beltRank: belt,
        beltCertificateNo: certNo,
        beltCertificateDate: certDate,
        federationCertNo: fedNo,
        federationCertDate: fedDate,
        phone: phone,
        parentName: text(cols.parentName, 120),
        parentPhone: phoneAt(cols.parentPhone, 'số điện thoại phụ huynh'),
        picture: picture,
        portraitFor: portraitFor,
        birthDateFor: birthDateFor,
        problems: problems,
        notes: notes,
        status: status,
      ));
    }
    if (out.isEmpty) return const MemberSheet([], error: 'Tệp không có dòng nào dưới tiêu đề "Họ và tên".');
    return MemberSheet(out, strayPictures: pictures.values.fold(0, (n, p) => n + p.length));
  }
  return const MemberSheet([], error: 'Không thấy dòng tiêu đề có cột "Họ và tên" và "Năm sinh". Hãy dùng tệp mẫu.');
}

/// The portrait among the pictures of one row, and what to tell when there is a doubt. With a photo
/// column only pictures over that column count; two of them are never guessed between.
(SheetPicture?, String?) _portraitOf(List<SheetPicture> all, int? column) {
  if (all.isEmpty) return (null, null);
  final fit = column == null ? all : [for (final p in all) if (p.firstColumn <= column && column <= p.lastColumn) p];
  if (fit.isEmpty) return (null, 'Bỏ ảnh không nằm ở cột "Ảnh chân dung".');
  if (fit.length > 1) return (null, 'Dòng có ${fit.length} ảnh, không dùng ảnh nào: chỉ để một ảnh.');
  return (fit.single, fit.single.straddles ? 'Ảnh nằm lệch giữa hai dòng, hãy kiểm tra đúng người.' : null);
}

/// "Nam" / "Nữ" from what people type: "nam", "NỮ", "nu", "Female", "x" in a column is not enough.
String? genderFromText(String text) {
  final f = _fold(text);
  if (f.isEmpty) return null;
  if (f == 'nam' || f == 'm' || f == 'male' || f == 'trai') return kGenderMale;
  if (f == 'nu' || f == 'f' || f == 'female' || f == 'gai') return kGenderFemale;
  return null;
}

/// The position from its label, with or without accents; empty is "Võ sinh", anything unknown is
/// "Khác" with the text as written.
(MemberPosition, String?) positionFromText(String text) {
  final f = _fold(text);
  if (f.isEmpty || f == 'vo sinh' || f == 'vdv' || f.contains('van dong vien') || f == 'hoc vien' || f == 'hoc sinh') {
    return (MemberPosition.student, null);
  }
  if (f.contains('truong clb') || f.contains('truong cau lac bo') || f == 'chu nhiem' || f.contains('chu nhiem clb')) {
    return (MemberPosition.clubHead, null);
  }
  if (f == 'hlv' || f.contains('huan luyen vien')) return (MemberPosition.coach, null);
  if (f.contains('tro giang') || f.contains('tro ly hlv') || f == 'pho hlv') return (MemberPosition.assistant, null);
  return (MemberPosition.other, text.length > 80 ? text.substring(0, 80) : text);
}

/// A belt of [kBeltRanks] from what people type, with or without accents ("vang", "Đai xanh lá",
/// "1 dang", "Huyền đai 2 đẳng").
String? beltFromText(String text) {
  final t = composeVi(text).trim();
  if (t.isEmpty) return null;
  final known = normalizeBelt(t);
  if (known != null) return known;
  final f = _fold(t);
  final dan = RegExp(r'(\d)\s*dang|dang\s*(\d)').firstMatch(f);
  if (f.contains('huyen') || f.contains('dang') || f.contains('dai den')) {
    final n = int.tryParse(dan?.group(1) ?? dan?.group(2) ?? '');
    const names = ['nhat', 'nhi', 'tam', 'tu', 'ngu', 'luc', 'that'];
    var i = n == null ? names.indexWhere((s) => RegExp('\\b$s\\b').hasMatch(f)) : n - 1;
    if (i < 0) i = 0;
    return kBeltRanks[7 + i.clamp(0, 6)];
  }
  if (f.contains('nau')) return 'Đai nâu cấp 1';
  if (RegExp(r'\bdo\b').hasMatch(f)) return 'Đai đỏ';
  if (f.contains('xanh duong') || f.contains('xanh da troi') || f.contains('xanh lam')) return 'Đai xanh dương';
  if (f.contains('xanh la') || f.contains('xanh luc')) return 'Đai xanh lá';
  if (RegExp(r'\bcam\b').hasMatch(f)) return 'Đai cam';
  if (RegExp(r'\bvang\b').hasMatch(f)) return 'Đai vàng';
  if (RegExp(r'\btrang\b').hasMatch(f)) return 'Đai trắng';
  return null;
}

/// A date from a cell: "dd/mm/yyyy" (also with "-" or "."), "yyyy-mm-dd", or Excel's serial number.
DateTime? dateFromCell(String text) {
  final t = text.trim();
  final dmy = RegExp(r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4})$').firstMatch(t);
  if (dmy != null) return _valid(int.parse(dmy[3]!), int.parse(dmy[2]!), int.parse(dmy[1]!));
  final ymd = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(t);
  if (ymd != null) return _valid(int.parse(ymd[1]!), int.parse(ymd[2]!), int.parse(ymd[3]!));
  final serial = double.tryParse(t);
  // 1950 to 2100
  if (serial != null && serial > 18264 && serial < 73051) {
    final d = DateTime.utc(1899, 12, 30).add(Duration(days: serial.floor()));
    return DateTime(d.year, d.month, d.day);
  }
  return null;
}

DateTime? _valid(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1 || d > 31 || y < 1900 || y > 2100) return null;
  final date = DateTime(y, m, d);
  return date.month == m ? date : null;
}

/// The birth year of a cell, and the full date when it has one. A real Excel date comes as its serial
/// number, so the date is tried first: 42005 is 01/01/2015, not the year 2005.
(int?, DateTime?) birthFromCell(String text) {
  final date = dateFromCell(text.replaceAllMapped(RegExp(r'\s*([/.\-])\s*'), (m) => m[1]!));
  if (date != null) return (date.year, date);
  return (int.tryParse(RegExp(r'(?<!\d)(19|20)\d\d(?!\d)').firstMatch(text)?.group(0) ?? ''), null);
}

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
