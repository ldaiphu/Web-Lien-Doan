/// Reading a belt exam's details from the federation's decision ("Quyết định thành lập Ban giám khảo
/// kỳ thi lên đai tại …", the paper the office issues for a club's exam), so the office opening the
/// exam for a club that sent its request on paper only checks the fields. It reads the text of the
/// PDF or Word file; a scan without text gives nothing.
library;

import 'club_people.dart' show nameKey;
import 'federation_models.dart';
import 'vi_text.dart';
import 'vn_places.dart';

/// What a decision says about its exam. Every field is null (or empty) when the text does not say it.
class ExamDecisionInfo {
  /// "110/QĐ-LĐKRT".
  final String? decisionNo;
  final DateTime? decisionDate;
  final DateTime? examDate;

  /// "HH:MM", 24 hours.
  final String? examTime;
  final String? location;

  /// One of [kLamDongCommunes].
  final String? commune;

  /// The club as the decision names it ("Câu lạc bộ Karate xã Quảng Tín"), and the id of the club it
  /// matches, when exactly one does.
  final String? clubName;
  final String? clubId;

  /// "02/TTr-CLB" and its date, the club's request the decision quotes.
  final String? requestNo;
  final DateTime? requestDate;

  final List<ExamJudge> judges;

  const ExamDecisionInfo({
    this.decisionNo,
    this.decisionDate,
    this.examDate,
    this.examTime,
    this.location,
    this.commune,
    this.clubName,
    this.clubId,
    this.requestNo,
    this.requestDate,
    this.judges = const [],
  });

  bool get isEmpty => decisionNo == null && examDate == null && location == null && clubName == null && judges.isEmpty;
}

/// Reads [text]; [clubs] are (id, name) of the federation's clubs to match the organizer against.
ExamDecisionInfo readExamDecision(String text, {Iterable<(String, String)> clubs = const []}) {
  final t = composeVi(text).replaceAll(RegExp(r'[ \t\u00a0]+'), ' ');
  // one line for the clauses that wrap
  final flat = t.replaceAll(RegExp(r'\s*\n\s*'), ' ');

  final no = RegExp(r'Số\s*:\s*([0-9]+\s*/\s*QĐ[\-–][A-ZĐ\-]+)', caseSensitive: false).firstMatch(flat)?.group(1);
  final decisionNo = no?.replaceAll(RegExp(r'\s+'), '').replaceAll('–', '-');

  final signed = RegExp(r'ngày\s+(\d{1,2})\s+tháng\s+(\d{1,2})\s+năm\s+(\d{4})', caseSensitive: false).firstMatch(flat);
  final decisionDate = signed == null ? null : _date(signed[3]!, signed[2]!, signed[1]!);

  // "Thời gian: 08h00 ngày 10/01/2027 (Chủ nhật)", also "8 giờ 00", "lúc 7h30"
  final when = RegExp(
    r'Thời gian\s*:?\s*(?:lúc\s*)?(\d{1,2})\s*(?:h|giờ|g|:)\s*(\d{2})?\s*(?:phút\s*)?,?\s*(?:ngày\s*)?(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})',
    caseSensitive: false,
  ).firstMatch(flat);
  String? examTime;
  DateTime? examDate;
  if (when != null) {
    final h = int.parse(when[1]!), m = int.tryParse(when[2] ?? '0') ?? 0;
    if (h < 24 && m < 60) examTime = '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    examDate = _date(when[5]!, when[4]!, when[3]!);
  } else {
    final day = RegExp(r'Thời gian\s*:?[^0-9]{0,20}(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})', caseSensitive: false).firstMatch(flat);
    if (day != null) examDate = _date(day[3]!, day[2]!, day[1]!);
  }

  // "Điều 2. Thời gian, địa điểm:" heads the article: the place is the line that names only it
  final place = RegExp(r'(?<!,\s?)Địa điểm\s*:\s*(.+?)(?=\s*(?:Điều\s+\d|$))', caseSensitive: false)
      .allMatches(flat)
      .map((m) => m.group(1)!)
      .where((v) => !RegExp('thời gian', caseSensitive: false).hasMatch(v))
      .firstOrNull;
  final location = place?.trim().replaceAll(RegExp(r'[.;,]+$'), '');

  // the commune of the subject line ("… kỳ thi lên đai tại xã Quảng Tín"), else of the place
  String? commune;
  for (final source in [
    RegExp(r'kỳ thi (?:lên|thăng) đai tại\s+(.+?)(?=\s+(?:gồm|CHỦ TỊCH|Căn cứ|Điều\s+\d|\d+\s*\.)|\s*$)', caseSensitive: false).firstMatch(flat)?.group(1),
    location,
  ]) {
    commune ??= source == null ? null : _commune(source);
  }

  final request = RegExp(
    r'Tờ trình số\s*([0-9]+\s*/\s*TTr[\-–][A-Z]+)\s*(?:ngày\s*(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4}))?',
    caseSensitive: false,
  ).firstMatch(flat);
  final clubName = RegExp(r'của\s+((?:Câu lạc bộ|CLB)\s+.+?)\s+về việc', caseSensitive: false).firstMatch(flat)?.group(1)?.trim() ??
      RegExp(r'[-–]\s*((?:Câu lạc bộ|CLB)\s+[^;\n]+?)\s*;', caseSensitive: false).firstMatch(t)?.group(1)?.trim();
  final clubId = clubName == null ? null : _club(clubName, clubs);

  final judges = <ExamJudge>[];
  final row = RegExp(
    r'\d+\s*\.\s*(Ông|Bà)\s*:?\s*(.+?)\s+Chức vụ\s*:\s*(.+?)\s+(Phó trưởng ban|Trưởng ban|Phó ban|Ủy viên|Uỷ viên|Thư ký)(?=\s|;|,|\.|$)',
    caseSensitive: false,
  );
  for (final m in row.allMatches(flat)) {
    final role = switch (_fold(m[4]!)) {
      'truong ban' => 'Trưởng ban',
      'pho truong ban' || 'pho ban' => 'Phó ban',
      'thu ky' => 'Thư ký',
      _ => 'Ủy viên',
    };
    judges.add(ExamJudge(
      salutation: _fold(m[1]!) == 'ba' ? 'Bà' : 'Ông',
      name: m[2]!.trim(),
      position: m[3]!.trim(),
      role: role,
    ));
    if (judges.length == 15) break;
  }

  return ExamDecisionInfo(
    decisionNo: decisionNo,
    decisionDate: decisionDate,
    examDate: examDate,
    examTime: examTime,
    location: location == null || location.isEmpty ? null : location,
    commune: commune,
    clubName: clubName,
    clubId: clubId,
    requestNo: request?.group(1)?.replaceAll(RegExp(r'\s+'), '').replaceAll('–', '-'),
    requestDate: request?.group(2) == null ? null : _date(request![4]!, request[3]!, request[2]!),
    judges: judges,
  );
}

DateTime? _date(String y, String m, String d) {
  final year = int.parse(y), month = int.parse(m), day = int.parse(d);
  if (month < 1 || month > 12 || day < 1 || day > 31 || year < 2000 || year > 2100) return null;
  final date = DateTime(year, month, day);
  return date.month == month ? date : null;
}

/// The commune of [kLamDongCommunes] that [text] names ("xã Quảng Tín", "Phường Xuân Hương").
String? _commune(String text) {
  final f = _fold(text);
  String? best;
  for (final c in kLamDongCommunes) {
    // "Phường Xuân Hương - Đà Lạt" is also written without its town
    final full = _fold(c);
    final short = _fold(c.split(' - ').first);
    if (RegExp('(^| )${RegExp.escape(short)}( |\$)').hasMatch(f) || f.contains(full)) {
      if (best == null || short.length > _fold(best.split(' - ').first).length) best = c;
    }
  }
  return best;
}

/// The id of the one club whose name, without "Câu lạc bộ" / "CLB" / "Karate", is the same as
/// [name]'s; else the one containing it.
String? _club(String name, Iterable<(String, String)> clubs) {
  String key(String s) => nameKey(_fold(s).replaceAll(RegExp(r'\b(cau lac bo|clb|karate|karatedo)\b'), ' '));
  final k = key(name);
  if (k.isEmpty) return null;
  final same = [for (final (id, n) in clubs) if (key(n) == k) id];
  if (same.length == 1) return same.single;
  if (same.length > 1) return null;
  final near = [for (final (id, n) in clubs) if (key(n).isNotEmpty && (key(n).contains(k) || k.contains(key(n)))) id];
  return near.length == 1 ? near.single : null;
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
