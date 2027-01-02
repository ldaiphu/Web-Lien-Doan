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
    const all = {1: kAllExamParts, 2: kAllExamParts, 3: kAllExamParts};
    expect(judgesVerdict({1: true, 2: true, 3: false}, all), ExamResult.passed);
    expect(judgesVerdict({1: false, 2: false, 3: true}, all), ExamResult.failed);
    expect(judgesVerdict({1: true, 2: false}, all), isNull);
    expect(judgesVerdict(const {}, all), isNull);
  });

  test('with the parts shared out, one part failed by its judges is not passed', () {
    const split = {1: {ExamPart.kata, ExamPart.waza}, 2: {ExamPart.kumite}, 3: {ExamPart.kihon, ExamPart.fitness}};
    expect(judgesVerdict({1: true, 2: false, 3: true}, split), ExamResult.failed, reason: 'only judge 2 saw kumite');
    expect(judgesVerdict({1: true, 2: true, 3: true}, split), ExamResult.passed);
    expect(judgesVerdict({1: true, 3: true}, split), ExamResult.passed, reason: 'judge 2 gave none yet');
    const shared = {1: {ExamPart.kata}, 2: {ExamPart.kata}, 3: {ExamPart.kumite}};
    expect(judgesVerdict({1: true, 2: false, 3: true}, shared), isNull, reason: 'kata is evenly split');
    expect(judgesVerdict({1: true, 2: false, 3: false}, shared), ExamResult.failed, reason: 'kumite is failed whatever kata gives');
  });

  test('a candidate is finished once each judge gave their own parts and a verdict', () {
    final until = DateTime(2027, 1, 3);
    ExamJudgeLink link(int judge, Set<ExamPart> parts) =>
        ExamJudgeLink(examId: 'x1', judge: judge, token: 't$judge', expiresAt: until, parts: parts);
    final links = [link(1, {ExamPart.kata, ExamPart.waza}), link(2, {ExamPart.kumite})];
    const pass = ExamMark.score(7);
    final marks = {
      'done': {1: {ExamPart.kata: pass, ExamPart.waza: pass}, 2: {ExamPart.kumite: pass}},
      'half': {1: {ExamPart.kata: pass}, 2: {ExamPart.kumite: pass}},
      'alone': {1: {ExamPart.kata: pass, ExamPart.waza: pass}},
      'open': {1: {ExamPart.kata: pass, ExamPart.waza: pass}, 2: {ExamPart.kumite: pass}},
    };
    const verdicts = {
      'done': {1: true, 2: true},
      'half': {1: true, 2: true},
      'alone': {1: true},
      'open': {1: true},
    };
    final judges = examJudgeParts(links, marks);
    expect(judges, {1: {ExamPart.kata, ExamPart.waza}, 2: {ExamPart.kumite}});
    expect(examOwnParts(judges), {ExamPart.kihon, ExamPart.fitness});
    expect(examJudgesFinished(marks, verdicts, judges), {'done'});
    // the links closed: the parts each judge marked for somebody stand for them
    expect(examJudgeParts(const [], marks), judges);
    expect(examJudgesFinished(marks, verdicts, examJudgeParts(const [], marks)), {'done'});
    expect(examJudgesFinished(const {}, const {}, examJudgeParts(links, const {})), isEmpty);
    expect(examOwnParts(const {}), kAllExamParts, reason: 'no judge: the club types everything');
  });

  test('the sheet takes the judges\' parts and keeps what the club typed in the others', () {
    const judges = {1: {ExamPart.kata, ExamPart.waza, ExamPart.kumite, ExamPart.kihon}};
    const given = {1: {ExamPart.kata: ExamMark.score(7), ExamPart.kumite: ExamMark.score(6)}};
    ExamMarks row([Map<ExamPart, ExamMark> marks = const {}]) =>
        examRowFromJudges(ExamMarks(entryId: 'e1', examId: 'x1', marks: marks, note: 'đến muộn'), marks: given, verdicts: const {1: true}, judges: judges);
    final blank = row();
    expect(blank.marks, {ExamPart.kata: const ExamMark.score(7), ExamPart.kumite: const ExamMark.score(6)});
    expect(blank.result, ExamResult.passed);
    expect(blank.note, 'đến muộn');
    expect(blank.withMark(ExamPart.fitness, const ExamMark.score(3)).result, ExamResult.failed, reason: 'marked by the club afterwards');
    final failed = row({ExamPart.fitness: const ExamMark.score(3), ExamPart.kata: const ExamMark.score(2)});
    expect(failed.marks[ExamPart.fitness], const ExamMark.score(3), reason: 'no judge marks it');
    expect(failed.marks[ExamPart.kata], const ExamMark.score(7), reason: 'the judges\' mark replaces the one typed');
    expect(failed.result, ExamResult.failed);
    // every part with the judges: their verdict stands, also against the marks
    final strict = examRowFromJudges(const ExamMarks(entryId: 'e1', examId: 'x1'),
        marks: given, verdicts: const {1: false}, judges: const {1: kAllExamParts});
    expect(strict.result, ExamResult.failed);
    expect(strict.chosen, ExamResult.failed);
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
