/// "Chia nhóm thi": the candidates of a belt exam in groups of one level, each with a number (số báo
/// danh), on one or more mats. What the grading lists, the judges and the result screen go by.
library;

import 'belts.dart';
import 'federation_models.dart';

/// A candidate's place: the exam entry and the number called out.
class ExamSeat {
  final String entryId;
  final int number;

  const ExamSeat(this.entryId, this.number);
}

class ExamGroup {
  /// 1, 2 … in the order they are called.
  final int no;
  final String level;
  final int mat;
  final List<ExamSeat> seats;

  const ExamGroup({required this.no, required this.level, this.mat = 1, this.seats = const []});

  ExamGroup _with({int? no, int? mat, List<ExamSeat>? seats}) =>
      ExamGroup(no: no ?? this.no, level: level, mat: mat ?? this.mat, seats: seats ?? this.seats);
}

const kMinGroupSize = 2;
const kMaxGroupSize = 20;
const kMaxExamMats = 6;

class ExamGrouping {
  final int size;
  final int mats;
  final List<ExamGroup> groups;

  const ExamGrouping({this.size = 6, this.mats = 1, this.groups = const []});

  /// Groups of at most [size] within a level, lowest belt first, close ages together and as even as
  /// they can be (20 in sixes are 5, 5, 5, 5: nobody is left alone when the level has more).
  factory ExamGrouping.divide(List<BeltExamEntry> entries, {int size = 6, int mats = 1}) {
    size = size.clamp(kMinGroupSize, kMaxGroupSize);
    mats = mats.clamp(1, kMaxExamMats);
    final levels = <String, List<BeltExamEntry>>{};
    for (final e in entries) {
      if (e.id != null) levels.putIfAbsent(e.targetBelt, () => []).add(e);
    }
    int rank(String level) => examLevelIndex(level) < 0 ? kExamTargetBelts.length : examLevelIndex(level);
    final order = levels.keys.toList()
      ..sort((a, b) => rank(a) != rank(b) ? rank(a).compareTo(rank(b)) : a.compareTo(b));
    final groups = <ExamGroup>[];
    var number = 0;
    for (final level in order) {
      final list = levels[level]!
        ..sort((a, b) {
          final age = b.birthYear.compareTo(a.birthYear);
          if (age != 0) return age;
          final name = a.fullName.compareTo(b.fullName);
          return name != 0 ? name : a.id!.compareTo(b.id!);
        });
      final count = (list.length / size).ceil();
      var at = 0;
      for (var i = 0; i < count; i++) {
        final n = list.length ~/ count + (i < list.length % count ? 1 : 0);
        groups.add(ExamGroup(
          no: groups.length + 1,
          level: level,
          mat: groups.length % mats + 1,
          seats: [for (final e in list.sublist(at, at += n)) ExamSeat(e.id!, ++number)],
        ));
      }
    }
    return ExamGrouping(size: size, mats: mats, groups: groups);
  }

  bool get isEmpty => groups.isEmpty;

  ExamGroup? groupOf(String? entryId) => groups.where((g) => g.seats.any((s) => s.entryId == entryId)).firstOrNull;
  int? numberOf(String? entryId) => groupOf(entryId)?.seats.firstWhere((s) => s.entryId == entryId).number;

  /// The group called after [no] on the same mat.
  ExamGroup? after(int no) {
    final now = groups.where((g) => g.no == no).firstOrNull;
    return now == null ? null : groups.where((g) => g.no > no && g.mat == now.mat && g.seats.isNotEmpty).firstOrNull;
  }

  ExamGrouping _with(List<ExamGroup> groups) => ExamGrouping(size: size, mats: mats, groups: groups);

  /// Brought up to date with the candidates: who left is taken out, who came late gets the next number
  /// in the smallest group of their level. Printed groups and numbers stay as they are.
  ExamGrouping synced(List<BeltExamEntry> entries) {
    if (isEmpty) return this;
    final known = {for (final e in entries) ?e.id};
    final list = [
      for (final g in groups) g._with(seats: [for (final s in g.seats) if (known.contains(s.entryId)) s]),
    ];
    final seated = {for (final g in list) for (final s in g.seats) s.entryId};
    var number = groups.expand((g) => g.seats).fold(0, (n, s) => s.number > n ? s.number : n);
    // in a fixed order, so every device gives them the same numbers before they are saved
    final late = [for (final e in entries) if (e.id != null && !seated.contains(e.id)) e]..sort((a, b) => a.id!.compareTo(b.id!));
    for (final e in late) {
      final seat = ExamSeat(e.id!, ++number);
      var at = -1;
      for (var i = 0; i < list.length; i++) {
        final n = list[i].seats.length;
        // one over the size is better than somebody alone
        if (list[i].level == e.targetBelt && n <= size && (at < 0 || n < list[at].seats.length)) at = i;
      }
      if (at < 0) {
        final load = [for (var m = 1; m <= mats; m++) list.where((g) => g.mat == m).length];
        final mat = load.indexOf(load.reduce((a, b) => a < b ? a : b)) + 1;
        list.add(ExamGroup(no: list.length + 1, level: e.targetBelt, mat: mat, seats: [seat]));
      } else {
        list[at] = list[at]._with(seats: [...list[at].seats, seat]);
      }
    }
    return _with(list);
  }

  /// Moves a candidate, number and all, to group [no].
  ExamGrouping moved(String entryId, int no) {
    final from = groupOf(entryId);
    if (from == null || from.no == no || !groups.any((g) => g.no == no)) return this;
    final seat = from.seats.firstWhere((s) => s.entryId == entryId);
    return _with([
      for (final g in groups)
        g.no == no
            ? g._with(seats: [...g.seats, seat]..sort((a, b) => a.number.compareTo(b.number)))
            : g._with(seats: [for (final s in g.seats) if (s.entryId != entryId) s]),
    ]);
  }

  /// Swaps group [no] with the one called before or after it; the candidates keep their numbers.
  ExamGrouping shifted(int no, {required bool up}) {
    final i = groups.indexWhere((g) => g.no == no), j = up ? i - 1 : i + 1;
    if (i < 0 || j < 0 || j >= groups.length) return this;
    final list = [...groups];
    list[i] = groups[j]._with(no: groups[i].no);
    list[j] = groups[i]._with(no: groups[j].no);
    return _with(list);
  }

  ExamGrouping onMat(int no, int mat) =>
      _with([for (final g in groups) g.no == no ? g._with(mat: mat.clamp(1, mats)) : g]);

  Map<String, dynamic> toJson() => {
        'size': size,
        'mats': mats,
        'groups': [
          for (final g in groups)
            {'no': g.no, 'level': g.level, 'mat': g.mat, 'seats': [for (final s in g.seats) {'id': s.entryId, 'n': s.number}]},
        ],
      };

  factory ExamGrouping.fromJson(Object? json) {
    if (json is! Map) return const ExamGrouping();
    return ExamGrouping(
      size: (json['size'] as num?)?.toInt() ?? 6,
      mats: (json['mats'] as num?)?.toInt() ?? 1,
      groups: [
        for (final g in (json['groups'] as List?) ?? const [])
          ExamGroup(
            no: ((g as Map)['no'] as num).toInt(),
            level: g['level'] as String,
            mat: (g['mat'] as num?)?.toInt() ?? 1,
            seats: [for (final s in (g['seats'] as List?) ?? const []) ExamSeat((s as Map)['id'] as String, (s['n'] as num).toInt())],
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ the result screen

/// One person on the result screen.
class ExamScreenPerson {
  final int? number;
  final String name;
  final int birthYear;
  final String club;
  final String level;
  final String? photo;
  final ExamResult result;

  const ExamScreenPerson({
    this.number,
    required this.name,
    required this.birthYear,
    this.club = '',
    required this.level,
    this.photo,
    required this.result,
  });

  Map<String, dynamic> toJson() => {
        'number': number, 'name': name, 'birth_year': birthYear, 'club': club, 'level': level, 'photo': photo, 'result': result.value, //
      };

  factory ExamScreenPerson.fromJson(Map<String, dynamic> j) => ExamScreenPerson(
        number: (j['number'] as num?)?.toInt(),
        name: j['name'] as String,
        birthYear: (j['birth_year'] as num).toInt(),
        club: j['club'] as String? ?? '',
        level: j['level'] as String,
        photo: j['photo'] as String?,
        result: ExamResult.parse(j['result']),
      );
}

enum ExamScreenKind { waiting, group, runnerUp, top }

/// What the big screen shows. It only ever gets what the operator sent, never the marks.
class ExamScreenFrame {
  final ExamScreenKind kind;
  final String exam;
  final String host;
  final String heading;

  /// The group that comes next, for its candidates to get ready.
  final String next;
  final List<ExamScreenPerson> people;

  const ExamScreenFrame({
    this.kind = ExamScreenKind.waiting,
    required this.exam,
    this.host = '',
    this.heading = '',
    this.next = '',
    this.people = const [],
  });

  /// A group's results, without the marks. "Thủ khoa" and "Á khoa" read "Đạt": they are kept for the
  /// end. Who did not pass is left out unless [showFailed]; who has no result yet always is.
  factory ExamScreenFrame.ofGroup({
    required String exam,
    String host = '',
    required String heading,
    String next = '',
    required List<ExamScreenPerson> people,
    bool showFailed = false,
  }) =>
      ExamScreenFrame(kind: ExamScreenKind.group, exam: exam, host: host, heading: heading, next: next, people: [
        for (final p in people)
          if (p.result.passes || (showFailed && p.result == ExamResult.failed))
            ExamScreenPerson(
              number: p.number,
              name: p.name,
              birthYear: p.birthYear,
              club: p.club,
              level: p.level,
              photo: p.photo,
              result: p.result.passes ? ExamResult.passed : ExamResult.failed,
            ),
      ]);

  Map<String, dynamic> toJson() => {
        'kind': kind.name, 'exam': exam, 'host': host, 'heading': heading, 'next': next, 'people': [for (final p in people) p.toJson()], //
      };

  factory ExamScreenFrame.fromJson(Map<String, dynamic> j) => ExamScreenFrame(
        kind: ExamScreenKind.values.byName(j['kind'] as String),
        exam: j['exam'] as String,
        host: j['host'] as String? ?? '',
        heading: j['heading'] as String? ?? '',
        next: j['next'] as String? ?? '',
        people: [for (final p in j['people'] as List) ExamScreenPerson.fromJson((p as Map).cast<String, dynamic>())],
      );
}
