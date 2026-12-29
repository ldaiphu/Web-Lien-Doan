import 'bracket.dart';
import 'models.dart';
import 'set_results.dart';

/// One entrant of a draw made in SET, as `xuat-so-do-SET.bat` writes it to so-do-SET.csv: CSV with
/// a header row, ';' between fields, every field in double quotes. Columns: event · category ·
/// team ("t" for a team category) · pool · pos (SET's 0-based order in the draw) · person (SET's
/// "Họ_Đệm Tên") · birth (YYYY-MM-DD) · club (SET's "Name(Short)") · team_name.
class SetDrawLine {
  final String event;
  final String category;
  final bool team;
  final int pool;
  final int pos;
  final String person;
  final int? birthYear;
  final String club;
  final String teamName;

  const SetDrawLine({
    required this.event,
    required this.category,
    this.team = false,
    this.pool = 1,
    required this.pos,
    this.person = '',
    this.birthYear,
    this.club = '',
    this.teamName = '',
  });

  /// The same names as [SetResultLine] reads them.
  SetResultLine get _names => SetResultLine(event: event, category: category, place: 1, person: person, club: club, teamName: teamName);

  String get personName => _names.personName;
  String get clubName => _names.clubName;
  String get teamLabel => _names.teamLabel;

  /// What the line names, for lists and the screen: the team, or the person and club.
  String get label => team ? teamLabel : (clubName.isEmpty ? personName : '$personName ($clubName)');

  static const List<String> columns = ['event', 'category', 'team', 'pool', 'pos', 'person', 'birth', 'club', 'team_name'];

  /// Reads the file's text. Throws a [FormatException] with a Vietnamese message when it is not
  /// that file.
  static List<SetDrawLine> parse(String text) {
    final records = SetResultLine.csvRecords(text.startsWith('\uFEFF') ? text.substring(1) : text);
    if (records.isEmpty) throw const FormatException('File trống.');
    final head = [for (final h in records.first) h.trim().toLowerCase()];
    final at = {for (final c in columns) c: head.indexOf(c)};
    if (at.values.any((i) => i < 0)) {
      throw const FormatException('Đây không phải file so-do-SET.csv do công cụ "xuat-so-do-SET.bat" tạo ra.');
    }
    String cell(List<String> r, String c) => at[c]! < r.length ? r[at[c]!].trim() : '';
    final out = <SetDrawLine>[];
    for (final r in records.skip(1)) {
      if (r.every((f) => f.trim().isEmpty)) continue;
      final pos = int.tryParse(cell(r, 'pos'));
      if (pos == null || pos < 0) continue;
      final birth = cell(r, 'birth');
      out.add(SetDrawLine(
        event: cell(r, 'event'),
        category: cell(r, 'category'),
        team: cell(r, 'team').toLowerCase() == 't',
        pool: int.tryParse(cell(r, 'pool')) ?? 1,
        pos: pos,
        person: cell(r, 'person'),
        birthYear: birth.length >= 4 ? int.tryParse(birth.substring(0, 4)) : null,
        club: cell(r, 'club'),
        teamName: cell(r, 'team_name'),
      ));
    }
    return out;
  }

  /// The events in [lines], in the order they first appear.
  static List<String> eventsOf(Iterable<SetDrawLine> lines) => {for (final l in lines) l.event}.toList();
}

/// The first round as SET draws [n] entrants: SET keeps only their order, and leaves the byes beside
/// seed 1, 2, 3… (their lines on the table, [seedLine]), the bye above the entrant. Every other
/// line takes the next entrant in SET's order, top to bottom. Returns, per line, the index in SET's
/// order, or null for a bye (checked against SET 13's sheets for 7, 9 and 12 entrants, 2026-12-29).
List<int?> setDrawLayout(int n) {
  if (n <= 0) return const [];
  final size = bracketSize(n);
  final bye = List<bool>.filled(size, false);
  var byes = size - n;
  for (var s = 1; byes > 0 && s <= size ~/ 2; s++) {
    final line = seedLine(s, size);
    if (line == null) break;
    final partner = line ^ 1;
    if (bye[partner] || bye[line]) continue;
    bye[partner] = true;
    byes--;
  }
  // tables over 32 lines have no fixed lines past seed 16: the rest from the bottom pair up
  for (var p = size ~/ 2 - 1; byes > 0 && p >= 0; p--) {
    if (bye[2 * p] || bye[2 * p + 1]) continue;
    bye[2 * p] = true;
    byes--;
  }
  var next = 0;
  return [for (final b in bye) b ? null : next++];
}

/// One category of SET's draw, matched to the site: the registration on each first-round line
/// (one member's for a team), null for a bye.
class SetDrawCategory {
  final String category;
  final List<String?> registrationIds;

  /// SET's names on each line, for the screen and the summary.
  final List<String?> labels;

  /// Entrants whose unit in SET differs from the site's (matched by name and birth year).
  final List<String> otherClub;

  const SetDrawCategory({required this.category, required this.registrationIds, required this.labels, this.otherClub = const []});

  int get entrants => registrationIds.where((r) => r != null).length;
}

/// A category of SET's draw that is not taken over, and why.
class SetDrawProblem {
  final String category;
  final String reason;

  const SetDrawProblem(this.category, this.reason);
}

/// SET's draws of one event matched to a tournament: a category is taken over only when every
/// entrant of SET is found on the site and the site has no entrant SET lacks, so the bracket shows
/// exactly SET's draw. Anything else is left in [problems], to be fixed in SET or on the site.
class SetDrawImport {
  final List<SetDrawCategory> categories;
  final List<SetDrawProblem> problems;

  const SetDrawImport._(this.categories, this.problems);

  factory SetDrawImport.of(
    Tournament t,
    Iterable<Registration> registrations,
    Iterable<SetDrawLine> lines, {
    required String Function(String clubId) unitName,
  }) {
    final m = SetEntryMatcher(t, registrations, unitName: unitName);
    final problems = <SetDrawProblem>[];
    final byCategory = <String, List<SetDrawLine>>{};
    final unknown = <String>{};
    for (final l in lines) {
      final c = m.category(l.category);
      if (c == null) {
        if (unknown.add(l.category)) problems.add(SetDrawProblem(l.category, 'Giải trên web không có nội dung này.'));
      } else {
        (byCategory[c] ??= []).add(l);
      }
    }
    final out = <SetDrawCategory>[];
    for (final MapEntry(key: category, value: drawn) in byCategory.entries) {
      final label = t.categoryLabel(category);
      if ({for (final l in drawn) l.pool}.length > 1) {
        problems.add(SetDrawProblem(label, 'SET chia nội dung này thành nhiều pool: web chưa hiện được, hãy dùng sơ đồ in của SET.'));
        continue;
      }
      final ordered = [...drawn]..sort((a, b) => a.pos.compareTo(b.pos));
      final regs = <String>[];
      final used = <String>{};
      final other = <String>[];
      String? why;
      for (final l in ordered) {
        final (found, otherClub, reason) =
            m.find(category, person: l.personName, club: l.clubName, birthYear: l.birthYear, team: l.teamLabel);
        if (found == null) {
          why = reason;
          break;
        }
        if (!used.add(m.entrantKey(category, found))) {
          why = '${t.isTeam(category) ? 'Đội' : 'VĐV'} "${l.label}" có hai vị trí trong sơ đồ của SET.';
          break;
        }
        if (otherClub) other.add(l.label);
        regs.add(found.id!);
      }
      if (why == null && regs.length != m.entrantCount(category)) {
        why = 'Web có ${m.entrantCount(category)} ${t.isTeam(category) ? 'đội' : 'VĐV'}, sơ đồ SET có ${regs.length}: '
            'đăng ký đã đổi sau khi xuất sang SET. Sửa cho khớp rồi xuất lại.';
      }
      if (why != null) {
        problems.add(SetDrawProblem(label, why));
        continue;
      }
      final layout = setDrawLayout(regs.length);
      out.add(SetDrawCategory(
        category: category,
        registrationIds: [for (final i in layout) i == null ? null : regs[i]],
        labels: [for (final i in layout) i == null ? null : ordered[i].label],
        otherClub: other,
      ));
    }
    final order = t.inCategoryOrder(t.categories);
    out.sort((a, b) => order.indexOf(a.category).compareTo(order.indexOf(b.category)));
    return SetDrawImport._(out, problems);
  }
}
