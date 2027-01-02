/// Scoreboards of a mat: kumite bouts (WKF points, SENSHU, warnings and decisions) and kata
/// bouts judged by flags. Plain state, sent as JSON from the control window to the big screens.
library;

/// The two corners: AKA (red) and AO (blue).
enum Side {
  aka('aka', 'AKA', 'Đỏ'),
  ao('ao', 'AO', 'Xanh');

  final String value;
  final String label;
  final String colour;

  const Side(this.value, this.label, this.colour);

  Side get other => this == aka ? ao : aka;

  static Side? parse(Object? v) => values.where((s) => s.value == v).firstOrNull;
}

/// How a kumite bout was decided (WKF Kumite rules, art. 12.2).
enum KumiteWin {
  lead('lead', 'Hơn 8 điểm'),
  points('points', 'Thắng điểm'),
  senshu('senshu', 'Senshu'),
  ippon('ippon', 'Nhiều Ippon hơn'),
  wazaAri('waza_ari', 'Nhiều Waza-ari hơn'),
  hantei('hantei', 'Hantei'),
  hansoku('hansoku', 'Đối thủ bị Hansoku'),
  shikkaku('shikkaku', 'Đối thủ bị Shikkaku'),
  kiken('kiken', 'Đối thủ bỏ cuộc (Kiken)'),
  draw('draw', 'Hòa (Hikiwake)');

  final String value;
  final String label;

  const KumiteWin(this.value, this.label);

  static KumiteWin? parse(Object? v) => values.where((w) => w.value == v).firstOrNull;
}

/// Warnings and penalty of one competitor, in WKF order (art. 10): 1–3 CHUI, 4 HANSOKU CHUI,
/// 5 HANSOKU (the bout is lost).
const kKumitePenalties = ['C1', 'C2', 'C3', 'HC', 'H'];

/// One competitor's side of a kumite bout.
class KumiteSide {
  final int points;
  final int ippon;
  final int wazaAri;
  final int yuko;

  /// 0 none, 1–5 as [kKumitePenalties].
  final int penalty;

  const KumiteSide({this.points = 0, this.ippon = 0, this.wazaAri = 0, this.yuko = 0, this.penalty = 0});

  KumiteSide plus(int value) => KumiteSide(
        points: points + value,
        ippon: ippon + (value == 3 ? 1 : 0),
        wazaAri: wazaAri + (value == 2 ? 1 : 0),
        yuko: yuko + (value == 1 ? 1 : 0),
        penalty: penalty,
      );

  KumiteSide withPenalty(int level) =>
      KumiteSide(points: points, ippon: ippon, wazaAri: wazaAri, yuko: yuko, penalty: level.clamp(0, kKumitePenalties.length));

  Map<String, dynamic> toJson() => {'p': points, 'i': ippon, 'w': wazaAri, 'y': yuko, 'pen': penalty};

  factory KumiteSide.fromJson(Map<String, dynamic>? j) => KumiteSide(
        points: (j?['p'] as num?)?.toInt() ?? 0,
        ippon: (j?['i'] as num?)?.toInt() ?? 0,
        wazaAri: (j?['w'] as num?)?.toInt() ?? 0,
        yuko: (j?['y'] as num?)?.toInt() ?? 0,
        penalty: (j?['pen'] as num?)?.toInt() ?? 0,
      );
}

/// Scores, SENSHU, warnings and the decision of a kumite bout. Every change gives a new bout,
/// so the control window keeps the earlier ones to undo. The clock lives apart ([BoutClock]).
class KumiteBout {
  final KumiteSide aka;
  final KumiteSide ao;

  /// First unopposed score advantage.
  final Side? senshu;

  /// SENSHU was withdrawn with less than 15 seconds left: nobody can get it any more (art. 12.2.9).
  final bool senshuLocked;

  /// Team bouts and round-robin bouts may end in a draw (HIKIWAKE) instead of HANTEI.
  final bool allowDraw;

  /// Time is up with equal scores, no SENSHU and no superiority: the panel votes (HANTEI).
  final bool awaitingHantei;
  final Side? winner;
  final KumiteWin? win;

  const KumiteBout({
    this.aka = const KumiteSide(),
    this.ao = const KumiteSide(),
    this.senshu,
    this.senshuLocked = false,
    this.allowDraw = false,
    this.awaitingHantei = false,
    this.winner,
    this.win,
  });

  bool get finished => win != null;
  KumiteSide side(Side s) => s == Side.aka ? aka : ao;

  KumiteBout _copy({
    KumiteSide? aka,
    KumiteSide? ao,
    Side? Function()? senshu,
    bool? senshuLocked,
    bool? allowDraw,
    bool? awaitingHantei,
    Side? winner,
    KumiteWin? win,
  }) =>
      KumiteBout(
        aka: aka ?? this.aka,
        ao: ao ?? this.ao,
        senshu: senshu == null ? this.senshu : senshu(),
        senshuLocked: senshuLocked ?? this.senshuLocked,
        allowDraw: allowDraw ?? this.allowDraw,
        awaitingHantei: awaitingHantei ?? this.awaitingHantei,
        winner: winner ?? this.winner,
        win: win ?? this.win,
      );

  KumiteBout _with(Side s, KumiteSide v) => s == Side.aka ? _copy(aka: v) : _copy(ao: v);

  KumiteBout _end(Side? winner, KumiteWin how) => _copy(winner: winner, win: how, awaitingHantei: false);

  /// YUKO (1), WAZA-ARI (2) or IPPON (3) for [s]. The very first score of the bout brings SENSHU
  /// (the control window takes it back for a simultaneous score); a lead of eight ends the bout.
  KumiteBout score(Side s, int value) {
    if (finished || awaitingHantei || value < 1 || value > 3) return this;
    final first = aka.points == 0 && ao.points == 0;
    var next = _with(s, side(s).plus(value));
    if (first && senshu == null && !senshuLocked) next = next._copy(senshu: () => s);
    final gap = next.aka.points - next.ao.points;
    if (gap.abs() >= 8) return next._end(gap > 0 ? Side.aka : Side.ao, KumiteWin.lead);
    return next;
  }

  /// Takes back one technique worth [value] from [s] (a score given by mistake). SENSHU stays: the
  /// control window withdraws it apart when needed.
  KumiteBout cancel(Side s, int value) {
    final x = side(s);
    final had = switch (value) { 3 => x.ippon, 2 => x.wazaAri, 1 => x.yuko, _ => 0 };
    if (finished || had == 0) return this;
    return _with(
      s,
      KumiteSide(
        points: x.points - value,
        ippon: x.ippon - (value == 3 ? 1 : 0),
        wazaAri: x.wazaAri - (value == 2 ? 1 : 0),
        yuko: x.yuko - (value == 1 ? 1 : 0),
        penalty: x.penalty,
      ),
    );
  }

  /// Gives SENSHU to [s] by hand (a score after a simultaneous exchange, a video review).
  KumiteBout giveSenshu(Side s) => finished || senshuLocked ? this : _copy(senshu: () => s);

  /// Withdraws SENSHU (TORIMASU). In the last 15 seconds nobody can get it again.
  KumiteBout withdrawSenshu({required bool lastSeconds}) =>
      finished ? this : _copy(senshu: () => null, senshuLocked: senshuLocked || lastSeconds);

  /// Sets [s]'s warnings to [level] (1–5, 0 clears). HANSOKU ends the bout for the opponent.
  KumiteBout penalize(Side s, int level) {
    if (finished) return this;
    final next = _with(s, side(s).withPenalty(level));
    return level >= kKumitePenalties.length ? next._end(s.other, KumiteWin.hansoku) : next;
  }

  /// SHIKKAKU (disqualified from the tournament) or KIKEN (absent, withdraws) of [s].
  KumiteBout disqualify(Side s, {bool kiken = false}) => finished ? this : _end(s.other, kiken ? KumiteWin.kiken : KumiteWin.shikkaku);

  KumiteBout setAllowDraw(bool v) => finished ? this : _copy(allowDraw: v);

  /// Time is up: more points, then SENSHU, then more IPPON, then more WAZA-ARI (art. 12.2.3);
  /// then a draw where allowed, else HANTEI.
  KumiteBout timeUp() {
    if (finished || awaitingHantei) return this;
    if (aka.points != ao.points) return _end(aka.points > ao.points ? Side.aka : Side.ao, KumiteWin.points);
    if (senshu != null) return _end(senshu, KumiteWin.senshu);
    if (aka.ippon != ao.ippon) return _end(aka.ippon > ao.ippon ? Side.aka : Side.ao, KumiteWin.ippon);
    if (aka.wazaAri != ao.wazaAri) return _end(aka.wazaAri > ao.wazaAri ? Side.aka : Side.ao, KumiteWin.wazaAri);
    if (allowDraw) return _end(null, KumiteWin.draw);
    return _copy(awaitingHantei: true);
  }

  /// The panel's majority vote after an undecided bout.
  KumiteBout hantei(Side s) => finished ? this : _end(s, KumiteWin.hantei);

  Map<String, dynamic> toJson() => {
        'aka': aka.toJson(),
        'ao': ao.toJson(),
        'senshu': senshu?.value,
        'locked': senshuLocked,
        'draw': allowDraw,
        'hantei': awaitingHantei,
        'winner': winner?.value,
        'win': win?.value,
      };

  factory KumiteBout.fromJson(Map<String, dynamic>? j) => KumiteBout(
        aka: KumiteSide.fromJson(j?['aka'] as Map<String, dynamic>?),
        ao: KumiteSide.fromJson(j?['ao'] as Map<String, dynamic>?),
        senshu: Side.parse(j?['senshu']),
        senshuLocked: j?['locked'] == true,
        allowDraw: j?['draw'] == true,
        awaitingHantei: j?['hantei'] == true,
        winner: Side.parse(j?['winner']),
        win: KumiteWin.parse(j?['win']),
      );
}

/// A kata bout judged by flags (WKF Kata rules art. 5.14): after both performances every judge
/// raises a red or a blue flag, and the majority wins. A disqualified side loses outright.
class KataBout {
  /// Judges on the panel: 3, 5 or 7 (WKF uses 5 with flags).
  final int judges;

  /// Red flags raised; null until the flags are entered.
  final int? akaFlags;

  /// The decision is on the big screens.
  final bool announced;

  /// KIKEN or SHIKKAKU of one side (art. 5.8, 6.4): the other wins.
  final Side? disqualified;

  const KataBout({this.judges = 5, this.akaFlags, this.announced = false, this.disqualified});

  int? get aoFlags => akaFlags == null ? null : judges - akaFlags!;

  Side? get winner {
    if (disqualified != null) return disqualified!.other;
    if (akaFlags == null) return null;
    return akaFlags! * 2 > judges ? Side.aka : Side.ao;
  }

  KataBout setJudges(int n) => KataBout(judges: n, disqualified: disqualified);

  KataBout setFlags(int aka) => KataBout(judges: judges, akaFlags: aka.clamp(0, judges), disqualified: disqualified);

  KataBout announce() => winner == null ? this : KataBout(judges: judges, akaFlags: akaFlags, announced: true, disqualified: disqualified);

  KataBout disqualify(Side? s) => KataBout(judges: judges, akaFlags: akaFlags, disqualified: s);

  Map<String, dynamic> toJson() => {'judges': judges, 'aka': akaFlags, 'shown': announced, 'out': disqualified?.value};

  factory KataBout.fromJson(Map<String, dynamic>? j) {
    final judges = (j?['judges'] as num?)?.toInt() ?? 5;
    return KataBout(
      judges: judges.isOdd && judges >= 3 ? judges : 5,
      akaFlags: (j?['aka'] as num?)?.toInt(),
      announced: j?['shown'] == true,
      disqualified: Side.parse(j?['out']),
    );
  }
}

/// The bout clock: counts down the effective time, stopped at each YAME.
class BoutClock {
  final int durationMs;
  final int remainingMs;

  /// When it was last started; null while stopped.
  final DateTime? startedAt;

  const BoutClock({required this.durationMs, int? remainingMs, this.startedAt}) : remainingMs = remainingMs ?? durationMs;

  bool get running => startedAt != null;

  int left(DateTime now) {
    final r = startedAt == null ? remainingMs : remainingMs - now.difference(startedAt!).inMilliseconds;
    return r < 0 ? 0 : r;
  }

  BoutClock start(DateTime now) => running || remainingMs <= 0 ? this : BoutClock(durationMs: durationMs, remainingMs: remainingMs, startedAt: now);

  BoutClock stop(DateTime now) => BoutClock(durationMs: durationMs, remainingMs: left(now));

  /// Sets the time left (a correction), keeping it running if it was.
  BoutClock setLeft(int ms, DateTime now) =>
      BoutClock(durationMs: durationMs, remainingMs: ms.clamp(0, 60 * 60 * 1000), startedAt: running ? now : null);

  /// A new bout length; the clock stops and starts over.
  BoutClock reset([int? durationMs]) => BoutClock(durationMs: durationMs ?? this.durationMs);

  Map<String, dynamic> toJson(DateTime now) => {'dur': durationMs, 'left': left(now), 'run': running, 'at': now.millisecondsSinceEpoch};

  /// Read on a big screen: a running clock keeps counting from when the message was sent.
  factory BoutClock.fromJson(Map<String, dynamic>? j) {
    final dur = (j?['dur'] as num?)?.toInt() ?? 0;
    final left = (j?['left'] as num?)?.toInt() ?? dur;
    final at = (j?['at'] as num?)?.toInt();
    return BoutClock(
      durationMs: dur,
      remainingMs: left,
      startedAt: j?['run'] == true && at != null ? DateTime.fromMillisecondsSinceEpoch(at) : null,
    );
  }
}

/// "m:ss" of [ms], rounding up so that 0:00 shows only when the time is over.
String formatBoutTime(int ms) {
  final s = (ms / 1000).ceil();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// [ms] left as `m:ss` and its hundredths apart (`.cc`), for the clocks that show them.
(String, String) formatBoutTimeFine(int ms) {
  final left = ms < 0 ? 0 : ms;
  final s = left ~/ 1000;
  return ('${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}', '.${(left % 1000 ~/ 10).toString().padLeft(2, '0')}');
}

/// The time typed into the clock: `1:23`, `1:23.45`, `45` or `14,5` (seconds); null when it is
/// not a time, or over 20 minutes.
int? parseBoutTime(String text) {
  final m = RegExp(r'^(?:(\d{1,2}):)?(\d{1,4})(?:[.,](\d{1,2}))?$').firstMatch(text.trim());
  if (m == null) return null;
  final min = int.parse(m[1] ?? '0');
  final sec = int.parse(m[2]!);
  if (m[1] != null && (sec > 59 || m[2]!.length > 2)) return null;
  final frac = m[3] == null ? 0 : int.parse(m[3]!.padRight(2, '0')) * 10;
  final ms = (min * 60 + sec) * 1000 + frac;
  return ms > 20 * 60 * 1000 ? null : ms;
}

/// A competitor on the scoreboard: name, unit, and in kata the kata announced. In a team match
/// [name] is the team and [member] who fights the current bout.
class BoardCompetitor {
  final String name;
  final String unit;
  final String kata;
  final String member;

  /// What the control window picked it from (a registration, or club and team number); not shown.
  final String ref;

  const BoardCompetitor({this.name = '', this.unit = '', this.kata = '', this.member = '', this.ref = ''});

  BoardCompetitor copyWith({String? name, String? unit, String? kata, String? member, String? ref}) => BoardCompetitor(
        name: name ?? this.name,
        unit: unit ?? this.unit,
        kata: kata ?? this.kata,
        member: member ?? this.member,
        ref: ref ?? this.ref,
      );

  Map<String, dynamic> toJson() => {'name': name, 'unit': unit, 'kata': kata, 'member': member, 'ref': ref};

  factory BoardCompetitor.fromJson(Map<String, dynamic>? j) => BoardCompetitor(
        name: j?['name'] as String? ?? '',
        unit: j?['unit'] as String? ?? '',
        kata: j?['kata'] as String? ?? '',
        member: j?['member'] as String? ?? '',
        ref: j?['ref'] as String? ?? '',
      );
}

// ------------------------------------------------------------------ team kumite

/// One bout of a team match as it counts for the match (WKF Kumite rules art. 12.5).
class TeamBout {
  final String akaMember;
  final String aoMember;
  final int akaPoints;
  final int aoPoints;

  /// Null for a draw (HIKIWAKE).
  final Side? winner;
  final KumiteWin? win;

  /// The extra bout fought after a tie in bouts and points (art. 12.5.2).
  final bool extra;

  const TeamBout({
    this.akaMember = '',
    this.aoMember = '',
    this.akaPoints = 0,
    this.aoPoints = 0,
    this.winner,
    this.win,
    this.extra = false,
  });

  /// The record of a finished [bout]. A member who loses by KIKEN, HANSOKU or SHIKKAKU scores 0 and
  /// the opponent 8 (art. 3.6.8, 10.6.1, 12.5.5).
  factory TeamBout.of(KumiteBout bout, {String akaMember = '', String aoMember = '', bool extra = false}) {
    var aka = bout.aka.points;
    var ao = bout.ao.points;
    if (bout.win == KumiteWin.kiken || bout.win == KumiteWin.hansoku || bout.win == KumiteWin.shikkaku) {
      aka = bout.winner == Side.aka ? 8 : 0;
      ao = bout.winner == Side.ao ? 8 : 0;
    }
    return TeamBout(
      akaMember: akaMember,
      aoMember: aoMember,
      akaPoints: aka,
      aoPoints: ao,
      winner: bout.winner,
      win: bout.win,
      extra: extra,
    );
  }

  int points(Side s) => s == Side.aka ? akaPoints : aoPoints;
  String member(Side s) => s == Side.aka ? akaMember : aoMember;

  Map<String, dynamic> toJson() => {
        'aka': akaMember,
        'ao': aoMember,
        'ap': akaPoints,
        'op': aoPoints,
        'winner': winner?.value,
        'win': win?.value,
        'extra': extra,
      };

  factory TeamBout.fromJson(Map<String, dynamic> j) => TeamBout(
        akaMember: j['aka'] as String? ?? '',
        aoMember: j['ao'] as String? ?? '',
        akaPoints: (j['ap'] as num?)?.toInt() ?? 0,
        aoPoints: (j['op'] as num?)?.toInt() ?? 0,
        winner: Side.parse(j['winner']),
        win: KumiteWin.parse(j['win']),
        extra: j['extra'] == true,
      );
}

/// A team match: the bouts fought so far and who wins it (WKF Kumite rules art. 12.5, elimination):
/// more bouts won; then more points, counting won and lost bouts; then an extra bout, decided by
/// HANTEI if need be. The match ends as soon as a team has won more bouts than the other can still
/// reach.
class TeamMatch {
  /// Bouts planned: 5 for men's teams, 3 for women's (art. 3.5).
  final int bouts;
  final List<TeamBout> results;

  const TeamMatch({this.bouts = 5, this.results = const []});

  List<TeamBout> get regular => [for (final r in results) if (!r.extra) r];
  TeamBout? get extraBout => results.where((r) => r.extra).lastOrNull;

  int wins(Side s) => regular.where((r) => r.winner == s).length;
  int points(Side s) => regular.fold(0, (sum, r) => sum + r.points(s));
  int get remaining => bouts > regular.length ? bouts - regular.length : 0;

  Side? get winner {
    final extra = extraBout;
    if (extra != null) return extra.winner;
    final aka = wins(Side.aka);
    final ao = wins(Side.ao);
    if (aka > ao + remaining) return Side.aka;
    if (ao > aka + remaining) return Side.ao;
    if (remaining > 0) return null;
    if (aka != ao) return aka > ao ? Side.aka : Side.ao;
    final pa = points(Side.aka);
    final po = points(Side.ao);
    if (pa != po) return pa > po ? Side.aka : Side.ao;
    return null;
  }

  bool get finished => winner != null;

  /// Every bout fought, bouts and points equal: the next bout is the extra one.
  bool get needsExtra => winner == null && remaining == 0;

  /// Number of the next bout (1-based), or 0 once the match is over.
  int get nextBout => finished ? 0 : regular.length + 1;

  /// How the match was won, for the big screens.
  String? get reason {
    final w = winner;
    if (w == null) return null;
    final mine = wins(w);
    final theirs = wins(w.other);
    if (extraBout != null) return 'Thắng trận phụ';
    if (mine != theirs) return remaining > 0 ? 'Thắng sớm $mine–$theirs trận' : 'Thắng $mine–$theirs trận';
    return 'Bằng $mine–$theirs trận, hơn điểm ${points(w)}–${points(w.other)}';
  }

  TeamMatch record(TeamBout b) => TeamMatch(bouts: bouts, results: [...results, b]);

  /// Takes back the last bout recorded.
  TeamMatch dropLast() => results.isEmpty ? this : TeamMatch(bouts: bouts, results: results.sublist(0, results.length - 1));

  TeamMatch setBouts(int n) => TeamMatch(bouts: n.clamp(1, 9), results: results);

  Map<String, dynamic> toJson() => {'bouts': bouts, 'results': [for (final r in results) r.toJson()]};

  factory TeamMatch.fromJson(Map<String, dynamic> j) => TeamMatch(
        bouts: ((j['bouts'] as num?)?.toInt() ?? 5).clamp(1, 9),
        results: [for (final r in (j['results'] as List? ?? const [])) TeamBout.fromJson(r as Map<String, dynamic>)],
      );
}

// ------------------------------------------------------------------ kata repetition

/// How kata may be repeated across the rounds of a tournament.
enum KataRepeat {
  /// WKF Kata rules art. 5.2: a different kata each round for the first rounds (5, or 4 under 14);
  /// then a kata may come back, never two rounds in a row and never more than twice; in the medal
  /// round any kata not yet performed twice.
  wkf('wkf', 'Theo luật WKF'),
  never('never', 'Không được lặp lại bài nào'),
  free('free', 'Được lặp lại tự do');

  final String value;
  final String label;

  const KataRepeat(this.value, this.label);

  static KataRepeat parse(Object? v) => values.where((r) => r.value == v).firstOrNull ?? wkf;
}

/// A tournament's rule on repeating kata.
class KataRule {
  final KataRepeat repeat;

  /// Rounds that each need a new kata: 5 in WKF ...
  final int distinctRounds;

  /// ... and 4 for categories under 14 years (art. 5.2.2).
  final int distinctRoundsUnder14;

  const KataRule({this.repeat = KataRepeat.wkf, this.distinctRounds = 5, this.distinctRoundsUnder14 = 4});

  /// Why [kata] may not be performed after [performed] (the kata of the earlier rounds, in order);
  /// null when it may.
  String? check(List<String> performed, String kata, {bool medalRound = false, bool under14 = false}) {
    final k = kataKey(kata);
    if (k.isEmpty) return null;
    final times = performed.where((p) => kataKey(p) == k).length;
    switch (repeat) {
      case KataRepeat.free:
        return null;
      case KataRepeat.never:
        return times > 0 ? 'Bài này đã diễn ở vòng trước; giải không cho lặp lại bài.' : null;
      case KataRepeat.wkf:
        if (times >= 2) return 'Bài này đã diễn 2 lần; không được diễn lần thứ ba.';
        if (medalRound) return null;
        // in the first rounds the wider rule says more than "not twice in a row"
        final rounds = under14 ? distinctRoundsUnder14 : distinctRounds;
        if (performed.length < rounds && times > 0) return 'Trong $rounds vòng đầu, mỗi vòng phải diễn một bài khác.';
        if (performed.isNotEmpty && kataKey(performed.last) == k) return 'Không được diễn một bài ở hai vòng liền nhau.';
        return null;
    }
  }

  Map<String, dynamic> toJson() => {'repeat': repeat.value, 'rounds': distinctRounds, 'rounds14': distinctRoundsUnder14};

  factory KataRule.fromJson(Map<String, dynamic>? j) => KataRule(
        repeat: KataRepeat.parse(j?['repeat']),
        distinctRounds: ((j?['rounds'] as num?)?.toInt() ?? 5).clamp(1, 10),
        distinctRoundsUnder14: ((j?['rounds14'] as num?)?.toInt() ?? 4).clamp(1, 10),
      );
}

/// A kata name compared without case, spaces, punctuation or the list number ("068 Papuren").
String kataKey(String name) => name.toLowerCase().replaceAll(RegExp(r'^\s*\d+[\s.·-]*'), '').replaceAll(RegExp(r'[^a-z0-9]'), '');

// ------------------------------------------------------------------ countdown

/// A countdown on the big screens, apart from the bout clock: the 35 seconds a kata competitor has
/// from the call to the first move (WKF Kata rules 2026), or a break between categories.
class BoardCountdown {
  /// A break covers the whole board; the kata call shows over it.
  final bool pause;
  final BoutClock clock;

  const BoardCountdown({required this.pause, required this.clock});

  /// WKF: 35 seconds from the call to the start of the kata.
  static const kataCallMs = 35000;

  /// WKF: a team's kata and Bunkai in a medal bout, 5 minutes in all.
  static const teamMedalMs = 5 * 60000;

  BoardCountdown withClock(BoutClock c) => BoardCountdown(pause: pause, clock: c);

  Map<String, dynamic> toJson(DateTime now) => {'pause': pause, 'clock': clock.toJson(now)};

  factory BoardCountdown.fromJson(Map<String, dynamic> j) =>
      BoardCountdown(pause: j['pause'] == true, clock: BoutClock.fromJson(j['clock'] as Map<String, dynamic>?));
}

// ------------------------------------------------------------------ frame

const _keep = Object();

/// Everything a big screen shows, as the control window sends it.
class ScoreboardFrame {
  final bool kata;
  final String title;
  final String category;
  final String round;
  final BoardCompetitor aka;
  final BoardCompetitor ao;
  final KumiteBout kumite;
  final KataBout kataBout;
  final BoutClock clock;

  /// A team kumite match (null: individual bouts).
  final TeamMatch? team;

  /// The mat of the bout, from "Lịch thi đấu" (0: not known).
  final int mat;

  /// The kata call or a break, while one is on.
  final BoardCountdown? countdown;

  const ScoreboardFrame({
    this.kata = false,
    this.title = '',
    this.category = '',
    this.round = '',
    this.aka = const BoardCompetitor(),
    this.ao = const BoardCompetitor(),
    this.kumite = const KumiteBout(),
    this.kataBout = const KataBout(),
    this.clock = const BoutClock(durationMs: 120000),
    this.team,
    this.mat = 0,
    this.countdown,
  });

  BoardCompetitor competitor(Side s) => s == Side.aka ? aka : ao;

  /// A team match counts only in kumite.
  TeamMatch? get teamMatch => kata ? null : team;

  ScoreboardFrame copyWith({
    bool? kata,
    String? title,
    String? category,
    String? round,
    BoardCompetitor? aka,
    BoardCompetitor? ao,
    KumiteBout? kumite,
    KataBout? kataBout,
    BoutClock? clock,
    Object? team = _keep,
    int? mat,
    Object? countdown = _keep,
  }) =>
      ScoreboardFrame(
        kata: kata ?? this.kata,
        title: title ?? this.title,
        category: category ?? this.category,
        round: round ?? this.round,
        aka: aka ?? this.aka,
        ao: ao ?? this.ao,
        kumite: kumite ?? this.kumite,
        kataBout: kataBout ?? this.kataBout,
        clock: clock ?? this.clock,
        team: identical(team, _keep) ? this.team : team as TeamMatch?,
        mat: mat ?? this.mat,
        countdown: identical(countdown, _keep) ? this.countdown : countdown as BoardCountdown?,
      );

  ScoreboardFrame withCompetitor(Side s, BoardCompetitor c) => s == Side.aka ? copyWith(aka: c) : copyWith(ao: c);

  Map<String, dynamic> toJson(DateTime now) => {
        'v': 1,
        'mode': kata ? 'kata' : 'kumite',
        'title': title,
        'category': category,
        'round': round,
        'aka': aka.toJson(),
        'ao': ao.toJson(),
        'kumite': kumite.toJson(),
        'kata': kataBout.toJson(),
        'clock': clock.toJson(now),
        if (team != null) 'team': team!.toJson(),
        if (mat > 0) 'mat': mat,
        if (countdown != null) 'count': countdown!.toJson(now),
      };

  factory ScoreboardFrame.fromJson(Map<String, dynamic> j) => ScoreboardFrame(
        kata: j['mode'] == 'kata',
        title: j['title'] as String? ?? '',
        category: j['category'] as String? ?? '',
        round: j['round'] as String? ?? '',
        aka: BoardCompetitor.fromJson(j['aka'] as Map<String, dynamic>?),
        ao: BoardCompetitor.fromJson(j['ao'] as Map<String, dynamic>?),
        kumite: KumiteBout.fromJson(j['kumite'] as Map<String, dynamic>?),
        kataBout: KataBout.fromJson(j['kata'] as Map<String, dynamic>?),
        clock: BoutClock.fromJson(j['clock'] as Map<String, dynamic>?),
        team: j['team'] is Map<String, dynamic> ? TeamMatch.fromJson(j['team'] as Map<String, dynamic>) : null,
        mat: (j['mat'] as num?)?.toInt() ?? 0,
        countdown: j['count'] is Map<String, dynamic> ? BoardCountdown.fromJson(j['count'] as Map<String, dynamic>) : null,
      );
}
