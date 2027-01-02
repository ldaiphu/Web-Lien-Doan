import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/utils/web_frame.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// The message a big screen sends when it opens, so the control window answers with the bout.
const kScoreboardHello = '{"hello":true}';

/// A big screen of the mat (`/bang-diem/man-hinh`, `?doi-ben=1` for the second one, which faces the
/// other way). It shows what the control window of this browser sends; nothing goes through the
/// internet, so it keeps working offline.
class ScoreboardDisplay extends StatefulWidget {
  /// AO on the left instead of AKA (a screen seen from the other side of the mat).
  final bool swap;

  /// Shown before any message (tests).
  final ScoreboardFrame? initialFrame;

  const ScoreboardDisplay({super.key, this.swap = false, this.initialFrame});

  @override
  State<ScoreboardDisplay> createState() => _ScoreboardDisplayState();
}

/// How far a big screen's text may shrink or grow.
const kMinTextScale = 0.8;
const kMaxTextScale = 1.3;

class _ScoreboardDisplayState extends State<ScoreboardDisplay> {
  late ScoreboardFrame? _frame = widget.initialFrame;
  late final void Function() _stop;
  Timer? _tick;
  Timer? _hideTools;
  bool _tools = true;

  /// Screen 2 turned back to AKA on the left from the control window.
  bool _screen2Aka = false;

  /// The text size of this screen, set on it with A− / A+ to suit the screen it is on, and
  /// remembered for each of the two big screens.
  late double _textScale = double.tryParse(readLocal(_scaleKey) ?? '')?.clamp(kMinTextScale, kMaxTextScale) ?? 1;

  String get _scaleKey => widget.swap ? 'scoreboard-text-2' : 'scoreboard-text-1';

  void _scaleText(double by) {
    final next = ((_textScale + by) * 10).round() / 10;
    if (next < kMinTextScale || next > kMaxTextScale) return;
    setState(() => _textScale = next);
    keepLocal(_scaleKey, '$next');
    _showTools();
  }

  @override
  void initState() {
    super.initState();
    _stop = listenScoreboard((m) {
      try {
        final j = jsonDecode(m) as Map<String, dynamic>;
        if (j['v'] == 1 && mounted) {
          setState(() {
            _frame = ScoreboardFrame.fromJson(j);
            _screen2Aka = j['mh2Aka'] == true;
          });
        }
      } catch (_) {}
    });
    broadcastScoreboard(kScoreboardHello);
    // the clock runs here between messages
    // often enough for the hundredths to run smoothly
    _tick = Timer.periodic(const Duration(milliseconds: 40), (_) {
      if ((_frame?.clock.running == true || _frame?.countdown?.clock.running == true) && mounted) setState(() {});
    });
    _showTools();
  }

  void _showTools() {
    if (!_tools) setState(() => _tools = true);
    _hideTools?.cancel();
    _hideTools = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _tools = false);
    });
  }

  @override
  void dispose() {
    _stop();
    _tick?.cancel();
    _hideTools?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = _frame;
    return Scaffold(
      backgroundColor: UIColor.scoreBg,
      body: MouseRegion(
        onHover: (_) => _showTools(),
        // the tools stay out of the double tap, which would hold their taps back
        child: Stack(children: [
            Positioned.fill(
              child: GestureDetector(
                onDoubleTap: toggleFullscreen,
                child: f == null
                  ? const _Waiting()
                  : MediaQuery(
                      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(_textScale)),
                      child: ScoreboardView(
                        key: const ValueKey('scoreboard-view'),
                        frame: f,
                        now: DateTime.now(),
                        swap: widget.swap && !_screen2Aka,
                        toolsRoom: true,
                      ),
                    ),
              ),
            ),
            // in the corner of the title bar, gone a few seconds after the mouse stops
            Positioned(
              right: 4,
              top: 4,
              child: AnimatedOpacity(
                opacity: _tools ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: IgnorePointer(
                  ignoring: !_tools,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      key: const ValueKey('scoreboard-text-smaller'),
                      onPressed: _textScale > kMinTextScale ? () => _scaleText(-0.1) : null,
                      tooltip: 'Chữ nhỏ hơn',
                      icon: const Icon(Icons.text_decrease_rounded, color: UIColor.scoreDim),
                    ),
                    Text('${(_textScale * 100).round()}%', key: const ValueKey('scoreboard-text-size'), style: AppTextStyle.small.copyWith(color: UIColor.scoreDim)),
                    IconButton(
                      key: const ValueKey('scoreboard-text-larger'),
                      onPressed: _textScale < kMaxTextScale ? () => _scaleText(0.1) : null,
                      tooltip: 'Chữ lớn hơn',
                      icon: const Icon(Icons.text_increase_rounded, color: UIColor.scoreDim),
                    ),
                    IconButton(
                      key: const ValueKey('scoreboard-fullscreen'),
                      onPressed: toggleFullscreen,
                      tooltip: 'Toàn màn hình (hoặc bấm đúp vào màn hình)',
                      icon: const Icon(Icons.fullscreen_rounded, color: UIColor.scoreDim),
                    ),
                  ]),
                ),
              ),
            ),
          ]),
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const FederationLogo(size: 110),
          const SizedBox(height: 22),
          Text('Đang chờ bảng điều khiển…', style: AppTextStyle.h1.copyWith(color: UIColor.white)),
          const SizedBox(height: 8),
          Text(
            'Mở "Bảng điểm thi đấu" trong một thẻ khác của trình duyệt này trên cùng máy.',
            textAlign: TextAlign.center,
            style: AppTextStyle.body.copyWith(color: UIColor.scoreDim),
          ),
        ]),
      );
}

/// What a big screen shows: both corners, scores or flags, SENSHU, warnings, the clock and the
/// decision. Also drawn small in the control window, so the operator sees what the hall sees.
class ScoreboardView extends StatelessWidget {
  final ScoreboardFrame frame;
  final DateTime now;
  final bool swap;

  /// Leaves room in the title bar for the big screen's full-screen button.
  final bool toolsRoom;

  const ScoreboardView({super.key, required this.frame, required this.now, this.swap = false, this.toolsRoom = false});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final u = (c.maxWidth / 1280 < c.maxHeight / 720 ? c.maxWidth / 1280 : c.maxHeight / 720).clamp(0.12, 3.0);
        final left = swap ? Side.ao : Side.aka;
        final sub = [frame.category, frame.round].where((s) => s.trim().isNotEmpty).join('  ·  ');
        final kumite = !frame.kata;
        final team = frame.teamMatch;
        final matchOver = team?.finished == true;
        final board = kumite ? _kumiteBoard(left, u, team, matchOver) : _kataBoard(left, u, sub);
        final count = frame.countdown;
        if (count == null) return board;
        return Stack(fit: StackFit.expand, children: [
          board,
          if (count.pause) _BreakCover(frame: frame, now: now, u: u) else Center(child: _KataCall(count: count, now: now, u: u)),
        ]);
      });

  /// SET's kumite screen: the AKA band over the AO band, each with its name, unit, warnings and
  /// score, and a black strip under them with the mat, the logo, the clock and the category.
  Widget _kumiteBoard(Side top, double u, TeamMatch? team, bool matchOver) => ColoredBox(
        color: UIColor.scoreBg,
        child: Column(children: [
          if (team != null) _TeamStrip(team: team, left: top, u: u),
          Expanded(
            child: Stack(children: [
              Column(children: [
                Expanded(child: _Band(frame: frame, side: top, u: u)),
                SizedBox(height: 6 * u),
                Expanded(child: _Band(frame: frame, side: top.other, u: u)),
              ]),
              if (_centreNote(frame) case final note?)
                Center(
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 34 * u, vertical: 14 * u),
                    decoration: BoxDecoration(color: UIColor.scoreWarn, borderRadius: BorderRadius.circular(14 * u)),
                    child: Text(note, style: AppTextStyle.display(46 * u, UIColor.boardBlack)),
                  ),
                ),
            ]),
          ),
          _BottomStrip(frame: frame, now: now, u: u, clock: !matchOver),
        ]),
      );

  Widget _kataBoard(Side left, double u, String sub) => ColoredBox(
          color: UIColor.scoreBg,
          child: Column(children: [
            // title bar
            Container(
              height: 86 * u,
              color: UIColor.scoreBar,
              padding: EdgeInsets.only(left: 22 * u, right: 22 * u + (toolsRoom ? 190 : 0)),
              child: Row(children: [
                FederationLogo(size: 60 * u),
                SizedBox(width: 16 * u),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      frame.title.isEmpty ? 'LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG' : frame.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.h2.copyWith(color: UIColor.white, fontSize: 24 * u),
                    ),
                    if (sub.isNotEmpty)
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.h2.copyWith(color: UIColor.scoreWarn, fontSize: 21 * u),
                      ),
                  ]),
                ),
                if (frame.mat > 0) ...[
                  Text('THẢM ${frame.mat}', style: AppTextStyle.display(30 * u, UIColor.scoreWarn)),
                  SizedBox(width: 18 * u),
                ],
                Text('KATA', style: AppTextStyle.display(30 * u, UIColor.scoreDim)),
              ]),
            ),
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _Half(frame: frame, side: left, u: u, outerLeft: true)),
                Expanded(child: _Half(frame: frame, side: left.other, u: u, outerLeft: false)),
              ]),
            ),
          ]),
        );

  /// HANTEI awaited, or a draw: said across the middle.
  static String? _centreNote(ScoreboardFrame f) {
    if (f.kata || f.teamMatch?.finished == true) return null;
    if (f.kumite.awaitingHantei) return 'HANTEI';
    if (f.kumite.win == KumiteWin.draw) return 'HÒA · HIKIWAKE';
    return null;
  }
}

/// One kata corner: name, unit, kata and flags; lit up when it wins.
class _Half extends StatelessWidget {
  final ScoreboardFrame frame;
  final Side side;
  final double u;

  /// On the left half: things line up on its outer (left) edge.
  final bool outerLeft;

  const _Half({required this.frame, required this.side, required this.u, required this.outerLeft});

  @override
  Widget build(BuildContext context) {
    final aka = side == Side.aka;
    final who = frame.competitor(side);
    final winner = frame.kataBout.announced ? frame.kataBout.winner : null;
    final lost = frame.kataBout.announced && winner != null && winner != side;
    final align = outerLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end;
    final textAlign = outerLeft ? TextAlign.left : TextAlign.right;
    final line1 = who.name;
    final line2 = who.unit;
    return Opacity(
      opacity: lost ? 0.38 : 1,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: aka ? const [UIColor.scoreAka, UIColor.scoreAkaDeep] : const [UIColor.scoreAo, UIColor.scoreAoDeep],
          ),
          border: winner == side ? Border.all(color: UIColor.scoreWarn, width: 8 * u) : null,
        ),
        padding: EdgeInsets.fromLTRB(30 * u, 22 * u, 30 * u, 22 * u),
        child: Column(crossAxisAlignment: align, children: [
          Text(side.label, style: AppTextStyle.display(40 * u, UIColor.white)),
          // capitals with two marks ("ĐỖ") reach over their line
          SizedBox(height: 18 * u),
          Text(
            line1.isEmpty ? '—' : line1.toUpperCase(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: textAlign,
            style: AppTextStyle.h1.copyWith(color: UIColor.white, fontSize: 44 * u, height: 1.15),
          ),
          if (line2.isNotEmpty)
            Text(
              line2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: textAlign,
              style: AppTextStyle.h2.copyWith(color: UIColor.scoreDim, fontSize: 26 * u),
            ),
          if (who.kata.isNotEmpty) ...[
            SizedBox(height: 8 * u),
            Text(
              'Kata: ${who.kata}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: textAlign,
              style: AppTextStyle.h2.copyWith(color: UIColor.white, fontSize: 30 * u),
            ),
          ],
          if (winner == side) ...[
            SizedBox(height: 12 * u),
            // a narrow half (the control's small preview) shrinks the banner instead of cutting it
            FittedBox(fit: BoxFit.scaleDown, alignment: outerLeft ? Alignment.centerLeft : Alignment.centerRight, child: _winBanner()),
          ],
          // the flags shrink into what the names leave (a large text size, a long name)
          Expanded(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: _flags()))),
        ]),
      ),
    );
  }

  Widget _flags() {
    final b = frame.kataBout;
    if (!b.announced) return const SizedBox.shrink();
    if (b.disqualified == side) return Text('BỊ LOẠI', style: AppTextStyle.display(80 * u, UIColor.white));
    final n = side == Side.aka ? (b.akaFlags ?? 0) : (b.aoFlags ?? 0);
    if (b.disqualified != null) return const SizedBox.shrink();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text('$n', style: AppTextStyle.scoreDigits(170 * u, UIColor.white)),
      SizedBox(height: 6 * u),
      Wrap(spacing: 4 * u, children: [
        for (var i = 0; i < n; i++) Icon(Icons.flag_rounded, size: 64 * u, color: UIColor.white),
        if (n == 0) Text('Không cờ', style: AppTextStyle.h2.copyWith(color: UIColor.scoreDim, fontSize: 28 * u)),
      ]),
    ]);
  }

  Widget _winBanner() {
    final how = frame.kataBout.disqualified != null ? 'Đối thủ bị loại' : '';
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 22 * u, vertical: 10 * u),
      decoration: BoxDecoration(color: UIColor.scoreWarn, borderRadius: BorderRadius.circular(12 * u)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.emoji_events_rounded, size: 40 * u, color: UIColor.boardBlack),
        SizedBox(width: 10 * u),
        Text('THẮNG', style: AppTextStyle.display(38 * u, UIColor.boardBlack)),
        if (how.isNotEmpty) ...[
          SizedBox(width: 12 * u),
          Text(how, style: AppTextStyle.h2.copyWith(color: UIColor.boardBlack, fontSize: 22 * u)),
        ],
      ]),
    );
  }
}

/// One corner in SET's kumite layout: a band with the corner's block, the name and unit, the
/// warnings and the score; lit up when it wins, dimmed when it lost.
class _Band extends StatelessWidget {
  final ScoreboardFrame frame;
  final Side side;
  final double u;

  const _Band({required this.frame, required this.side, required this.u});

  @override
  Widget build(BuildContext context) {
    final aka = side == Side.aka;
    final who = frame.competitor(side);
    final team = frame.teamMatch;
    final matchOver = team?.finished == true;
    final winner = matchOver ? team!.winner : frame.kumite.winner;
    final decided = matchOver || frame.kumite.finished;
    final lost = decided && winner != null && winner != side;
    final k = frame.kumite.side(side);
    final member = team != null && !matchOver && who.member.isNotEmpty;
    final line1 = member ? who.member : who.name;
    final line2 = member ? who.name : who.unit;
    final senshu = !matchOver && frame.kumite.senshu == side;
    final bright = aka ? UIColor.scoreAka : UIColor.scoreAo;
    final light = aka ? UIColor.scoreAkaLight : UIColor.scoreAoLight;
    return Opacity(
      opacity: lost ? 0.38 : 1,
      child: Container(
        key: ValueKey('scoreboard-band-${side.name}'),
        decoration: BoxDecoration(
          color: aka ? UIColor.scoreAkaDeep : UIColor.scoreAoDeep,
          border: winner == side ? Border.all(color: UIColor.scoreWarn, width: 8 * u) : null,
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // the corner's block, where SET has the country flag
          Container(
            width: 150 * u,
            color: bright,
            alignment: Alignment.center,
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(side.label, style: AppTextStyle.display(54 * u, UIColor.white))),
          ),
          Expanded(
            child: Padding(
              // room above for capitals with two marks, as in "NGUYỄN": they reach over their line
              padding: EdgeInsets.fromLTRB(28 * u, 26 * u, 20 * u, 14 * u),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Row(children: [
                  Flexible(
                    child: Text(
                      line1.isEmpty ? '—' : line1.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.h1.copyWith(color: UIColor.white, fontSize: 58 * u, height: 1.1),
                    ),
                  ),
                  if (senshu) ...[SizedBox(width: 16 * u), _senshu()],
                ]),
                if (line2.isNotEmpty)
                  Text(
                    line2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.h2.copyWith(color: UIColor.scoreDim, fontSize: 30 * u),
                  ),
                if (!matchOver)
                  Row(children: [
                    Text('WARNING', style: AppTextStyle.display(24 * u, UIColor.scoreDim)),
                    SizedBox(width: 14 * u),
                    for (var i = 0; i < kKumitePenalties.length; i++) ...[
                      if (i > 0) SizedBox(width: 8 * u),
                      _penalty(kKumitePenalties[i], i + 1 <= k.penalty, last: i == kKumitePenalties.length - 1),
                    ],
                    if (winner == side) ...[
                      SizedBox(width: 20 * u),
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: _winBanner(null))),
                    ],
                  ])
                else if (winner == side)
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: _winBanner(team)),
              ]),
            ),
          ),
          // the score, as SET: big coloured digits on black
          Container(
            width: 300 * u,
            color: UIColor.scoreBg,
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: matchOver
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('${team!.wins(side)}', style: AppTextStyle.scoreDigits(170 * u, light)),
                      Text('TRẬN THẮNG', style: AppTextStyle.display(24 * u, UIColor.scoreDim)),
                    ])
                  : Text('${k.points}', key: ValueKey('scoreboard-points-${side.name}'), style: AppTextStyle.scoreDigits(210 * u, light)),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _senshu() => Container(
        padding: EdgeInsets.symmetric(horizontal: 14 * u, vertical: 4 * u),
        decoration: BoxDecoration(color: UIColor.scoreWarn, borderRadius: BorderRadius.circular(8 * u)),
        child: Text('SENSHU', style: AppTextStyle.display(26 * u, UIColor.boardBlack)),
      );

  /// SET writes the warnings 1, 2, 3, HC, H.
  Widget _penalty(String label, bool on, {required bool last}) => Container(
        width: 62 * u,
        height: 44 * u,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? (last ? UIColor.white : UIColor.scoreWarn) : UIColor.transparent,
          borderRadius: BorderRadius.circular(6 * u),
          border: Border.all(color: on ? UIColor.transparent : UIColor.scoreOff, width: 2 * u),
        ),
        child: Text(
          label.startsWith('C') ? label.substring(1) : label,
          style: AppTextStyle.h2.copyWith(fontSize: 22 * u, color: on ? (last ? UIColor.scoreAka : UIColor.boardBlack) : UIColor.scoreOff),
        ),
      );

  Widget _winBanner(TeamMatch? team) => Container(
        key: team != null ? const ValueKey('scoreboard-team-winner') : null,
        padding: EdgeInsets.symmetric(horizontal: 18 * u, vertical: 6 * u),
        decoration: BoxDecoration(color: UIColor.scoreWarn, borderRadius: BorderRadius.circular(10 * u)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.emoji_events_rounded, size: 32 * u, color: UIColor.boardBlack),
          SizedBox(width: 8 * u),
          Text(team != null ? 'THẮNG CHUNG CUỘC' : 'THẮNG', style: AppTextStyle.display(30 * u, UIColor.boardBlack)),
          if ((team != null ? team.reason ?? '' : frame.kumite.win?.label ?? '') case final how when how.isNotEmpty) ...[
            SizedBox(width: 10 * u),
            Text(how, style: AppTextStyle.h2.copyWith(color: UIColor.boardBlack, fontSize: 20 * u)),
          ],
        ]),
      );
}

/// The black strip under the kumite bands: the mat, the federation's logo, the clock and the
/// category with its round. The clock has hundredths of a second: white while stopped, yellow
/// while running, red in the last 15 seconds (the user, 2027-01-01).
class _BottomStrip extends StatelessWidget {
  final ScoreboardFrame frame;
  final DateTime now;
  final double u;
  final bool clock;

  const _BottomStrip({required this.frame, required this.now, required this.u, required this.clock});

  @override
  Widget build(BuildContext context) {
    final left = frame.clock.left(now);
    final colour = left < 15000 ? UIColor.scoreAlarm : (frame.clock.running ? UIColor.scoreWarn : UIColor.white);
    final (time, hundredths) = formatBoutTimeFine(left);
    return Container(
      height: 150 * u,
      color: UIColor.boardBlack,
      padding: EdgeInsets.symmetric(horizontal: 24 * u),
      child: Row(children: [
        if (frame.mat > 0) ...[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('THẢM', style: AppTextStyle.display(24 * u, UIColor.scoreWarn)),
              Text('${frame.mat}', key: const ValueKey('scoreboard-mat'), style: AppTextStyle.scoreDigits(80 * u, UIColor.scoreWarn)),
            ]),
          ),
          SizedBox(width: 24 * u),
        ],
        FederationLogo(size: 96 * u),
        SizedBox(width: 24 * u),
        Expanded(
          child: clock
              ? FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
                  FittedBox(
                    child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      SteadyTime(time, key: const ValueKey('scoreboard-clock'), style: AppTextStyle.scoreDigits(112 * u, colour)),
                      SteadyTime(hundredths, key: const ValueKey('scoreboard-clock-ms'), style: AppTextStyle.scoreDigits(58 * u, colour)),
                    ]),
                  ),
                  Text(
                    frame.clock.running ? 'ĐANG THI ĐẤU' : (left <= 0 ? 'HẾT GIỜ' : 'TẠM DỪNG'),
                    style: AppTextStyle.h2.copyWith(color: UIColor.scoreDim, fontSize: 18 * u),
                  ),
                ]))
              : Center(child: Text('KẾT THÚC', style: AppTextStyle.display(56 * u, UIColor.scoreWarn))),
        ),
        SizedBox(width: 24 * u),
        SizedBox(
          width: 440 * u,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (text, size, colour) in [
              (frame.category, 32.0, UIColor.white),
              (frame.round, 28.0, UIColor.scoreWarn),
              (frame.title.isEmpty ? 'LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG' : frame.title, 18.0, UIColor.scoreDim),
            ])
              if (text.trim().isNotEmpty)
                // a long category shrinks rather than losing its weight class
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(text, maxLines: 1, style: AppTextStyle.h2.copyWith(color: colour, fontSize: size * u)),
                ),
          ]),
        ),
      ]),
    );
  }
}

/// The 35 seconds from the call to the first move of a kata, over the board.
class _KataCall extends StatelessWidget {
  final BoardCountdown count;
  final DateTime now;
  final double u;

  const _KataCall({required this.count, required this.now, required this.u});

  @override
  Widget build(BuildContext context) {
    final left = count.clock.left(now);
    final colour = left <= 0 ? UIColor.scoreAlarm : (count.clock.running ? UIColor.scoreWarn : UIColor.white);
    final (time, hundredths) = formatBoutTimeFine(left);
    return Container(
      key: const ValueKey('scoreboard-kata-call'),
      padding: EdgeInsets.symmetric(horizontal: 48 * u, vertical: 10 * u),
      decoration: BoxDecoration(
        color: UIColor.scoreBg,
        borderRadius: BorderRadius.circular(20 * u),
        border: Border.all(color: colour, width: 4 * u),
      ),
      // only the time, with hundredths, as the bout clock (the user, 2027-01-02)
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        SteadyTime(time, key: const ValueKey('scoreboard-countdown'), style: AppTextStyle.scoreDigits(150 * u, colour)),
        SteadyTime(hundredths, style: AppTextStyle.scoreDigits(80 * u, colour)),
      ]),
    );
  }
}

/// A break between categories: the whole screen, with the time left.
class _BreakCover extends StatelessWidget {
  final ScoreboardFrame frame;
  final DateTime now;
  final double u;

  const _BreakCover({required this.frame, required this.now, required this.u});

  @override
  Widget build(BuildContext context) {
    final c = frame.countdown!.clock;
    final left = c.left(now);
    final colour = left <= 0 ? UIColor.scoreAlarm : (c.running ? UIColor.scoreWarn : UIColor.white);
    return ColoredBox(
      key: const ValueKey('scoreboard-break'),
      color: UIColor.scoreBg,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            FederationLogo(size: 130 * u),
            SizedBox(height: 18 * u),
            Text(frame.title.isEmpty ? 'LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG' : frame.title,
                style: AppTextStyle.h2.copyWith(color: UIColor.white, fontSize: 26 * u)),
            if (frame.mat > 0) Text('THẢM ${frame.mat}', style: AppTextStyle.display(30 * u, UIColor.scoreWarn)),
            SizedBox(height: 18 * u),
            Text('NGHỈ GIẢI LAO', style: AppTextStyle.display(64 * u, UIColor.white)),
            SteadyTime(formatBoutTime(left), key: const ValueKey('scoreboard-countdown'), style: AppTextStyle.scoreDigits(200 * u, colour)),
          ]),
        ),
      ),
    );
  }
}

/// Under the title in a team match: bouts won and points of each team, a dot per bout, and which
/// bout is on.
class _TeamStrip extends StatelessWidget {
  final TeamMatch team;
  final Side left;
  final double u;

  const _TeamStrip({required this.team, required this.left, required this.u});

  @override
  Widget build(BuildContext context) {
    final w = team.winner;
    final now = w != null ? 'KẾT THÚC' : (team.needsExtra ? 'TRẬN PHỤ' : 'TRẬN ${team.nextBout}/${team.bouts}');
    Widget side(Side s, bool atLeft) => Expanded(
          child: Align(
            alignment: atLeft ? Alignment.centerLeft : Alignment.centerRight,
            child: Text(
              'THẮNG ${team.wins(s)}  ·  ${team.points(s)} ĐIỂM',
              style: AppTextStyle.display(26 * u, s == Side.aka ? UIColor.scoreAkaLight : UIColor.scoreAoLight),
            ),
          ),
        );
    Widget dot(TeamBout? r, {bool extra = false}) {
      final colour = r == null
          ? UIColor.transparent
          : (r.winner == null ? UIColor.scoreDim : (r.winner == Side.aka ? UIColor.scoreAka : UIColor.scoreAo));
      return Container(
        width: 20 * u,
        height: 20 * u,
        margin: EdgeInsets.symmetric(horizontal: 4 * u),
        decoration: BoxDecoration(
          color: colour,
          shape: BoxShape.circle,
          border: Border.all(color: extra ? UIColor.scoreWarn : UIColor.scoreDim, width: 2 * u),
        ),
      );
    }

    final regular = team.regular;
    return Container(
      key: const ValueKey('scoreboard-team-strip'),
      height: 64 * u,
      color: UIColor.scoreBg,
      padding: EdgeInsets.symmetric(horizontal: 30 * u),
      child: Row(children: [
        side(left, true),
        Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('ĐỒNG ĐỘI  ·  $now', style: AppTextStyle.display(22 * u, UIColor.scoreWarn)),
          SizedBox(height: 4 * u),
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < team.bouts; i++) dot(i < regular.length ? regular[i] : null),
            if (team.extraBout != null || team.needsExtra) dot(team.extraBout, extra: true),
          ]),
        ]),
        side(left.other, false),
      ]),
    );
  }
}

/// A time with every digit in a cell of the same width: the font's digits differ in width, so
/// a running clock would otherwise shift and, inside a FittedBox, change size (the user,
/// 2027-01-02: "giữ nguyên khung thời gian không để lắc qua lại").
class SteadyTime extends StatelessWidget {
  final String text;
  final TextStyle style;

  const SteadyTime(this.text, {super.key, required this.style});

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    double width(String s) => (TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, textScaler: scaler)..layout()).width;
    final digit = [for (var d = 0; d < 10; d++) width('$d')].reduce(max);
    return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
      for (final ch in text.split(''))
        SizedBox(
          width: '0123456789'.contains(ch) ? digit : width(ch),
          child: Text(ch, textAlign: TextAlign.center, maxLines: 1, softWrap: false, style: style),
        ),
    ]);
  }
}
