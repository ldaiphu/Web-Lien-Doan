/// "Bảng chấm thi": the judges' marks of a belt exam, typed in by the club that held it from the
/// signed paper sheet. They only propose results; the federation decides in "Chấm kết quả".
library;

import 'federation_models.dart';

/// Lowest score that passes, on a scale of [kExamMaxScore].
const double kExamPassScore = 5;
const double kExamMaxScore = 10;

/// Parts of a belt exam, in the order of the paper sheet.
enum ExamPart {
  kata('kata', 'Kata'),
  waza('waza', 'Waza'),
  kumite('kumite', 'Kumite'),
  kihon('kihon', 'Kihon'),
  fitness('the_luc', 'Thể lực');

  final String value;
  final String label;

  const ExamPart(this.value, this.label);
}

/// One judged part: a score, or only "Đạt" / "Không đạt", as the board chose to mark it.
class ExamMark {
  /// Null when the part is marked without a score.
  final double? score;
  final bool passes;

  const ExamMark.score(double this.score) : passes = score >= kExamPassScore;
  const ExamMark.verdict(this.passes) : score = null;

  /// "7", "7,5", "Đạt", "Không đạt".
  String get label => switch (score) {
        null => passes ? 'Đạt' : 'Không đạt',
        final s => scoreText(s),
      };

  Object toJson() => score ?? (passes ? 'dat' : 'khong_dat');

  static ExamMark? fromJson(Object? v) => switch (v) {
        num n => ExamMark.score(n.toDouble()),
        'dat' => const ExamMark.verdict(true),
        'khong_dat' => const ExamMark.verdict(false),
        _ => null,
      };

  static String scoreText(double s) => (s == s.roundToDouble() ? '${s.toInt()}' : '$s').replaceAll('.', ',');

  /// A typed score from 0 to 10 with at most two decimals ("7", "7,5", "7.25"), null when it is none.
  static double? parseScore(String text) {
    final t = text.trim().replaceAll(',', '.');
    if (!RegExp(r'^\d{1,2}(\.\d{1,2})?$').hasMatch(t)) return null;
    final v = double.parse(t);
    return v > kExamMaxScore ? null : v;
  }

  @override
  bool operator ==(Object other) => other is ExamMark && other.score == score && other.passes == passes;

  @override
  int get hashCode => Object.hash(score, passes);
}

/// The marks of one candidate.
class ExamMarks {
  final String entryId;
  final String examId;
  final Map<ExamPart, ExamMark> marks;

  /// Chosen by hand (Thủ khoa, vắng …); null = worked out from the marks.
  final ExamResult? chosen;
  final String note;

  const ExamMarks({required this.entryId, required this.examId, this.marks = const {}, this.chosen, this.note = ''});

  /// Every marked part has to pass; "Chờ kết quả" while nothing is marked.
  ExamResult get computed => marks.isEmpty
      ? ExamResult.pending
      : marks.values.every((m) => m.passes)
          ? ExamResult.passed
          : ExamResult.failed;

  ExamResult get result => chosen ?? computed;
  bool get graded => result != ExamResult.pending;

  /// Average of the parts marked with a score; null without any.
  double? get average {
    final scores = [for (final m in marks.values) ?m.score];
    return scores.isEmpty ? null : scores.reduce((a, b) => a + b) / scores.length;
  }

  /// "Kata 7 · Kumite Đạt · Ghi chú: …", empty when nothing was typed.
  String get summary => [
        for (final p in ExamPart.values)
          if (marks[p] != null) '${p.label} ${marks[p]!.label}',
        if (note.trim().isNotEmpty) 'Ghi chú: ${note.trim()}',
      ].join(' · ');

  factory ExamMarks.fromJson(Map<String, dynamic> j) {
    final m = (j['marks'] as Map?) ?? const {};
    return ExamMarks(
      entryId: j['entry_id'] as String,
      examId: j['exam_id'] as String,
      marks: {
        for (final p in ExamPart.values) p: ?ExamMark.fromJson(m[p.value]),
      },
      chosen: j['result'] == null ? null : ExamResult.parse(j['result']),
      note: (j['note'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'entry_id': entryId,
        'exam_id': examId,
        'marks': {for (final MapEntry(:key, :value) in marks.entries) key.value: value.toJson()},
        'result': chosen?.value,
        'note': note.trim().isEmpty ? null : note.trim(),
      };

  ExamMarks withMark(ExamPart part, ExamMark? mark) => ExamMarks(
        entryId: entryId,
        examId: examId,
        marks: {
          for (final p in ExamPart.values) p: ?(p == part ? mark : marks[p]),
        },
        chosen: chosen,
        note: note,
      );

  ExamMarks withChosen(ExamResult? r) => ExamMarks(entryId: entryId, examId: examId, marks: marks, chosen: r, note: note);
  ExamMarks withNote(String n) => ExamMarks(entryId: entryId, examId: examId, marks: marks, chosen: chosen, note: n);

  bool sameAs(ExamMarks o) =>
      chosen == o.chosen &&
      note.trim() == o.note.trim() &&
      ExamPart.values.every((p) => marks[p] == o.marks[p]);
}

/// All marks of one exam, by entry id, and when the club sent them (null while it still works on them).
class ExamMarkSheet {
  final Map<String, ExamMarks> rows;
  final DateTime? submittedAt;

  const ExamMarkSheet({this.rows = const {}, this.submittedAt});

  bool get submitted => submittedAt != null;
}
