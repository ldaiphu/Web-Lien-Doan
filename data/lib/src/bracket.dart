/// Single-elimination brackets ("sơ đồ thi đấu") for kumite and kata: the draw, byes, bouts,
/// both ways of giving the bronze medals, and the podium the results follow.
library;

import 'dart:math';

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v as String);

/// How the bronze medals of a bracket are given.
enum BracketMode {
  /// Both semi-final losers share third place: two bronzes, no repechage.
  bronzePair('bronze_pair', 'Đồng hạng ba', 'Hai VĐV thua bán kết cùng nhận huy chương đồng, không đấu vớt.'),

  /// WKF repechage: those beaten by each finalist fight on in the order they lost; the last
  /// winner of each half takes a bronze.
  repechage(
    'repechage',
    'Đấu vớt (repechage)',
    'Những VĐV đã thua hai người vào chung kết đấu vớt theo thứ tự vòng; người thắng cuối mỗi nhánh nhận huy chương đồng.',
  );

  final String value;
  final String label;
  final String description;

  const BracketMode(this.value, this.label, this.description);

  static BracketMode parse(Object? v) => values.firstWhere((m) => m.value == v, orElse: () => bronzePair);
}

/// One athlete, or one team of a club, in a bracket; the server takes it from the registrations
/// when the bracket is drawn.
class BracketEntrant {
  /// The registration the medal is linked to (any member's, for a team).
  final String? registrationId;
  final String? clubId;
  final String name;

  /// The unit's name in this tournament when the bracket was drawn.
  final String? unit;

  /// Team number of the club in a team category (null for individual categories).
  final int? teamNo;

  /// A team's members.
  final List<String> members;

  /// Every registration of the entrant (a team has one per member).
  final List<String> registrationIds;

  /// The seed a master gave the entrant in this category ("Gắn số seed"), 1 = top seed.
  final int? seed;

  const BracketEntrant({
    this.registrationId,
    this.clubId,
    required this.name,
    this.unit,
    this.teamNo,
    this.members = const [],
    this.registrationIds = const [],
    this.seed,
  });

  factory BracketEntrant.fromJson(Map<String, dynamic> j) => BracketEntrant(
        registrationId: j['reg'] as String?,
        clubId: j['club'] as String?,
        name: j['name'] as String? ?? '',
        unit: j['unit'] as String?,
        teamNo: (j['team'] as num?)?.toInt(),
        members: [for (final m in (j['members'] as List?) ?? const []) m as String],
        registrationIds: [
          for (final r in (j['regs'] as List?) ?? [?j['reg']]) r as String,
        ],
        seed: (j['seed'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'reg': registrationId,
        'club': clubId,
        'name': name,
        'unit': unit,
        'team': teamNo,
        if (members.isNotEmpty) 'members': members,
        if (registrationIds.isNotEmpty) 'regs': registrationIds,
        'seed': ?seed,
      };

  bool get isTeam => teamNo != null;

  /// Entrants of one club are kept apart in the draw.
  String get clubKey => clubId ?? 'unit:${(unit ?? name).trim().toLowerCase()}';
}

/// A recorded bout: who won, who lost, and an optional score ("5 – 2", "Hantei", "Kiken").
class BoutResult {
  final int winner;
  final int loser;
  final String? score;

  const BoutResult({required this.winner, required this.loser, this.score});

  factory BoutResult.fromJson(Map<String, dynamic> j) => BoutResult(
        winner: (j['w'] as num).toInt(),
        loser: (j['l'] as num).toInt(),
        score: j['s'] as String?,
      );

  Map<String, dynamic> toJson() => {'w': winner, 'l': loser, if (score != null && score!.trim().isNotEmpty) 's': score!.trim()};

  /// A result counts only while the bout still has these two entrants: a change in an earlier
  /// bout makes the later results it touched void, and brings them back if it is undone.
  bool fits(int a, int b) => (winner == a && loser == b) || (winner == b && loser == a);
}

/// The bracket of one tournament category.
/// A "Thư ký sàn" account: one per mat of a tournament, signing in as [login].
class MatAccount {
  final String userId;
  final String tournamentId;
  final int mat;
  final String login;

  const MatAccount({required this.userId, required this.tournamentId, required this.mat, required this.login});

  factory MatAccount.fromJson(Map<String, dynamic> j) => MatAccount(
        userId: j['user_id'] as String,
        tournamentId: j['tournament_id'] as String,
        mat: (j['mat'] as num).toInt(),
        login: j['login'] as String,
      );
}

class TournamentBracket {
  final String id;
  final String tournamentId;
  final String category;
  final BracketMode mode;
  final List<BracketEntrant> entrants;

  /// Random number from the server; with [entrants] it fixes the draw.
  final int seed;

  /// A master's own arrangement of the first-round positions (entrant index or null for a
  /// bye); null = the draw.
  final List<int?>? slots;

  /// Recorded bouts, by bout key ([BracketBout.key]).
  final Map<String, BoutResult> results;

  /// How many times the category was drawn.
  final int drawNo;
  final DateTime? drawnAt;
  final DateTime? arrangedAt;
  final DateTime? updatedAt;

  /// When the tournament's brackets were shown to its units ("Công bố sơ đồ"); null = staff only.
  final DateTime? publishedAt;

  /// The first round was taken over from SET's draw ("Nhập sơ đồ từ SET"), not drawn on the site.
  final bool fromSet;

  const TournamentBracket({
    required this.id,
    required this.tournamentId,
    required this.category,
    this.mode = BracketMode.bronzePair,
    required this.entrants,
    required this.seed,
    this.slots,
    this.results = const {},
    this.drawNo = 1,
    this.drawnAt,
    this.arrangedAt,
    this.updatedAt,
    this.publishedAt,
    this.fromSet = false,
  });

  factory TournamentBracket.fromJson(Map<String, dynamic> j) => TournamentBracket(
        id: j['id'] as String,
        tournamentId: j['tournament_id'] as String,
        category: j['category'] as String,
        mode: BracketMode.parse(j['mode']),
        entrants: [for (final e in (j['entrants'] as List?) ?? const []) BracketEntrant.fromJson(e as Map<String, dynamic>)],
        seed: (j['seed'] as num).toInt(),
        slots: j['slots'] == null ? null : [for (final s in j['slots'] as List) (s as num?)?.toInt()],
        results: {
          for (final e in ((j['results'] as Map?) ?? const {}).entries)
            e.key as String: BoutResult.fromJson(e.value as Map<String, dynamic>),
        },
        drawNo: (j['draw_no'] as num?)?.toInt() ?? 1,
        drawnAt: _date(j['drawn_at']),
        arrangedAt: _date(j['arranged_at']),
        updatedAt: _date(j['updated_at']),
        publishedAt: _date(j['published_at']),
        fromSet: j['drawn_in'] == 'set',
      );

  TournamentBracket copyWith(
          {BracketMode? mode, List<int?>? slots, Map<String, BoutResult>? results, DateTime? updatedAt, DateTime? publishedAt, bool unpublish = false}) =>
      TournamentBracket(
        id: id,
        tournamentId: tournamentId,
        category: category,
        mode: mode ?? this.mode,
        entrants: entrants,
        seed: seed,
        slots: slots ?? this.slots,
        results: results ?? this.results,
        drawNo: drawNo,
        drawnAt: drawnAt,
        arrangedAt: arrangedAt,
        updatedAt: updatedAt ?? this.updatedAt,
        publishedAt: unpublish ? null : publishedAt ?? this.publishedAt,
        fromSet: fromSet,
      );

  int get size => bracketSize(entrants.length);

  /// First-round positions, top to bottom: entrant index, or null for a bye.
  List<int?> get positions => slots ?? drawPositions(entrants, seed);

  bool get arranged => slots != null;

  BracketPlay get play => BracketPlay.of(this);
}

/// The brackets of a tournament without their entrants and bouts (for the tournament cards).
class BracketInfo {
  final String id;
  final String tournamentId;
  final String category;
  final DateTime? publishedAt;

  const BracketInfo({required this.id, required this.tournamentId, required this.category, this.publishedAt});

  factory BracketInfo.fromJson(Map<String, dynamic> j) => BracketInfo(
        id: j['id'] as String,
        tournamentId: j['tournament_id'] as String,
        category: j['category'] as String,
        publishedAt: _date(j['published_at']),
      );
}

/// Positions in the first round: the smallest power of two that holds [entrants] (1 for one).
int bracketSize(int entrants) {
  var size = 1;
  while (size < entrants) {
    size *= 2;
  }
  return size;
}

/// Park–Miller generator: exact in doubles, so the web and the VM draw alike.
class _Rng {
  int _s;

  _Rng(int seed) : _s = seed % 2147483646 + 1;

  int _next() => _s = (_s * 48271) % 2147483647;

  int below(int n) => _next() % n;

  void shuffle<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = below(i + 1);
      final t = list[i];
      list[i] = list[j];
      list[j] = t;
    }
  }
}

/// The draw: entrants of one club go to opposite halves, then quarters and so on, as far as the
/// numbers allow, so they meet as late as possible. Byes are spread evenly, never two in one bout.
/// The same [entrants] and [seed] always give the same positions. Brackets already drawn depend on
/// this: never change what it returns, add a new version beside it instead.
List<int?> drawPositions(List<BracketEntrant> entrants, int seed) {
  if (entrants.isEmpty) return const [];
  final rng = _Rng(seed);
  final size = bracketSize(entrants.length);
  if (entrants.any((e) => e.seed != null) && size >= 2) return _placeSeeded(entrants, size, rng);
  return _place([for (var i = 0; i < entrants.length; i++) i], size, entrants, rng);
}

/// SET's lines for seeds 1–16 on a 16-line table, top to bottom (checked in SET 13 on 2026-12-29).
const _set16 = [16, 8, 12, 4, 14, 6, 10, 2, 15, 7, 11, 3, 13, 5, 9, 1];

/// The 0-based line of seed [s] on a [size]-line table, as SET places it, or null when the table
/// has no fixed line for it (a 32-line table seeds 16 on its even lines; a smaller one keeps the
/// 16-line order on every second, fourth… line).
int? seedLine(int s, int size) {
  if (size >= 16) {
    final step = size ~/ 16;
    final i = _set16.indexOf(s);
    if (i < 0) return null;
    return i * step + step - 1;
  }
  // 8 lines: the seeds of the even lines of the 16 table; 4 and 2 lines likewise
  var order = _set16;
  var lines = 16;
  while (lines > size) {
    order = [for (var i = 1; i < order.length; i += 2) order[i]];
    lines ~/= 2;
  }
  final i = order.indexOf(s);
  return i < 0 ? null : i;
}

/// Seeded entrants on their fixed lines, the byes beside seed 1, 2, 3…, then the others drawn with
/// a club's entrants kept as far apart as the table allows.
List<int?> _placeSeeded(List<BracketEntrant> entrants, int size, _Rng rng) {
  const free = -3;
  final lines = List<int>.filled(size, free);
  final seeded = [for (var i = 0; i < entrants.length; i++) if (entrants[i].seed != null) i]
    ..sort((a, b) => entrants[a].seed!.compareTo(entrants[b].seed!));
  final placed = <int>{};
  for (final i in seeded) {
    final line = seedLine(entrants[i].seed!, size);
    if (line == null || lines[line] != free) continue;
    lines[line] = i;
    placed.add(i);
  }
  var byes = size - entrants.length;
  // the byes go beside the top seeds first
  for (final i in seeded.where(placed.contains)) {
    if (byes == 0) break;
    final partner = lines.indexOf(i) ^ 1;
    if (lines[partner] == free) {
      lines[partner] = kBracketBye;
      byes--;
    }
  }
  // the rest of the byes: one per empty pair, alternating halves
  final emptyPairs = [for (var p = 0; p < size ~/ 2; p++) if (lines[2 * p] == free && lines[2 * p + 1] == free) p];
  rng.shuffle(emptyPairs);
  final top = emptyPairs.where((p) => p * 2 < size ~/ 2).toList();
  final bottom = emptyPairs.where((p) => p * 2 >= size ~/ 2).toList();
  final alternate = <int>[];
  for (var k = 0; k < max(top.length, bottom.length); k++) {
    if (k < top.length) alternate.add(top[k]);
    if (k < bottom.length) alternate.add(bottom[k]);
  }
  for (final p in alternate) {
    if (byes == 0) break;
    lines[2 * p + (rng.below(2))] = kBracketBye;
    byes--;
  }
  // the others: clubs with the most entrants first, each to the free line farthest from its club
  final rest = [for (var i = 0; i < entrants.length; i++) if (!placed.contains(i)) i];
  final byClub = <String, List<int>>{};
  for (final i in rest) {
    byClub.putIfAbsent(entrants[i].clubKey, () => []).add(i);
  }
  final groups = byClub.values.toList();
  rng.shuffle(groups);
  groups.sort((a, b) => b.length - a.length);
  int apart(int a, int b) => a == b ? 0 : (a ^ b).bitLength;
  for (final g in groups) {
    rng.shuffle(g);
    for (final i in g) {
      final club = entrants[i].clubKey;
      final mates = [for (var l = 0; l < size; l++) if (lines[l] >= 0 && entrants[lines[l]].clubKey == club) l];
      final open = [for (var l = 0; l < size; l++) if (lines[l] == free) l];
      rng.shuffle(open);
      var best = open.first;
      var bestScore = -1;
      for (final l in open) {
        final score = mates.isEmpty ? 0 : mates.map((m) => apart(l, m)).reduce(min);
        if (score > bestScore) {
          best = l;
          bestScore = score;
        }
      }
      lines[best] = i;
    }
  }
  return [for (final l in lines) l >= 0 ? l : null];
}

List<int?> _place(List<int> list, int size, List<BracketEntrant> entrants, _Rng rng) {
  if (size == 1) return [list.isEmpty ? null : list.first];
  if (list.length == 1 && size == 2) return [list.first, null];
  final n = list.length;
  var top = n ~/ 2;
  var bottom = n ~/ 2;
  if (n.isOdd) {
    if (rng.below(2) == 0) {
      top++;
    } else {
      bottom++;
    }
  }
  // clubs with the most entrants first; equal clubs and the members of each in random order
  final byClub = <String, List<int>>{};
  for (final i in list) {
    byClub.putIfAbsent(entrants[i].clubKey, () => []).add(i);
  }
  final groups = byClub.values.toList();
  rng.shuffle(groups);
  for (final g in groups) {
    rng.shuffle(g);
  }
  final order = [for (var i = 0; i < groups.length; i++) i]
    ..sort((a, b) => groups[a].length != groups[b].length ? groups[b].length - groups[a].length : a - b);
  final upper = <int>[];
  final lower = <int>[];
  for (final gi in order) {
    var inUpper = 0;
    var inLower = 0;
    for (final i in groups[gi]) {
      final roomUp = top - upper.length;
      final roomDown = bottom - lower.length;
      bool up;
      if (roomUp == 0) {
        up = false;
      } else if (roomDown == 0) {
        up = true;
      } else if (inUpper != inLower) {
        up = inUpper < inLower;
      } else if (roomUp != roomDown) {
        up = roomUp > roomDown;
      } else {
        up = rng.below(2) == 0;
      }
      if (up) {
        upper.add(i);
        inUpper++;
      } else {
        lower.add(i);
        inLower++;
      }
    }
  }
  return [..._place(upper, size ~/ 2, entrants, rng), ..._place(lower, size ~/ 2, entrants, rng)];
}

/// Why [slots] cannot be a first round for [entrants] entrants, or null when they can.
String? checkSlots(List<int?> slots, int entrants) {
  final size = bracketSize(entrants);
  if (slots.length != size) return 'Sơ đồ phải có đúng $size vị trí.';
  final seen = <int>{};
  for (final s in slots) {
    if (s == null) continue;
    if (s < 0 || s >= entrants || !seen.add(s)) return 'Mỗi VĐV phải có đúng một vị trí.';
  }
  if (seen.length != entrants) return 'Mỗi VĐV phải có đúng một vị trí.';
  for (var i = 0; i + 1 < size; i += 2) {
    if (slots[i] == null && slots[i + 1] == null) return 'Hai vị trí miễn đấu không được gặp nhau (cặp ${i ~/ 2 + 1}).';
  }
  return null;
}

/// A side of a bout that is not an entrant.
const int kBracketBye = -1;
const int kBracketPending = -2;

/// One bout of a bracket. [a] is AKA (red, called first), [b] is AO (blue): an entrant's index,
/// [kBracketBye] or [kBracketPending] (the winner of an earlier bout, not known yet).
class BracketBout {
  /// `m<round>-<index>` in the main bracket, `r<half>-<step>` in the repechage.
  final String key;
  final int round;
  final int index;
  final int a;
  final int b;

  /// The recorded result, when it fits the two entrants.
  final BoutResult? result;

  /// Order of the bouts to fight ("Trận n"); null for a bye.
  final int? number;

  const BracketBout({
    required this.key,
    required this.round,
    required this.index,
    required this.a,
    required this.b,
    this.result,
    this.number,
  });

  bool get repechage => key.startsWith('r');

  /// One side is a bye: the other goes through without a bout.
  bool get isBye => (a == kBracketBye) != (b == kBracketBye);

  /// Both entrants are known and the bout has no result yet.
  bool get ready => a >= 0 && b >= 0 && result == null;
  bool get done => result != null;

  /// The entrant going on, [kBracketBye] or [kBracketPending].
  int get winner {
    if (a == kBracketBye && b == kBracketBye) return kBracketBye;
    if (a == kBracketBye) return b;
    if (b == kBracketBye) return a;
    if (a < 0 || b < 0) return kBracketPending;
    return result?.winner ?? kBracketPending;
  }

  /// The entrant who lost a fought bout, else null.
  int? get loser => result?.loser;

  BracketBout _numbered(int n) => BracketBout(key: key, round: round, index: index, a: a, b: b, result: result, number: n);
}

/// What a bracket's bouts give: rounds, repechage, medals.
class BracketPlay {
  final TournamentBracket bracket;

  /// Main rounds, first round first; the last round is the final.
  final List<List<BracketBout>> rounds;

  /// Repechage bouts of the top and bottom halves (empty without repechage or before they are known).
  final List<List<BracketBout>> repechage;

  /// Medal places that are decided: 1 gold, 2 silver, 3 and 4 bronze, to the entrant index.
  final Map<int, int> podium;

  /// The final has a winner (or there was nobody to fight).
  final bool finalDecided;

  /// Every medal is decided.
  final bool complete;

  const BracketPlay._(this.bracket, this.rounds, this.repechage, this.podium, this.finalDecided, this.complete);

  factory BracketPlay.of(TournamentBracket t) {
    final n = t.entrants.length;
    if (n == 0) return BracketPlay._(t, const [], const [[], []], const {}, false, false);
    if (n == 1) return BracketPlay._(t, const [], const [[], []], const {1: 0}, true, true);
    final positions = t.positions;
    final rounds = <List<BracketBout>>[];
    var sides = positions.map((p) => p ?? kBracketBye).toList();
    var round = 1;
    while (sides.length > 1) {
      final bouts = <BracketBout>[];
      for (var i = 0; i + 1 < sides.length; i += 2) {
        final key = 'm$round-${i ~/ 2}';
        final a = sides[i];
        final b = sides[i + 1];
        final r = t.results[key];
        bouts.add(BracketBout(
          key: key,
          round: round,
          index: i ~/ 2,
          a: a,
          b: b,
          result: a >= 0 && b >= 0 && r != null && r.fits(a, b) ? r : null,
        ));
      }
      rounds.add(bouts);
      sides = [for (final bout in bouts) bout.winner];
      round++;
    }
    final last = rounds.length;
    final finalBout = rounds.last.single;

    // bronze of each half: the semi-final loser, or the last winner of its repechage
    final repechage = <List<BracketBout>>[[], []];
    final bronze = <int?>[null, null];
    final bronzePending = <bool>[false, false];
    if (last >= 2) {
      for (var h = 0; h < 2; h++) {
        final semi = rounds[last - 2][h];
        final finalist = semi.winner;
        if (finalist < 0) {
          bronzePending[h] = finalist == kBracketPending;
          continue;
        }
        if (t.mode == BracketMode.bronzePair) {
          bronze[h] = semi.loser;
          continue;
        }
        final beaten = [
          for (var r = 0; r < last - 1; r++)
            for (final bout in rounds[r])
              if (bout.result?.winner == finalist) bout.result!.loser,
        ];
        if (beaten.isEmpty) continue;
        var holder = beaten.first;
        for (var step = 1; step < beaten.length; step++) {
          final key = 'r$h-$step';
          final a = holder;
          final b = beaten[step];
          final r = t.results[key];
          final bout = BracketBout(
            key: key,
            round: step,
            index: h,
            a: a,
            b: b,
            result: a >= 0 && r != null && r.fits(a, b) ? r : null,
          );
          repechage[h].add(bout);
          holder = bout.winner;
        }
        if (holder >= 0) {
          bronze[h] = holder;
        } else {
          bronzePending[h] = true;
        }
      }
    }

    // number the bouts to fight: main rounds before the final, the repechage, then the final
    var number = 0;
    List<BracketBout> numbered(List<BracketBout> bouts) =>
        [for (final b in bouts) b.a == kBracketBye || b.b == kBracketBye ? b : b._numbered(++number)];
    final numberedRounds = [for (var r = 0; r < last - 1; r++) numbered(rounds[r])];
    final numberedRepechage = [numbered(repechage[0]), numbered(repechage[1])];
    numberedRounds.add(numbered(rounds.last));

    final podium = <int, int>{};
    final decided = finalBout.winner >= 0;
    if (decided) {
      podium[1] = finalBout.winner;
      if (finalBout.loser != null) podium[2] = finalBout.loser!;
    }
    var place = 3;
    for (final b in bronze) {
      if (b != null) podium[place++] = b;
    }
    final complete = decided && !bronzePending.contains(true);
    return BracketPlay._(t, numberedRounds, numberedRepechage, podium, decided, complete);
  }

  /// Every bout, in the order to fight them (byes left out).
  List<BracketBout> get bouts {
    final all = [
      for (final r in rounds) ...r,
      for (final r in repechage) ...r,
    ].where((b) => b.number != null).toList()
      ..sort((x, y) => x.number!.compareTo(y.number!));
    return all;
  }

  BracketBout? bout(String key) {
    for (final b in [for (final r in rounds) ...r, for (final r in repechage) ...r]) {
      if (b.key == key) return b;
    }
    return null;
  }

  int get boutsDone => bouts.where((b) => b.done).length;

  /// Bouts whose two entrants are known and that have no result yet.
  List<BracketBout> get readyBouts => bouts.where((b) => b.ready).toList();

  /// "Chung kết", "Bán kết", "Tứ kết", "Vòng 1/8"… for a main round (1-based).
  String roundName(int round) => bracketRoundName(round, rounds.length);
}

/// Name of main round [round] (1-based) of [rounds].
String bracketRoundName(int round, int rounds) {
  final left = rounds - round;
  if (left == 0) return 'Chung kết';
  if (left == 1) return 'Bán kết';
  if (left == 2) return 'Tứ kết';
  return 'Vòng 1/${1 << left}';
}
