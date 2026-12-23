import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const row = ExamMarks(entryId: 'e', examId: 'x');

  test('scores are read with a comma or a dot, from 0 to 10', () {
    expect(ExamMark.parseScore(' 7,5 '), 7.5);
    expect(ExamMark.parseScore('10'), 10);
    expect(ExamMark.parseScore('0'), 0);
    for (final t in ['', '10,5', '11', '-1', 'a', '7,', '7,555']) {
      expect(ExamMark.parseScore(t), isNull, reason: t);
    }
    expect(const ExamMark.score(7.5).label, '7,5');
    expect(const ExamMark.score(8).label, '8');
  });

  test('5 passes, and every marked part has to pass', () {
    expect(row.result, ExamResult.pending);
    final ok = row.withMark(ExamPart.kata, const ExamMark.score(5)).withMark(ExamPart.kumite, const ExamMark.verdict(true));
    expect(ok.result, ExamResult.passed);
    expect(ok.withMark(ExamPart.waza, const ExamMark.score(4.9)).result, ExamResult.failed);
    expect(ok.withMark(ExamPart.waza, const ExamMark.verdict(false)).result, ExamResult.failed);
    expect(ok.withChosen(ExamResult.top).result, ExamResult.top);
    expect(ok.withMark(ExamPart.kata, null).withMark(ExamPart.kumite, null).graded, isFalse);
  });

  test('a row survives the trip to the database', () {
    final r = row
        .withMark(ExamPart.fitness, const ExamMark.verdict(false))
        .withMark(ExamPart.kata, const ExamMark.score(6.5))
        .withChosen(ExamResult.runnerUp)
        .withNote(' tốt ');
    expect(r.toJson(), {
      'entry_id': 'e',
      'exam_id': 'x',
      'marks': {'kata': 6.5, 'the_luc': 'khong_dat'},
      'result': 'runner_up',
      'note': 'tốt',
    });
    expect(ExamMarks.fromJson(r.toJson()).sameAs(r), isTrue);
    expect(r.summary, 'Kata 6,5 · Thể lực Không đạt · Ghi chú: tốt');
  });
}
