import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// The athletes file of [t] for SET as it would be exported now: every unit, a master's seeds.
Future<List<List<String>>> setAthleteLinesNow(AppState state, Tournament t) async {
  var seeds = state.canSetSeeds;
  if (seeds) {
    try {
      await state.loadEntrySeeds(t.id!);
    } catch (_) {
      seeds = false;
    }
  }
  return SetEntryExport.of(t, state.registrations, unitName: (u) => state.unitName(t.id, u), seedOf: seeds ? state.seedOf : null).rows;
}

/// "Thay đổi cho SET": what changed in [t]'s entries since the athletes file was last exported.
Future<void> showSetChangesDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, builder: (_) => _SetChangesDialog(tournament: t));

class _SetChangesDialog extends StatefulWidget {
  final Tournament tournament;

  const _SetChangesDialog({required this.tournament});

  @override
  State<_SetChangesDialog> createState() => _SetChangesDialogState();
}

class _SetChangesDialogState extends State<_SetChangesDialog> {
  SetExportSnapshot? _before;
  List<List<String>>? _now;
  SetChanges? _changes;
  String? _error;
  var _loading = true;
  var _saving = false;

  Tournament get t => widget.tournament;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = AppScope.read(context);
    try {
      final before = await state.setExport(t.id!);
      final now = await setAthleteLinesNow(state, t);
      if (!mounted) return;
      setState(() {
        _before = before;
        _now = now;
        _changes = before == null ? null : SetChanges.compare(before.lines, now);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppException.from(e).message;
        _loading = false;
      });
    }
  }

  void _downloadCsv() {
    final c = _changes!;
    downloadBytes(c.csvBytes, '${exportFileName(['set', 'bo sung', t.name])}.csv', 'text/csv;charset=utf-8');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
      key: const ValueKey('set-changes-csv-done'),
      content: Text('Đã tải ${c.csvLines.length} dòng bổ sung cho SET. Nhập vào SET bằng "Import Athlete Entry", '
          'xóa tay các dòng "Rút" và nội dung cũ của các dòng "Đổi nội dung", rồi bấm "Đã cập nhật xong vào SET".'),
    ));
  }

  /// The thư ký giải has brought SET up to date: what is entered now becomes the starting point.
  Future<void> _markDone() async {
    final ok = await confirmDialog(
      context,
      title: 'Đã cập nhật xong vào SET?',
      message: 'Web ghi nhận danh sách đăng ký hiện tại là lần xuất mới nhất. Lần sau, danh sách thay đổi chỉ tính từ bây giờ.',
      confirmLabel: 'Đã cập nhật xong',
    );
    if (!ok || !mounted) return;
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await state.saveSetExport(t.id!, _now!);
      navigator.pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Đã ghi nhận. Thay đổi sau này tính từ bây giờ.')));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = AppException.from(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _changes;
    return AppDialog(
      key: const ValueKey('set-changes-dialog'),
      title: 'Thay đổi cần cập nhật vào SET',
      subtitle: t.name,
      maxWidth: 860,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'SET chỉ thêm khi nhập file, không tự xóa hay sửa. Danh sách này so đăng ký hiện tại với lần xuất file '
          '"Vận động viên" (cả giải) gần nhất: dòng "Thêm" nhập bằng file CSV bổ sung, dòng "Rút" xóa tay trong SET, '
          'dòng "Đổi nội dung" xóa ở nội dung cũ rồi nhập file bổ sung.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 12),
        if (_loading)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (_error != null)
          AppNotice(_error!, error: true)
        else if (_before == null)
          const AppNotice(
            key: ValueKey('set-changes-none-yet'),
            'Chưa có lần xuất file "Vận động viên" cho cả giải nào được ghi nhận. Tải file đó một lần (trong "Xuất danh sách", '
            'không lọc đơn vị) để nhập vào SET; từ đó web nhớ lần xuất và liệt kê thay đổi ở đây.',
          )
        else ...[
          Text(
            key: const ValueKey('set-changes-since'),
            'Lần xuất gần nhất: ${formatDateTime(_before!.exportedAt)} · ${_before!.lines.length} dòng.',
            style: AppTextStyle.label,
          ),
          const SizedBox(height: 8),
          if (c!.isEmpty)
            const AppNotice(key: ValueKey('set-changes-empty'), 'Không có thay đổi nào: SET đang khớp với đăng ký trên web.')
          else ...[
            Text(
              key: const ValueKey('set-changes-summary'),
              '${c.count(SetChangeKind.added)} thêm · ${c.count(SetChangeKind.removed)} rút · '
              '${c.count(SetChangeKind.moved)} đổi nội dung',
              style: AppTextStyle.label,
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 380),
              child: ListView(shrinkWrap: true, children: [
                for (final (i, x) in c.changes.indexed) _row(i, x),
              ]),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Danh sách để sửa trong SET:', style: AppTextStyle.small),
              ExportButtons(
                key: const ValueKey('set-changes-export'),
                table: () => c.toTable(tournament: t.name, since: _before!.exportedAt),
                fileName: exportFileName(['thay doi SET', t.name]),
              ),
            ]),
          ],
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        if (c != null && !c.isEmpty) ...[
          AppOutlineButton(
            key: const ValueKey('set-changes-csv'),
            label: 'Tải CSV bổ sung (${c.csvLines.length} dòng)',
            icon: Icons.download_outlined,
            onPressed: c.csvLines.isEmpty || _saving ? null : _downloadCsv,
          ),
          AppButton(
            key: const ValueKey('set-changes-mark'),
            label: 'Đã cập nhật xong vào SET',
            icon: Icons.done_all_rounded,
            loading: _saving,
            onPressed: _markDone,
          ),
        ],
      ],
    );
  }

  Widget _row(int i, SetChange x) {
    // Be Vietnam Pro has no arrow glyph: the move is drawn with an icon between the two names
    final category = switch (x.kind) {
      SetChangeKind.added => Text(x.categoryNow, style: AppTextStyle.small),
      SetChangeKind.removed => Text(x.categoryBefore, style: AppTextStyle.small),
      SetChangeKind.moved => Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(x.categoryBefore, style: AppTextStyle.small),
          Icon(Icons.arrow_forward_rounded, size: 16, color: UIColor.textMuted),
          Text(x.categoryNow, style: AppTextStyle.small),
        ]),
    };
    return Container(
      key: ValueKey('set-change:$i'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(8)),
      child: Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        AppPill(x.kind.label, red: x.kind == SetChangeKind.removed),
        Text(x.name, style: AppTextStyle.label),
        Text('${x.birthYear} · ${x.unit}${x.team.isEmpty ? '' : ' · ${x.team}'}', style: AppTextStyle.small),
        category,
      ]),
    );
  }
}
