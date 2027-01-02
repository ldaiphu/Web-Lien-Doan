import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/screen/admin/bracket_board.dart' show reportKeptPodium;
import 'package:presentation/screen/scoreboard/scoreboard_display.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart' show siteOrigin;
import 'package:presentation/utils/format.dart';
import 'package:presentation/utils/web_frame.dart';
import 'package:ui_kit/ui_kit.dart';

/// Address of the control window, for [tournamentId] when given.
String scoreboardUrl([String? tournamentId, String? bracketId, String? boutKey]) => Uri.parse('${siteOrigin()}/bang-diem')
    .replace(queryParameters: {
      'giai': ?tournamentId,
      'so-do': ?bracketId,
      'tran': ?boutKey,
    })
    .toString()
    .replaceFirst(RegExp(r'\?$'), '');

/// Address of a big screen; the second one shows AO on the left.
String scoreboardScreenUrl({bool swap = false}) => '${siteOrigin()}/bang-diem/man-hinh${swap ? '?doi-ben=1' : ''}';

/// Rounds offered with one tap.
const kScoreboardRounds = ['Vòng loại', 'Vòng 1/8', 'Tứ kết', 'Bán kết', 'Chung kết', 'Đấu vớt', 'Tranh HCĐ'];

/// Bout lengths offered with one tap, in seconds; any other is typed in.
const kBoutLengths = [60, 90, 120, 180];

const _storeKey = 'karatelamdong.scoreboard';
const _kataLogKey = 'karatelamdong.kataLog';
const _kataRulesKey = 'karatelamdong.kataRules';
const _sidesKey = 'karatelamdong.scoreboardSides';

/// Opens the control window of the mat scoreboard in a new tab.
/// Always the same tab, so a bout opened from a bracket replaces the one before instead of
/// leaving one tab per bout.
void openScoreboard([String? tournamentId, String? bracketId, String? boutKey]) =>
    openTab(scoreboardUrl(tournamentId, bracketId, boutKey), 'karate-scoreboard-control');

/// The mat's control window (`/bang-diem?giai=<id>`): the scorekeeper's laptop. It keeps the bout,
/// runs the clock and the buzzer, and sends every change to the big screens of this browser
/// ([ScoreboardDisplay]). Nothing is saved on the server; the bout survives a reload.
class ScoreboardControl extends StatefulWidget {
  final String? tournamentId;

  /// A bout of a draw to load ("Mở bảng điểm" in "Nhập kết quả trận"): its bracket and bout key.
  final String? bracketId;
  final String? boutKey;

  /// The time (tests).
  final DateTime Function()? clock;

  const ScoreboardControl({super.key, this.tournamentId, this.bracketId, this.boutKey, this.clock});

  @override
  State<ScoreboardControl> createState() => _ScoreboardControlState();
}

class _ScoreboardControlState extends State<ScoreboardControl> {
  ScoreboardFrame _f = const ScoreboardFrame();
  String? _tournamentId;
  String _category = '';
  final List<ScoreboardFrame> _undo = [];
  Timer? _tick;
  bool _warned = false;
  bool _syncing = false;
  late final void Function() _stopListen;
  AppState? _state;

  /// Names the bout in the kata log, so that announcing it again replaces its entries.
  String _boutId = '';

  /// The bout of a draw this bout is for, when it was picked from one: bracket id and bout key.
  String? _bracketId;
  String? _boutKey;
  bool _bracketsAsked = false;

  /// The category of the bout last written to its bracket, so "Trận kế tiếp" stays in it.
  String? _lastBracketId;

  /// AO on the left of this control window, to match where the person at the table sees the
  /// referee's corners; the big screens keep their own side.
  bool _flipped = false;

  /// Screen 2 with AKA on the left after all (it opens with AO on the left, for the far side of
  /// the mat). Both choices are remembered for the next bouts.
  bool _screen2Aka = false;

  /// The length of the next break, in minutes, typed in its box.
  final _breakMinutes = TextEditingController(text: '5');

  /// Tournaments whose "Lịch thi đấu" was asked for, to show the bout's mat.
  final Set<String> _scheduleAsked = {};

  /// The corners from left to right on this window.
  void _flip() {
    setState(() => _flipped = !_flipped);
    _saveSides();
  }

  void _flipScreen2() {
    setState(() => _screen2Aka = !_screen2Aka);
    _saveSides();
    _broadcast();
  }

  void _saveSides() => keepLocal(_sidesKey, jsonEncode({'bang': _flipped, 'mh2': _screen2Aka}));

  void _restoreSides() {
    try {
      final j = jsonDecode(readLocal(_sidesKey) ?? '{}') as Map<String, dynamic>;
      _flipped = j['bang'] == true;
      _screen2Aka = j['mh2'] == true;
    } catch (_) {}
  }

  List<Side> get _sides => _flipped ? const [Side.ao, Side.aka] : const [Side.aka, Side.ao];
  bool _savingBracket = false;

  /// Kata performed, per tournament, category and competitor ([_logKey]), oldest first.
  Map<String, List<_KataDone>> _kataLog = {};

  /// Each tournament's rule on repeating kata (by tournament id; '_' without one).
  Map<String, KataRule> _kataRules = {};

  final _title = TextEditingController();
  final _round = TextEditingController();
  final _names = {for (final s in Side.values) s: TextEditingController()};
  final _units = {for (final s in Side.values) s: TextEditingController()};
  final _katas = {for (final s in Side.values) s: TextEditingController()};
  final _kataFocus = {for (final s in Side.values) s: FocusNode()};

  /// What the big screens show now. In kata it waits until both kata are named (the user,
  /// 2027-01-01: "nhập tên kata rồi mới chiếu lên màn hình 2"), so the screens keep the bout
  /// before meanwhile.
  ScoreboardFrame? _shown;
  final _members = {for (final s in Side.values) s: TextEditingController()};

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _tournamentId = widget.tournamentId;
    _restore();
    _restoreKata();
    _restoreSides();
    if (_boutId.isEmpty) _boutId = _newId();
    _syncFields();
    // the kata picker writes its text itself (a pick from the list, or typing)
    for (final s in Side.values) {
      _katas[s]!.addListener(() {
        if (!_syncing && _katas[s]!.text.trim() != _f.competitor(s).kata) _typed(s);
      });
    }
    for (final s in Side.values) {
      // a kata typed by hand counts once the field is left
      _kataFocus[s]!.addListener(() {
        if (!mounted) return;
        setState(() {});
        _broadcast();
      });
    }
    _stopListen = listenScoreboard((m) {
      if (m == kScoreboardHello) _broadcast();
    });
    _tick = Timer.periodic(const Duration(milliseconds: 100), (_) => _onTick());
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.read(context);
    if (!identical(s, _state)) {
      _state?.removeListener(_broadcast);
      _state = s..addListener(_broadcast);
    }
    _askBrackets();
  }

  // ---------------------------------------------------------------- draws

  /// Reads the tournament's draws once, and loads the bout the address names.
  Future<void> _askBrackets() async {
    final state = _state;
    final id = _tournamentId;
    if (state == null || id == null || _bracketsAsked || !(state.canViewTournament(id) || state.canScoreBrackets(id))) return;
    _bracketsAsked = true;
    try {
      await state.loadBrackets(id);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final b = state.brackets[id]?.where((x) => x.id == widget.bracketId).firstOrNull;
    final bout = b?.play.bout(widget.boutKey ?? '');
    if (b != null && bout != null && bout.a >= 0 && bout.b >= 0) {
      _loadBracketBout(b, bout);
    } else {
      setState(() {});
    }
  }

  TournamentBracket? get _bracket =>
      _bracketId == null ? null : _state?.brackets[_tournamentId]?.where((b) => b.id == _bracketId).firstOrNull;

  BracketBout? get _bracketBout => _bracket?.play.bout(_boutKey ?? '');

  /// The bout after this one, as "Sơ đồ điều khiển" marks it: the first bout of the same
  /// category with both corners known, then one of another category.
  (TournamentBracket, BracketBout)? get _nextBout {
    final list = _state?.brackets[_tournamentId] ?? const <TournamentBracket>[];
    final here = _bracketId ?? _lastBracketId;
    (TournamentBracket, BracketBout)? first(Iterable<TournamentBracket> bs) {
      for (final b in bs) {
        for (final bout in b.play.readyBouts) {
          if (!(b.id == _bracketId && bout.key == _boutKey)) return (b, bout);
        }
      }
      return null;
    }
    return first(list.where((b) => b.id == here)) ?? first(list.where((b) => b.id != here));
  }

  /// "Trận kế tiếp": writes the decided bout to its bracket first, then loads the next one.
  Future<void> _goNext() async {
    if (_bracketBout != null && _decided != null) {
      await _saveToBracket();
      if (!mounted || _bracketId != null) return; // not saved: the message says why
    }
    final next = _nextBout;
    if (next != null) _loadBracketBout(next.$1, next.$2);
  }

  /// A new bout set up from bout [bout] of [b]: its category, round, AKA and AO.
  void _loadBracketBout(TournamentBracket b, BracketBout bout) {
    _newBout();
    _pickCategory(b.category);
    final play = b.play;
    BoardCompetitor who(int i) {
      final e = b.entrants[i];
      return BoardCompetitor(name: e.name, unit: e.isTeam ? '' : e.unit ?? '', ref: e.registrationId ?? '');
    }
    setState(() {
      _bracketId = b.id;
      _boutKey = bout.key;
    });
    _apply(
      _f.copyWith(round: bout.repechage ? 'Đấu vớt' : play.roundName(bout.round), aka: who(bout.a), ao: who(bout.b)),
      undoable: false,
      sync: true,
    );
  }

  /// Who won this bout, once it is decided (a whole team match, for a team).
  Side? get _decided {
    if (_f.kata) return _f.kataBout.winner;
    final team = _f.teamMatch;
    if (team != null) return team.winner;
    return _f.kumite.finished ? _f.kumite.winner : null;
  }

  String get _score {
    if (_f.kata) {
      final b = _f.kataBout;
      return b.disqualified != null ? 'Kiken' : '${b.akaFlags ?? 0}–${(b.judges) - (b.akaFlags ?? 0)} cờ';
    }
    final team = _f.teamMatch;
    if (team != null) return '${team.wins(Side.aka)}–${team.wins(Side.ao)} trận';
    return '${_f.kumite.aka.points}–${_f.kumite.ao.points}';
  }

  /// "Ghi kết quả vào sơ đồ": the winner goes on in the draw.
  Future<void> _saveToBracket() async {
    final b = _bracket;
    final bout = _bracketBout;
    final side = _decided;
    final state = _state;
    if (b == null || bout == null || side == null || state == null) return;
    final winner = side == Side.aka ? bout.a : bout.b;
    final loser = side == Side.aka ? bout.b : bout.a;
    setState(() => _savingBracket = true);
    try {
      final kept = await state.setBracketBout(b, bout.key, BoutResult(winner: winner, loser: loser, score: _score));
      // the control bracket in the admin window reads it again
      broadcastBracketChange(b.tournamentId);
      if (!mounted) return;
      setState(() {
        _lastBracketId = b.id;
        _bracketId = null;
        _boutKey = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã ghi vào sơ đồ: ${b.entrants[winner].name} thắng ($_score).')),
      );
      await reportKeptPodium(context, b, kept);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message), backgroundColor: UIColor.redText));
      }
    } finally {
      if (mounted) setState(() => _savingBracket = false);
    }
  }

  @override
  void dispose() {
    _stopListen();
    _tick?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    _state?.removeListener(_broadcast);
    for (final c in [_title, _round, _breakMinutes, ..._names.values, ..._units.values, ..._katas.values, ..._members.values]) {
      c.dispose();
    }
    for (final f in _kataFocus.values) {
      f.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- state

  Tournament? get _tournament => _state?.tournamentById(_tournamentId);

  /// The frame as the big screens get it: the tournament's name as title.
  ScoreboardFrame get _outgoing => _f.copyWith(title: _tournament?.name ?? _title.text.trim(), mat: _mat);

  /// The mat "Lịch thi đấu" puts the category on; a mat account's own mat.
  int get _mat {
    final state = _state;
    if (state == null) return 0;
    if (state.isMat) return state.session.mat ?? 0;
    for (final s in state.scheduleOf(_tournamentId)?.slots ?? const <ScheduleSlot>[]) {
      if (s.category == _category) return s.mat;
    }
    return 0;
  }

  // the time alone could repeat (a fixed clock in tests), so a random part is added
  String _newId() => '${_now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30).toRadixString(36)}';

  /// A kata is named once picked from the WKF list, or typed and the field left.
  bool _kataNamed(Side s) {
    final k = _f.competitor(s).kata;
    return k.isNotEmpty && (kWkfKataLabels.contains(k) || !_kataFocus[s]!.hasFocus);
  }

  /// Both kata named, or the bout needs none (kumite, or a corner out by Kiken / Shikkaku).
  bool get _readyToShow => !_f.kata || _f.kataBout.disqualified != null || Side.values.every(_kataNamed);

  /// What the big screens show: the bout once it is ready. A kata bout waiting for its kata names
  /// keeps the last kata bout, or, coming from kumite, shows the kata board without kata names (it
  /// used to keep the kumite board); a countdown shows either way.
  ScoreboardFrame get _onScreen {
    if (_readyToShow) return _outgoing;
    final s = _shown;
    if (s != null && s.kata) return s.copyWith(countdown: _f.countdown);
    final o = _outgoing;
    return o.copyWith(aka: o.aka.copyWith(kata: ''), ao: o.ao.copyWith(kata: ''));
  }

  void _broadcast() {
    final f = _onScreen;
    if (_readyToShow) _shown = f;
    broadcastScoreboard(jsonEncode({...f.toJson(_now()), 'mh2Aka': _screen2Aka}));
  }

  void _save() => keepLocal(
        _storeKey,
        jsonEncode({'giai': _tournamentId, 'nd': _category, 'title': _title.text, 'bout': _boutId, 'frame': _f.toJson(_now())}),
      );

  void _restore() {
    try {
      final raw = readLocal(_storeKey);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      // a link to another tournament starts afresh
      if (widget.tournamentId != null && j['giai'] != widget.tournamentId) return;
      _tournamentId = j['giai'] as String?;
      _category = j['nd'] as String? ?? '';
      _title.text = j['title'] as String? ?? '';
      _boutId = j['bout'] as String? ?? '';
      final f = ScoreboardFrame.fromJson(j['frame'] as Map<String, dynamic>);
      // after a reload the clock waits for the scorekeeper
      _f = f.copyWith(clock: BoutClock(durationMs: f.clock.durationMs, remainingMs: f.clock.remainingMs));
      _warned = _f.clock.remainingMs <= 15000;
    } catch (_) {}
  }

  void _restoreKata() {
    try {
      final log = jsonDecode(readLocal(_kataLogKey) ?? '{}') as Map<String, dynamic>;
      _kataLog = {
        for (final e in log.entries) e.key: [for (final d in e.value as List) _KataDone.fromJson(d as Map<String, dynamic>)],
      };
      final rules = jsonDecode(readLocal(_kataRulesKey) ?? '{}') as Map<String, dynamic>;
      _kataRules = {for (final e in rules.entries) e.key: KataRule.fromJson(e.value as Map<String, dynamic>)};
    } catch (_) {}
  }

  void _saveKata() {
    keepLocal(_kataLogKey, jsonEncode({for (final e in _kataLog.entries) e.key: [for (final d in e.value) d.toJson()]}));
    keepLocal(_kataRulesKey, jsonEncode({for (final e in _kataRules.entries) e.key: e.value.toJson()}));
  }

  /// Puts the frame's names, units, kata, members and round in the fields (after a pick, an undo, a new bout).
  void _syncFields() {
    _syncing = true;
    try {
      for (final s in Side.values) {
        final c = _f.competitor(s);
        _names[s]!.text = c.name;
        _units[s]!.text = c.unit;
        _katas[s]!.text = c.kata;
        _members[s]!.text = c.member;
      }
      _round.text = _f.round;
    } finally {
      _syncing = false;
    }
  }

  void _apply(ScoreboardFrame next, {bool undoable = true, bool sync = false}) {
    if (undoable) {
      _undo.add(_f);
      if (_undo.length > 300) _undo.removeAt(0);
    }
    setState(() => _f = next);
    if (sync) _syncFields();
    _broadcast();
    _save();
  }

  void _undoLast() {
    if (_undo.isEmpty) return;
    final prev = _undo.removeLast();
    setState(() => _f = prev.copyWith(clock: _f.clock));
    _syncFields();
    _broadcast();
    _save();
  }

  void _setClock(BoutClock c) {
    _warned = c.left(_now()) <= 15000;
    _apply(_f.copyWith(clock: c), undoable: false);
  }

  void _onTick() {
    if (!mounted) return;
    final count = _f.countdown;
    if (count != null && count.clock.running) {
      if (count.clock.left(_now()) <= 0) {
        beep(count: 3, ms: 420);
        _apply(_f.copyWith(countdown: count.withClock(count.clock.stop(_now()))), undoable: false);
        return;
      }
      if (!_f.clock.running) return setState(() {});
    }
    if (!_f.clock.running) return;
    final left = _f.clock.left(_now());
    if (!_warned && left <= 15000 && left > 0) {
      _warned = true;
      beep(); // ATOSHI BARAKU: 15 seconds left
    }
    if (left <= 0) {
      beep(count: 3, ms: 420); // time up
      _apply(_f.copyWith(clock: _f.clock.stop(_now())), undoable: false);
    } else {
      setState(() {});
    }
  }

  void _toggleClock() {
    if (_f.kata || _f.kumite.finished || _f.teamMatch?.finished == true) return;
    final now = _now();
    final c = _f.clock;
    // starting the bout ends a countdown
    _apply(c.running ? _f.copyWith(clock: c.stop(now)) : _f.copyWith(clock: c.start(now), countdown: null), undoable: false);
  }

  /// The 35 seconds of a kata call, or [kataMs] (a team's kata and Bunkai), or a break of
  /// [_breakMinutes]; each starts at once.
  void _startCountdown({required bool pause, int kataMs = BoardCountdown.kataCallMs}) {
    final minutes = (int.tryParse(_breakMinutes.text.trim()) ?? 5).clamp(1, 60);
    _breakMinutes.text = '$minutes';
    final ms = pause ? minutes * 60000 : kataMs;
    _apply(_f.copyWith(countdown: BoardCountdown(pause: pause, clock: BoutClock(durationMs: ms).start(_now()))), undoable: false);
  }

  void _toggleCountdown() {
    final c = _f.countdown;
    if (c == null) return;
    final now = _now();
    _apply(_f.copyWith(countdown: c.withClock(c.clock.running ? c.clock.stop(now) : c.clock.start(now))), undoable: false);
  }

  void _endCountdown() => _apply(_f.copyWith(countdown: null), undoable: false);

  /// A new bout or its result ends the kata call; a break goes on.
  BoardCountdown? get _breakOnly => _f.countdown?.pause == true ? _f.countdown : null;

  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || !mounted || (ModalRoute.of(context)?.isCurrent == false)) return false;
    final typing = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;
    if (typing) return false;
    if (e.logicalKey == LogicalKeyboardKey.space) {
      _toggleClock();
      return true;
    }
    final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    if (ctrl && e.logicalKey == LogicalKeyboardKey.keyZ) {
      _undoLast();
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------------- actions

  /// Changes the bout as it is now (not as the button saw it when drawn: two quick clicks both count).
  void _kumite(KumiteBout Function(KumiteBout b) change) => _apply(_f.copyWith(kumite: change(_f.kumite)));
  void _kata(KataBout Function(KataBout b) change) => _apply(_f.copyWith(kataBout: change(_f.kataBout)));

  void _setMode(bool kata) {
    if (kata == _f.kata) return;
    if (_f.clock.running) _f = _f.copyWith(clock: _f.clock.stop(_now()));
    _apply(_f.copyWith(kata: kata, countdown: _breakOnly));
  }

  void _pickTournament(String? id) {
    setState(() {
      _tournamentId = id;
      _category = '';
    });
    _apply(_f.copyWith(category: ''), undoable: false);
  }

  /// WKF: 5 bouts for men's teams, 3 for women's (art. 3.5).
  int _defaultBouts([String? category]) {
    final c = category ?? _category;
    return _tournament?.categoryGenders[c] == kGenderFemale || foldVietnamese(c).contains(' nu') ? 3 : 5;
  }

  void _pickCategory(String category) {
    final t = _tournament;
    final folded = foldVietnamese(category);
    setState(() => _category = category);
    var next = _f.copyWith(category: t?.categoryLabel(category) ?? category);
    if (folded.contains('kata')) next = next.copyWith(kata: true);
    if (folded.contains('kumite')) next = next.copyWith(kata: false);
    // a team category runs team matches, an individual one single bouts
    final team = t?.isTeam(category) ?? false;
    if (team && next.team == null) {
      next = next.copyWith(team: TeamMatch(bouts: _defaultBouts(category)), kumite: next.kumite.setAllowDraw(true));
    } else if (!team && next.team != null) {
      next = next.copyWith(team: null, kumite: next.kumite.setAllowDraw(false));
    }
    _apply(next, undoable: false);
  }

  void _setTeam(bool on) => _apply(_f.copyWith(
        team: on ? TeamMatch(bouts: _defaultBouts()) : null,
        // team bouts may end in a draw (HIKIWAKE, art. 12.2.5)
        kumite: _f.kumite.setAllowDraw(on),
      ));

  void _pickCompetitor(Side s, BoardCompetitor c) {
    _apply(_f.withCompetitor(s, c.copyWith(kata: _f.competitor(s).kata)), sync: true);
  }

  void _typed(Side s) {
    final old = _f.competitor(s);
    final name = _names[s]!.text.trim();
    _apply(
      _f.withCompetitor(
        s,
        old.copyWith(
          name: name,
          unit: _units[s]!.text.trim(),
          kata: _katas[s]!.text.trim(),
          member: _members[s]!.text.trim(),
          // a name typed over a picked one no longer points at that entry
          ref: name == old.name ? old.ref : '',
        ),
      ),
      undoable: false,
    );
  }

  void _pickMember(Side s, String member) {
    _apply(_f.withCompetitor(s, _f.competitor(s).copyWith(member: member)), sync: true);
  }

  /// A new bout of the same kind: in a team match a draw counts, except in the extra bout.
  KumiteBout _freshKumite(TeamMatch? team) => KumiteBout(allowDraw: team == null ? _f.kumite.allowDraw : !team.needsExtra);

  /// Same competitors again, scores and clock back to the start.
  void _rematch() {
    _warned = false;
    _apply(
      _f.copyWith(
        kumite: _freshKumite(_f.team),
        kataBout: KataBout(judges: _f.kataBout.judges),
        clock: _f.clock.reset(),
      ),
    );
  }

  /// The next bout: scores, clock and names cleared (a team match starts over); the category,
  /// round and bout length stay.
  void _newBout() {
    _warned = false;
    _boutId = _newId();
    final team = _f.team == null ? null : TeamMatch(bouts: _f.team!.bouts);
    _apply(
      _f.copyWith(
        aka: const BoardCompetitor(),
        ao: const BoardCompetitor(),
        kumite: _freshKumite(team),
        kataBout: KataBout(judges: _f.kataBout.judges),
        clock: _f.clock.reset(),
        team: team,
        countdown: _breakOnly,
      ),
      sync: true,
    );
  }

  /// Records the finished bout in the team match and sets up the next one (or the extra bout).
  void _recordTeamBout() {
    final team = _f.team;
    final b = _f.kumite;
    if (team == null || !b.finished || team.finished) return;
    final next = team.record(TeamBout.of(b, akaMember: _f.aka.member, aoMember: _f.ao.member, extra: team.needsExtra));
    _warned = false;
    _apply(
      _f.copyWith(
        team: next,
        kumite: KumiteBout(allowDraw: !next.needsExtra),
        clock: _f.clock.reset(),
        aka: _f.aka.copyWith(member: ''),
        ao: _f.ao.copyWith(member: ''),
      ),
      sync: true,
    );
  }

  void _dropTeamBout() {
    final team = _f.team;
    if (team == null || team.results.isEmpty) return;
    final next = team.dropLast();
    _apply(_f.copyWith(team: next, kumite: _f.kumite.setAllowDraw(!next.needsExtra)));
  }

  void _setTeamBouts(int n) {
    final team = _f.team;
    if (team == null) return;
    final next = team.setBouts(n);
    _apply(_f.copyWith(team: next, kumite: _f.kumite.setAllowDraw(!next.needsExtra)));
  }

  void _swapCorners() => _apply(_f.copyWith(aka: _f.ao, ao: _f.aka), sync: true);

  Future<void> _customLength() async {
    final ms = await showDialog<int>(context: context, builder: (_) => _LengthDialog(initialMs: _f.clock.durationMs));
    if (ms != null && ms > 0) _setClock(_f.clock.reset(ms));
  }

  // ---------------------------------------------------------------- kata rules

  String get _tKey => _tournamentId ?? '_';
  KataRule get _kataRule => _kataRules[_tKey] ?? const KataRule();

  /// WKF art. 5.2.2: categories under 14 years.
  bool get _under14 {
    final age = _tournament?.categoryAges[_category]?.maxAge;
    return age != null && age < 14;
  }

  /// The final and the bronze bouts.
  bool get _medalRound {
    final r = foldVietnamese(_f.round);
    return r.contains('chung ket') || r.contains('tranh') || r.contains('huy chuong');
  }

  String _logKey(BoardCompetitor c) =>
      [_tKey, _category.isEmpty ? _f.category : _category, foldVietnamese(c.name).trim(), foldVietnamese(c.unit).trim()].join('|');

  /// Kata [s] performed in earlier bouts of this category (this bout left out).
  List<_KataDone> _performed(Side s) {
    final c = _f.competitor(s);
    if (c.name.trim().isEmpty) return const [];
    return [for (final d in _kataLog[_logKey(c)] ?? const <_KataDone>[]) if (d.bout != _boutId) d];
  }

  /// Why the kata [s] announced breaks the tournament's rule, or null.
  String? _kataProblem(Side s) => _kataRule.check(
        [for (final d in _performed(s)) d.kata],
        _f.competitor(s).kata,
        medalRound: _medalRound,
        under14: _under14,
      );

  /// Shows the decision and writes both kata into the log.
  void _announceKata() {
    if (_f.countdown?.pause == false) _f = _f.copyWith(countdown: null);
    _kata((b) => b.announce());
    setState(() {
      for (final s in Side.values) {
        final c = _f.competitor(s);
        if (c.name.trim().isEmpty || c.kata.trim().isEmpty) continue;
        final key = _logKey(c);
        _kataLog[key] = [
          for (final d in _kataLog[key] ?? const <_KataDone>[]) if (d.bout != _boutId) d,
          _KataDone(kata: c.kata, round: _f.round, bout: _boutId),
        ];
      }
    });
    _saveKata();
  }

  void _forgetKata(Side s, _KataDone done) {
    final key = _logKey(_f.competitor(s));
    setState(() => _kataLog[key] = [for (final d in _kataLog[key] ?? const <_KataDone>[]) if (!identical(d, done)) d]);
    _saveKata();
  }

  Future<void> _editKataRule() async {
    final rule = await showDialog<KataRule>(
      context: context,
      builder: (_) => _KataRuleDialog(initial: _kataRule, tournament: _tournament?.name ?? _title.text.trim()),
    );
    if (rule == null) return;
    setState(() => _kataRules[_tKey] = rule);
    _saveKata();
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // the bout's mat comes from "Lịch thi đấu"
    final tid = _tournamentId;
    if (tid != null && !state.isMat && !state.scheduleLoaded(tid) && _scheduleAsked.add(tid)) {
      state.loadSchedule(tid).then((_) {
        if (mounted) _broadcast();
      }, onError: (_) {});
    }
    return Scaffold(
      backgroundColor: UIColor.page,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= 1100;
          final pad = c.maxWidth < 700 ? 14.0 : 24.0;
          final setup = Column(children: [
            if (_tournamentId != null && (state.brackets[_tournamentId]?.isNotEmpty ?? false)) ...[
              _BracketPanel(control: this, state: state),
              const SizedBox(height: 16),
            ],
            _SetupPanel(control: this, state: state),
          ]);
          // the countdowns sit with the scoring, where the operator's hands are
          final bout = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _f.kata ? _KataPanel(control: this) : _KumitePanel(control: this),
            const SizedBox(height: 16),
            _CountdownPanel(control: this),
          ]);
          final preview = _PreviewPanel(frame: _onScreen, now: _now(), waiting: !_readyToShow);
          return SingleChildScrollView(
            padding: EdgeInsets.all(pad),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Header(control: this),
              const SizedBox(height: 18),
              if (wide)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 390, child: Column(children: [setup, const SizedBox(height: 16), preview])),
                  const SizedBox(width: 18),
                  Expanded(child: bout),
                ])
              else ...[
                bout,
                const SizedBox(height: 16),
                setup,
                const SizedBox(height: 16),
                preview,
              ],
            ]),
          );
        }),
      ),
    );
  }
}

// ------------------------------------------------------------------ header

class _Header extends StatelessWidget {
  final _ScoreboardControlState control;

  const _Header({required this.control});

  @override
  Widget build(BuildContext context) {
    final buttons = Wrap(spacing: 10, runSpacing: 10, children: [
      AppButton(
        key: const ValueKey('sb-open-screen'),
        label: 'Mở màn hình lớn',
        icon: Icons.tv_rounded,
        onPressed: () => openWindow(scoreboardScreenUrl(), 'karate-scoreboard-1'),
      ),
      AppOutlineButton(
        key: const ValueKey('sb-open-screen-2'),
        label: 'Mở màn hình 2',
        icon: Icons.tv_rounded,
        onPressed: () => openWindow(scoreboardScreenUrl(swap: true), 'karate-scoreboard-2'),
      ),
      AppOutlineButton(
        key: const ValueKey('sb-screen2-side'),
        label: control._screen2Aka ? 'Màn hình 2: AKA bên trái' : 'Màn hình 2: AO bên trái',
        icon: Icons.swap_horiz_rounded,
        onPressed: control._flipScreen2,
      ),
      AppOutlineButton(
        key: const ValueKey('sb-flip'),
        label: control._flipped ? 'Bảng này: AO bên trái' : 'Bảng này: AKA bên trái',
        icon: Icons.compare_arrows_rounded,
        onPressed: control._flip,
      ),
    ]);
    return Wrap(
      spacing: 20,
      runSpacing: 14,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('BẢNG ĐIỂM THI ĐẤU', style: AppTextStyle.eyebrow),
            const SizedBox(height: 4),
            Text('Bảng điều khiển của thảm đấu', style: AppTextStyle.h1.copyWith(fontSize: isPhone(context) ? 24 : 30)),
            const SizedBox(height: 6),
            Text(
              'Mở màn hình lớn, kéo cửa sổ đó sang máy chiếu hoặc TV rồi bấm đúp để toàn màn hình. '
              'Màn hình 2 cho phía bên kia thảm, mở ra với AO bên trái. Hai nút "Màn hình 2" và "Bảng này" đổi bên ngay, không cần mở lại cửa sổ, và được nhớ cho các trận sau. Phím cách: chạy / dừng giờ; Ctrl+Z: hoàn tác. '
              'Không cần internet khi đang thi đấu.',
              style: AppTextStyle.body,
            ),
          ]),
        ),
        buttons,
      ],
    );
  }
}

// ------------------------------------------------------------------ setup

/// "Trận trong sơ đồ": pick a bout of the tournament's draws, and write its winner back.
class _BracketPanel extends StatelessWidget {
  final _ScoreboardControlState control;
  final AppState state;

  const _BracketPanel({required this.control, required this.state});

  @override
  Widget build(BuildContext context) {
    final t = control._tournament;
    final list = state.brackets[control._tournamentId] ?? const <TournamentBracket>[];
    final ready = [
      for (final b in list)
        for (final bout in b.play.readyBouts) (b, bout),
    ];
    final current = control._bracketBout;
    final b = control._bracket;
    String name(TournamentBracket b, int i) => i >= 0 && i < b.entrants.length ? b.entrants[i].name : '…';
    final decided = control._decided;
    return AppPanel(
      key: const ValueKey('sb-bracket-panel'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Trận trong sơ đồ', style: AppTextStyle.h2),
        const SizedBox(height: 10),
        AppDropdown<String>(
          key: const ValueKey('sb-bracket-bout'),
          label: 'Chọn trận đã đủ hai bên (${ready.length})',
          value: current == null ? '' : '${b!.id}|${current.key}',
          hint: 'Chọn trận',
          items: [
            if (current == null) ('', ready.isEmpty ? 'Không còn trận chờ đấu' : 'Chọn trận'),
            if (current != null && !ready.any((r) => r.$1.id == b!.id && r.$2.key == current.key))
              ('${b!.id}|${current.key}', '${t?.categoryLabel(b.category) ?? b.category} · Trận ${current.number}'),
            for (final (rb, bout) in ready)
              ('${rb.id}|${bout.key}', '${t?.categoryLabel(rb.category) ?? rb.category} · Trận ${bout.number} · ${name(rb, bout.a)} – ${name(rb, bout.b)}'),
          ],
          onChanged: (v) {
            final hit = ready.where((r) => '${r.$1.id}|${r.$2.key}' == v).firstOrNull;
            if (hit != null) control._loadBracketBout(hit.$1, hit.$2);
          },
        ),
        if (current != null && b != null) ...[
          const SizedBox(height: 10),
          Text(
            decided == null ? 'Khi trận kết thúc, bấm "Ghi kết quả vào sơ đồ" để người thắng vào vòng sau.' : 'Trận đã có kết quả: ${decided.label} thắng (${control._score}).',
            style: AppTextStyle.small,
          ),
          const SizedBox(height: 8),
          AppButton(
            key: const ValueKey('sb-bracket-save'),
            label: 'Ghi kết quả vào sơ đồ',
            icon: Icons.account_tree_outlined,
            loading: control._savingBracket,
            onPressed: decided == null || control._savingBracket ? null : control._saveToBracket,
          ),
        ],
      ]),
    );
  }
}

/// The countdowns on the big screens: the 35 seconds of a kata call, and a break of a chosen
/// length between categories (kata and kumite).
class _CountdownPanel extends StatelessWidget {
  final _ScoreboardControlState control;

  const _CountdownPanel({required this.control});

  @override
  Widget build(BuildContext context) {
    final c = control._f.countdown;
    final now = control._now();
    final left = c?.clock.left(now) ?? 0;
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Đếm ngược trên màn hình', style: AppTextStyle.h2),
        const SizedBox(height: 12),
        if (c != null) ...[
          Row(children: [
            Expanded(
              child: Text(
                c.pause
                    ? 'Nghỉ giải lao'
                    : (c.clock.durationMs == BoardCountdown.teamMedalMs ? 'Kata và Bunkai đồng đội (5 phút)' : 'Chuẩn bị kata (35 giây)'),
                style: AppTextStyle.bodyStrong,
              ),
            ),
            Text(
              c.clock.durationMs > 60000 ? formatBoutTime(left) : '${(left / 1000).ceil()} giây',
              key: const ValueKey('sb-countdown-left'),
              style: AppTextStyle.h2.copyWith(color: left <= 0 ? UIColor.red : (c.clock.running ? UIColor.warning : UIColor.ink)),
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            AppOutlineButton(
              key: const ValueKey('sb-countdown-pause'),
              label: c.clock.running ? 'Tạm dừng' : 'Chạy tiếp',
              icon: c.clock.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
              onPressed: left <= 0 ? null : control._toggleCountdown,
            ),
            AppOutlineButton(
              key: const ValueKey('sb-countdown-off'),
              label: 'Tắt đếm ngược',
              icon: Icons.close_rounded,
              onPressed: control._endCountdown,
            ),
          ]),
          const SizedBox(height: 14),
        ],
        if (control._f.kata) ...[
          AppOutlineButton(
            key: const ValueKey('sb-kata-call'),
            label: 'Gọi VĐV: đếm 35 giây',
            icon: Icons.campaign_rounded,
            onPressed: () => control._startCountdown(pause: false),
          ),
          const SizedBox(height: 8),
          // WKF: in team medal bouts the kata and its Bunkai have 5 minutes in all
          AppOutlineButton(
            key: const ValueKey('sb-kata-team'),
            label: 'Đồng đội tranh huy chương: 5 phút',
            icon: Icons.groups_rounded,
            onPressed: () => control._startCountdown(pause: false, kataMs: BoardCountdown.teamMedalMs),
          ),
          const SizedBox(height: 10),
        ],
        Row(children: [
          SizedBox(
            width: 120,
            child: AppTextField(
              key: const ValueKey('sb-break-minutes'),
              label: 'Nghỉ (phút)',
              controller: control._breakMinutes,
              keyboardType: TextInputType.number,
              onSubmitted: (_) => control._startCountdown(pause: true),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton(
              key: const ValueKey('sb-break'),
              label: 'Nghỉ giải lao',
              icon: Icons.free_breakfast_rounded,
              expand: true,
              onPressed: () => control._startCountdown(pause: true),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _SetupPanel extends StatelessWidget {
  final _ScoreboardControlState control;
  final AppState state;

  const _SetupPanel({required this.control, required this.state});

  @override
  Widget build(BuildContext context) {
    final f = control._f;
    final tournaments = [for (final t in state.tournaments) if (t.id != null && state.canScoreBrackets(t.id)) t];
    final t = control._tournament;
    final entries = _entriesOf(state, t, control._category);
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Trận đấu', style: AppTextStyle.h2),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          key: const ValueKey('sb-mode'),
          segments: const [
            ButtonSegment(value: false, label: Text('Kumite'), icon: Icon(Icons.sports_martial_arts_rounded)),
            ButtonSegment(value: true, label: Text('Kata (cờ)'), icon: Icon(Icons.flag_rounded)),
          ],
          selected: {f.kata},
          showSelectedIcon: false,
          onSelectionChanged: (v) => control._setMode(v.first),
        ),
        const SizedBox(height: 14),
        if (tournaments.isNotEmpty)
          AppDropdown<String>(
            key: const ValueKey('sb-tournament'),
            label: 'Giải đấu',
            value: control._tournamentId ?? '',
            items: [('', 'Không theo giải trên trang'), for (final x in tournaments) (x.id!, x.name)],
            onChanged: (v) => control._pickTournament(v == null || v.isEmpty ? null : v),
          ),
        if (t == null) ...[
          if (tournaments.isNotEmpty) const SizedBox(height: 12),
          AppTextField(
            key: const ValueKey('sb-title'),
            label: 'Tên giải (hiện trên màn hình)',
            controller: control._title,
            hint: 'Ví dụ: Giải Karate các CLB',
            onChanged: (_) => control._apply(control._f, undoable: false),
          ),
        ] else ...[
          const SizedBox(height: 12),
          AppDropdown<String>(
            key: const ValueKey('sb-category'),
            label: 'Nội dung',
            value: control._category,
            hint: 'Chọn nội dung',
            items: [for (final c in t.categories) (c, t.categoryLabel(c))],
            onChanged: (v) => v == null ? null : control._pickCategory(v),
          ),
        ],
        const SizedBox(height: 12),
        AppTextField(
          key: const ValueKey('sb-round'),
          label: 'Vòng đấu',
          controller: control._round,
          hint: 'Ví dụ: Bán kết',
          onChanged: (v) => control._apply(control._f.copyWith(round: v.trim()), undoable: false),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final r in kScoreboardRounds)
            ChoiceChip(
              key: ValueKey('sb-round:$r'),
              label: Text(r),
              labelStyle: AppTextStyle.small.copyWith(color: f.round == r ? UIColor.white : UIColor.textBody),
              selected: f.round == r,
              selectedColor: UIColor.ink,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              onSelected: (_) {
                control._round.text = r;
                control._apply(control._f.copyWith(round: r), undoable: false);
              },
            ),
        ]),
        if (!f.kata) ...[
          const SizedBox(height: 10),
          _TeamSwitch(control: control),
        ],
        const SizedBox(height: 16),
        for (final s in Side.values) ...[
          _CompetitorFields(control: control, side: s, entries: entries, members: _membersOf(state, t, control._category, f.competitor(s).ref)),
          const SizedBox(height: 12),
        ],
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppOutlineButton(
            key: const ValueKey('sb-swap'),
            label: 'Đổi chỗ AKA và AO',
            icon: Icons.swap_vert_rounded,
            compact: true,
            onPressed: control._swapCorners,
          ),
        ]),
      ]),
    );
  }
}

/// Those entered in [category] of [t]: individuals by name, teams as their unit (and team number).
List<BoardCompetitor> _entriesOf(AppState s, Tournament? t, String category) {
  if (t == null || category.isEmpty) return const [];
  final regs = s.registrations.where((r) => r.tournamentId == t.id && r.category == category && !r.isCoach);
  final out = <String, BoardCompetitor>{};
  if (t.isTeam(category)) {
    final teamsOf = <String, Set<int>>{};
    for (final r in regs) {
      (teamsOf[r.clubId] ??= {}).add(r.teamNo ?? 1);
    }
    for (final MapEntry(key: club, value: teams) in teamsOf.entries) {
      for (final n in teams) {
        final unit = s.unitName(t.id, club);
        out['$club|$n'] = BoardCompetitor(name: teams.length > 1 ? '$unit · Đội $n' : unit, ref: '$club|$n');
      }
    }
  } else {
    for (final r in regs) {
      out[r.id ?? '${r.clubId}|${r.fullName}'] = BoardCompetitor(name: r.fullName, unit: s.unitName(t.id, r.clubId), ref: r.id ?? '');
    }
  }
  return out.values.toList()
    ..sort((a, b) {
      final c = compareVi(a.unit, b.unit);
      return c != 0 ? c : compareVi(a.name, b.name);
    });
}

class _CompetitorFields extends StatelessWidget {
  final _ScoreboardControlState control;
  final Side side;
  final List<BoardCompetitor> entries;

  /// Members of the team picked, in a team match.
  final List<String> members;

  const _CompetitorFields({required this.control, required this.side, required this.entries, this.members = const []});

  @override
  Widget build(BuildContext context) {
    final colour = side == Side.aka ? UIColor.scoreAka : UIColor.scoreAo;
    final current = control._f.competitor(side);
    final picked = entries.indexWhere((e) => e.name == current.name && e.unit == current.unit);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colour.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${side.label} · ${side.colour}', style: AppTextStyle.h3.copyWith(color: colour)),
        const SizedBox(height: 8),
        if (entries.isNotEmpty) ...[
          AppDropdown<int>(
            key: ValueKey('sb-pick:${side.value}'),
            value: picked < 0 ? null : picked,
            hint: 'Chọn trong ${entries.length} người / đội đã đăng ký',
            items: [for (var i = 0; i < entries.length; i++) (i, [entries[i].name, entries[i].unit].where((x) => x.isNotEmpty).join(' · '))],
            onChanged: (i) => i == null ? null : control._pickCompetitor(side, entries[i]),
          ),
          const SizedBox(height: 8),
        ],
        TextField(
          key: ValueKey('sb-name:${side.value}'),
          controller: control._names[side],
          style: AppTextStyle.input,
          decoration: appInputDecoration(hint: 'Họ và tên (hoặc tên đội)'),
          onChanged: (_) => control._typed(side),
        ),
        const SizedBox(height: 8),
        TextField(
          key: ValueKey('sb-unit:${side.value}'),
          controller: control._units[side],
          style: AppTextStyle.input,
          decoration: appInputDecoration(hint: 'Đơn vị'),
          onChanged: (_) => control._typed(side),
        ),
        if (control._f.kata) ...[
          const SizedBox(height: 8),
          _KataPicker(key: ValueKey('sb-kata:${side.value}'), controller: control._katas[side]!, focusNode: control._kataFocus[side]!),
        ],
        if (control._f.teamMatch != null) ...[
          const SizedBox(height: 10),
          Text('Vận động viên đánh trận này', style: AppTextStyle.label),
          const SizedBox(height: 6),
          if (members.isNotEmpty) ...[
            AppDropdown<String>(
              key: ValueKey('sb-member-pick:${side.value}'),
              value: members.contains(current.member) ? current.member : null,
              hint: 'Chọn trong ${members.length} thành viên của đội',
              items: [for (final m in members) (m, m)],
              onChanged: (m) => m == null ? null : control._pickMember(side, m),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            key: ValueKey('sb-member:${side.value}'),
            controller: control._members[side],
            style: AppTextStyle.input,
            decoration: appInputDecoration(hint: 'Họ và tên vận động viên'),
            onChanged: (_) => control._typed(side),
          ),
        ],
      ]),
    );
  }
}

// ------------------------------------------------------------------ kumite

class _KumitePanel extends StatelessWidget {
  final _ScoreboardControlState control;

  const _KumitePanel({required this.control});

  @override
  Widget build(BuildContext context) {
    final b = control._f.kumite;
    final team = control._f.teamMatch;
    return AppPanel(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(builder: (context, c) {
        final row = c.maxWidth >= 760;
        final clock = _ClockPanel(control: control);
        final aka = _KumiteSidePanel(control: control, side: control._sides.first);
        final ao = _KumiteSidePanel(control: control, side: control._sides.last);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (team != null) ...[
            _TeamPanel(control: control),
            const SizedBox(height: 12),
          ],
          if (team?.finished == true)
            const SizedBox.shrink()
          else if (row)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: aka),
                const SizedBox(width: 12),
                SizedBox(width: 250, child: clock),
                const SizedBox(width: 12),
                Expanded(child: ao),
              ]),
            )
          else ...[
            clock,
            const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: aka),
                const SizedBox(width: 8),
                Expanded(child: ao),
              ]),
            ),
          ],
          if ((b.awaitingHantei || b.finished) && team?.finished != true) ...[
            const SizedBox(height: 12),
            _Outcome(control: control),
          ],
          const SizedBox(height: 12),
          _BoutActions(control: control),
        ]);
      }),
    );
  }
}

/// One corner's buttons: points, SENSHU, warnings, KIKEN / SHIKKAKU, HANTEI.
class _KumiteSidePanel extends StatelessWidget {
  final _ScoreboardControlState control;
  final Side side;

  const _KumiteSidePanel({required this.control, required this.side});

  @override
  Widget build(BuildContext context) {
    final f = control._f;
    final b = f.kumite;
    final k = b.side(side);
    final colour = side == Side.aka ? UIColor.scoreAka : UIColor.scoreAo;
    final deep = side == Side.aka ? UIColor.scoreAkaDeep : UIColor.scoreAoDeep;
    final open = !b.finished && !b.awaitingHantei && f.teamMatch?.finished != true;
    final name = f.competitor(side).name;
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: colour, width: 2)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: colour,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${side.label} · ${side.colour}', style: AppTextStyle.h3.copyWith(color: UIColor.white)),
            Text(
              name.isEmpty ? 'Chưa nhập tên' : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.small.copyWith(color: UIColor.white),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text('${k.points}', key: ValueKey('sb-points:${side.value}'), style: AppTextStyle.scoreDigits(54, deep)),
              const Spacer(),
              if (b.senshu == side)
                Container(
                  key: ValueKey('sb-senshu-badge:${side.value}'),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: UIColor.scoreWarn, borderRadius: BorderRadius.circular(6)),
                  child: Text('SENSHU', style: AppTextStyle.label.copyWith(color: UIColor.boardBlack)),
                ),
            ]),
            Text('Ippon ${k.ippon} · Waza-ari ${k.wazaAri} · Yuko ${k.yuko}', style: AppTextStyle.small),
            const SizedBox(height: 8),
            for (final (v, label) in const [(1, '+1 Yuko'), (2, '+2 Waza-ari'), (3, '+3 Ippon')]) ...[
              _SideButton(
                key: ValueKey('sb-score:${side.value}:$v'),
                label: label,
                colour: colour,
                onPressed: open ? () => control._kumite((b) => b.score(side, v)) : null,
              ),
              const SizedBox(height: 6),
            ],
            Wrap(spacing: 6, runSpacing: 6, children: [
              AppOutlineButton(
                key: ValueKey('sb-senshu:${side.value}'),
                label: b.senshu == side ? 'Rút Senshu' : 'Cho Senshu',
                compact: true,
                onPressed: !open || (b.senshu != side && b.senshuLocked)
                    ? null
                    : () => control._kumite((b) => b.senshu == side
                        ? b.withdrawSenshu(lastSeconds: control._f.clock.left(control._now()) <= 15000)
                        : b.giveSenshu(side)),
              ),
              PopupMenuButton<int>(
                key: ValueKey('sb-cancel:${side.value}'),
                tooltip: 'Bỏ một điểm cho sai',
                enabled: !b.finished && k.points > 0,
                onSelected: (v) => control._kumite((b) => b.cancel(side, v)),
                itemBuilder: (_) => [
                  for (final (v, label, n) in [(1, 'Bỏ 1 Yuko (−1)', k.yuko), (2, 'Bỏ 1 Waza-ari (−2)', k.wazaAri), (3, 'Bỏ 1 Ippon (−3)', k.ippon)])
                    PopupMenuItem(value: v, enabled: n > 0, child: Text(label, style: AppTextStyle.body)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                  child: Text('Sửa điểm', style: AppTextStyle.buttonOutline.copyWith(fontSize: 11.5)),
                ),
              ),
            ]),
            if (b.senshuLocked) ...[
              const SizedBox(height: 4),
              Text('Đã rút Senshu trong 15 giây cuối: không trao lại.', style: AppTextStyle.small),
            ],
            const SizedBox(height: 10),
            Text('Lỗi', style: AppTextStyle.label),
            const SizedBox(height: 5),
            Wrap(spacing: 5, runSpacing: 5, children: [
              for (var i = 1; i <= kKumitePenalties.length; i++)
                _PenaltyBox(
                  key: ValueKey('sb-pen:${side.value}:$i'),
                  label: kKumitePenalties[i - 1],
                  on: k.penalty >= i,
                  // tapping the highest warning given takes it back
                  onTap: b.finished ? null : () => control._kumite((b) {
                    final p = b.side(side).penalty;
                    return b.penalize(side, p == i ? i - 1 : i);
                  }),
                ),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              AppOutlineButton(
                key: ValueKey('sb-kiken:${side.value}'),
                label: 'Kiken',
                compact: true,
                danger: true,
                onPressed: b.finished ? null : () => control._kumite((b) => b.disqualify(side, kiken: true)),
              ),
              AppOutlineButton(
                key: ValueKey('sb-shikkaku:${side.value}'),
                label: 'Shikkaku',
                compact: true,
                danger: true,
                onPressed: b.finished ? null : () => control._kumite((b) => b.disqualify(side)),
              ),
            ]),
            if (b.awaitingHantei) ...[
              const SizedBox(height: 10),
              _SideButton(
                key: ValueKey('sb-hantei:${side.value}'),
                label: '${side.label} thắng Hantei',
                colour: deep,
                onPressed: () => control._kumite((b) => b.hantei(side)),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _ClockPanel extends StatelessWidget {
  final _ScoreboardControlState control;

  const _ClockPanel({required this.control});

  @override
  Widget build(BuildContext context) {
    final f = control._f;
    final c = f.clock;
    final now = control._now();
    final left = c.left(now);
    // as on the big screen: dark while stopped, amber while running, red in the last 15 s
    final colour = left < 15000 ? UIColor.red : (c.running ? UIColor.warning : UIColor.ink);
    final b = f.kumite;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: _TimeField(
            left: left,
            colour: colour,
            editable: !c.running,
            onSet: (ms) => control._setClock(c.setLeft(ms, now)),
          ),
        ),
        Center(
          child: Text(
            c.running ? 'Đang chạy' : (left <= 0 ? 'Hết giờ' : 'Đang dừng'),
            style: AppTextStyle.small,
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const ValueKey('sb-clock'),
          onPressed: b.finished || (left <= 0 && !c.running) ? null : control._toggleClock,
          style: FilledButton.styleFrom(
            backgroundColor: c.running ? UIColor.boardBlack : UIColor.success,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
          icon: Icon(c.running ? Icons.pause_rounded : Icons.play_arrow_rounded, color: UIColor.white),
          label: Text(c.running ? 'Dừng · Yame (phím cách)' : 'Chạy · Hajime (phím cách)', style: AppTextStyle.button),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: AppOutlineButton(
              key: const ValueKey('sb-minus'),
              label: '−1 giây',
              compact: true,
              onPressed: () => control._setClock(c.setLeft(left - 1000, now)),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: AppOutlineButton(
              key: const ValueKey('sb-plus'),
              label: '+1 giây',
              compact: true,
              onPressed: () => control._setClock(c.setLeft(left + 1000, now)),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Text('Thời gian trận', style: AppTextStyle.label),
        const SizedBox(height: 6),
        Wrap(spacing: 5, runSpacing: 5, children: [
          for (final s in kBoutLengths)
            ChoiceChip(
              key: ValueKey('sb-dur:$s'),
              label: Text(formatBoutTime(s * 1000)),
              labelStyle: AppTextStyle.small.copyWith(color: c.durationMs == s * 1000 ? UIColor.white : UIColor.textBody),
              selected: c.durationMs == s * 1000,
              selectedColor: UIColor.ink,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              onSelected: c.running ? null : (_) => control._setClock(c.reset(s * 1000)),
            ),
          ActionChip(
            key: const ValueKey('sb-dur-custom'),
            label: Text(
              kBoutLengths.any((s) => s * 1000 == c.durationMs) ? 'Khác…' : '${formatBoutTime(c.durationMs)} · Khác…',
            ),
            labelStyle: AppTextStyle.small,
            visualDensity: VisualDensity.compact,
            onPressed: c.running ? null : control._customLength,
          ),
        ]),
        const SizedBox(height: 6),
        TextButton(
          key: const ValueKey('sb-reset-clock'),
          onPressed: c.running ? null : () => control._setClock(c.reset()),
          child: Text('Đặt lại ${formatBoutTime(c.durationMs)}', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
        ),
        if (f.teamMatch != null)
          Text(
            f.teamMatch!.needsExtra
                ? 'Trận phụ: không có hòa, điểm bằng thì xử Hantei.'
                : 'Đồng đội: điểm bằng thì hòa (Hikiwake).',
            style: AppTextStyle.small,
          )
        else
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Cho phép hòa', style: AppTextStyle.bodyStrong),
                Text('Vòng bảng', style: AppTextStyle.small),
              ]),
            ),
            Switch(
              key: const ValueKey('sb-draw'),
              value: b.allowDraw,
              onChanged: b.finished ? null : (v) => control._kumite((b) => b.setAllowDraw(v)),
            ),
          ]),
        const SizedBox(height: 4),
        FilledButton(
          key: const ValueKey('sb-timeup'),
          onPressed: c.running || b.finished || b.awaitingHantei ? null : () => control._kumite((b) => b.timeUp()),
          style: FilledButton.styleFrom(
            backgroundColor: UIColor.red,
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
          child: Text('Kết thúc trận', style: AppTextStyle.button),
        ),
        const SizedBox(height: 4),
        Text(
          'Theo luật WKF: hơn điểm, rồi Senshu, rồi nhiều Ippon, nhiều Waza-ari; vẫn bằng thì Hantei.',
          style: AppTextStyle.small,
        ),
      ]),
    );
  }
}

/// The decision, or the HANTEI call, under the corners.
class _Outcome extends StatelessWidget {
  final _ScoreboardControlState control;

  const _Outcome({required this.control});

  @override
  Widget build(BuildContext context) {
    final f = control._f;
    final b = f.kumite;
    final team = f.teamMatch;
    final String text;
    if (b.awaitingHantei) {
      text = 'Hết giờ, điểm bằng nhau, không Senshu: trọng tài biểu quyết (Hantei). Bấm bên thắng ở trên.';
    } else if (b.win == KumiteWin.draw) {
      text = 'Hòa (Hikiwake).';
    } else {
      final w = b.winner!;
      final c = f.competitor(w);
      final name = team != null && c.member.isNotEmpty ? c.member : c.name;
      text = '${w.label}${name.isEmpty ? '' : ' · $name'} thắng: ${b.win!.label}.';
    }
    return Container(
      key: const ValueKey('sb-outcome'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: UIColor.boardGoldSoft, borderRadius: BorderRadius.circular(10), border: Border.all(color: UIColor.boardGold)),
      child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.emoji_events_rounded, color: UIColor.boardGold),
          const SizedBox(width: 10),
          Flexible(child: Text(text, style: AppTextStyle.bodyStrong)),
        ]),
        // a team match: the bout goes into the match, and the next one is set up
        if (team != null && b.finished)
          AppButton(
            key: const ValueKey('sb-team-record'),
            label: team.needsExtra ? 'Ghi kết quả trận phụ' : (team.remaining == 1 ? 'Ghi kết quả trận cuối' : 'Ghi kết quả, sang trận tiếp'),
            icon: Icons.playlist_add_check_rounded,
            onPressed: control._recordTeamBout,
          ),
      ]),
    );
  }
}

class _BoutActions extends StatelessWidget {
  final _ScoreboardControlState control;

  const _BoutActions({required this.control});

  @override
  Widget build(BuildContext context) {
    final next = control._nextBout;
    final unsaved = control._bracketBout != null && control._decided != null;
    String who(TournamentBracket b, int i) => i >= 0 && i < b.entrants.length ? b.entrants[i].name : '…';
    return Wrap(spacing: 8, runSpacing: 8, children: [
        if (next != null || unsaved)
          AppButton(
            key: const ValueKey('sb-next-bout'),
            label: next == null
                ? 'Ghi kết quả vào sơ đồ'
                : '${unsaved ? 'Ghi kết quả, sang' : 'Trận kế tiếp:'} Trận ${next.$2.number} · ${who(next.$1, next.$2.a)} – ${who(next.$1, next.$2.b)}',
            icon: Icons.skip_next_rounded,
            loading: control._savingBracket,
            // a bout of the bracket still on: finish it first
            onPressed: control._savingBracket || (control._bracketBout != null && control._decided == null) ? null : control._goNext,
          ),
        AppOutlineButton(
          key: const ValueKey('sb-undo'),
          label: 'Hoàn tác (Ctrl+Z)',
          icon: Icons.undo_rounded,
          onPressed: control._undo.isEmpty ? null : control._undoLast,
        ),
        AppOutlineButton(
          key: const ValueKey('sb-rematch'),
          label: 'Đấu lại trận này',
          icon: Icons.replay_rounded,
          onPressed: control._rematch,
        ),
        AppOutlineButton(
          key: const ValueKey('sb-new'),
          label: control._f.teamMatch != null ? 'Trận đồng đội mới' : 'Trận mới',
          icon: Icons.add_rounded,
          onPressed: control._newBout,
        ),
      ]);
  }
}

class _SideButton extends StatelessWidget {
  final String label;
  final Color colour;
  final VoidCallback? onPressed;

  const _SideButton({super.key, required this.label, required this.colour, this.onPressed});

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: colour,
          disabledBackgroundColor: colour.withValues(alpha: 0.35),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.button),
      );
}

class _PenaltyBox extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback? onTap;

  const _PenaltyBox({super.key, required this.label, required this.on, this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: on ? UIColor.scoreWarn : UIColor.white,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(7),
          child: Container(
            width: 40,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: on ? UIColor.warning : UIColor.inputLine),
            ),
            child: Text(label, style: AppTextStyle.label.copyWith(color: on ? UIColor.boardBlack : UIColor.textMuted)),
          ),
        ),
      );
}

// ------------------------------------------------------------------ kata

class _KataPanel extends StatelessWidget {
  final _ScoreboardControlState control;

  const _KataPanel({required this.control});

  @override
  Widget build(BuildContext context) {
    final f = control._f;
    final b = f.kataBout;
    final winner = b.winner;
    return AppPanel(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Kata chấm cờ', style: AppTextStyle.h2),
        const SizedBox(height: 4),
        Text(
          'Hai bên lần lượt biểu diễn. Trọng tài phất cờ đỏ hoặc xanh cùng lúc; bên nhiều cờ hơn thắng. '
          'Nhập số cờ rồi bấm "Công bố" để hiện lên màn hình lớn.',
          style: AppTextStyle.body,
        ),
        const SizedBox(height: 14),
        _KataRuleBox(control: control),
        const SizedBox(height: 10),
        for (final s in control._sides) _KataHistory(control: control, side: s),
        const SizedBox(height: 14),
        Text('Số trọng tài', style: AppTextStyle.label),
        const SizedBox(height: 6),
        Wrap(spacing: 6, children: [
          for (final n in const [3, 5, 7])
            ChoiceChip(
              key: ValueKey('sb-judges:$n'),
              label: Text('$n trọng tài'),
              labelStyle: AppTextStyle.small.copyWith(color: b.judges == n ? UIColor.white : UIColor.textBody),
              selected: b.judges == n,
              selectedColor: UIColor.ink,
              showCheckmark: false,
              onSelected: (_) => control._kata((b) => b.setJudges(n)),
            ),
        ]),
        const SizedBox(height: 14),
        Text('Kết quả cờ (đỏ – xanh)', style: AppTextStyle.label),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var red = b.judges; red >= 0; red--)
            _FlagsButton(
              key: ValueKey('sb-flags:$red'),
              red: red,
              blue: b.judges - red,
              selected: b.akaFlags == red && b.disqualified == null,
              onTap: () => control._kata((b) => b.setFlags(red)),
            ),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in Side.values)
            AppOutlineButton(
              key: ValueKey('sb-out:${s.value}'),
              label: b.disqualified == s ? 'Bỏ loại ${s.label}' : '${s.label} bị loại (Kiken / Shikkaku)',
              danger: b.disqualified != s,
              compact: true,
              onPressed: () => control._kata((b) => b.disqualify(b.disqualified == s ? null : s)),
            ),
        ]),
        const SizedBox(height: 14),
        if (winner != null)
          Container(
            key: const ValueKey('sb-kata-winner'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: UIColor.boardGoldSoft, borderRadius: BorderRadius.circular(10), border: Border.all(color: UIColor.boardGold)),
            child: Text(
              '${winner.label}${f.competitor(winner).name.isEmpty ? '' : ' · ${f.competitor(winner).name}'} thắng'
              '${b.disqualified != null ? ' (đối thủ bị loại)' : ' ${winner == Side.aka ? b.akaFlags : b.aoFlags}–${winner == Side.aka ? b.aoFlags : b.akaFlags}'}'
              '${b.announced ? ' · đã công bố' : ' · chưa công bố'}',
              style: AppTextStyle.bodyStrong,
            ),
          ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppButton(
            key: const ValueKey('sb-announce'),
            label: b.announced ? 'Đã công bố' : 'Công bố kết quả',
            icon: Icons.campaign_rounded,
            onPressed: winner == null || b.announced ? null : control._announceKata,
          ),
          if (b.announced)
            AppOutlineButton(
              key: const ValueKey('sb-hide'),
              label: 'Ẩn kết quả',
              onPressed: () => control._kata((b) => KataBout(judges: b.judges, akaFlags: b.akaFlags, disqualified: b.disqualified)),
            ),
        ]),
        const SizedBox(height: 12),
        _BoutActions(control: control),
      ]),
    );
  }
}

class _FlagsButton extends StatelessWidget {
  final int red;
  final int blue;
  final bool selected;
  final VoidCallback onTap;

  const _FlagsButton({super.key, required this.red, required this.blue, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? UIColor.boardGoldSoft : UIColor.white,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: selected ? UIColor.boardGold : UIColor.inputLine, width: selected ? 2 : 1),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.flag_rounded, size: 18, color: UIColor.scoreAka),
              Text(' $red', style: AppTextStyle.h3.copyWith(color: UIColor.scoreAka)),
              Text('  –  ', style: AppTextStyle.h3),
              Text('$blue ', style: AppTextStyle.h3.copyWith(color: UIColor.scoreAo)),
              const Icon(Icons.flag_rounded, size: 18, color: UIColor.scoreAo),
            ]),
          ),
        ),
      );
}

// ------------------------------------------------------------------ preview

class _PreviewPanel extends StatelessWidget {
  final ScoreboardFrame frame;
  final DateTime now;

  /// A kata bout not on the screens yet: a kata name is missing.
  final bool waiting;

  const _PreviewPanel({required this.frame, required this.now, this.waiting = false});

  @override
  Widget build(BuildContext context) => AppPanel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Màn hình lớn đang hiện', style: AppTextStyle.h3),
          if (waiting) ...[
            const SizedBox(height: 6),
            Text(
              'Chưa chiếu trận này: chọn hoặc nhập tên bài kata của cả AKA và AO, màn hình lớn sẽ tự chuyển sang.',
              key: const ValueKey('sb-kata-waiting'),
              style: AppTextStyle.small.copyWith(color: UIColor.redText),
            ),
          ],
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(aspectRatio: 16 / 9, child: ScoreboardView(frame: frame, now: now)),
          ),
        ]),
      );
}

// ------------------------------------------------------------------ bout length

class _LengthDialog extends StatefulWidget {
  final int initialMs;

  const _LengthDialog({required this.initialMs});

  @override
  State<_LengthDialog> createState() => _LengthDialogState();
}

class _LengthDialogState extends State<_LengthDialog> {
  late final _min = TextEditingController(text: '${widget.initialMs ~/ 60000}');
  late final _sec = TextEditingController(text: '${(widget.initialMs % 60000) ~/ 1000}');
  String? _error;

  @override
  void dispose() {
    _min.dispose();
    _sec.dispose();
    super.dispose();
  }

  void _save() {
    final m = int.tryParse(_min.text.trim()) ?? -1;
    final s = int.tryParse(_sec.text.trim().isEmpty ? '0' : _sec.text.trim()) ?? -1;
    final total = m * 60 + s;
    if (m < 0 || s < 0 || s > 59 || total < 10 || total > 20 * 60) {
      setState(() => _error = 'Nhập từ 0:10 đến 20:00 (giây từ 0 đến 59).');
      return;
    }
    Navigator.of(context).pop(total * 1000);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Thời gian trận',
        maxWidth: 380,
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(key: const ValueKey('sb-dur-save'), label: 'Dùng thời gian này', onPressed: _save),
        ],
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
              child: AppTextField(
                key: const ValueKey('sb-dur-min'),
                label: 'Phút',
                controller: _min,
                keyboardType: TextInputType.number,
                onSubmitted: (_) => _save(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppTextField(
                key: const ValueKey('sb-dur-sec'),
                label: 'Giây',
                controller: _sec,
                keyboardType: TextInputType.number,
                onSubmitted: (_) => _save(),
              ),
            ),
          ]),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: AppTextStyle.small.copyWith(color: UIColor.redText)),
          ],
        ]),
      );
}

// ------------------------------------------------------------------ launcher

/// "Bảng điểm thi đấu" on the tournaments page, for those who run [tournament].
class ScoreboardLauncher extends StatelessWidget {
  final Tournament tournament;

  const ScoreboardLauncher({super.key, required this.tournament});

  @override
  Widget build(BuildContext context) => AppPanel(
        key: const ValueKey('scoreboard-launcher'),
        padding: const EdgeInsets.all(18),
        child: Wrap(
          spacing: 16,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const AppIconBadge(Icons.scoreboard_outlined, red: true),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Bảng điểm thi đấu', style: AppTextStyle.h3),
                    const SizedBox(height: 3),
                    Text(
                      'Kumite tính điểm theo luật WKF, kata chấm cờ. Mỗi thảm một máy tính: bảng điều khiển trên máy, '
                      'màn hình lớn trên máy chiếu hoặc TV (một hoặc hai màn hình).',
                      style: AppTextStyle.small,
                    ),
                  ]),
                ),
              ]),
            ),
            AppButton(
              key: const ValueKey('scoreboard-open'),
              label: 'Mở bảng điều khiển',
              icon: Icons.open_in_new_rounded,
              onPressed: () => openScoreboard(tournament.id),
            ),
          ],
        ),
      );
}

// ------------------------------------------------------------------ team kumite

/// Members of the team [ref] ("club|team number") entered in [category] of [t].
List<String> _membersOf(AppState s, Tournament? t, String category, String ref) {
  final parts = ref.split('|');
  if (t == null || !t.isTeam(category) || parts.length != 2) return const [];
  return [
    for (final r in s.registrations)
      if (r.tournamentId == t.id && r.category == category && !r.isCoach && r.clubId == parts[0] && '${r.teamNo ?? 1}' == parts[1])
        r.fullName,
  ]..sort(compareVi);
}

class _TeamSwitch extends StatelessWidget {
  final _ScoreboardControlState control;

  const _TeamSwitch({required this.control});

  @override
  Widget build(BuildContext context) {
    final team = control._f.team;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Đồng đội', style: AppTextStyle.bodyStrong),
            Text('Ghi kết quả từng trận, xử thắng chung cuộc theo luật WKF', style: AppTextStyle.small),
          ]),
        ),
        Switch(key: const ValueKey('sb-team'), value: team != null, onChanged: control._setTeam),
      ]),
      if (team != null) ...[
        const SizedBox(height: 8),
        AppDropdown<int>(
          key: const ValueKey('sb-team-bouts'),
          label: 'Số trận của một lượt đồng đội',
          value: team.bouts,
          items: [
            for (var n = 1; n <= 9; n++) (n, n == 5 ? '5 trận (đội nam, WKF)' : (n == 3 ? '3 trận (đội nữ, WKF)' : '$n trận')),
          ],
          onChanged: (n) => n == null ? null : control._setTeamBouts(n),
        ),
      ],
    ]);
  }
}

/// The team match so far: bouts won and points of each team, every bout recorded, and the decision.
class _TeamPanel extends StatelessWidget {
  final _ScoreboardControlState control;

  const _TeamPanel({required this.control});

  @override
  Widget build(BuildContext context) {
    final f = control._f;
    final team = f.teamMatch!;
    final w = team.winner;
    // "AKA · <team>", or just "AKA" while no team name is typed
    String corner(Side s) => f.competitor(s).name.isEmpty ? s.label : '${s.label} · ${f.competitor(s).name}';
    final status = w != null
        ? '${corner(w)} thắng chung cuộc: ${team.reason}.'
        : (team.needsExtra
            ? 'Bằng ${team.wins(Side.aka)}–${team.wins(Side.ao)} trận và ${team.points(Side.aka)}–${team.points(Side.ao)} điểm: '
                'đánh trận phụ, mỗi đội cử một vận động viên.'
            : 'Đang đánh trận ${team.nextBout}/${team.bouts}.');
    Widget total(Side s) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: s == Side.aka ? UIColor.scoreAka : UIColor.scoreAo,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '${s.label}: thắng ${team.wins(s)} · ${team.points(s)} điểm',
            key: ValueKey('sb-team-total:${s.value}'),
            style: AppTextStyle.label.copyWith(color: UIColor.white),
          ),
        );
    return Container(
      key: const ValueKey('sb-team-panel'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: w != null ? UIColor.boardGoldSoft : UIColor.iconBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: w != null ? UIColor.boardGold : UIColor.iconBg),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Trận đồng đội', style: AppTextStyle.h3),
          total(Side.aka),
          total(Side.ao),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          if (w != null) ...[const Icon(Icons.emoji_events_rounded, color: UIColor.boardGold), const SizedBox(width: 8)],
          Expanded(child: Text(status, key: const ValueKey('sb-team-status'), style: AppTextStyle.bodyStrong)),
        ]),
        if (team.results.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final (i, r) in team.results.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(key: ValueKey('sb-team-bout:$i'), children: [
                SizedBox(width: 44, child: Text(r.extra ? 'Phụ' : '${i + 1}', style: AppTextStyle.label)),
                Expanded(
                  child: Text(
                    r.akaMember.isEmpty ? '—' : r.akaMember,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.small.copyWith(color: UIColor.scoreAkaDeep),
                  ),
                ),
                SizedBox(
                  width: 58,
                  child: Text('${r.akaPoints} – ${r.aoPoints}', textAlign: TextAlign.center, style: AppTextStyle.bodyStrong),
                ),
                Expanded(
                  child: Text(
                    r.aoMember.isEmpty ? '—' : r.aoMember,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: AppTextStyle.small.copyWith(color: UIColor.scoreAoDeep),
                  ),
                ),
                SizedBox(
                  width: 74,
                  child: Text(
                    r.winner == null ? 'Hòa' : '${r.winner!.label} thắng',
                    textAlign: TextAlign.right,
                    style: AppTextStyle.label.copyWith(
                      color: r.winner == null ? UIColor.textMuted : (r.winner == Side.aka ? UIColor.scoreAka : UIColor.scoreAo),
                    ),
                  ),
                ),
              ]),
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: AppOutlineButton(
              key: const ValueKey('sb-team-drop'),
              label: 'Bỏ trận vừa ghi',
              icon: Icons.remove_circle_outline_rounded,
              compact: true,
              onPressed: control._dropTeamBout,
            ),
          ),
        ],
      ]),
    );
  }
}

// ------------------------------------------------------------------ kata list and repeats

/// The kata field: the WKF official list to pick from, filtered as one types; any other name may be typed.
class _KataPicker extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;

  const _KataPicker({super.key, required this.controller, required this.focusNode});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => DropdownMenu<String>(
          controller: controller,
          focusNode: focusNode,
          width: c.maxWidth,
          menuHeight: 320,
          enableFilter: true,
          enableSearch: true,
          requestFocusOnTap: true,
          hintText: 'Bài kata: chọn hoặc gõ tên (danh sách WKF)',
          textStyle: AppTextStyle.input,
          dropdownMenuEntries: [for (final k in kWkfKataLabels) DropdownMenuEntry(value: k, label: k)],
        ),
      );
}

/// A kata written into the log when a bout was announced.
class _KataDone {
  final String kata;
  final String round;
  final String bout;

  const _KataDone({required this.kata, required this.round, required this.bout});

  Map<String, dynamic> toJson() => {'k': kata, 'r': round, 'b': bout};

  factory _KataDone.fromJson(Map<String, dynamic> j) =>
      _KataDone(kata: j['k'] as String? ?? '', round: j['r'] as String? ?? '', bout: j['b'] as String? ?? '');
}

String _ruleSummary(KataRule r) => switch (r.repeat) {
      KataRepeat.wkf => '${r.distinctRounds} vòng đầu mỗi vòng một bài khác (dưới 14 tuổi: ${r.distinctRoundsUnder14} vòng). '
          'Sau đó được diễn lại, nhưng không hai vòng liền nhau và mỗi bài tối đa 2 lần. '
          'Trận tranh huy chương được diễn bài bất kỳ chưa diễn 2 lần.',
      KataRepeat.never => 'Mỗi vòng phải diễn một bài chưa diễn ở các vòng trước.',
      KataRepeat.free => 'Được diễn lại bài cũ; bảng không kiểm tra.',
    };

class _KataRuleBox extends StatelessWidget {
  final _ScoreboardControlState control;

  const _KataRuleBox({required this.control});

  @override
  Widget build(BuildContext context) {
    final rule = control._kataRule;
    return Container(
      key: const ValueKey('sb-kata-rule-box'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(10)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Quy định lặp bài của giải: ${rule.repeat.label}', style: AppTextStyle.bodyStrong),
            const SizedBox(height: 2),
            Text(_ruleSummary(rule), style: AppTextStyle.small),
          ]),
        ),
        const SizedBox(width: 10),
        AppOutlineButton(key: const ValueKey('sb-kata-rule'), label: 'Đổi', compact: true, onPressed: control._editKataRule),
      ]),
    );
  }
}

/// Kata [side] performed in earlier rounds of this category, and a warning when the kata now
/// announced breaks the tournament's rule.
class _KataHistory extends StatelessWidget {
  final _ScoreboardControlState control;
  final Side side;

  const _KataHistory({required this.control, required this.side});

  @override
  Widget build(BuildContext context) {
    final c = control._f.competitor(side);
    if (c.name.trim().isEmpty) return const SizedBox.shrink();
    final done = control._performed(side);
    final problem = control._kataProblem(side);
    final colour = side == Side.aka ? UIColor.scoreAka : UIColor.scoreAo;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          done.isEmpty ? '${side.label} · ${c.name}: chưa diễn bài nào ở vòng trước' : '${side.label} · ${c.name}: bài đã diễn',
          style: AppTextStyle.label.copyWith(color: colour),
        ),
        if (done.isNotEmpty) ...[
          const SizedBox(height: 5),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (i, d) in done.indexed)
              InputChip(
                key: ValueKey('sb-kata-done:${side.value}:$i'),
                label: Text(d.round.isEmpty ? d.kata : '${d.round}: ${d.kata}'),
                labelStyle: AppTextStyle.small.copyWith(color: UIColor.ink),
                visualDensity: VisualDensity.compact,
                deleteButtonTooltipMessage: 'Xóa khỏi danh sách',
                onDeleted: () => control._forgetKata(side, d),
              ),
          ]),
        ],
        if (problem != null) ...[
          const SizedBox(height: 6),
          Row(key: ValueKey('sb-kata-problem:${side.value}'), crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.warning_amber_rounded, size: 18, color: UIColor.red),
            const SizedBox(width: 6),
            Expanded(child: Text('Bài "${c.kata}": $problem', style: AppTextStyle.small.copyWith(color: UIColor.redText))),
          ]),
        ],
      ]),
    );
  }
}

class _KataRuleDialog extends StatefulWidget {
  final KataRule initial;
  final String tournament;

  const _KataRuleDialog({required this.initial, required this.tournament});

  @override
  State<_KataRuleDialog> createState() => _KataRuleDialogState();
}

class _KataRuleDialogState extends State<_KataRuleDialog> {
  late KataRule _rule = widget.initial;

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Quy định lặp bài kata',
        subtitle: widget.tournament.isEmpty ? null : widget.tournament,
        maxWidth: 520,
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(key: const ValueKey('sb-kata-rule-save'), label: 'Lưu quy định', onPressed: () => Navigator.of(context).pop(_rule)),
        ],
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          for (final r in KataRepeat.values) ...[
            InkWell(
              key: ValueKey('sb-kata-repeat:${r.value}'),
              borderRadius: BorderRadius.circular(9),
              onTap: () => setState(() => _rule = KataRule(
                    repeat: r,
                    distinctRounds: _rule.distinctRounds,
                    distinctRoundsUnder14: _rule.distinctRoundsUnder14,
                  )),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: _rule.repeat == r ? UIColor.red : UIColor.inputLine),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(
                    _rule.repeat == r ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    size: 20,
                    color: _rule.repeat == r ? UIColor.red : UIColor.iconMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.label, style: AppTextStyle.bodyStrong),
                      Text(_ruleSummary(KataRule(repeat: r, distinctRounds: _rule.distinctRounds, distinctRoundsUnder14: _rule.distinctRoundsUnder14)),
                          style: AppTextStyle.small),
                    ]),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (_rule.repeat == KataRepeat.wkf) ...[
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: AppDropdown<int>(
                  key: const ValueKey('sb-kata-rounds'),
                  label: 'Số vòng đầu phải khác bài',
                  value: _rule.distinctRounds,
                  items: [for (var n = 1; n <= 8; n++) (n, n == 5 ? '5 (WKF)' : '$n')],
                  onChanged: (n) => setState(() => _rule = KataRule(repeat: _rule.repeat, distinctRounds: n ?? 5, distinctRoundsUnder14: _rule.distinctRoundsUnder14)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppDropdown<int>(
                  key: const ValueKey('sb-kata-rounds14'),
                  label: 'Dưới 14 tuổi',
                  value: _rule.distinctRoundsUnder14,
                  items: [for (var n = 1; n <= 8; n++) (n, n == 4 ? '4 (WKF)' : '$n')],
                  onChanged: (n) => setState(() => _rule = KataRule(repeat: _rule.repeat, distinctRounds: _rule.distinctRounds, distinctRoundsUnder14: n ?? 4)),
                ),
              ),
            ]),
          ],
          const SizedBox(height: 10),
          Text(
            'Quy định này lưu trên máy này, riêng cho giải đang chọn. Bảng ghi lại bài mỗi vận động viên đã diễn khi bấm '
            '"Công bố kết quả", rồi cảnh báo khi bài nhập vào trái quy định.',
            style: AppTextStyle.small,
          ),
        ]),
      );
}

/// The time left on the control window, with hundredths. While the clock is stopped a tap turns
/// it into a field: type `1:23`, `1:23.45` or `45` and press Enter; Esc or a tap elsewhere keeps
/// the time as it was.
class _TimeField extends StatefulWidget {
  final int left;
  final Color colour;
  final bool editable;
  final ValueChanged<int> onSet;

  const _TimeField({required this.left, required this.colour, required this.editable, required this.onSet});

  @override
  State<_TimeField> createState() => _TimeFieldState();
}

class _TimeFieldState extends State<_TimeField> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _editing = false;
  bool _bad = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _editing) setState(() => _editing = false);
    });
  }

  @override
  void didUpdateWidget(_TimeField old) {
    super.didUpdateWidget(old);
    if (!widget.editable && _editing) _editing = false;
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _start() {
    final (time, hundredths) = formatBoutTimeFine(widget.left);
    _text.text = '$time$hundredths';
    _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
    setState(() {
      _editing = true;
      _bad = false;
    });
    _focus.requestFocus();
  }

  void _submit() {
    final ms = parseBoutTime(_text.text);
    if (ms == null) {
      setState(() => _bad = true);
      _focus.requestFocus();
      return;
    }
    setState(() => _editing = false);
    widget.onSet(ms);
  }

  @override
  Widget build(BuildContext context) {
    if (_editing) {
      return SizedBox(
        width: 230,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => setState(() => _editing = false)},
            child: TextField(
              key: const ValueKey('sb-time-edit'),
              controller: _text,
              focusNode: _focus,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: AppTextStyle.scoreDigits(40, UIColor.ink),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: UIColor.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
                errorText: _bad ? 'Gõ dạng 1:23 hoặc 1:23.45' : null,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(height: 4),
          Text('Enter: dùng giờ này · Esc: hủy', style: AppTextStyle.small),
        ]),
      );
    }
    final (time, hundredths) = formatBoutTimeFine(widget.left);
    final digits = FittedBox(
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        SteadyTime(time, key: const ValueKey('sb-time'), style: AppTextStyle.scoreDigits(58, widget.colour)),
        SteadyTime(hundredths, key: const ValueKey('sb-time-ms'), style: AppTextStyle.scoreDigits(30, widget.colour)),
      ]),
    );
    if (!widget.editable) return digits;
    return Tooltip(
      message: 'Bấm để sửa giờ',
      child: InkWell(
        key: const ValueKey('sb-time-tap'),
        borderRadius: BorderRadius.circular(9),
        onTap: _start,
        child: digits,
      ),
    );
  }
}
