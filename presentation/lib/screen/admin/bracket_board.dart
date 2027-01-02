import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/scoreboard/scoreboard_control.dart' show openScoreboard;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/web_frame.dart';
import 'package:presentation/widgets/common.dart' show confirmDialog, runWithFeedback;
import 'package:ui_kit/ui_kit.dart';

/// "Sơ đồ điều khiển": the secretary's bracket of one category. A tap on a bout opens its
/// scoreboard or records the winner; a result saved from the scoreboard window shows here by itself.
Future<void> showBracketBoard(BuildContext context, Tournament t, String category) => showDialog(
      context: context,
      builder: (_) => Dialog.fullscreen(child: BracketBoard(tournament: t, category: category)),
    );

class BracketBoard extends StatefulWidget {
  final Tournament tournament;
  final String category;
  const BracketBoard({super.key, required this.tournament, required this.category});

  @override
  State<BracketBoard> createState() => _BracketBoardState();
}

class _BracketBoardState extends State<BracketBoard> {
  void Function()? _stopListen;
  String? _busy;

  // box sizes of the tree
  static const _cardW = 240.0;
  static const _cardH = 84.0;
  static const _gapX = 44.0;
  static const _slotH = 100.0;

  @override
  void initState() {
    super.initState();
    _stopListen = listenBracketChange((id) {
      if (id == widget.tournament.id && mounted) _reload();
    });
  }

  @override
  void dispose() {
    _stopListen?.call();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      await AppScope.read(context).loadBrackets(widget.tournament.id!);
    } catch (_) {
      // a failed refresh keeps the bracket as it was; "Làm mới" tries again
    }
  }

  Future<void> _set(TournamentBracket b, BracketBout bout, BoutResult? r) async {
    final state = AppScope.read(context);
    setState(() => _busy = bout.key);
    try {
      final kept = await state.setBracketBout(b, bout.key, r);
      broadcastBracketChange(b.tournamentId);
      if (mounted) await reportKeptPodium(context, b, kept);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message), backgroundColor: UIColor.redText));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  String _name(TournamentBracket b, int side) {
    if (side == kBracketBye) return '—';
    if (side < 0 || side >= b.entrants.length) return '…';
    return bracketLabel(b.entrants[side]);
  }

  String _title(BracketPlay play, BracketBout bout) {
    if (bout.number == null) return 'Miễn đấu';
    final round = bout.repechage ? 'Đấu vớt' : play.roundName(bout.round);
    return 'Trận ${bout.number} · $round';
  }

  void _open(TournamentBracket b, BracketPlay play, BracketBout bout) {
    if (bout.a < 0 || bout.b < 0 || _busy != null) return;
    showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        key: const ValueKey('bracket-board-bout'),
        title: _title(play, bout),
        subtitle: widget.tournament.categoryLabel(b.category),
        maxWidth: 460,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('AKA: ${_name(b, bout.a)}', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.scoreAka)),
          const SizedBox(height: 4),
          Text('AO: ${_name(b, bout.b)}', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.scoreAo)),
          if (bout.done) ...[
            const SizedBox(height: 10),
            Text('Kết quả: ${_name(b, bout.result!.winner)} thắng${bout.result!.score == null ? '' : ' (${bout.result!.score})'}.',
                style: AppTextStyle.body),
          ],
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (!bout.done)
              AppButton(
                key: const ValueKey('bracket-board-scoreboard'),
                label: 'Mở bảng điểm',
                icon: Icons.scoreboard_outlined,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  openScoreboard(widget.tournament.id, b.id, bout.key);
                },
              ),
            for (final (side, aka) in [(bout.a, true), (bout.b, false)])
              AppOutlineButton(
                key: ValueKey('bracket-board-win:${aka ? 'aka' : 'ao'}'),
                label: aka ? 'AKA thắng' : 'AO thắng',
                icon: Icons.emoji_events_outlined,
                onPressed: bout.result?.winner == side
                    ? null
                    : () {
                        Navigator.of(ctx).pop();
                        _set(b, bout, BoutResult(winner: side, loser: aka ? bout.b : bout.a));
                      },
              ),
            if (bout.done)
              AppOutlineButton(
                key: const ValueKey('bracket-board-clear'),
                label: 'Xóa kết quả',
                icon: Icons.undo_rounded,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _set(b, bout, null);
                },
              ),
          ]),
        ]),
        actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(ctx).pop())],
      ),
    );
  }

  Widget _card(TournamentBracket b, BracketPlay play, BracketBout bout, {required bool next}) {
    final fought = bout.number != null;
    final known = bout.a >= 0 && bout.b >= 0;
    final winner = bout.result?.winner;
    Widget side(int entrant, bool aka) {
      final won = winner != null && winner == entrant;
      return Row(children: [
        Container(width: 4, height: 18, color: aka ? UIColor.scoreAka : UIColor.scoreAo),
        const SizedBox(width: 6),
        Expanded(
          child: Text(_name(b, entrant),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (won ? AppTextStyle.bodyStrong : AppTextStyle.body).copyWith(
                  color: entrant < 0 || (winner != null && !won) ? UIColor.textMuted : UIColor.ink)),
        ),
        if (won) const Icon(Icons.check_circle_rounded, size: 16, color: UIColor.success),
      ]);
    }

    final busy = _busy == bout.key;
    return Material(
      color: bout.done ? UIColor.successSoft : (known ? UIColor.white : UIColor.surfaceSoft),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: next ? const BorderSide(color: UIColor.boardGold, width: 3) : const BorderSide(color: UIColor.line),
      ),
      child: InkWell(
        key: ValueKey('bracket-board:${bout.key}'),
        borderRadius: BorderRadius.circular(8),
        onTap: fought && known ? () => _open(b, play, bout) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.center, children: [
            Row(children: [
              Expanded(
                child: Text(next ? '${_title(play, bout)} · KẾ TIẾP' : _title(play, bout),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.small.copyWith(color: UIColor.textBody)),
              ),
              if (busy)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
              else if (bout.result?.score != null)
                Text(bout.result!.score!, style: AppTextStyle.small.copyWith(color: UIColor.ink)),
            ]),
            const SizedBox(height: 4),
            side(bout.a, true),
            const SizedBox(height: 2),
            side(bout.b, false),
          ]),
        ),
      ),
    );
  }

  Widget _tree(TournamentBracket b, BracketPlay play, String? next) {
    final rounds = play.rounds;
    final first = rounds.first.length;
    final width = rounds.length * (_cardW + _gapX);
    final height = first * _slotH;
    double cy(int r, int j) => (j + 0.5) * _slotH * (1 << r);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _Lines(rounds: [for (final r in rounds) r.length], cy: cy))),
        for (var r = 0; r < rounds.length; r++)
          for (final bout in rounds[r])
            Positioned(
              left: r * (_cardW + _gapX),
              top: cy(r, bout.index) - _cardH / 2,
              width: _cardW,
              height: _cardH,
              child: _card(b, play, bout, next: bout.key == next),
            ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = widget.tournament;
    final b = state.bracketOf(t.id, widget.category);
    final play = b?.play;
    final next = play?.readyBouts.firstOrNull;
    final podium = play?.podium ?? const <int, int>{};
    const medals = {1: 'Vàng', 2: 'Bạc', 3: 'Đồng', 4: 'Đồng'};
    return Scaffold(
      key: const ValueKey('bracket-board'),
      backgroundColor: UIColor.page,
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            color: UIColor.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('Sơ đồ điều khiển · ${t.categoryLabel(widget.category)}', style: AppTextStyle.h3),
                  Text(
                      play == null
                          ? t.name
                          : '${t.name} · ${play.boutsDone}/${play.bouts.length} trận · bấm vào một trận để mở bảng điểm hoặc ghi người thắng',
                      style: AppTextStyle.small),
                ]),
              ),
              if (next != null && b != null)
                AppButton(
                  key: const ValueKey('bracket-board-next'),
                  label: 'Trận kế tiếp: Trận ${next.number}',
                  icon: Icons.scoreboard_outlined,
                  onPressed: () => openScoreboard(t.id, b.id, next.key),
                ),
              AppOutlineButton(key: const ValueKey('bracket-board-reload'), label: 'Làm mới', icon: Icons.refresh_rounded, onPressed: _reload),
              AppOutlineButton(key: const ValueKey('bracket-board-close'), label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
            ]),
          ),
          if (podium.isNotEmpty)
            Container(
              color: UIColor.surfaceSoft,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                [for (final e in (podium.entries.toList()..sort((x, y) => x.key.compareTo(y.key)))) '${medals[e.key]}: ${_name(b!, e.value)}'].join('   ·   '),
                style: AppTextStyle.bodyStrong,
              ),
            ),
          Expanded(
            child: b == null || play == null || play.rounds.isEmpty
                ? Center(child: Text(b == null ? 'Nội dung này chưa bốc thăm.' : 'Nội dung này không có trận nào.', style: AppTextStyle.body))
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SingleChildScrollView(scrollDirection: Axis.horizontal, child: _tree(b, play, next?.key)),
                      if (play.repechage.any((r) => r.isNotEmpty)) ...[
                        const SizedBox(height: 20),
                        Text('Đấu vớt (tranh huy chương đồng)', style: AppTextStyle.h3),
                        const SizedBox(height: 8),
                        Wrap(spacing: 12, runSpacing: 12, children: [
                          for (final r in play.repechage)
                            for (final bout in r) SizedBox(width: _cardW, height: _cardH, child: _card(b, play, bout, next: bout.key == next?.key)),
                        ]),
                      ],
                    ]),
                  ),
          ),
        ]),
      ),
    );
  }
}

/// The lines joining each bout to the bout its winner goes on to.
class _Lines extends CustomPainter {
  final List<int> rounds;
  final double Function(int r, int j) cy;
  _Lines({required this.rounds, required this.cy});

  @override
  void paint(Canvas canvas, Size size) {
    const w = _BracketBoardState._cardW, gap = _BracketBoardState._gapX;
    final paint = Paint()
      ..color = UIColor.line
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    for (var r = 0; r + 1 < rounds.length; r++) {
      for (var j = 0; j < rounds[r]; j++) {
        final x0 = r * (w + gap) + w, x1 = (r + 1) * (w + gap), xm = x0 + gap / 2;
        final y0 = cy(r, j), y1 = cy(r + 1, j ~/ 2);
        canvas.drawPath(Path()..moveTo(x0, y0)..lineTo(xm, y0)..lineTo(xm, y1)..lineTo(x1, y1), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Lines old) => old.rounds.length != rounds.length;
}

/// After a bout: the medal places the bracket did not write, because "Kết quả & trao huy chương"
/// had them entered by hand ([AppState.setBracketBout]). Those who manage the tournament are
/// asked whether to replace them; a mat account is told they stay.
Future<void> reportKeptPodium(BuildContext context, TournamentBracket b, List<int> kept) async {
  if (kept.isEmpty || !context.mounted) return;
  final state = AppScope.read(context);
  final places = {for (final p in kept) p == 1 ? 'Vàng' : (p == 2 ? 'Bạc' : 'Đồng')}.join(', ');
  final t = state.tournamentById(b.tournamentId);
  final category = t?.categoryLabel(b.category) ?? b.category;
  if (!state.canManageTournament(b.tournamentId)) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('$category đã có kết quả nhập tay ($places): web giữ nguyên, thư ký giải sẽ kiểm tra.'),
    ));
    return;
  }
  final replace = await confirmDialog(
    context,
    title: 'Thay kết quả nhập tay?',
    message: '$category đã có kết quả nhập tay ở hạng $places, khác với sơ đồ. '
        'Thay bằng kết quả từ sơ đồ? Chọn "Hủy" để giữ kết quả nhập tay.',
    confirmLabel: 'Thay bằng kết quả sơ đồ',
  );
  if (replace && context.mounted) {
    await runWithFeedback(context, () => state.forceBracketPodium(b), success: "Đã thay bằng kết quả từ sơ đồ.");
  }
}
