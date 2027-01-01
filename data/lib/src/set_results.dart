import 'category_order.dart';
import 'models.dart';
import 'set_export.dart';

/// One medal SET recorded, as `xuat-ket-qua-SET.bat` writes it to ket-qua-SET.csv: CSV with a
/// header row, ';' between fields, every field in double quotes. Columns: event · category · team
/// ("t" for a team category) · place (SET's `erg`: 1, 2, 3, 3 or 4) · place_real · person (SET's
/// stored name, "Họ_Đệm Tên": the family name's spaces are '_') · birth (YYYY-MM-DD) · club (SET's
/// "Name(Short)") · team_name (SET's team name, followed by its members in brackets).
class SetResultLine {
  final String event;
  final String category;
  final bool team;
  final int place;
  final int placeReal;
  final String person;
  final int? birthYear;
  final String club;
  final String teamName;

  const SetResultLine({
    required this.event,
    required this.category,
    this.team = false,
    required this.place,
    this.placeReal = 0,
    this.person = '',
    this.birthYear,
    this.club = '',
    this.teamName = '',
  });

  /// The person's name in reading order: "Hồ_Văn_Mười Ba" → "Hồ Văn Mười Ba".
  String get personName => person.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// The club without SET's short name in brackets: "CLB A(A)" → "CLB A".
  String get clubName => _dropBrackets(club);

  /// The team's name without its members in brackets.
  String get teamLabel => _dropBrackets(teamName);

  /// What the line names, for lists: the team, or the person and club.
  String get label => team ? teamLabel : [personName, if (clubName.isNotEmpty) clubName].join(' · ');

  /// Names SET writes have no brackets of their own ([SetEntryExport.clean]), so the last '('
  /// starts the part SET added.
  static String _dropBrackets(String s) {
    final t = s.trim();
    if (!t.endsWith(')')) return t;
    final open = t.lastIndexOf('(');
    return open <= 0 ? t : t.substring(0, open).trim();
  }

  static const List<String> columns = ['event', 'category', 'team', 'place', 'place_real', 'person', 'birth', 'club', 'team_name'];

  /// Reads the file's text. Throws a [FormatException] with a Vietnamese message when it is not
  /// that file (another CSV, or SET's own exports).
  static List<SetResultLine> parse(String text) {
    final records = csvRecords(text.startsWith('\uFEFF') ? text.substring(1) : text);
    if (records.isEmpty) throw const FormatException('File trống.');
    final head = [for (final h in records.first) h.trim().toLowerCase()];
    final at = {for (final c in columns) c: head.indexOf(c)};
    if (at.values.any((i) => i < 0)) {
      throw const FormatException('Đây không phải file ket-qua-SET.csv do công cụ "xuat-ket-qua-SET.bat" tạo ra.');
    }
    String cell(List<String> r, String c) => at[c]! < r.length ? r[at[c]!].trim() : '';
    final out = <SetResultLine>[];
    for (final r in records.skip(1)) {
      if (r.every((f) => f.trim().isEmpty)) continue;
      final place = int.tryParse(cell(r, 'place'));
      if (place == null || place < 1 || place > 4) continue;
      final birth = cell(r, 'birth');
      out.add(SetResultLine(
        event: cell(r, 'event'),
        category: cell(r, 'category'),
        team: cell(r, 'team').toLowerCase() == 't',
        place: place,
        placeReal: int.tryParse(cell(r, 'place_real')) ?? 0,
        person: cell(r, 'person'),
        birthYear: birth.length >= 4 ? int.tryParse(birth.substring(0, 4)) : null,
        club: cell(r, 'club'),
        teamName: cell(r, 'team_name'),
      ));
    }
    return out;
  }

  /// The events in [lines], in the order they first appear.
  static List<String> eventsOf(Iterable<SetResultLine> lines) => {for (final l in lines) l.event}.toList();

  /// RFC 4180 records with ';' between fields: quotes double inside quoted fields, which may hold
  /// ';' and line breaks.
  static List<List<String>> csvRecords(String text) {
    final records = <List<String>>[];
    var fields = <String>[];
    final field = StringBuffer();
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (quoted) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          field.write(ch);
        }
      } else if (ch == '"') {
        quoted = true;
      } else if (ch == ';') {
        fields.add(field.toString());
        field.clear();
      } else if (ch == '\n' || ch == '\r') {
        if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        fields.add(field.toString());
        field.clear();
        records.add(fields);
        fields = <String>[];
      } else {
        field.write(ch);
      }
    }
    if (field.isNotEmpty || fields.isNotEmpty) {
      fields.add(field.toString());
      records.add(fields);
    }
    return records;
  }
}

/// A medal of SET matched to a registration of the tournament: for a team, one member's
/// registration stands for the team, as in the results editor.
class SetResultMatch {
  final String category;

  /// The site's place: 1 gold, 2 silver, 3 and 4 the two bronzes.
  final int place;
  final Registration registration;
  final SetResultLine line;

  /// The club in SET differs from the unit on the site (matched by name and birth year).
  final bool otherClub;

  const SetResultMatch({required this.category, required this.place, required this.registration, required this.line, this.otherClub = false});
}

/// A medal of SET that is not taken over, and why.
class SetResultProblem {
  final SetResultLine line;
  final String reason;

  const SetResultProblem(this.line, this.reason);
}

/// SET's medals of one event matched to a tournament's categories and registrations: categories by
/// their name as [SetEntryExport] wrote it, people by name (then unit, then birth year), teams by
/// the team name [SetEntryExport] gave them (else the unit's only team in that category). SET's
/// two bronzes become places 3 and 4. What cannot be matched safely is left in [problems], to be
/// entered by hand.
class SetResultImport {
  final List<SetResultMatch> matches;
  final List<SetResultProblem> problems;

  const SetResultImport._(this.matches, this.problems);

  factory SetResultImport.of(
    Tournament t,
    Iterable<Registration> registrations,
    Iterable<SetResultLine> lines, {
    required String Function(String clubId) unitName,
  }) {
    final m = SetEntryMatcher(t, registrations, unitName: unitName);
    final matches = <SetResultMatch>[];
    final problems = <SetResultProblem>[];
    final byCategory = <String, List<SetResultLine>>{};
    for (final l in lines) {
      final c = m.category(l.category);
      if (c == null) {
        problems.add(SetResultProblem(l, 'Giải trên web không có nội dung "${l.category}".'));
      } else {
        (byCategory[c] ??= []).add(l);
      }
    }

    for (final MapEntry(key: category, value: medals) in byCategory.entries) {
      final ordered = [...medals]..sort((a, b) {
          final p = (a.place >= 3 ? 3 : a.place).compareTo(b.place >= 3 ? 3 : b.place);
          if (p != 0) return p;
          final ar = a.placeReal > 0 ? a.placeReal : 99;
          final br = b.placeReal > 0 ? b.placeReal : 99;
          return ar != br ? ar.compareTo(br) : a.place.compareTo(b.place);
        });
      final used = <String>{};
      var gold = 0, silver = 0, bronze = 0;
      for (final l in ordered) {
        final int place;
        if (l.place == 1) {
          if (gold++ > 0) {
            problems.add(SetResultProblem(l, 'SET có hơn một huy chương vàng ở nội dung này.'));
            continue;
          }
          place = 1;
        } else if (l.place == 2) {
          if (silver++ > 0) {
            problems.add(SetResultProblem(l, 'SET có hơn một huy chương bạc ở nội dung này.'));
            continue;
          }
          place = 2;
        } else {
          if (bronze >= 2) {
            problems.add(SetResultProblem(l, 'SET có hơn hai huy chương đồng ở nội dung này.'));
            continue;
          }
          place = 3 + bronze++;
        }

        final (found, otherClub, why) =
            m.find(category, person: l.personName, club: l.clubName, birthYear: l.birthYear, team: l.teamLabel);
        if (found == null) {
          problems.add(SetResultProblem(l, why!));
          continue;
        }
        if (!used.add(m.entrantKey(category, found))) {
          problems.add(SetResultProblem(l, 'Cùng một ${t.isTeam(category) ? 'đội' : 'VĐV'} có hai huy chương ở nội dung này.'));
          continue;
        }
        matches.add(SetResultMatch(category: category, place: place, registration: found, line: l, otherClub: otherClub));
      }
    }
    final order = t.inCategoryOrder(t.categories);
    matches.sort((a, b) {
      final c = order.indexOf(a.category).compareTo(order.indexOf(b.category));
      return c != 0 ? c : a.place.compareTo(b.place);
    });
    return SetResultImport._(matches, problems);
  }
}

/// Finds SET's categories, people and teams among a tournament's categories and registrations:
/// categories by their name as [SetEntryExport] wrote it, people by name (then unit, then birth
/// year), teams by the team name [SetEntryExport] gave them (else the unit's only team in that
/// category). Shared by the results and the draws taken from SET.
class SetEntryMatcher {
  final Tournament t;
  final List<Registration> regs;
  final Map<String, String> _categories = {};
  final Map<String, String> _units;
  final Map<String, Set<String>> _teamCategories = {};
  final String Function(String clubId) unitName;

  SetEntryMatcher(this.t, Iterable<Registration> registrations, {required this.unitName})
      : regs = [for (final r in registrations) if (r.tournamentId == t.id && !r.isCoach && r.id != null) r],
        _units = {} {
    final setNames = SetEntryExport.spacedNames(t);
    for (final c in t.categories) {
      _categories.putIfAbsent(key(SetEntryExport.categoryName(c)), () => c);
      _categories.putIfAbsent(key(c), () => c);
      if (setNames[c] case final name?) _categories.putIfAbsent(key(name), () => c);
    }
    for (final r in regs) {
      _units[r.clubId] = key(SetEntryExport.clubName(unitName(r.clubId)));
      if (t.isTeam(r.category)) (_teamCategories[r.clubId] ??= {}).add(r.category);
    }
  }

  /// The tournament's category SET calls [setName], if any.
  String? category(String setName) => _categories[key(setName)];

  /// Registrations of [category].
  List<Registration> entriesOf(String category) => [for (final r in regs) if (r.category == category) r];

  /// One key per entrant: the registration, or the team for a team category.
  String entrantKey(String category, Registration r) => t.isTeam(category) ? r.teamKey : r.id!;

  /// How many entrants [category] has on the site (people, or teams).
  int entrantCount(String category) => {for (final r in entriesOf(category)) entrantKey(category, r)}.length;

  String _setName(Registration r) {
    final (first, last) = SetEntryExport.splitName(r.fullName);
    return key('$last $first');
  }

  String _teamName(Registration r) => key(SetEntryExport.teamName(
        SetEntryExport.clubName(unitName(r.clubId)),
        r.teamNo,
        SetEntryExport.categoryName(r.category),
        manyCategories: (_teamCategories[r.clubId]?.length ?? 0) > 1,
      ));

  /// The registration SET's line stands for (one member's for a team), whether only the name and
  /// birth year matched (the unit differs), and why nothing was found.
  (Registration?, bool, String?) find(String category, {String person = '', String club = '', int? birthYear, String team = ''}) {
    final entries = entriesOf(category);
    if (t.isTeam(category)) {
      final teams = <String, Registration>{};
      for (final r in entries) {
        teams.putIfAbsent(r.teamKey, () => r);
      }
      final named = [for (final r in teams.values) if (_teamName(r) == key(team)) r];
      final ofClub = [for (final r in teams.values) if (_units[r.clubId] == key(club)) r];
      if (named.length == 1) return (named.single, false, null);
      if (named.isEmpty && ofClub.length == 1) return (ofClub.single, false, null);
      return (
        null,
        false,
        ofClub.length > 1
            ? 'Đơn vị có nhiều đội ở nội dung này và tên đội trong SET đã bị đổi: chọn đội bằng tay.'
            : 'Không tìm thấy đội "$team" trong danh sách đăng ký trên web.',
      );
    }
    final named = [for (final r in entries) if (_setName(r) == key(person)) r];
    final ofClub = [for (final r in named) if (_units[r.clubId] == key(club)) r];
    final pick = ofClub.length > 1 && birthYear != null ? [for (final r in ofClub) if (r.birthYear == birthYear) r] : ofClub;
    final born = [for (final r in named) if (birthYear != null && r.birthYear == birthYear) r];
    if (pick.length == 1) return (pick.single, false, null);
    if (ofClub.isEmpty && born.length == 1) return (born.single, true, null);
    return (
      null,
      false,
      named.isEmpty
          ? 'Không tìm thấy VĐV "$person" trong danh sách đăng ký nội dung này trên web.'
          : 'Có nhiều VĐV trùng tên "$person" ở nội dung này: chọn bằng tay.',
    );
  }

  /// Lower case without diacritics, single spaces.
  static String key(String s) => categoryWords(s).join(' ');
}
