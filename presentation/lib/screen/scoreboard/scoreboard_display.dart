import 'dart:async';
import 'dart:convert';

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

class _ScoreboardDisplayState extends State<ScoreboardDisplay> {
  late ScoreboardFrame? _frame = widget.initialFrame;
  late final void Function() _stop;
  Timer? _tick;
  Timer? _hideTools;
  bool _tools = true;

  /// Screen 2 turned back to AKA on the left from the control window.
  bool _screen2Aka = false;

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
      if (_frame?.clock.running == true && mounted) setState(() {});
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
        child: GestureDetector(
          onDoubleTap: toggleFullscreen,
          child: Stack(children: [
            Positioned.fill(
              child: f == null
                  ? const _Waiting()
                  : ScoreboardView(key: const ValueKey('scoreboard-view'), frame: f, now: DateTime.now(), swap: widget.swap && !_screen2Aka, toolsRoom: true),
            ),
            // in the corner of the title bar, gone a few seconds after the mouse stops
            Positioned(
              right: 4,
              top: 4,
              child: AnimatedOpacity(
                opacity: _tools ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: IconButton(
                  key: const ValueKey('scoreboard-fullscreen'),
                  onPressed: toggleFullscreen,
                  tooltip: 'Toàn màn hình (hoặc bấm đúp vào màn hình)',
                  icon: const Icon(Icons.fullscreen_rounded, color: UIColor.scoreDim),
                ),
              ),
            ),
          ]),
        ),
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
        return ColoredBox(
          color: UIColor.scoreBg,
          child: Column(children: [
            // title bar
            Container(
              height: 86 * u,
              color: UIColor.scoreBar,
              padding: EdgeInsets.only(left: 22 * u, right: 22 * u + (toolsRoom ? 40 : 0)),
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
                Text(kumite ? 'KUMITE' : 'KATA', style: AppTextStyle.display(30 * u, UIColor.scoreDim)),
              ]),
            ),
            if (team != null) _TeamStrip(team: team, left: left, u: u),
            Expanded(
              child: Stack(children: [
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: _Half(frame: frame, side: left, u: u, outerLeft: true)),
                  Expanded(child: _Half(frame: frame, side: left.other, u: u, outerLeft: false)),
                ]),
                if (kumite && !matchOver) Align(alignment: Alignment.bottomCenter, child: _Clock(frame: frame, now: now, u: u)),
                if (_centreNote(frame) case final note?)
                  Align(
                    alignment: kumite ? const Alignment(0, -0.2) : Alignment.center,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 34 * u, vertical: 14 * u),
                      decoration: BoxDecoration(color: UIColor.scoreWarn, borderRadius: BorderRadius.circular(14 * u)),
                      child: Text(note, style: AppTextStyle.display(46 * u, UIColor.boardBlack)),
                    ),
                  ),
              ]),
            ),
          ]),
        );
      });

  /// HANTEI awaited, or a draw: said across the middle.
  static String? _centreNote(ScoreboardFrame f) {
    if (f.kata || f.teamMatch?.finished == true) return null;
    if (f.kumite.awaitingHantei) return 'HANTEI';
    if (f.kumite.win == KumiteWin.draw) return 'HÒA · HIKIWAKE';
    return null;
  }
}

/// One corner: name, unit, score or flags, SENSHU and warnings; lit up when it wins.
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
    final team = frame.teamMatch;
    // once a team match is decided, the corners show the match, not the last bout
    final matchOver = team?.finished == true;
    final winner = frame.kata
        ? (frame.kataBout.announced ? frame.kataBout.winner : null)
        : (matchOver ? team!.winner : frame.kumite.winner);
    final decided = frame.kata ? frame.kataBout.announced : (matchOver || frame.kumite.finished);
    final lost = decided && winner != null && winner != side;
    final align = outerLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end;
    final textAlign = outerLeft ? TextAlign.left : TextAlign.right;
    final k = frame.kumite.side(side);
    // in a team bout: the member big, the team under it
    final member = team != null && !matchOver && who.member.isNotEmpty;
    final line1 = member ? who.member : who.name;
    final line2 = member ? who.name : who.unit;
    final senshu = !frame.kata && !matchOver && frame.kumite.senshu == side;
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
          Row(mainAxisAlignment: outerLeft ? MainAxisAlignment.start : MainAxisAlignment.end, children: [
            if (!outerLeft && senshu) ...[_senshu(), SizedBox(width: 14 * u)],
            Text(side.label, style: AppTextStyle.display(40 * u, UIColor.white)),
            if (outerLeft && senshu) ...[SizedBox(width: 14 * u), _senshu()],
          ]),
          SizedBox(height: 6 * u),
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
          if (frame.kata && who.kata.isNotEmpty) ...[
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
          Expanded(
            child: Align(
              alignment: frame.kata ? Alignment.center : (outerLeft ? Alignment.centerLeft : Alignment.centerRight),
              child: frame.kata ? _flags() : (matchOver ? _matchWins(team!.wins(side)) : _score(k.points)),
            ),
          ),
          if (!frame.kata && !matchOver)
            Row(mainAxisAlignment: outerLeft ? MainAxisAlignment.start : MainAxisAlignment.end, children: [
              for (var i = 0; i < kKumitePenalties.length; i++) ...[
                if (i > 0) SizedBox(width: 8 * u),
                _penalty(kKumitePenalties[i], i + 1 <= k.penalty, last: i == kKumitePenalties.length - 1),
              ],
            ]),
        ]),
      ),
    );
  }

  Widget _score(int points) => Padding(
        padding: EdgeInsets.symmetric(horizontal: 20 * u),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('$points', style: AppTextStyle.scoreDigits(250 * u, UIColor.white)),
        ),
      );

  /// Bouts won, once the team match is decided.
  Widget _matchWins(int wins) => Padding(
        padding: EdgeInsets.symmetric(horizontal: 20 * u),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: outerLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end, children: [
            Text('$wins', style: AppTextStyle.scoreDigits(250 * u, UIColor.white)),
            Text('TRẬN THẮNG', style: AppTextStyle.display(30 * u, UIColor.scoreDim)),
          ]),
        ),
      );

  Widget _senshu() => Container(
        padding: EdgeInsets.symmetric(horizontal: 14 * u, vertical: 4 * u),
        decoration: BoxDecoration(color: UIColor.scoreWarn, borderRadius: BorderRadius.circular(8 * u)),
        child: Text('SENSHU', style: AppTextStyle.display(26 * u, UIColor.boardBlack)),
      );

  Widget _penalty(String label, bool on, {required bool last}) => Container(
        width: 66 * u,
        height: 46 * u,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? (last ? UIColor.white : UIColor.scoreWarn) : UIColor.transparent,
          borderRadius: BorderRadius.circular(8 * u),
          border: Border.all(color: on ? UIColor.transparent : UIColor.scoreOff, width: 2 * u),
        ),
        child: Text(
          label,
          style: AppTextStyle.h2.copyWith(
            fontSize: 22 * u,
            color: on ? (last ? UIColor.scoreAka : UIColor.boardBlack) : UIColor.scoreOff,
          ),
        ),
      );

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
    final team = frame.teamMatch;
    if (team != null && team.finished) {
      // the team match: the title on one line, how it was won under it
      return Container(
        key: const ValueKey('scoreboard-team-winner'),
        padding: EdgeInsets.symmetric(horizontal: 22 * u, vertical: 10 * u),
        decoration: BoxDecoration(color: UIColor.scoreWarn, borderRadius: BorderRadius.circular(12 * u)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: outerLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.emoji_events_rounded, size: 40 * u, color: UIColor.boardBlack),
            SizedBox(width: 10 * u),
            Text('THẮNG CHUNG CUỘC', style: AppTextStyle.display(38 * u, UIColor.boardBlack)),
          ]),
          Text(team.reason ?? '', style: AppTextStyle.h2.copyWith(color: UIColor.boardBlack, fontSize: 22 * u)),
        ]),
      );
    }
    final how = frame.kata
        ? (frame.kataBout.disqualified != null ? 'Đối thủ bị loại' : 'Thắng cờ')
        : (frame.kumite.win?.label ?? '');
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

/// The bout clock between the two corners, with hundredths of a second: white while stopped,
/// yellow while running, red in the last 15 seconds (the user, 2027-01-01).
class _Clock extends StatelessWidget {
  final ScoreboardFrame frame;
  final DateTime now;
  final double u;

  const _Clock({required this.frame, required this.now, required this.u});

  @override
  Widget build(BuildContext context) {
    final left = frame.clock.left(now);
    final colour = left < 15000 ? UIColor.scoreAlarm : (frame.clock.running ? UIColor.scoreWarn : UIColor.white);
    final (time, hundredths) = formatBoutTimeFine(left);
    return Container(
      width: 500 * u,
      margin: EdgeInsets.only(bottom: 20 * u),
      padding: EdgeInsets.symmetric(vertical: 10 * u),
      decoration: BoxDecoration(
        color: UIColor.scoreBg,
        borderRadius: BorderRadius.circular(18 * u),
        border: Border.all(color: colour, width: 3 * u),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        FittedBox(
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(time, key: const ValueKey('scoreboard-clock'), style: AppTextStyle.scoreDigits(120 * u, colour)),
            Text(hundredths, key: const ValueKey('scoreboard-clock-ms'), style: AppTextStyle.scoreDigits(64 * u, colour)),
          ]),
        ),
        Text(
          frame.clock.running ? 'ĐANG THI ĐẤU' : (left <= 0 ? 'HẾT GIỜ' : 'TẠM DỪNG'),
          style: AppTextStyle.h2.copyWith(color: UIColor.scoreDim, fontSize: 18 * u),
        ),
      ]),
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
