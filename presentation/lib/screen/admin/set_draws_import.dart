import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/files.dart';
import 'package:ui_kit/ui_kit.dart';

/// The tool that reads SET's draws and writes so-do-SET.csv (a cmd line, then Java that SET's own
/// JDK runs). Downloaded from the dialog, so it needs no separate copy.
const String kSetDrawsToolAsset = 'assets/set/xuat-so-do-SET.bat';

/// "Nhập sơ đồ từ SET": reads so-do-SET.csv, matches each category to the tournament's
/// registrations, and saves the brackets with SET's first round.
Future<void> showSetDrawsImportDialog(BuildContext context, String tournamentId) =>
    showDialog(context: context, builder: (_) => SetDrawsImportDialog(tournamentId: tournamentId));

class SetDrawsImportDialog extends StatefulWidget {
  final String tournamentId;

  /// Test hook: the file to read instead of the browser's chooser.
  @visibleForTesting
  static Future<PickedFile?> Function()? debugPick;

  const SetDrawsImportDialog({super.key, required this.tournamentId});

  @override
  State<SetDrawsImportDialog> createState() => _SetDrawsImportDialogState();
}

class _SetDrawsImportDialogState extends State<SetDrawsImportDialog> {
  List<SetDrawLine>? _lines;
  String? _fileName;
  String? _error;
  String? _event;
  bool _saving = false;

  Future<void> _downloadTool() async {
    final data = await rootBundle.load(kSetDrawsToolAsset);
    // cmd wants CRLF, whatever the checkout did to the file
    final text = utf8.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)).replaceAll('\r\n', '\n').replaceAll('\n', '\r\n');
    downloadBytes(Uint8List.fromList(utf8.encode(text)), 'xuat-so-do-SET.bat', 'application/octet-stream');
  }

  Future<void> _pick() async {
    final f = await (SetDrawsImportDialog.debugPick ?? () => pickFile(accept: '.csv,text/csv'))();
    if (f == null || !mounted) return;
    try {
      final lines = SetDrawLine.parse(utf8.decode(f.bytes, allowMalformed: true));
      setState(() {
        _lines = lines;
        _fileName = f.name;
        _error = lines.isEmpty ? 'File không có sơ đồ nào. Trong SET đã bốc thăm ("Generate draws") chưa?' : null;
        _event = null;
      });
    } on FormatException catch (e) {
      setState(() {
        _lines = null;
        _fileName = f.name;
        _error = e.message;
      });
    }
  }

  SetDrawImport _import(AppState state, Tournament t, String? event) => SetDrawImport.of(
        t,
        state.registrations,
        [for (final l in _lines ?? const <SetDrawLine>[]) if (event == null || l.event == event) l],
        unitName: (id) => state.unitName(t.id, id),
      );

  Future<void> _save(AppState state, Tournament t, List<SetDrawCategory> todo) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final n = await state.importSetDraws(t, todo);
      messenger.showSnackBar(SnackBar(
        key: const ValueKey('set-draws-done'),
        content: Text('Đã nhập $n sơ đồ từ SET. Bấm "Chiếu tất cả lên màn hình 2" để chiếu lần lượt.'),
      ));
      navigator.pop();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Nhập sơ đồ dừng lại: ${AppException.from(e).message}'), backgroundColor: UIColor.redText));
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tournamentById(widget.tournamentId);
    if (t == null) return AppDialog(title: 'Nhập sơ đồ từ SET', body: Text('Không tìm thấy giải đấu.', style: AppTextStyle.muted));

    final lines = _lines;
    final events = lines == null ? const <String>[] : SetDrawLine.eventsOf(lines);
    // several events in SET: start on the one that matches this tournament best
    var event = _event;
    if (event == null && events.length > 1) {
      var best = -1;
      for (final e in events) {
        final n = _import(state, t, e).categories.length;
        if (n > best) (best, event) = (n, e);
      }
    }
    final x = lines == null || lines.isEmpty ? null : _import(state, t, events.length > 1 ? event : null);
    final todo = x?.categories ?? const <SetDrawCategory>[];
    final replaced = [for (final c in todo) if (state.bracketOf(t.id, c.category) != null) c];
    final withBouts = [for (final c in replaced) if (state.bracketOf(t.id, c.category)!.results.isNotEmpty) c];

    return AppDialog(
      key: const ValueKey('set-draws-dialog'),
      title: 'Nhập sơ đồ từ SET',
      subtitle: '${t.name} · sơ đồ phần mềm SET (Sportdata) đã bốc',
      maxWidth: 780,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _steps(),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppOutlineButton(
            key: const ValueKey('set-draws-tool'),
            label: 'Tải công cụ xuất sơ đồ (.bat)',
            icon: Icons.download_rounded,
            onPressed: _downloadTool,
          ),
          AppButton(
            key: const ValueKey('set-draws-pick'),
            label: lines == null ? 'Chọn file so-do-SET.csv' : 'Chọn file khác',
            icon: Icons.upload_file_rounded,
            onPressed: _saving ? null : _pick,
          ),
          if (_fileName != null) Text(_fileName!, style: AppTextStyle.small),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 12),
          AppNotice(_error!, error: true, key: const ValueKey('set-draws-error')),
        ],
        if (x != null) ...[
          const SizedBox(height: 14),
          if (events.length > 1) ...[
            AppDropdown<String>(
              key: const ValueKey('set-draws-event'),
              label: 'Giải trong SET',
              value: event,
              items: [for (final e in events) (e, e)],
              onChanged: (v) => setState(() => _event = v),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            key: const ValueKey('set-draws-summary'),
            '${todo.length} sơ đồ khớp với danh sách đăng ký'
            '${replaced.isEmpty ? '' : ', ${replaced.length} sẽ thay sơ đồ đang có trên web'}.'
            '${x.problems.isEmpty ? '' : ' ${x.problems.length} nội dung không nhập được (bên dưới).'}',
            style: AppTextStyle.bodyStrong,
          ),
          if (withBouts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                key: const ValueKey('set-draws-bouts'),
                '${withBouts.length} sơ đồ đang có kết quả trận đấu: nhập lại sẽ xóa các kết quả đó'
                '${state.isMaster ? '' : ' (chỉ ban tổ chức làm được)'}.',
                style: AppTextStyle.small.copyWith(color: UIColor.redText),
              ),
            ),
          const SizedBox(height: 8),
          for (final c in todo) _row(state, t, c),
          if (x.problems.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Không nhập được', style: AppTextStyle.bodyStrong),
            const SizedBox(height: 6),
            for (final (i, p) in x.problems.indexed)
              Container(
                key: ValueKey('set-draws-problem:$i'),
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: UIColor.redSoft, borderRadius: BorderRadius.circular(9)),
                child: Text('${p.category}\n${p.reason}', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
              ),
          ],
          const SizedBox(height: 6),
          Text(
            'Vị trí từng VĐV giữ đúng như SET đã bốc. Bốc lại trong SET thì xuất và nhập lại file mới.',
            style: AppTextStyle.small,
          ),
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        if (x != null)
          AppButton(
            key: const ValueKey('set-draws-save'),
            label: 'Nhập ${todo.length} sơ đồ',
            icon: Icons.download_done_rounded,
            loading: _saving,
            onPressed: todo.isEmpty || _saving ? null : () => _save(state, t, todo),
          ),
      ],
    );
  }

  Widget _steps() {
    Widget step(String n, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 22, child: Text(n, style: AppTextStyle.bodyStrong)),
            Expanded(child: Text(text, style: AppTextStyle.small)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: UIColor.surfaceSoft, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        step('1.', 'Trong SET bốc thăm một lượt tất cả nội dung ("Generate draws").'),
        step('2.', 'Tải công cụ bên dưới (một lần) và chép vào thư mục của SET, cạnh Start-SET.exe.'),
        step('3.', 'SET chạy một máy: đóng SET trước. SET dùng máy chủ MySQL (nhiều thảm): không cần đóng.'),
        step('4.', 'Bấm đúp "xuat-so-do-SET.bat". Nó tạo file so-do-SET.csv trong thư mục SET (chỉ đọc, không sửa gì trong SET).'),
        step('5.', 'Chọn file đó ở đây, xem lại, rồi bấm "Nhập".'),
      ]),
    );
  }

  Widget _row(AppState state, Tournament t, SetDrawCategory c) {
    final old = state.bracketOf(t.id, c.category);
    return Container(
      key: ValueKey('set-draws-row:${c.category}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      child: Row(children: [
        const Icon(Icons.account_tree_outlined, size: 22, color: UIColor.textMuted),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.categoryLabel(c.category), style: AppTextStyle.bodyStrong),
            Text('${c.entrants} ${t.isTeam(c.category) ? 'đội' : 'VĐV'} · bảng ${c.registrationIds.length} vị trí', style: AppTextStyle.small),
            if (c.otherClub.isNotEmpty)
              Text('Đơn vị trong SET khác web: ${c.otherClub.join('; ')}', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
          ]),
        ),
        const SizedBox(width: 8),
        AppPill(old == null ? 'Mới' : 'Thay', red: old != null),
      ]),
    );
  }
}
