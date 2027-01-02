import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/pdf_draws.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Sơ đồ SET theo thảm": SET's draws PDF cut into one PDF per mat, in the order of the schedule.
/// The file is read in the browser only; nothing is uploaded.
Future<void> showSetDrawsDialog(
  BuildContext context,
  Tournament tournament,
  List<List<ScheduledCategory>> timeline, {
  Future<List<DrawPageText>> Function(Uint8List bytes)? readPages,
  Future<Uint8List> Function(Uint8List bytes, List<DrawPagePick> pages)? pickPages,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => SetDrawsDialog(
        tournament: tournament,
        timeline: timeline,
        readPages: readPages ?? pdfPageTexts,
        pickPages: pickPages ?? pdfPickPages,
      ),
    );

class SetDrawsDialog extends StatefulWidget {
  final Tournament tournament;
  final List<List<ScheduledCategory>> timeline;
  final Future<List<DrawPageText>> Function(Uint8List bytes) readPages;
  final Future<Uint8List> Function(Uint8List bytes, List<DrawPagePick> pages) pickPages;

  const SetDrawsDialog({super.key, required this.tournament, required this.timeline, required this.readPages, required this.pickPages});

  @override
  State<SetDrawsDialog> createState() => _SetDrawsDialogState();
}

class _SetDrawsDialogState extends State<SetDrawsDialog> {
  Uint8List? _bytes;
  String? _fileName;
  List<String?> _titles = const [];
  List<String?> _categoryOf = const [];
  var _busy = false;
  String? _error;

  Tournament get t => widget.tournament;

  Future<void> _pick() async {
    final file = await pickFile(accept: '.pdf,application/pdf', maxBytes: 60 << 20);
    if (file == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pages = await widget.readPages(file.bytes);
      final titles = [for (final p in pages) drawPageTitle(p)];
      setState(() {
        _bytes = file.bytes;
        _fileName = file.name;
        _titles = titles;
        _categoryOf = [for (final title in titles) title == null ? null : matchDrawTitle(t, title)];
      });
    } catch (e) {
      setState(() => _error = 'Không đọc được file này. Hãy chọn file PDF sơ đồ do SET lưu ("All draws as PDF").');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<DrawPagePick> _picks(List<DrawSheetPage> pages, int mat) {
    final days = t.days > 1;
    return [
      for (final p in pages)
        (
          page: p.page,
          box: '$mat',
          note: '${days ? 'Ngay ${scheduleDay(p.start)}  ' : ''}#${p.order}  ${clockOf(p.start)}',
        ),
    ];
  }

  String _matFile(int mat) => '${exportFileName(['so do tham $mat', t.name])}.pdf';

  Future<void> _download(int mat, List<DrawSheetPage> pages) async {
    setState(() => _busy = true);
    try {
      downloadBytes(await widget.pickPages(_bytes!, _picks(pages, mat)), _matFile(mat), kPdfMime);
    } catch (e) {
      if (mounted) setState(() => _error = 'Không ghép được sơ đồ thảm $mat: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadAll(List<List<DrawSheetPage>> sheets) async {
    setState(() => _busy = true);
    try {
      final files = <String, Uint8List>{};
      for (final (i, pages) in sheets.indexed) {
        if (pages.isNotEmpty) files[_matFile(i + 1)] = await widget.pickPages(_bytes!, _picks(pages, i + 1));
      }
      downloadBytes(zipFiles(files), '${exportFileName(['so do cac tham', t.name])}.zip', 'application/zip');
    } catch (e) {
      if (mounted) setState(() => _error = 'Không ghép được sơ đồ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _assignRow(int page, List<String> scheduled) {
    final title = Text('Trang ${page + 1}: ${_titles[page] ?? '(không đọc được tên)'}', style: AppTextStyle.small);
    final pick = AppDropdown<String?>(
      key: ValueKey('set-draws-assign:$page'),
      label: 'Nội dung',
      value: scheduled.contains(_categoryOf[page]) ? _categoryOf[page] : null,
      items: [(null, 'Bỏ qua trang này'), for (final c in scheduled) (c, t.categoryLabel(c))],
      onChanged: (c) => setState(() => _categoryOf = [..._categoryOf]..[page] = c),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: isPhone(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [title, const SizedBox(height: 4), pick])
          : Row(children: [Expanded(child: title), const SizedBox(width: 8), SizedBox(width: 280, child: pick)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loaded = _bytes != null;
    final sheets = loaded ? drawSheets(widget.timeline, _categoryOf) : const <List<DrawSheetPage>>[];
    final unplaced = loaded ? unplacedDrawPages(widget.timeline, _categoryOf) : const <int>[];
    final scheduled = [for (final mat in widget.timeline) for (final c in mat) if (!c.empty) c.category];
    final withSheet = _categoryOf.toSet();
    final missing = loaded ? [for (final c in scheduled) if (!withSheet.contains(c)) c] : const <String>[];
    return AppDialog(
      key: const ValueKey('set-draws-dialog'),
      title: 'Sơ đồ SET theo thảm',
      subtitle: t.name,
      maxWidth: 760,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Trong SET: in sơ đồ bằng "All draws as PDF" và chọn "Save as only one PDF file". Chọn file đó ở đây: web '
          'tìm từng nội dung trong lịch thi đấu, tách thành một file cho mỗi thảm theo đúng thứ tự, ghi số thảm vào ô '
          '"Tatami" và thứ tự, giờ dự kiến bên cạnh. File chỉ đọc trên máy này, không tải lên đâu cả.',
          style: AppTextStyle.muted,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppOutlineButton(
            key: const ValueKey('set-draws-pick'),
            label: loaded ? 'Chọn file khác' : 'Chọn file sơ đồ SET (PDF)',
            icon: Icons.upload_file_outlined,
            onPressed: _busy ? null : _pick,
          ),
          if (_busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          if (_fileName != null) Text(_fileName!, style: AppTextStyle.small),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, key: const ValueKey('set-draws-error'), style: AppTextStyle.muted.copyWith(color: UIColor.redText)),
        ],
        if (loaded) ...[
          const SizedBox(height: 12),
          Text(
            '${_titles.length} trang · ${sheets.fold(0, (n, m) => n + m.length)} trang đã xếp vào thảm'
            '${unplaced.isEmpty ? '' : ' · ${unplaced.length} trang chưa khớp'}',
            key: const ValueKey('set-draws-summary'),
            style: AppTextStyle.bodyStrong,
          ),
          const SizedBox(height: 8),
          for (final (i, pages) in sheets.indexed)
            if (pages.isNotEmpty)
              Container(
                key: ValueKey('set-draws-row:${i + 1}'),
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(9)),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('THẢM ${i + 1}', style: AppTextStyle.bodyStrong),
                      Text('${pages.map((p) => p.category).toSet().length} nội dung · ${pages.length} trang · từ ${clockOf(pages.first.start)}',
                          style: AppTextStyle.small),
                    ]),
                  ),
                  AppOutlineButton(
                    key: ValueKey('set-draws-mat:${i + 1}'),
                    label: 'Tải PDF',
                    icon: Icons.picture_as_pdf_outlined,
                    compact: true,
                    onPressed: _busy ? null : () => _download(i + 1, pages),
                  ),
                ]),
              ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('set-draws-zip'),
              label: 'Tải tất cả các thảm (ZIP)',
              icon: Icons.folder_zip_outlined,
              onPressed: _busy || sheets.every((m) => m.isEmpty) ? null : () => _downloadAll(sheets),
            ),
          ),
          if (unplaced.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Trang chưa khớp với nội dung nào trong lịch: chọn nội dung cho từng trang.',
                style: AppTextStyle.bodyStrong.copyWith(color: UIColor.deadlineText)),
            const SizedBox(height: 6),
            for (final page in unplaced) _assignRow(page, scheduled),
          ],
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Chưa có sơ đồ trong file: ${missing.map(t.categoryLabel).join('; ')}.',
              key: const ValueKey('set-draws-missing'),
              style: AppTextStyle.small,
            ),
          ],
        ],
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}
