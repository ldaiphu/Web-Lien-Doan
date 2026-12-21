import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/screen/tournaments/results_widgets.dart' show placeColor, placeLabel;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/files.dart';
import 'package:ui_kit/ui_kit.dart';

/// The tool that reads SET's medals and writes ket-qua-SET.csv (a cmd line, then Java that SET's
/// own JDK runs). Downloaded from the dialog, so it needs no separate copy.
const String kSetResultsToolAsset = 'assets/set/xuat-ket-qua-SET.bat';

/// "Nhập kết quả từ SET": reads ket-qua-SET.csv, shows each medal matched to the tournament's
/// registrations, and saves them as the tournament's results.
Future<void> showSetResultsImportDialog(BuildContext context, String tournamentId) =>
    showDialog(context: context, builder: (_) => SetResultsImportDialog(tournamentId: tournamentId));

class SetResultsImportDialog extends StatefulWidget {
  final String tournamentId;

  /// Test hook: the file to read instead of the browser's chooser.
  @visibleForTesting
  static Future<PickedFile?> Function()? debugPick;

  const SetResultsImportDialog({super.key, required this.tournamentId});

  @override
  State<SetResultsImportDialog> createState() => _SetResultsImportDialogState();
}

/// What saving a matched medal would do on the site.
enum _Change { add, replace, same }

class _SetResultsImportDialogState extends State<SetResultsImportDialog> {
  List<SetResultLine>? _lines;
  String? _fileName;
  String? _error;
  String? _event;
  bool _replace = true;
  bool _saving = false;

  Future<void> _downloadTool() async {
    final data = await rootBundle.load(kSetResultsToolAsset);
    // cmd wants CRLF, whatever the checkout did to the file
    final text = utf8.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)).replaceAll('\r\n', '\n').replaceAll('\n', '\r\n');
    downloadBytes(Uint8List.fromList(utf8.encode(text)), 'xuat-ket-qua-SET.bat', 'application/octet-stream');
  }

  Future<void> _pick() async {
    final f = await (SetResultsImportDialog.debugPick ?? () => pickFile(accept: '.csv,text/csv'))();
    if (f == null || !mounted) return;
    try {
      final lines = SetResultLine.parse(utf8.decode(f.bytes, allowMalformed: true));
      setState(() {
        _lines = lines;
        _fileName = f.name;
        _error = lines.isEmpty ? 'File không có huy chương nào. Trong SET đã có kết quả của nội dung nào chưa?' : null;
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

  SetResultImport _import(AppState state, Tournament t, String? event) => SetResultImport.of(
        t,
        state.registrations,
        [for (final l in _lines ?? const <SetResultLine>[]) if (event == null || l.event == event) l],
        unitName: (id) => state.unitName(t.id, id),
      );

  /// The site's [r] holds the person (or, in a team category, the team) of [reg].
  bool _sameEntry(AppState state, TournamentResult r, Registration reg, bool team) {
    if (!team) return r.registrationId == reg.id;
    final held = state.registrations.where((x) => x.id == r.registrationId).firstOrNull;
    return held != null && held.teamKey == reg.teamKey;
  }

  _Change _changeOf(AppState state, SetResultMatch m, List<TournamentResult> results, bool team) {
    final current = results.where((r) => r.category == m.category && r.place == m.place).firstOrNull;
    if (current == null) return _Change.add;
    return _sameEntry(state, current, m.registration, team) ? _Change.same : _Change.replace;
  }

  /// The site's results that would show a person (or team) twice once [todo] is saved: SET moved
  /// them to another place, and nothing from SET takes their old place.
  List<TournamentResult> _staleOf(AppState state, Tournament t, List<TournamentResult> results, List<SetResultMatch> todo) => [
        for (final r in results)
          if (!todo.any((m) => m.category == r.category && m.place == r.place) &&
              todo.any((m) => m.category == r.category && _sameEntry(state, r, m.registration, t.isTeam(r.category))))
            r,
      ];

  Future<void> _save(AppState state, Tournament t, List<SetResultMatch> todo, List<TournamentResult> stale) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    var n = 0;
    try {
      final results = state.resultsOf(t.id);
      for (final r in stale) {
        await state.repo.deleteTournamentResult(r.id!);
      }
      for (final m in todo) {
        final current = results.where((r) => r.category == m.category && r.place == m.place).firstOrNull;
        // the place's row is updated in place (one row per category and place), so its entry time
        // and the order of the results sheet stay
        final r = m.registration;
        await state.repo.saveTournamentResult(
          TournamentResult(
            tournamentId: t.id!,
            category: m.category,
            place: m.place,
            registrationId: r.id,
            athleteId: r.athleteId,
            clubId: r.clubId,
            fullName: r.fullName,
          ),
          id: current?.id,
        );
        n++;
      }
      await state.refresh();
      messenger.showSnackBar(SnackBar(
        key: const ValueKey('set-results-done'),
        content: Text('Đã nhập $n kết quả từ SET. Kiểm tra lại rồi bấm "Cập nhật thành tích vào hồ sơ".'),
      ));
      navigator.pop();
    } catch (e) {
      await state.refresh();
      messenger.showSnackBar(SnackBar(
        content: Text('Đã nhập $n kết quả, rồi dừng: ${AppException.from(e).message}'),
        backgroundColor: UIColor.redText,
      ));
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tournamentById(widget.tournamentId);
    if (t == null) return AppDialog(title: 'Nhập kết quả từ SET', body: Text('Không tìm thấy giải đấu.', style: AppTextStyle.muted));

    final lines = _lines;
    final events = lines == null ? const <String>[] : SetResultLine.eventsOf(lines);
    // several events in SET: start on the one that matches this tournament best
    var event = _event;
    if (event == null && events.length > 1) {
      var best = -1;
      for (final e in events) {
        final n = _import(state, t, e).matches.length;
        if (n > best) (best, event) = (n, e);
      }
    }
    final x = lines == null || lines.isEmpty ? null : _import(state, t, events.length > 1 ? event : null);
    final results = state.resultsOf(t.id);
    final changes = {for (final m in x?.matches ?? const <SetResultMatch>[]) m: _changeOf(state, m, results, t.isTeam(m.category))};
    final todo = [
      for (final MapEntry(key: m, value: c) in changes.entries)
        if (c == _Change.add || (c == _Change.replace && _replace)) m,
    ];
    final adds = changes.values.where((c) => c == _Change.add).length;
    final replaces = changes.values.where((c) => c == _Change.replace).length;
    final same = changes.values.where((c) => c == _Change.same).length;
    final stale = _staleOf(state, t, results, todo);

    return AppDialog(
      key: const ValueKey('set-results-dialog'),
      title: 'Nhập kết quả từ SET',
      subtitle: '${t.name} · huy chương phần mềm SET (Sportdata) đã ghi',
      maxWidth: 780,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _steps(),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppOutlineButton(
            key: const ValueKey('set-results-tool'),
            label: 'Tải công cụ xuất kết quả (.bat)',
            icon: Icons.download_rounded,
            onPressed: _downloadTool,
          ),
          AppButton(
            key: const ValueKey('set-results-pick'),
            label: lines == null ? 'Chọn file ket-qua-SET.csv' : 'Chọn file khác',
            icon: Icons.upload_file_rounded,
            onPressed: _saving ? null : _pick,
          ),
          if (_fileName != null) Text(_fileName!, style: AppTextStyle.small),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 12),
          AppNotice(_error!, error: true, key: const ValueKey('set-results-error')),
        ],
        if (x != null) ...[
          const SizedBox(height: 14),
          if (events.length > 1) ...[
            AppDropdown<String>(
              key: const ValueKey('set-results-event'),
              label: 'Giải trong SET',
              value: event,
              items: [for (final e in events) (e, e)],
              onChanged: (v) => setState(() => _event = v),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            key: const ValueKey('set-results-summary'),
            '${x.matches.length} huy chương khớp với danh sách đăng ký: $adds mới, $replaces khác với kết quả đang có, $same giống.'
            '${x.problems.isEmpty ? '' : ' ${x.problems.length} huy chương không nhập được (bên dưới).'}',
            style: AppTextStyle.bodyStrong,
          ),
          if (replaces > 0)
            CheckboxListTile(
              key: const ValueKey('set-results-replace'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _replace,
              onChanged: (v) => setState(() => _replace = v ?? false),
              title: Text('Thay $replaces kết quả đang có trên web bằng kết quả của SET', style: AppTextStyle.body),
            ),
          if (stale.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                key: const ValueKey('set-results-stale'),
                'SET xếp lại hạng nên ${stale.length} kết quả cũ trên web sẽ được gỡ để không trùng người: '
                '${stale.map((r) => '${placeLabel(r.place)} ${r.fullName}').join('; ')}.',
                style: AppTextStyle.small.copyWith(color: UIColor.redText),
              ),
            ),
          const SizedBox(height: 8),
          for (final m in x.matches) _matchRow(state, t, m, changes[m]!, results),
          if (x.problems.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Không nhập được: nhập bằng tay trong "Kết quả thi đấu"', style: AppTextStyle.bodyStrong),
            const SizedBox(height: 6),
            for (final (i, p) in x.problems.indexed)
              Container(
                key: ValueKey('set-results-problem:$i'),
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: UIColor.redSoft, borderRadius: BorderRadius.circular(9)),
                child: Text(
                  '${p.line.category} · ${_placeName(p.line.place)} · ${p.line.label}\n${p.reason}',
                  style: AppTextStyle.small.copyWith(color: UIColor.redText),
                ),
              ),
          ],
          const SizedBox(height: 6),
          Text(
            'Chỉ thêm hoặc thay các hạng SET có. Kết quả web đang có ở hạng SET chưa có được giữ nguyên. '
            'Nhập lại file mới bao nhiêu lần cũng được.',
            style: AppTextStyle.small,
          ),
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        if (x != null)
          AppButton(
            key: const ValueKey('set-results-save'),
            label: 'Nhập ${todo.length} kết quả',
            icon: Icons.download_done_rounded,
            loading: _saving,
            onPressed: todo.isEmpty || _saving ? null : () => _save(state, t, todo, stale),
          ),
      ],
    );
  }

  static String _placeName(int setPlace) => switch (setPlace) { 1 => 'Hạng 1', 2 => 'Hạng 2', _ => 'Hạng 3' };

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
        step('1.', 'Tải công cụ bên dưới (một lần) và chép vào thư mục của SET, cạnh Start-SET.exe.'),
        step('2.', 'SET chạy một máy: đóng SET trước. SET dùng máy chủ MySQL (nhiều thảm): không cần đóng.'),
        step('3.', 'Bấm đúp "xuat-ket-qua-SET.bat". Nó tạo file ket-qua-SET.csv trong thư mục SET (chỉ đọc, không sửa gì trong SET).'),
        step('4.', 'Chọn file đó ở đây, xem lại, rồi bấm "Nhập".'),
      ]),
    );
  }

  Widget _matchRow(AppState state, Tournament t, SetResultMatch m, _Change change, List<TournamentResult> results) {
    final current = results.where((r) => r.category == m.category && r.place == m.place).firstOrNull;
    final team = t.isTeam(m.category);
    final r = m.registration;
    final who = team
        ? '${state.unitName(t.id, r.clubId)} · Đội ${r.teamNo ?? 1} (${state.teamMembers(r.teamKey).map((p) => p.fullName).join(', ')})'
        : '${r.fullName} · ${state.unitName(t.id, r.clubId)}';
    final (tag, red) = switch (change) {
      _Change.add => ('Mới', false),
      _Change.replace => ('Thay', true),
      _Change.same => ('Giống', false),
    };
    return Container(
      key: ValueKey('set-results-match:${m.category}:${m.place}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      child: Row(children: [
        Icon(Icons.military_tech_rounded, size: 24, color: placeColor(m.place)),
        const SizedBox(width: 6),
        SizedBox(width: 44, child: Text(placeLabel(m.place), style: AppTextStyle.bodyStrong)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.categoryLabel(m.category), style: AppTextStyle.small),
            Text(who, style: AppTextStyle.body),
            if (change == _Change.replace && current != null)
              Text('Đang có trên web: ${current.fullName}', style: AppTextStyle.small),
            if (m.otherClub) Text('Đơn vị trong SET: ${m.line.clubName}', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
          ]),
        ),
        const SizedBox(width: 8),
        AppPill(tag, red: red),
      ]),
    );
  }
}
