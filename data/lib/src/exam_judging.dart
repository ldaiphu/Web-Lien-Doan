/// "Link cho giám khảo": each judge of a belt exam marks on a tablet or phone without an account, and
/// the club's "Bảng chấm thi" takes the average of the judges.
library;

import 'exam_groups.dart';
import 'exam_marks.dart';
import 'federation_models.dart';

/// One judge's link of an exam.
class ExamJudgeLink {
  final String examId;

  /// 1, 2 … in the order of the judging board.
  final int judge;
  final String judgeName;
  final String token;
  final DateTime expiresAt;

  /// The parts this judge marks; every part unless the club gave fewer.
  final Set<ExamPart> parts;

  const ExamJudgeLink({
    required this.examId,
    required this.judge,
    this.judgeName = '',
    required this.token,
    required this.expiresAt,
    this.parts = kAllExamParts,
  });

  bool get active => expiresAt.isAfter(DateTime.now());

  /// "Giám khảo 2 · Ông Nguyễn Văn A".
  String get label => ['Giám khảo $judge', if (judgeName.trim().isNotEmpty) judgeName.trim()].join(' · ');

  factory ExamJudgeLink.fromJson(Map<String, dynamic> j) => ExamJudgeLink(
        examId: j['exam_id'] as String,
        judge: (j['judge'] as num).toInt(),
        judgeName: (j['judge_name'] as String?) ?? '',
        token: j['token'] as String,
        expiresAt: DateTime.parse(j['expires_at'] as String).toLocal(),
        parts: examPartsFromJson(j['parts']),
      );

  ExamJudgeLink copyWith({Set<ExamPart>? parts}) =>
      ExamJudgeLink(examId: examId, judge: judge, judgeName: judgeName, token: token, expiresAt: expiresAt, parts: parts ?? this.parts);
}

const kAllExamParts = {ExamPart.kata, ExamPart.waza, ExamPart.kumite, ExamPart.kihon, ExamPart.fitness};

/// Parts from ["kata", "the_luc"]; none or nothing known gives every part.
Set<ExamPart> examPartsFromJson(Object? j) {
  final names = j is List ? {for (final x in j) '$x'} : const <String>{};
  final parts = {for (final p in ExamPart.values) if (names.contains(p.value)) p};
  return parts.isEmpty ? kAllExamParts : parts;
}

/// In the order of ExamPart.values.
List<String> examPartsToJson(Set<ExamPart> parts) => [for (final p in ExamPart.values) if (parts.contains(p)) p.value];

/// Parsed marks of one candidate ({"kata": 7.5, "kumite": "dat"}).
Map<ExamPart, ExamMark> examMarksFromJson(Object? j) {
  final m = j is Map ? j : const {};
  return {for (final p in ExamPart.values) p: ?ExamMark.fromJson(m[p.value])};
}

Map<String, Object> examMarksToJson(Map<ExamPart, ExamMark> marks) => {
      for (final MapEntry(:key, :value) in marks.entries) key.value: value.toJson(),
    };

/// What a judge's link opens: the exam, its candidates and this judge's own marks.
class ExamJudgeSheet {
  final int judge;
  final String judgeName;

  /// How many judges the club opened links for.
  final int judges;
  final DateTime expiresAt;

  /// False once the club sent its sheet or the results deadline passed: the marks only show.
  final bool open;
  final String examId;
  final String examName;
  final DateTime? examDate;
  final String location;
  final List<BeltExamEntry> entries;

  /// Club names by id.
  final Map<String, String> clubs;

  /// This judge's marks, by entry id.
  final Map<String, Map<ExamPart, ExamMark>> marks;
  final ExamGrouping groups;

  /// This judge's verdict, "Đạt" (true) or "Không đạt", by entry id.
  final Map<String, bool> verdicts;

  /// The parts this judge marks.
  final Set<ExamPart> parts;

  const ExamJudgeSheet({
    required this.judge,
    this.judgeName = '',
    this.judges = 1,
    required this.expiresAt,
    this.open = true,
    required this.examId,
    required this.examName,
    this.examDate,
    this.location = '',
    this.entries = const [],
    this.clubs = const {},
    this.marks = const {},
    this.groups = const ExamGrouping(),
    this.verdicts = const {},
    this.parts = kAllExamParts,
  });

  String get judgeLabel => ['Giám khảo $judge', if (judgeName.trim().isNotEmpty) judgeName.trim()].join(' · ');

  factory ExamJudgeSheet.fromJson(Map<String, dynamic> j) {
    final exam = (j['exam'] as Map).cast<String, dynamic>();
    return ExamJudgeSheet(
      judge: (j['judge'] as num).toInt(),
      judgeName: (j['judge_name'] as String?) ?? '',
      judges: (j['judges'] as num?)?.toInt() ?? 1,
      expiresAt: DateTime.parse(j['expires_at'] as String).toLocal(),
      open: j['open'] == true,
      examId: exam['id'] as String,
      examName: (exam['name'] as String?) ?? '',
      examDate: exam['exam_date'] == null ? null : DateTime.parse(exam['exam_date'] as String),
      location: (exam['location'] as String?) ?? '',
      entries: [for (final e in (j['entries'] as List? ?? const [])) BeltExamEntry.fromJson((e as Map).cast<String, dynamic>())],
      clubs: {for (final MapEntry(:key, :value) in ((j['clubs'] as Map?) ?? const {}).entries) '$key': '$value'},
      marks: {for (final MapEntry(:key, :value) in ((j['marks'] as Map?) ?? const {}).entries) '$key': examMarksFromJson(value)},
      groups: ExamGrouping.fromJson(j['groups']),
      parts: examPartsFromJson(j['parts']),
      verdicts: {
        for (final MapEntry(:key, :value) in ((j['verdicts'] as Map?) ?? const {}).entries)
          if (value is bool) '$key': value,
      },
    );
  }
}

/// Each judge's parts: those of their link, or, once it is closed, the parts they marked for somebody.
Map<int, Set<ExamPart>> examJudgeParts(List<ExamJudgeLink> links, Map<String, Map<int, Map<ExamPart, ExamMark>>> marks) {
  final linked = {for (final l in links) l.judge: l.parts};
  final closed = <int, Set<ExamPart>>{};
  for (final byJudge in marks.values) {
    for (final MapEntry(key: judge, value: m) in byJudge.entries) {
      if (!linked.containsKey(judge)) closed.putIfAbsent(judge, () => {}).addAll(m.keys);
    }
  }
  return {...linked, ...closed};
}

/// The parts no judge marks: the club types them itself.
Set<ExamPart> examOwnParts(Map<int, Set<ExamPart>> judges) => {
      for (final p in ExamPart.values) if (!judges.values.any((parts) => parts.contains(p))) p,
    };

/// The candidates every judge has finished: each with the parts given to them ([judges]) and a verdict.
Set<String> examJudgesFinished(
  Map<String, Map<int, Map<ExamPart, ExamMark>>> marks,
  Map<String, Map<int, bool>> verdicts,
  Map<int, Set<ExamPart>> judges,
) =>
    {
      for (final MapEntry(key: entry, value: byJudge) in marks.entries)
        if (judges.entries.every((j) => verdicts[entry]?[j.key] != null && j.value.every((p) => byJudge[j.key]?[p] != null))) entry,
    };

/// The judges' verdicts of a candidate, each for the parts that judge marks ([judges]): "Không đạt" when most
/// judges of some part say so, else "Đạt". Judges who all mark every part so decide by their majority. Null when
/// the judges of a part are evenly split or no judge gave a verdict (the result then follows the marks).
ExamResult? judgesVerdict(Map<int, bool> verdicts, Map<int, Set<ExamPart>> judges) {
  var split = verdicts.isEmpty;
  for (final p in ExamPart.values) {
    final votes = [for (final MapEntry(key: j, value: v) in verdicts.entries) if ((judges[j] ?? kAllExamParts).contains(p)) v];
    final no = votes.where((v) => !v).length, yes = votes.length - no;
    if (no > yes) return ExamResult.failed;
    if (no == yes && no > 0) split = true;
  }
  return split ? null : ExamResult.passed;
}

/// [row] with what the judges gave: their average in the parts they mark, the club's own marks in the others,
/// and their verdict. Where the club has parts of its own, its marks count too: a verdict that says the same as
/// the marks is not kept, and "Đạt" gives way to a part the club failed.
ExamMarks examRowFromJudges(
  ExamMarks row, {
  Map<int, Map<ExamPart, ExamMark>> marks = const {},
  Map<int, bool> verdicts = const {},
  required Map<int, Set<ExamPart>> judges,
}) {
  final own = examOwnParts(judges), average = averageJudgeMarks(marks.values);
  final filled = ExamMarks(
    entryId: row.entryId,
    examId: row.examId,
    marks: {for (final p in ExamPart.values) p: ?(own.contains(p) ? row.marks[p] : average[p])},
    note: row.note,
  );
  final verdict = judgesVerdict(verdicts, judges);
  final byMarks = own.isNotEmpty && (verdict == filled.computed || own.any((p) => filled.marks[p]?.passes == false));
  return byMarks ? filled : filled.withChosen(verdict);
}

/// The judges' marks of a candidate merged into one per part: the average of the scores, rounded to
/// two decimals; a part marked only "Đạt" / "Không đạt" passes when more judges say "Đạt" than "Không
/// đạt" (a tie does not pass). A part with both scores and verdicts takes the scores. Parts no judge
/// marked stay blank.
Map<ExamPart, ExamMark> averageJudgeMarks(Iterable<Map<ExamPart, ExamMark>> judges) {
  final out = <ExamPart, ExamMark>{};
  for (final p in ExamPart.values) {
    final marks = [for (final j in judges) ?j[p]];
    if (marks.isEmpty) continue;
    final scores = [for (final m in marks) ?m.score];
    if (scores.isNotEmpty) {
      final avg = scores.reduce((a, b) => a + b) / scores.length;
      out[p] = ExamMark.score((avg * 100).round() / 100);
    } else {
      final yes = marks.where((m) => m.passes).length;
      out[p] = ExamMark.verdict(yes > marks.length - yes);
    }
  }
  return out;
}
