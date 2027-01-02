import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/bracket_board.dart';
import 'package:presentation/screen/admin/entry_seeds_dialog.dart';
import 'package:presentation/screen/admin/set_draws_import.dart';
import 'package:presentation/screen/scoreboard/scoreboard_control.dart' show openScoreboard;
import 'package:presentation/screen/tournaments/draw_screen.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Bốc thăm & sơ đồ": the tournament's categories with their draw, for those who manage it.
Future<void> showBracketsDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, builder: (_) => BracketsDialog(tournament: t));

/// The categories in the order they are fought: the schedule's mats and order when there is one,
/// else the tournament's own order.
List<String> bracketCategoryOrder(Tournament t, TournamentSchedule? schedule) {
  final cats = [...t.categories];
  final slots = schedule?.slots ?? const <ScheduleSlot>[];
  if (slots.isEmpty) return cats;
  final rank = {for (final s in slots) s.category: s.mat * 1000 + s.order};
  return cats..sort((a, b) => (rank[a] ?? 1 << 30).compareTo(rank[b] ?? 1 << 30));
}

/// Plays the draw of [b] on the draw screen (second screen).
void showBracketOnScreen(BuildContext context, Tournament t, TournamentBracket b) {
  final schedule = AppScope.read(context).scheduleOf(t.id);
  showDrawOnScreen(DrawShow.of(b,
      event: t.name, category: t.categoryLabel(b.category), mat: schedule?.slots.where((s) => s.category == b.category).firstOrNull?.mat));
}

/// Plays every draw of [list] on the draw screen, in the order they are fought, then keeps
/// showing the brackets in turn ("bốc một lượt tất cả").
void showAllBracketsOnScreen(BuildContext context, Tournament t, List<TournamentBracket> list) {
  final schedule = AppScope.read(context).scheduleOf(t.id);
  final order = bracketCategoryOrder(t, schedule);
  final sorted = [...list]..sort((a, b) => order.indexOf(a.category).compareTo(order.indexOf(b.category)));
  showDrawsOnScreen([
    for (final b in sorted)
      DrawShow.of(b,
          event: t.name, category: t.categoryLabel(b.category), mat: schedule?.slots.where((s) => s.category == b.category).firstOrNull?.mat),
  ]);
}

/// One PDF of draw sheets, like SET prints them, with a QR code to the brackets on the site.
/// [forUnit] prints a unit's copy: the title says whose it is.
Future<void> printBrackets(BuildContext context, Tournament t, List<TournamentBracket> list, {String? title, String? forUnit}) {
  final state = AppScope.read(context);
  final schedule = state.scheduleOf(t.id);
  final order = bracketCategoryOrder(t, schedule);
  final sorted = [...list]..sort((a, b) => order.indexOf(a.category).compareTo(order.indexOf(b.category)));
  int? matOf(String c) => schedule?.slots.where((s) => s.category == c).firstOrNull?.mat;
  return showPdfPreview(
    context,
    title: title ?? 'In sơ đồ thi đấu',
    subtitle: '${t.name} · ${sorted.length} sơ đồ',
    note: 'In khổ A4 ngang, 100 %. Mỗi nội dung một trang, theo thứ tự lịch thi đấu khi đã xếp lịch.',
    fileName: forUnit == null ? 'so-do-${t.id}.pdf' : 'so-do-${t.id}-don-vi.pdf',
    build: () async => bracketsPdf(sorted,
        eventTitle: t.name,
        fonts: await exportFonts(),
        printedAt: DateTime.now(),
        matOf: matOf,
        qrLink: t.id == null ? null : bracketsLink(t.id!),
        forUnit: forUnit),
  );
}

/// "In sơ đồ theo đơn vị" (tournament staff): pick a unit, then print the brackets it has entrants
/// in, to hand to it.
Future<void> printBracketsForUnit(BuildContext context, Tournament t, List<TournamentBracket> drawn) async {
  final state = AppScope.read(context);
  final units = <String, String>{};
  for (final b in drawn) {
    for (final e in b.entrants) {
      if (e.clubId != null) units[e.clubId!] = state.unitName(t.id, e.clubId!);
    }
  }
  final sorted = units.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
  final picked = await showDialog<String>(
    context: context,
    builder: (ctx) => AppDialog(
      key: const ValueKey('brackets-unit-picker'),
      title: 'In sơ đồ theo đơn vị',
      subtitle: 'Mỗi đơn vị nhận các sơ đồ có VĐV của mình, kèm mã QR để xem trên web.',
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final u in sorted)
          ListTile(
            key: ValueKey('brackets-unit:${u.key}'),
            dense: true,
            title: Text(u.value, style: AppTextStyle.body),
            subtitle: Text('${drawn.where((b) => b.entrants.any((e) => e.clubId == u.key)).length} sơ đồ', style: AppTextStyle.small),
            trailing: const Icon(Icons.print_outlined),
            onTap: () => Navigator.of(ctx).pop(u.key),
          ),
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(ctx).pop())],
    ),
  );
  if (picked == null || !context.mounted) return;
  final mine = [for (final b in drawn) if (b.entrants.any((e) => e.clubId == picked)) b];
  await printBrackets(context, t, mine, title: 'Sơ đồ của ${units[picked]}', forUnit: units[picked]);
}

class BracketsDialog extends StatefulWidget {
  final Tournament tournament;

  const BracketsDialog({super.key, required this.tournament});

  @override
  State<BracketsDialog> createState() => _BracketsDialogState();
}

class _BracketsDialogState extends State<BracketsDialog> {
  var _loading = true;
  String? _busy;

  Tournament get t => widget.tournament;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final state = AppScope.read(context);
    try {
      await state.loadBrackets(t.id!);
      if (state.scheduleOf(t.id) == null) await state.loadSchedule(t.id!).catchError((_) => null);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _run(String key, Future<void> Function() job, {String? done}) async {
    setState(() => _busy = key);
    try {
      await job();
      if (mounted && done != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message), backgroundColor: UIColor.redText));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _draw(String category, {bool again = false}) async {
    final state = AppScope.read(context);
    if (again) {
      final ok = await confirmDialog(
        context,
        title: 'Bốc thăm lại "$category"?',
        message: 'Sơ đồ cũ của nội dung này sẽ được thay bằng lần bốc mới. Nếu đã in sơ đồ cũ, hãy in lại.',
        confirmLabel: 'Bốc lại',
      );
      if (!ok || !mounted) return;
    }
    await _run('draw:$category', () async {
      await state.drawBracket(t, category, state.bracketOf(t.id, category)?.mode ?? BracketMode.bronzePair);
      // a draw screen that is open plays it at once
      final b = state.bracketOf(t.id, category);
      if (b != null && mounted) showBracketOnScreen(context, t, b);
    }, done: 'Đã bốc thăm "$category".');
  }

  Future<void> _drawAll(List<String> cats) async {
    final state = AppScope.read(context);
    await _run('draw-all', () async {
      for (final c in cats) {
        await state.drawBracket(t, c, BracketMode.bronzePair);
      }
    }, done: 'Đã bốc thăm ${cats.length} nội dung.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (_loading) {
      return const AppDialog(
        key: ValueKey('brackets-dialog'),
        title: 'Bốc thăm & sơ đồ thi đấu',
        maxWidth: 980,
        body: SizedBox(height: 220, child: Center(child: CircularProgressIndicator())),
      );
    }
    final order = bracketCategoryOrder(t, state.scheduleOf(t.id));
    final drawn = [for (final c in order) ?state.bracketOf(t.id, c)];
    final undrawn = [for (final c in order) if (state.bracketOf(t.id, c) == null && state.bracketCandidates(t, c).length >= 2) c];
    final published = state.bracketsPublished(t.id);
    final webDraw = !t.drawsInSet;
    final busy = _busy != null;
    return AppDialog(
      key: const ValueKey('brackets-dialog'),
      title: 'Bốc thăm & sơ đồ thi đấu',
      subtitle: '${t.name} · ${drawn.length}/${order.length} nội dung đã bốc · ${published ? 'đã công bố cho đơn vị' : 'chỉ ban tổ chức thấy'}',
      maxWidth: 980,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppNotice(
          webDraw
              ? 'Giải này bốc thăm trên web (không dùng SET; đổi trong "Sửa giải"). Mỗi lần bốc (hoặc "Chiếu lên màn hình 2") tên VĐV lần lượt vào sơ đồ. '
                  'VĐV có số seed (ban tổ chức gắn) vào ô cố định như SET; ô đi thẳng dành cho seed 1, 2, 3…; gắn hoặc đổi seed xong thì bốc lại nội dung đó. '
                  'Những VĐV còn lại được bốc ngẫu nhiên, tách VĐV cùng đơn vị ra xa nhau. Mặc định hai VĐV thua bán kết cùng hạng ba, không đấu vớt. '
                  'Sau khi công bố, các đơn vị có VĐV trong giải xem được toàn bộ sơ đồ; khách không thấy.'
              : 'Giải này bốc thăm bằng SET: sơ đồ chính thức là sơ đồ của SET. Bốc một lượt tất cả nội dung trong SET, rồi "Nhập sơ đồ từ SET" '
                  '(vị trí giữ đúng như SET). Mở màn hình 2, kéo sang máy chiếu và bấm "Chiếu tất cả lên màn hình 2": từng nội dung lần lượt hiện '
                  'hoạt ảnh bốc thăm cho mọi người xem (vị trí vẫn đúng như SET), rồi các sơ đồ được chiếu xoay vòng, kèm mã QR để đơn vị xem trên web. '
                  'Sau khi công bố, các đơn vị có VĐV trong giải xem được toàn bộ sơ đồ; khách không thấy.',
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!webDraw)
            AppButton(
              key: const ValueKey('brackets-set-import'),
              label: 'Nhập sơ đồ từ SET',
              icon: Icons.upload_file_rounded,
              onPressed: busy ? null : () => showSetDrawsImportDialog(context, t.id!),
            ),
          AppButton(
            key: const ValueKey('brackets-show-all'),
            label: 'Chiếu tất cả lên màn hình 2 (${drawn.length})',
            icon: Icons.slideshow_rounded,
            onPressed: busy || drawn.isEmpty ? null : () => showAllBracketsOnScreen(context, t, drawn),
          ),
          if (webDraw && undrawn.isNotEmpty)
            AppOutlineButton(
              key: const ValueKey('brackets-draw-all'),
              label: 'Bốc thăm ${undrawn.length} nội dung chưa bốc',
              icon: Icons.shuffle_rounded,
              loading: _busy == 'draw-all',
              onPressed: busy ? null : () => _drawAll(undrawn),
            ),
          if (webDraw && state.canSetSeeds)
            AppOutlineButton(
              key: const ValueKey('brackets-seeds'),
              label: 'Gắn số seed',
              icon: Icons.format_list_numbered_rounded,
              onPressed: busy ? null : () => showEntrySeedsDialog(context, t),
            ),
          AppOutlineButton(
            key: const ValueKey('brackets-screen'),
            label: 'Mở màn hình 2 (hoạt ảnh bốc thăm)',
            icon: Icons.connected_tv_rounded,
            onPressed: openDrawScreen,
          ),
          AppOutlineButton(
            key: const ValueKey('brackets-print-all'),
            label: 'In tất cả sơ đồ (${drawn.length})',
            icon: Icons.print_outlined,
            onPressed: busy || drawn.isEmpty ? null : () => printBrackets(context, t, drawn, title: 'In tất cả sơ đồ'),
          ),
          AppOutlineButton(
            key: const ValueKey('brackets-print-units'),
            label: 'In sơ đồ theo đơn vị',
            icon: Icons.groups_outlined,
            onPressed: busy || drawn.isEmpty ? null : () => printBracketsForUnit(context, t, drawn),
          ),
          AppOutlineButton(
            key: const ValueKey('brackets-publish'),
            label: published ? 'Ẩn sơ đồ với đơn vị' : 'Công bố sơ đồ cho đơn vị',
            icon: published ? Icons.visibility_off_outlined : Icons.campaign_outlined,
            onPressed: busy || drawn.isEmpty
                ? null
                : () => _run('publish', () => state.setBracketsPublished(t.id!, !published),
                    done: published ? 'Đã ẩn sơ đồ: chỉ ban tổ chức thấy.' : 'Đã công bố: các đơn vị dự giải xem được sơ đồ.'),
          ),
        ]),
        const SizedBox(height: 12),
        for (final c in order) _row(state, c, webDraw),
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: busy ? null : () => Navigator.of(context).pop())],
    );
  }

  Widget _row(AppState state, String category, bool webDraw) {
    final b = state.bracketOf(t.id, category);
    final now = state.bracketCandidates(t, category).length;
    final outdated = b != null && state.bracketOutdated(t, b);
    final busy = _busy != null;
    final play = b?.play;
    final status = switch (b) {
      null when now < 2 => now == 0 ? 'Chưa có VĐV đăng ký' : 'Chỉ 1 VĐV, không cần bốc thăm',
      null => 'Chưa bốc thăm · $now VĐV',
      _ => '${b.entrants.length} VĐV · sơ đồ ${b.size} ô · ${b.fromSet ? 'từ SET' : 'bốc trên web lần ${b.drawNo}'}'
          '${play!.boutsDone > 0 ? ' · đã nhập ${play.boutsDone}/${play.bouts.length} trận' : ''}',
    };
    return Container(
      key: ValueKey('bracket-row:$category'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: UIColor.white, border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(8)),
      child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 260, maxWidth: 420),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.categoryLabel(category), style: AppTextStyle.bodyStrong),
            Text(status, style: AppTextStyle.small),
            if (outdated)
              Text('Đăng ký đã thay đổi sau lần bốc này: bốc lại để có đủ VĐV.',
                  key: ValueKey('bracket-outdated:$category'), style: AppTextStyle.small.copyWith(color: UIColor.redText)),
          ]),
        ),
        if (webDraw && b == null && now >= 2)
          AppOutlineButton(
            key: ValueKey('bracket-draw:$category'),
            label: 'Bốc thăm',
            icon: Icons.shuffle_rounded,
            compact: true,
            onPressed: busy ? null : () => _draw(category),
          ),
        if (b != null) ...[
          AppOutlineButton(
            key: ValueKey('bracket-print:$category'),
            label: 'Xem / in',
            icon: Icons.print_outlined,
            compact: true,
            onPressed: busy ? null : () => printBrackets(context, t, [b], title: 'Sơ đồ ${t.categoryLabel(category)}'),
          ),
          AppOutlineButton(
            key: ValueKey('bracket-show:$category'),
            label: 'Chiếu lên màn hình 2',
            icon: Icons.connected_tv_rounded,
            compact: true,
            onPressed: busy ? null : () => showBracketOnScreen(context, t, b),
          ),
          AppOutlineButton(
            key: ValueKey('bracket-board-open:$category'),
            label: 'Sơ đồ điều khiển',
            icon: Icons.account_tree_outlined,
            compact: true,
            onPressed: busy ? null : () => showBracketBoard(context, t, category),
          ),
          AppOutlineButton(
            key: ValueKey('bracket-bouts:$category'),
            label: 'Nhập kết quả trận',
            icon: Icons.sports_martial_arts_rounded,
            compact: true,
            onPressed: busy ? null : () => showDialog(context: context, builder: (_) => BracketBoutsDialog(tournament: t, category: category)),
          ),
          // like draw_bracket: others draw again only before any bout and once the entries changed
          if (webDraw && (state.canArrangeBrackets || (play!.boutsDone == 0 && outdated)))
            AppOutlineButton(
              key: ValueKey('bracket-redraw:$category'),
              label: 'Bốc lại',
              icon: Icons.restart_alt_rounded,
              compact: true,
              onPressed: busy ? null : () => _draw(category, again: true),
            ),
        ],
      ]),
    );
  }
}

/// Bouts of one bracket in fighting order, with AKA / AO to record the winner.
class BracketBoutsDialog extends StatefulWidget {
  final Tournament tournament;
  final String category;

  const BracketBoutsDialog({super.key, required this.tournament, required this.category});

  @override
  State<BracketBoutsDialog> createState() => _BracketBoutsDialogState();
}

class _BracketBoutsDialogState extends State<BracketBoutsDialog> {
  String? _busy;

  Future<void> _set(TournamentBracket b, BracketBout bout, BoutResult? r) async {
    final state = AppScope.read(context);
    setState(() => _busy = bout.key);
    try {
      final kept = await state.setBracketBout(b, bout.key, r);
      if (mounted) await reportKeptPodium(context, b, kept);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message), backgroundColor: UIColor.redText));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = widget.tournament;
    final b = state.bracketOf(t.id, widget.category);
    if (b == null) return const AppDialog(title: 'Nhập kết quả trận', body: Text('Nội dung này chưa bốc thăm.'));
    final play = b.play;
    String name(int i) => i >= 0 && i < b.entrants.length ? bracketLabel(b.entrants[i]) : '…';
    return AppDialog(
      key: const ValueKey('bracket-bouts-dialog'),
      title: 'Nhập kết quả trận',
      subtitle: '${t.categoryLabel(b.category)} · ${play.boutsDone}/${play.bouts.length} trận',
      maxWidth: 760,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final bout in play.bouts)
          Container(
            key: ValueKey('bracket-bout:${bout.key}'),
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: UIColor.white, border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(8)),
            child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(width: 150, child: Text('Trận ${bout.number} · ${bout.repechage ? 'Đấu vớt' : play.roundName(bout.round)}', style: AppTextStyle.bodyStrong)),
              if (bout.ready)
                AppOutlineButton(
                  key: ValueKey('bracket-scoreboard:${bout.key}'),
                  label: 'Mở bảng điểm',
                  icon: Icons.scoreboard_outlined,
                  compact: true,
                  onPressed: () => openScoreboard(t.id, b.id, bout.key),
                ),
              for (final (side, aka) in [(bout.a, true), (bout.b, false)])
                ChoiceChip(
                  key: ValueKey('bracket-win:${bout.key}:${aka ? 'aka' : 'ao'}'),
                  label: Text('${aka ? 'AKA' : 'AO'} · ${name(side)}'),
                  selected: bout.result?.winner == side,
                  selectedColor: aka ? UIColor.akaSoft : UIColor.aoSoft,
                  onSelected: _busy != null || side < 0
                      ? null
                      : (on) => _set(b, bout, on ? BoutResult(winner: side, loser: aka ? bout.b : bout.a) : null),
                ),
            ]),
          ),
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}
