import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/export_buttons.dart';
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
    final signed = {
      for (final d in state.documents)
        if (d.kind == DocumentKind.tournamentList && d.tournamentId == t.id && o.units.contains(d.clubId)) d.clubId,
    }.length;
    final showFees = t.hasFees && state.canSeeTournamentFees(t.id);
    final paid = o.units.where((u) => state.feeConfirmed(FeeKind.tournament, t.id, u)).length;
    final missing = [for (final u in o.unitsWithoutOfficials) state.unitName(tournament.id, u)]..sort(compareVi);

    return Column(key: const ValueKey('tournament-overview'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Tổng quan giải', style: AppTextStyle.h3),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 10, children: [
        _Figure(label: 'Đơn vị tham gia', value: '$units'),
        _Figure(label: 'Vận động viên', value: '${o.athletes}', note: 'Nam ${o.men} · Nữ ${o.women}'),
        _Figure(label: 'Lượt thi đấu', value: '${o.entries}', note: o.teams == 0 ? null : '${o.teams} đội'),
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
      AppTable(
        minWidth: 560,
        columnWidths: const {1: FixedColumnWidth(90), 2: FixedColumnWidth(70), 3: FixedColumnWidth(70), 4: FixedColumnWidth(70)},
        columns: const ['Nội dung', 'Lượt', 'Đội', 'Nam', 'Nữ'],
        rows: [
          for (final c in o.categories)
            [
              Text(t.categoryLabel(c.category), style: c.entries == 0 ? AppTextStyle.muted : AppTextStyle.body),
              Text(c.entries == 0 ? 'Chưa có' : '${c.entries}', style: c.entries == 0 ? AppTextStyle.muted : AppTextStyle.bodyStrong),
              Text(c.team ? '${c.teams}' : '–'),
              Text('${c.men}'),
              Text('${c.women}'),
            ],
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
class TournamentExportList extends StatelessWidget {
  final Tournament tournament;

  /// Only this club in the athlete and official lists (null: all units).
  final String? clubId;

  const TournamentExportList({super.key, required this.tournament, this.clubId});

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

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      exportRow(
        'athletes',
        club == null ? 'Vận động viên (tất cả đơn vị)' : 'Vận động viên ($club)',
        () => tournamentExport(state, t, clubId: clubId),
        'danh sach thi dau',
      ),
      exportRow('units', 'Tên các đơn vị tham gia', () => tournamentUnitsExport(state, t), 'danh sach don vi'),
      // the four places of every category, in the order certificates are printed
      exportRow('results', 'Kết quả thi đấu (Vàng, Bạc, Đồng, Đồng)', () => tournamentResultsExport(state, t), 'ket qua thi dau'),
      exportRow(
        'officials',
        club == null ? 'Cán bộ đơn vị (gộp theo đơn vị)' : 'Cán bộ đơn vị ($club)',
        () => tournamentOfficialsExport(state, t, clubId: clubId),
        'danh sach can bo don vi',
      ),
      if (t.hasFees && state.canConfirmFeesOf(t.id))
        exportRow('fees', 'Tổng hợp lệ phí các đơn vị', () => tournamentFeeSummaryExport(state, t), 'tong hop le phi'),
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
          ]),
          Text(
            'Trong SET, thẻ "Import": nhập Nội dung bằng "Import Categories (for Athletes)", Vận động viên bằng '
            '"Import Athlete Entry", Cán bộ bằng "Import Coach, Referee, Official Entry".',
            style: AppTextStyle.small,
          ),
        ]),
      ),
    ]);
  }

  /// One of the SET files ([kind]: categories, athletes or officials), with a line saying what it holds.
  void _downloadSet(BuildContext context, AppState state, Tournament t, String? club, String kind) {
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
        final x = SetEntryExport.of(t, regs, unitName: unit);
        rows = x.rows;
        done = 'Đã tải ${rows.length} lượt đăng ký của ${x.athletes} vận động viên, '
            '${{for (final r in rows) r.first}.length} đơn vị${x.teams > 0 ? ' (${x.teams} đội)' : ''} cho SET.';
        none = 'Chưa có vận động viên nào đăng ký.';
    }
    final messenger = ScaffoldMessenger.of(context);
    if (rows.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(none)));
      return;
    }
    final name = {'categories': 'noi dung', 'officials': 'can bo'}[kind] ?? 'van dong vien';
    downloadBytes(SetEntryExport.bytesOf(rows), '${exportFileName(['set', name, t.name, ?club])}.csv', 'text/csv;charset=utf-8');
    messenger.showSnackBar(SnackBar(key: ValueKey('set-export-done:$kind'), content: Text(done)));
  }
}

/// "Xuất danh sách" on a tournament row: the same lists, for all units.
Future<void> showTournamentExportsDialog(BuildContext context, Tournament t) => showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        key: const ValueKey('tournament-exports-dialog'),
        title: 'Xuất danh sách',
        subtitle: t.name,
        maxWidth: 640,
        body: TournamentExportList(tournament: t),
        actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(ctx).pop())],
      ),
    );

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
