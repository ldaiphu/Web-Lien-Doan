import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the judges average into one mark per part', () {
    final judges = [
      {ExamPart.kata: const ExamMark.score(7), ExamPart.kumite: const ExamMark.verdict(true)},
      {ExamPart.kata: const ExamMark.score(8), ExamPart.kumite: const ExamMark.verdict(false)},
      {ExamPart.kata: const ExamMark.score(6.5), ExamPart.kumite: const ExamMark.verdict(true), ExamPart.kihon: const ExamMark.score(4)},
    ];
    final m = averageJudgeMarks(judges);
    expect(m[ExamPart.kata], const ExamMark.score(7.17), reason: '(7 + 8 + 6.5) / 3, two decimals');
    expect(m[ExamPart.kumite], const ExamMark.verdict(true), reason: 'two Đạt against one');
    expect(m[ExamPart.kihon], const ExamMark.score(4), reason: 'only the judge who marked it counts');
    expect(m.containsKey(ExamPart.waza), isFalse);
    expect(averageJudgeMarks([
      {ExamPart.waza: const ExamMark.verdict(true)},
      {ExamPart.waza: const ExamMark.verdict(false)},
    ])[ExamPart.waza], const ExamMark.verdict(false), reason: 'a tie does not pass');
    expect(averageJudgeMarks([
      {ExamPart.waza: const ExamMark.verdict(false)},
      {ExamPart.waza: const ExamMark.score(6)},
    ])[ExamPart.waza], const ExamMark.score(6), reason: 'scores win over verdicts');
  });

  test('most judges decide Đạt or Không đạt; a tie or none leaves it to the marks', () {
    expect(judgesVerdict([true, true, false]), ExamResult.passed);
    expect(judgesVerdict([false, false, true]), ExamResult.failed);
    expect(judgesVerdict([true, false]), isNull);
    expect(judgesVerdict(const []), isNull);
  });

  test('a judge sheet and a link read from the server', () {
    final s = ExamJudgeSheet.fromJson({
      'judge': 2,
      'judge_name': 'Ông A',
      'judges': 3,
      'expires_at': '2027-01-03T17:00:00Z',
      'open': true,
      'exam': {'id': 'x1', 'name': 'Thi đai', 'exam_date': '2027-01-03', 'location': 'Nhà thi đấu'},
      'entries': [
        {'id': 'e1', 'exam_id': 'x1', 'club_id': 'c1', 'full_name': 'Nguyễn An', 'birth_year': 2014, 'target_belt': 'Đai vàng'},
      ],
      'clubs': {'c1': 'CLB Mẫu'},
      'marks': {
        'e1': {'kata': 7.5, 'kumite': 'dat'},
      },
      'verdicts': {'e1': false},
    });
    expect(s.verdicts, {'e1': false});
    expect(s.judgeLabel, 'Giám khảo 2 · Ông A');
    expect(s.entries.single.fullName, 'Nguyễn An');
    expect(s.marks['e1']![ExamPart.kata], const ExamMark.score(7.5));
    expect(s.marks['e1']![ExamPart.kumite], const ExamMark.verdict(true));
    expect(examMarksToJson(s.marks['e1']!), {'kata': 7.5, 'kumite': 'dat'});
    final l = ExamJudgeLink.fromJson({'exam_id': 'x1', 'judge': 1, 'judge_name': '', 'token': 't', 'expires_at': '2027-01-03T17:00:00Z'});
    expect(l.label, 'Giám khảo 1');
    expect(l.parts, kAllExamParts, reason: 'links from before the parts mark everything');
  });

  test('judge parts read and write in the usual order, none meaning every part', () {
    expect(examPartsFromJson(['the_luc', 'kata']), {ExamPart.kata, ExamPart.fitness});
    expect(examPartsFromJson(const []), kAllExamParts);
    expect(examPartsFromJson(null), kAllExamParts);
    expect(examPartsToJson({ExamPart.fitness, ExamPart.kata}), ['kata', 'the_luc']);
    final s = ExamJudgeSheet.fromJson({
      'judge': 2,
      'expires_at': '2027-01-03T17:00:00Z',
      'parts': ['kumite'],
      'exam': {'id': 'x1', 'name': 'Thi'},
    });
    expect(s.parts, {ExamPart.kumite});
  });
}
