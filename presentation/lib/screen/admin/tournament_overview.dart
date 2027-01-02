import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/entry_seeds_dialog.dart';
import 'package:presentation/screen/admin/set_changes_dialog.dart';
import 'package:presentation/screen/admin/weigh_in_dialog.dart';
import 'package:presentation/screen/tournaments/weigh_station.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Tổng quan giải" above the total registration list (brief "điều chỉnh lần 5"): the numbers the
/// thư ký giải checks, the categories nobody entered yet, the units without officials, and the
/// lists to export (athletes, units, officials with the unit merged over their rows).
class TournamentOverviewPanel extends StatelessWidget {
  final Tournament tournament;

  /// The club chosen in the list's filter: the athlete and official lists cover only it.
  final String? clubId;

  const TournamentOverviewPanel({super.key, required this.tournament, this.clubId});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = tournament;
    final o = TournamentOverview.compute(t, state.registrations);
    final units = o.units.length;
    final signedUnits = {
      for (final d in state.documents)
        if (d.kind == DocumentKind.tournamentList && d.tournamentId == t.id && o.units.contains(d.clubId)) ?d.clubId,
    };
    final signed = signedUnits.length;
    final showFees = t.hasFees && state.canSeeTournamentFees(t.id);
    final paidUnits = o.units.where((u) => state.feeConfirmed(FeeKind.tournament, t.id, u)).toSet();
    final paid = paidUnits.length;
    final checks = tournamentChecks(t, state.registrations,
        unitName: (u) => state.unitName(t.id, u), signedUnits: signedUnits, paidUnits: showFees ? paidUnits : null);
    final thin = thinCategories(t, state.registrations);
    final missing = [for (final u in o.unitsWithoutOfficials) state.unitName(tournament.id, u)]..sort(compareVi);

    return Column(key: const ValueKey('tournament-overview'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Tổng quan giải', style: AppTextStyle.h3),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 10, children: [
        _Figure(label: 'Đơn vị tham gia', value: '$units'),
        _Figure(label: 'Vận động viên', value: '${o.athletes}', note: 'Nam ${o.men} · Nữ ${o.women}'),
        _Figure(label: 'Tổng nội dung thi đấu', value: '${o.entries}', note: o.teams == 0 ? null : 'trong đó ${o.teams} đội'),
        _Figure(label: 'Cán bộ đơn vị', value: '${o.officials}'),
        _Figure(label: 'Đăng ký muộn', value: '${o.late}', warn: o.late > 0),
        _Figure(label: 'Danh sách có chữ ký', value: '$signed/$units', note: 'đơn vị đã gửi', warn: signed < units),
        if (showFees) _Figure(label: 'Lệ phí đã xác nhận', value: '$paid/$units', note: 'đơn vị', warn: paid < units),
      ]),
      if (missing.isNotEmpty) ...[
        const SizedBox(height: 12),
        AppNotice('Chưa đăng ký cán bộ đơn vị (${missing.length}): ${missing.join(', ')}.', error: true),
      ],
      const SizedBox(height: 14),
      TournamentChecksPanel(checks: checks),
      if (state.canManageTournament(t.id) && (t.categories.any((c) => isWeightCategory(t, c)) || thin.isNotEmpty)) ...[
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (t.categories.any((c) => isWeightCategory(t, c))) ...[
            AppOutlineButton(
              key: const ValueKey('tournament-weigh-in'),
              label: 'Cân ký trên web',
              icon: Icons.monitor_weight_outlined,
              compact: true,
              onPressed: () => showWeighInDialog(context, t),
            ),
            AppOutlineButton(
              key: const ValueKey('tournament-weigh-link'),
              label: 'Link cho tổ cân',
              icon: Icons.tablet_mac_rounded,
              compact: true,
              onPressed: () => showWeighLinkDialog(context, t),
            ),
          ],
          if (thin.isNotEmpty)
            AppOutlineButton(
              key: const ValueKey('tournament-thin'),
              label: 'Gộp / hủy nội dung thiếu VĐV (${thin.length})',
              icon: Icons.merge_rounded,
              compact: true,
              onPressed: () => showThinCategoriesDialog(context, t),
            ),
        ]),
      ],
      const SizedBox(height: 14),
      PagedTable(
        // another tournament starts on its first page, without the search
        key: ValueKey('overview-categories:${t.id}'),
        id: 'overview-categories',
        searchHint: 'Tìm nội dung, ví dụ: kumite nữ 30kg',
        unit: 'nội dung',
        minWidth: 560,
        columnWidths: const {1: FixedColumnWidth(90), 2: FixedColumnWidth(70), 3: FixedColumnWidth(70), 4: FixedColumnWidth(70)},
        columns: const ['Nội dung', 'Lượt', 'Đội', 'Nam', 'Nữ'],
        rows: [
          for (final c in o.categories)
            (
              search: t.categoryLabel(c.category),
              cells: () => [
                Text(t.categoryLabel(c.category), style: c.entries == 0 ? AppTextStyle.muted : AppTextStyle.body),
                Text(c.entries == 0 ? 'Chưa có' : '${c.entries}', style: c.entries == 0 ? AppTextStyle.muted : AppTextStyle.bodyStrong),
                Text(c.team ? '${c.teams}' : '–'),
                Text('${c.men}'),
                Text('${c.women}'),
              ],
            ),
        ],
      ),
      const SizedBox(height: 14),
      Text('Xuất danh sách', style: AppTextStyle.h3),
      TournamentExportList(tournament: t, clubId: clubId),
    ]);
  }
}

/// The lists of a tournament to export: athletes, unit names, unit officials (merged over their
/// rows), for those who see fees the fee summary, and the athletes as a CSV file for Sportdata SET.
/// Shared by the overview and the tournament row.
/// Whether [t] has Kumite weight classes; their weigh-in sheets carry the verdicts marked on the
/// web, so those are loaded here.
bool _hasWeights(AppState state, Tournament t) {
  final has = t.categories.any((c) => !t.isTeam(c) && CategoryDiscipline.of(c) == CategoryDiscipline.kumite && categoryWeight(c).$1 != null);
  if (has && t.id != null) state.ensureWeighIns(t.id!);
  return has;
}

class TournamentExportList extends StatelessWidget {
  final Tournament tournament;

  /// Only this club in the athlete and official lists (null: all units).
  final String? clubId;

  /// Only the results sheet (the "Xuất kết quả" button).
  final bool resultsOnly;

  const TournamentExportList({super.key, required this.tournament, this.clubId, this.resultsOnly = false});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = tournament;
    final club = clubId == null ? null : state.unitName(t.id, clubId);
    Widget exportRow(String key, String label, ExportTable Function() table, String file) => Padding(
          key: ValueKey('tournament-export:$key'),
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(width: 230, child: Text(label, style: AppTextStyle.label)),
            ExportButtons(table: table, fileName: exportFileName([file, t.name, ?club])),
          ]),
        );

    final results = exportRow(
      'results',
      club == null ? 'Kết quả thi đấu (Vàng, Bạc, Đồng, Đồng)' : 'Kết quả thi đấu ($club)',
      () => tournamentResultsExport(state, t, clubId: clubId),
      'ket qua thi dau',
    );
    if (resultsOnly) return results;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      exportRow(
        'athletes',
        club == null ? 'Vận động viên (tất cả đơn vị)' : 'Vận động viên ($club)',
        () => tournamentExport(state, t, clubId: clubId),
        'danh sach thi dau',
      ),
      exportRow('units', 'Tên các đơn vị tham gia', () => tournamentUnitsExport(state, t), 'danh sach don vi'),
      // one copy per unit, each from its own page with the unit's and the checking team's signatures
      if (clubId == null)
        exportRow(
          'athletes-units',
          'Nội dung thi đấu – mỗi đơn vị 1 bản (ký xác nhận)',
          () => tournamentExportByUnit(state, t),
          'noi dung thi dau tung don vi',
        ),
      // the four places of every category, in the order certificates are printed
      results,
      exportRow(
        'officials',
        club == null ? 'Cán bộ đơn vị (gộp theo đơn vị)' : 'Cán bộ đơn vị ($club)',
        () => tournamentOfficialsExport(state, t, clubId: clubId),
        'danh sach can bo don vi',
      ),
      // the Kumite weight entries for the scales on the day: one copy per unit (its own when filtered),
      // signed by the club's representative and the checking team
      if (_hasWeights(state, t))
        clubId == null
            ? exportRow(
                'weigh-in-units',
                'Danh sách cân ký – mỗi đơn vị 1 bản (ký xác nhận)',
                () => weighInByUnit(state, t),
                'danh sach can ky tung don vi',
              )
            : exportRow(
                'weigh-in',
                'Danh sách cân ký ($club)',
                () => weighInSheet(t, state.registrations,
                    unitName: (u) => state.unitName(t.id, u),
                    clubId: clubId,
                    unitOrder: tournamentUnitOrder(state, t),
                    verdictOf: (r) => state.weighInOf(r)?.result,
                    weightOf: (r) => state.weighInOf(r)?.weightKg,
                    confirmationOf: (u) => state.weighConfirmationOf(t.id, u)),
                'danh sach can ky',
              ),
      if (t.hasFees && state.canConfirmFeesOf(t.id))
        exportRow('fees', 'Tổng hợp lệ phí các đơn vị', () => tournamentFeeSummaryExport(state, t), 'tong hop le phi'),
      // the whole tournament on one page to file afterwards: units, athletes, categories, fees, medals
      if (clubId == null)
        exportRow('report', 'Báo cáo tổng kết giải', () => tournamentReportExport(state, t), 'bao cao tong ket giai'),
      // CSV files that Sportdata SET imports, for brackets and scoreboards on the day: the categories,
      // the athletes with their entries (units and categories SET does not have yet are created),
      // and the units' officials
      Padding(
        key: const ValueKey('tournament-export:set'),
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: 230, child: Text('File CSV cho phần mềm SET (Sportdata)', style: AppTextStyle.label)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (kind, label) in [('categories', 'Nội dung'), ('athletes', 'Vận động viên'), ('officials', 'Cán bộ')])
              AppOutlineButton(
                key: ValueKey('set-export:$kind'),
                label: label,
                icon: Icons.download_outlined,
                compact: true,
                onPressed: () => _downloadSet(context, state, t, club, kind),
              ),
            // what changed since the athletes file was last exported: SET only adds on import
            if (clubId == null && state.canManageTournament(t.id))
              AppOutlineButton(
                key: const ValueKey('set-changes-open'),
                label: 'Thay đổi từ lần xuất trước',
                icon: Icons.compare_arrows_rounded,
                compact: true,
                onPressed: () => showSetChangesDialog(context, t),
              ),
            // masters seed the strongest entries; the athlete file carries the seeds
            if (state.canSetSeeds)
              AppOutlineButton(
                key: const ValueKey('set-seeds-open'),
                label: 'Gắn số seed',
                icon: Icons.format_list_numbered_rounded,
                compact: true,
                onPressed: () => showEntrySeedsDialog(context, t),
              ),
          ]),
          Text(
            'Trong SET, thẻ "Import": nhập Nội dung bằng "Import Categories (for Athletes)", Vận động viên bằng '
            '"Import Athlete Entry", Cán bộ bằng "Import Coach, Referee, Official Entry". Đăng ký thay đổi sau khi đã nhập: '
            'bấm "Thay đổi từ lần xuất trước".',
            style: AppTextStyle.small,
          ),
        ]),
      ),
    ]);
  }

  /// One of the SET files ([kind]: categories, athletes or officials), with a line saying what it holds.
  Future<void> _downloadSet(BuildContext context, AppState state, Tournament t, String? club, String kind) async {
    final messenger = ScaffoldMessenger.of(context);
    // a master's athletes file carries the seeds; nobody else's does, and it downloads without them
    final seeds = state.canSetSeeds;
    var seedsFailed = false;
    if (seeds && kind == 'athletes') {
      try {
        await state.loadEntrySeeds(t.id!);
      } catch (_) {
        seedsFailed = true;
      }
    }
    final regs = clubId == null ? state.registrations : state.registrations.where((r) => r.clubId == clubId);
    String unit(String id) => state.unitName(t.id, id);
    final List<List<String>> rows;
    final String done;
    final String none;
    switch (kind) {
      case 'categories':
        rows = SetEntryExport.categoryRows(t);
        done = 'Đã tải ${rows.length} nội dung thi đấu cho SET.';
        none = 'Giải chưa có nội dung thi đấu.';
      case 'officials':
        rows = SetEntryExport.officialRows(t, regs, unitName: unit);
        done = 'Đã tải ${rows.length} cán bộ của ${{for (final r in rows) r.first}.length} đơn vị cho SET.';
        none = 'Chưa có cán bộ đơn vị nào đăng ký.';
      default:
        final x = SetEntryExport.of(t, regs, unitName: unit, seedOf: seeds && !seedsFailed ? state.seedOf : null);
        rows = x.rows;
        final seeded = rows.where((r) => r.length > SetEntryExport.seedColumn).length;
        done = 'Đã tải ${rows.length} lượt đăng ký của ${x.athletes} vận động viên, '
            '${{for (final r in rows) r.first}.length} đơn vị${x.teams > 0 ? ' (${x.teams} đội)' : ''}'
            '${seeded > 0 ? ', $seeded lượt có seed' : ''} cho SET.${seedsFailed ? ' Chưa đọc được số seed nên file không có seed.' : ''}';
        none = 'Chưa có vận động viên nào đăng ký.';
    }
    if (rows.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(none)));
      return;
    }
    final name = {'categories': 'noi dung', 'officials': 'can bo'}[kind] ?? 'van dong vien';
    downloadBytes(SetEntryExport.bytesOf(rows), '${exportFileName(['set', name, t.name, ?club])}.csv', 'text/csv;charset=utf-8');
    // the whole athletes file is what SET gets: the changes listed later start from it
    var noted = '';
    if (kind == 'athletes' && clubId == null && state.canManageTournament(t.id)) {
      try {
        await state.saveSetExport(t.id!, rows);
        noted = ' Web đã ghi nhận lần xuất này để liệt kê thay đổi sau.';
      } catch (_) {
        noted = ' Chưa ghi nhận được lần xuất này, nên "Thay đổi từ lần xuất trước" vẫn tính từ lần trước.';
      }
    }
    messenger.showSnackBar(SnackBar(key: ValueKey('set-export-done:$kind'), content: Text('$done$noted')));
  }
}

/// "Xuất danh sách" on a tournament row: the same lists, for all units or one unit picked at the
/// top. With [resultsOnly] just the results sheet ("Xuất kết quả").
Future<void> showTournamentExportsDialog(BuildContext context, Tournament t, {bool resultsOnly = false}) =>
    showDialog(context: context, builder: (_) => _TournamentExportsDialog(tournament: t, resultsOnly: resultsOnly));

class _TournamentExportsDialog extends StatefulWidget {
  final Tournament tournament;
  final bool resultsOnly;

  const _TournamentExportsDialog({required this.tournament, required this.resultsOnly});

  @override
  State<_TournamentExportsDialog> createState() => _TournamentExportsDialogState();
}

class _TournamentExportsDialogState extends State<_TournamentExportsDialog> {
  String? _clubId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = widget.tournament;
    // the units with entries, and for the results sheet also those that won a medal
    final units = {
      ...tournamentUnitOrder(state, t),
      if (widget.resultsOnly) ...state.resultsOf(t.id).map((r) => r.clubId).nonNulls,
    }.toList()
      ..sort((a, b) => compareVi(state.unitName(t.id, a), state.unitName(t.id, b)));
    return AppDialog(
      key: const ValueKey('tournament-exports-dialog'),
      title: widget.resultsOnly ? 'Xuất kết quả' : 'Xuất danh sách',
      subtitle: t.name,
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AppDropdown<String?>(
          key: const ValueKey('tournament-exports-unit'),
          label: 'Đơn vị',
          value: _clubId,
          items: [(null, 'Tất cả đơn vị'), for (final u in units) (u, state.unitName(t.id, u))],
          onChanged: (v) => setState(() => _clubId = v),
        ),
        TournamentExportList(key: ValueKey('tournament-exports-list:$_clubId'), tournament: t, clubId: _clubId, resultsOnly: widget.resultsOnly),
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}

/// "Kiểm tra trước khi chốt": what to fix before the lists go to SET, each kind folded to its
/// title and count, opened with a tap.
class TournamentChecksPanel extends StatefulWidget {
  final List<TournamentCheck> checks;

  const TournamentChecksPanel({super.key, required this.checks});

  @override
  State<TournamentChecksPanel> createState() => _TournamentChecksPanelState();
}

class _TournamentChecksPanelState extends State<TournamentChecksPanel> {
  final _open = <String>{};

  /// Lines shown before "… và n trường hợp khác".
  static const _shown = 30;

  @override
  Widget build(BuildContext context) {
    final warnings = widget.checks.where((c) => c.warn).length;
    return Column(key: const ValueKey('tournament-checks'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Kiểm tra trước khi chốt', style: AppTextStyle.h3),
      const SizedBox(height: 4),
      Text(
        warnings == 0
            ? 'Không có lỗi cần sửa trước khi xuất danh sách cho SET.'
            : 'Sửa các mục dưới đây trước khi xuất danh sách cho SET. Bấm vào từng mục để xem chi tiết.',
        style: AppTextStyle.small,
      ),
      const SizedBox(height: 8),
      for (final c in widget.checks)
        Container(
          key: ValueKey('tournament-check:${c.key}'),
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            color: c.warn ? UIColor.redSoft : UIColor.surfaceSoft,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.warn ? UIColor.redLine : UIColor.lineSoft),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _open.contains(c.key) ? _open.remove(c.key) : _open.add(c.key)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(children: [
                  Icon(c.warn ? Icons.error_outline_rounded : Icons.info_outline_rounded,
                      size: 18, color: c.warn ? UIColor.redText : UIColor.iconMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${c.title} (${c.lines.length})', style: c.warn ? AppTextStyle.bodyStrong : AppTextStyle.body),
                  ),
                  Icon(_open.contains(c.key) ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: UIColor.iconMuted),
                ]),
              ),
            ),
            if (_open.contains(c.key))
              Padding(
                padding: const EdgeInsets.fromLTRB(40, 0, 12, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final l in c.lines.take(_shown)) Text('• $l', style: AppTextStyle.small),
                  if (c.lines.length > _shown) Text('… và ${c.lines.length - _shown} trường hợp khác.', style: AppTextStyle.small),
                ]),
              ),
          ]),
        ),
    ]);
  }
}

class _Figure extends StatelessWidget {
  final String label;
  final String value;
  final String? note;

  /// Something still to chase (late entries, lists or fees missing).
  final bool warn;

  const _Figure({required this.label, required this.value, this.note, this.warn = false});

  @override
  Widget build(BuildContext context) => Container(
        width: 150,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: warn ? UIColor.redSoft : UIColor.white,
          border: Border.all(color: UIColor.lineSoft),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: AppTextStyle.statLabel),
          const SizedBox(height: 4),
          Text(value, style: AppTextStyle.statValue.copyWith(fontSize: 22)),
          if (note != null) Text(note!, style: AppTextStyle.small),
        ]),
      );
}
