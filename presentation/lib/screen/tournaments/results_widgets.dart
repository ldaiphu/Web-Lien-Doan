import 'dart:async';
import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart' show exportFileName, medalTallyExport, siteOrigin;
import 'package:presentation/utils/format.dart';
import 'package:presentation/utils/web_frame.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Vàng", "Bạc", "Đồng" for places 1–4 (two bronzes).
String placeLabel(int place) => switch (place) { 1 => 'Vàng', 2 => 'Bạc', _ => 'Đồng' };

Color placeColor(int place) => medalColor(place == 1 ? Medal.gold : (place == 2 ? Medal.silver : Medal.bronze));

// ------------------------------------------------------------------ live statistics

/// Real-time numbers of one tournament for federation staff (refreshed with the app's poll).
class TournamentLiveStats extends StatefulWidget {
  final Tournament tournament;

  const TournamentLiveStats({super.key, required this.tournament});

  @override
  State<TournamentLiveStats> createState() => _TournamentLiveStatsState();
}

class _TournamentLiveStatsState extends State<TournamentLiveStats> {
  TournamentStats? _stats;
  DateTime? _at;
  int _tick = -1;
  String? _loadedFor;

  Future<void> _load() async {
    final id = widget.tournament.id!;
    try {
      final s = await AppScope.read(context).tournamentStats(id);
      if (mounted && widget.tournament.id == id) {
        setState(() {
          _stats = s;
          _at = DateTime.now();
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (_tick != state.pollTick || _loadedFor != widget.tournament.id) {
      if (_loadedFor != widget.tournament.id) _stats = null;
      _tick = state.pollTick;
      _loadedFor = widget.tournament.id;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
    final s = _stats;
    String n(int? v) => v?.toString() ?? '…';
    final cols = isPhone(context) ? 2 : 4;
    final categories = s == null ? const <MapEntry<String, int>>[] : (s.byCategory.entries.toList()..sort((a, b) => compareVi(a.key, b.key)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSectionHeader(
        title: 'Số liệu trực tiếp · ${widget.tournament.name}',
        note: _at == null ? 'Đang tải…' : 'Tự cập nhật mỗi phút · lần cuối ${formatDateTime(_at)}',
        trailing: AppOutlineButton(label: 'Làm mới', icon: Icons.refresh_rounded, compact: true, onPressed: _load),
      ),
      const SizedBox(height: 14),
      ResponsiveGrid(columns: cols, children: [
        AppStatCard(label: 'Đơn vị tham gia', value: n(s?.clubs), icon: Icons.apartment_outlined),
        AppStatCard(label: 'VĐV Nam / Nữ', value: s == null ? '…' : '${s.male} / ${s.female}', icon: Icons.people_outline_rounded),
        AppStatCard(label: 'Huấn luyện viên', value: n(s?.coaches), icon: Icons.badge_outlined),
        AppStatCard(label: 'Lượt đăng ký nội dung', value: n(s?.entries), icon: Icons.format_list_numbered_rounded, red: true),
      ]),
      if (categories.isNotEmpty) ...[
        const SizedBox(height: 14),
        AppPanel(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in categories) AppPill('${widget.tournament.categoryLabel(e.key)}: ${e.value}'),
          ]),
        ),
      ],
    ]);
  }
}

// ------------------------------------------------------------------ public results

/// Shown to masters once [t]'s results are kept from everyone else.
Widget resultsArchivedNote(AppState state, Tournament t) {
  if (!state.isMaster || !t.resultsArchivedAt(state.clock())) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: AppNotice(
      key: const ValueKey('results-archived'),
      'Đã ẩn với mọi người từ ${formatDate(t.resultsArchivedFrom)} (7 ngày sau khi giải kết thúc). Chỉ admin Liên đoàn '
      'còn xem; thành tích vẫn có trong hồ sơ thành viên, giấy chứng nhận và trang tra cứu.',
    ),
  );
}

Future<void> showResultsDialog(BuildContext context, Tournament t) => showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        title: 'Kết quả thi đấu',
        subtitle: t.name,
        maxWidth: 880,
        body: _ResultsView(tournament: t),
        actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(ctx).pop())],
      ),
    );

/// The results dialog: the medal standings first, or the medals of each category.
class _ResultsView extends StatefulWidget {
  final Tournament tournament;

  const _ResultsView({required this.tournament});

  @override
  State<_ResultsView> createState() => _ResultsViewState();
}

class _ResultsViewState extends State<_ResultsView> {
  var _tally = true;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = widget.tournament;
    // kept for the award ceremony: visitors and clubs read neither the standings nor the results
    // of each category (the server keeps them back too)
    if (!state.canSeeMedalTally(t)) {
      return Text(kTallyKeptNote, key: const ValueKey('results-tally-kept'), style: AppTextStyle.muted);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      resultsArchivedNote(state, t),
      Align(
        alignment: Alignment.centerLeft,
        child: SegmentedButton<bool>(
          segments: [
            ButtonSegment(
              value: true,
              icon: const Icon(Icons.leaderboard_outlined, size: 16),
              label: Text('Tổng sắp huy chương', key: const ValueKey('results-view:tally'), style: AppTextStyle.label),
            ),
            ButtonSegment(
              value: false,
              icon: const Icon(Icons.military_tech_outlined, size: 16),
              label: Text('Theo nội dung', key: const ValueKey('results-view:categories'), style: AppTextStyle.label),
            ),
          ],
          selected: {_tally},
          onSelectionChanged: (v) => setState(() => _tally = v.first),
        ),
      ),
      const SizedBox(height: 16),
      if (!_tally)
        ResultsBoard(tournament: t)
      else ...[
        if (t.medalTallyHidden) ...[const MedalTallyHiddenBadge(), const SizedBox(height: 12)],
        MedalTallyTable(tally: state.medalTallyOf(t)),
        const SizedBox(height: 14),
        ExportButtons(table: () => medalTallyExport(state, t), fileName: exportFileName(['tong sap huy chuong', t.name])),
      ],
    ]);
  }
}

// ------------------------------------------------------------------ medal standings

/// Podium screen "category" that shows the medal standings instead of one category.
const kPodiumTally = '__tong_sap__';

/// What visitors and clubs read while a tournament's standings are kept for the award ceremony.
const kTallyKeptNote = 'Kết quả và bảng tổng sắp huy chương của giải đang được giữ kín, sẽ công bố tại lễ trao giải.';

/// Tells the tournament's staff that visitors and clubs don't see the standings now.
class MedalTallyHiddenBadge extends StatelessWidget {
  const MedalTallyHiddenBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('medal-tally-hidden-badge'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: UIColor.redSoft, borderRadius: BorderRadius.circular(9)),
        child: Row(children: [
          const Icon(Icons.visibility_off_outlined, size: 18, color: UIColor.redText),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Đang giữ kín với khách và các CLB: chỉ ban tổ chức giải thấy kết quả và bảng này. '
              'Bấm "Công bố kết quả" khi trao giải.',
              style: AppTextStyle.muted.copyWith(color: UIColor.redText),
            ),
          ),
        ]),
      );
}

/// "Tổng sắp huy chương" on the tournaments page: the standings of one tournament with results
/// (the one picked on the page when it has some, else the latest), a picker for the others,
/// downloads, and for those who run the tournament, the podium screen and "Ẩn tổng sắp" /
/// "Công bố tổng sắp", which keeps the standings from visitors and clubs until the ceremony.
class MedalTallySection extends StatefulWidget {
  /// The tournament picked on the page.
  final String? preferredId;

  const MedalTallySection({super.key, this.preferredId});

  @override
  State<MedalTallySection> createState() => _MedalTallySectionState();
}

class _MedalTallySectionState extends State<MedalTallySection> {
  String? _id;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // a tournament keeping its results back is listed too, with "công bố tại lễ trao giải"
    final withResults = [
      for (final t in state.tournaments)
        if (state.resultsOf(t.id).isNotEmpty || (!state.canSeeMedalTally(t) && !state.resultsArchived(t))) t,
    ]
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
    if (withResults.isEmpty) return const SizedBox.shrink();
    final t = withResults.where((t) => t.id == _id).firstOrNull ??
        withResults.where((t) => t.id == widget.preferredId).firstOrNull ??
        withResults.first;
    final tally = state.medalTallyOf(t);
    final seen = state.canSeeMedalTally(t);
    final manage = state.canManageTournament(t.id);
    return Padding(
      key: const ValueKey('medal-tally'),
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Tổng sắp huy chương',
          note: !seen
              ? '${withResults.length > 1 ? '' : '${t.name} · '}công bố tại lễ trao giải'
              : '${withResults.length > 1 ? '' : '${t.name} · '}${tally.categories} nội dung đã có kết quả · '
                  '${tally.rows.length} đơn vị đoạt huy chương',
          trailing: withResults.length < 2
              ? null
              : SizedBox(
                  width: 360,
                  child: AppDropdown<String>(
                    key: const ValueKey('medal-tally-pick'),
                    value: t.id,
                    items: [for (final x in withResults) (x.id!, x.name)],
                    onChanged: (id) => setState(() => _id = id),
                  ),
                ),
        ),
        const SizedBox(height: 14),
        AppPanel(
          padding: EdgeInsets.all(isPhone(context) ? 14 : 22),
          child: !seen
              ? const AppEmptyState(
                  key: ValueKey('medal-tally-kept'),
                  icon: Icons.emoji_events_outlined,
                  title: 'Tổng sắp huy chương sẽ công bố tại lễ trao giải',
                  message: 'Ban tổ chức đang giữ kín kết quả và bảng tổng sắp của giải tới lễ trao giải.',
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  resultsArchivedNote(state, t),
                  if (t.medalTallyHidden) ...[const MedalTallyHiddenBadge(), const SizedBox(height: 14)],
                  MedalTallyTable(tally: tally),
                  const SizedBox(height: 16),
                  Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    ExportButtons(table: () => medalTallyExport(state, t), fileName: exportFileName(['tong sap huy chuong', t.name])),
                    if (manage)
                      AppOutlineButton(
                        key: const ValueKey('medal-tally-project'),
                        label: 'Chiếu lên màn hình 2',
                        icon: Icons.connected_tv_outlined,
                        compact: true,
                        onPressed: () => projectPodium(t.id!, kPodiumTally, open: true),
                      ),
                    if (manage)
                      AppOutlineButton(
                        key: const ValueKey('medal-tally-toggle'),
                        label: t.medalTallyHidden ? 'Công bố kết quả' : 'Giữ kín kết quả với khách',
                        icon: t.medalTallyHidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        compact: true,
                        onPressed: () => runWithFeedback(
                          context,
                          () => state.setMedalTallyHidden(t, !t.medalTallyHidden),
                          success: t.medalTallyHidden
                              ? 'Đã công bố: mọi người xem được kết quả và bảng tổng sắp (máy đang mở trang cần tải lại).'
                              : 'Đã giữ kín kết quả và bảng tổng sắp với khách và các CLB.',
                        ),
                      ),
                  ]),
                ]),
        ),
      ]),
    );
  }
}

/// Medal standings as a table: rank, unit, gold, silver, bronze and total, with a total line.
/// [scale] enlarges it for the podium screen and [onDark] lightens it for its background;
/// [maxRows] cuts the list there, naming how many units are left out.
class MedalTallyTable extends StatelessWidget {
  final MedalTally tally;
  final double scale;
  final bool onDark;
  final int? maxRows;

  const MedalTallyTable({super.key, required this.tally, this.scale = 1, this.onDark = false, this.maxRows});

  @override
  Widget build(BuildContext context) {
    if (tally.isEmpty) {
      return const AppEmptyState(icon: Icons.leaderboard_outlined, title: 'Chưa có huy chương', message: 'Bảng tổng sắp hiện khi có kết quả.');
    }
    final narrow = scale == 1 && isPhone(context);
    final s = scale;
    final numW = (narrow ? 40.0 : 70.0) * s;
    final rankW = (narrow ? 44.0 : 54.0) * s;
    final ink = onDark ? UIColor.onDark : UIColor.ink;
    final muted = onDark ? UIColor.onDarkMuted : UIColor.textMuted;
    final line = onDark ? UIColor.onDarkLine : UIColor.lineSoft;
    final text = AppTextStyle.body.copyWith(fontSize: 13.5 * s, color: ink, height: 1.3);
    final strong = AppTextStyle.bodyStrong.copyWith(fontSize: 14 * s, color: ink, height: 1.3);
    final shown = maxRows == null ? tally.rows : tally.rows.take(maxRows!).toList();

    Widget number(int n, {bool bold = false}) => SizedBox(
          width: numW,
          child: Text('$n', textAlign: TextAlign.center, style: (bold ? strong : text).copyWith(color: n == 0 ? muted : null)),
        );
    Widget medal(int place, String label) => SizedBox(
          width: numW,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.circle, size: 13 * s, color: placeColor(place)),
            if (!narrow) Text(label, style: AppTextStyle.label.copyWith(fontSize: 12 * s, color: muted)),
          ]),
        );
    Widget rank(int r) => SizedBox(
          width: rankW,
          child: Align(
            alignment: Alignment.centerLeft,
            child: r <= 3
                ? Container(
                    width: 26 * s,
                    height: 26 * s,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: placeColor(r), shape: BoxShape.circle),
                    child: Text('$r', style: strong.copyWith(color: UIColor.white, fontSize: 13 * s)),
                  )
                : Padding(padding: EdgeInsets.only(left: 8 * s), child: Text('$r', style: strong)),
          ),
        );
    Widget row(List<Widget> cells, {Key? key, bool top = true}) => Container(
          key: key,
          padding: EdgeInsets.symmetric(vertical: 9 * s),
          decoration: BoxDecoration(border: top ? Border(top: BorderSide(color: line)) : null),
          child: Row(children: cells),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      row(top: false, [
        SizedBox(width: rankW, child: Text('Hạng', style: AppTextStyle.label.copyWith(fontSize: 12 * s, color: muted))),
        Expanded(child: Text('Đơn vị', style: AppTextStyle.label.copyWith(fontSize: 12 * s, color: muted))),
        medal(1, 'Vàng'),
        medal(2, 'Bạc'),
        medal(3, 'Đồng'),
        SizedBox(width: numW, child: Text('Tổng', textAlign: TextAlign.center, style: AppTextStyle.label.copyWith(fontSize: 12 * s, color: muted))),
      ]),
      for (final r in shown)
        row(key: ValueKey('medal-tally-row:${r.key}'), [
          rank(r.rank),
          Expanded(child: Text(r.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: strong)),
          number(r.gold),
          number(r.silver),
          number(r.bronze),
          number(r.total, bold: true),
        ]),
      if (shown.length < tally.rows.length)
        row([
          SizedBox(width: rankW),
          Expanded(child: Text('… và ${tally.rows.length - shown.length} đơn vị khác', style: text.copyWith(color: muted))),
        ]),
      Container(
        padding: EdgeInsets.symmetric(vertical: 10 * s),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: onDark ? UIColor.onDarkMuted : UIColor.line, width: 1.5))),
        child: Row(children: [
          SizedBox(width: rankW),
          Expanded(child: Text('Tổng cộng', style: strong)),
          number(tally.gold, bold: true),
          number(tally.silver, bold: true),
          number(tally.bronze, bold: true),
          number(tally.total, bold: true),
        ]),
      ),
    ]);
  }
}

/// Medal table of a tournament: per category, gold, silver and two bronzes.
class ResultsBoard extends StatelessWidget {
  final Tournament tournament;

  const ResultsBoard({super.key, required this.tournament});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final results = state.resultsOf(tournament.id);
    if (results.isEmpty) {
      return const AppEmptyState(icon: Icons.military_tech_outlined, title: 'Chưa có kết quả', message: 'Kết quả sẽ được công bố sau khi thi đấu.');
    }
    final categories = [for (final c in tournament.categories) if (results.any((r) => r.category == c)) c];
    for (final r in results) {
      if (!categories.contains(r.category)) categories.add(r.category);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final c in categories) ...[
        Text(tournament.categoryLabel(c), style: AppTextStyle.h3),
        const SizedBox(height: 8),
        for (final r in results.where((r) => r.category == c)) _ResultRow(r),
        const SizedBox(height: 16),
      ],
    ]);
  }
}

class _ResultRow extends StatelessWidget {
  final TournamentResult r;

  const _ResultRow(this.r);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        Icon(Icons.military_tech_rounded, size: 28, color: placeColor(r.place)),
        const SizedBox(width: 8),
        SizedBox(width: 44, child: Text(placeLabel(r.place), style: AppTextStyle.bodyStrong)),
        StorageImage(path: r.portraitPath, width: 36, height: 48, radius: 4),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.fullName, style: AppTextStyle.bodyStrong),
            Text(r.clubName ?? state.clubName(r.clubId), style: AppTextStyle.small),
          ]),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ podium (second screen)

/// Address of the podium screen for [tournamentId], opened in a second window.
String podiumUrl(String tournamentId, [String? category]) =>
    '${siteOrigin()}/trao-huy/$tournamentId${category == null ? '' : '?nd=${Uri.encodeQueryComponent(category)}'}';

/// Shows [category] of [tournamentId] on the podium screen (opening it when needed).
void projectPodium(String tournamentId, String category, {bool open = false}) {
  if (open) openWindow(podiumUrl(tournamentId, category), 'karate-podium');
  broadcastPodium(jsonEncode({'t': tournamentId, 'c': category}));
}

/// Full-screen podium: four places with portrait, name and club, for a projector
/// or a second monitor. The results page switches the category remotely.
class PodiumScreen extends StatefulWidget {
  final String tournamentId;
  final String? category;

  const PodiumScreen({super.key, required this.tournamentId, this.category});

  @override
  State<PodiumScreen> createState() => _PodiumScreenState();
}

class _PodiumScreenState extends State<PodiumScreen> {
  late String? _category = widget.category;
  late final void Function() _stop;
  Timer? _reload;

  @override
  void initState() {
    super.initState();
    _stop = listenPodium((m) {
      try {
        final j = jsonDecode(m) as Map<String, dynamic>;
        if (j['t'] == widget.tournamentId) {
          setState(() => _category = j['c'] as String?);
          AppScope.read(context).refresh();
        }
      } catch (_) {}
    });
    // Results may be corrected during the ceremony.
    _reload = Timer.periodic(const Duration(seconds: 30), (_) => AppScope.read(context).refresh());
  }

  @override
  void dispose() {
    _stop();
    _reload?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tournamentById(widget.tournamentId);
    final results = state.resultsOf(widget.tournamentId);
    final categories = [for (final c in t?.categories ?? const <String>[]) if (results.any((r) => r.category == c)) c];
    final category = _category ?? categories.firstOrNull;
    final tally = category == kPodiumTally;
    TournamentResult? at(int place) => results.where((r) => r.category == category && r.place == place).firstOrNull;
    return Scaffold(
      backgroundColor: UIColor.sidebar,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final unit = (c.maxWidth / 1280).clamp(0.45, 1.6);
          Widget step(int place, double height) {
            final r = at(place);
            return Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 10 * unit),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Container(
                    padding: EdgeInsets.all(4 * unit),
                    decoration: BoxDecoration(color: placeColor(place), borderRadius: BorderRadius.circular(12 * unit)),
                    child: StorageImage(
                      path: r?.portraitPath,
                      width: 150 * unit,
                      height: 200 * unit,
                      radius: 9 * unit,
                      placeholder: r == null ? '—' : r.fullName,
                    ),
                  ),
                  SizedBox(height: 10 * unit),
                  Text(
                    r?.fullName ?? '—',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: AppTextStyle.h2.copyWith(color: UIColor.white, fontSize: 26 * unit),
                  ),
                  Text(
                    r == null ? '' : (r.clubName ?? state.clubName(r.clubId)),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: AppTextStyle.body.copyWith(color: UIColor.sidebarText, fontSize: 18 * unit),
                  ),
                  SizedBox(height: 12 * unit),
                  Container(
                    height: height * unit,
                    width: double.infinity,
                    alignment: Alignment.topCenter,
                    padding: EdgeInsets.only(top: 14 * unit),
                    decoration: BoxDecoration(
                      color: placeColor(place),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(10 * unit)),
                    ),
                    child: Column(children: [
                      Text(place == 4 ? '3' : '$place', style: AppTextStyle.banner.copyWith(fontSize: 46 * unit, color: UIColor.white)),
                      Text('HUY CHƯƠNG ${placeLabel(place).toUpperCase()}',
                          style: AppTextStyle.eyebrow.copyWith(color: UIColor.white, fontSize: 14 * unit)),
                    ]),
                  ),
                ]),
              ),
            );
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(30 * unit, 24 * unit, 30 * unit, 0),
            child: Column(children: [
              Row(children: [
                FederationLogo(size: 70 * unit),
                SizedBox(width: 16 * unit),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG', style: AppTextStyle.brand.copyWith(fontSize: 18 * unit)),
                    Text(t?.name ?? 'Đang tải…', style: AppTextStyle.h1.copyWith(color: UIColor.white, fontSize: 30 * unit)),
                  ]),
                ),
                // the tournament's own logo, top right
                if (t?.logoPath != null) ...[
                  SizedBox(width: 16 * unit),
                  Image.network(
                    state.publicImageUrl(t!.logoPath!),
                    height: 110 * unit,
                    width: 220 * unit,
                    fit: BoxFit.contain,
                    alignment: Alignment.topRight,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ],
              ]),
              SizedBox(height: 18 * unit),
              Text(
                tally
                    ? 'TỔNG SẮP HUY CHƯƠNG'
                    : (category == null ? 'Chưa có kết quả' : (t?.categoryLabel(category) ?? category).toUpperCase()),
                textAlign: TextAlign.center,
                style: AppTextStyle.banner.copyWith(color: UIColor.brandRing, fontSize: 34 * unit),
              ),
              Expanded(
                child: tally && t != null
                    ? _PodiumTally(tally: state.medalTallyOf(t), unit: unit)
                    : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        step(2, 170),
                        step(1, 220),
                        step(3, 120),
                        step(4, 120),
                      ]),
              ),
            ]),
          );
        }),
      ),
    );
  }
}

/// The medal standings on the podium screen, as many units as fit the screen.
class _PodiumTally extends StatelessWidget {
  final MedalTally tally;
  final double unit;

  const _PodiumTally({required this.tally, required this.unit});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final scale = 1.8 * unit;
        // header, total line and a margin, then one line per unit
        final fit = ((c.maxHeight - 130 * scale) / (42 * scale)).floor();
        return Padding(
          padding: EdgeInsets.only(top: 16 * unit),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 1150 * unit),
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: MedalTallyTable(tally: tally, scale: scale, onDark: true, maxRows: fit.clamp(1, 99)),
              ),
            ),
          ),
        );
      });
}
