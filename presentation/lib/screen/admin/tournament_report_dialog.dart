import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/utils/tournament_report_draft.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Báo cáo gửi Liên đoàn": the organisers' written report on [t], filled in from the site's
/// figures, completed by hand, kept as a draft and sent to the federation.
Future<void> showTournamentReportDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => _ReportDialog(tournament: t));

/// A picture shown in the form; [bytes] is null when its file cannot be read.
class _Photo {
  final String path;
  final Uint8List? bytes;
  final TextEditingController caption;

  _Photo(this.path, this.bytes, [String caption = '']) : caption = TextEditingController(text: caption);
}

class _ReportDialog extends StatefulWidget {
  final Tournament tournament;

  const _ReportDialog({required this.tournament});

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _c = {
    for (final k in const [
      'organizer', 'number', 'place', 'date', 'name', 'grounds', 'time', 'location', 'committee', 'referees', 'units',
      'categories', 'results', 'remarks', 'signer-title', 'signer-name', //
    ])
      k: TextEditingController(),
  };
  List<ReportMedalRow> _tally = const [];
  final _photos = <_Photo>[];

  /// Pictures uploaded since the last save.
  final _uploaded = <String>{};
  bool _loading = true;
  bool _busy = false;
  bool _asked = false;
  String _saved = '';

  Tournament get t => widget.tournament;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    for (final p in _photos) {
      p.caption.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final state = AppScope.read(context);
    var content = state.reportOf(t.id)?.draft;
    if (content == null) {
      var decisions = const TournamentDecisions();
      try {
        decisions = await state.tournamentDecisionsOf(t.id!);
      } catch (_) {
        // the committee is then typed by hand
      }
      content = tournamentReportDraft(state, t, decisions);
    }
    final pictures = await Future.wait([for (final p in content.photos) state.documentBytes(p.path)]);
    if (!mounted) return;
    setState(() {
      _show(content!);
      for (final (i, p) in content.photos.indexed) {
        _photos.add(_Photo(p.path, pictures[i], p.caption));
      }
      _saved = _snapshot();
      _loading = false;
    });
  }

  void _show(ReportContent c) {
    _c['organizer']!.text = c.organizer;
    _c['number']!.text = c.number;
    _c['place']!.text = c.place;
    _c['date']!.text = c.date == null ? '' : formatDate(c.date);
    _c['name']!.text = c.tournamentName;
    _c['grounds']!.text = c.grounds;
    _c['time']!.text = c.time;
    _c['location']!.text = c.location;
    _c['committee']!.text = c.committee;
    _c['referees']!.text = c.referees;
    _c['units']!.text = c.units;
    _c['categories']!.text = c.categories;
    _c['results']!.text = c.results;
    _c['remarks']!.text = c.remarks;
    _c['signer-title']!.text = c.signerTitle;
    _c['signer-name']!.text = c.signerName;
    _tally = c.tally;
  }

  ReportContent get _content {
    String v(String k) => _c[k]!.text;
    return ReportContent(
      organizer: v('organizer'),
      number: v('number'),
      place: v('place'),
      date: parseDate(v('date')),
      tournamentName: v('name'),
      grounds: v('grounds'),
      time: v('time'),
      location: v('location'),
      committee: v('committee'),
      referees: v('referees'),
      units: v('units'),
      categories: v('categories'),
      results: v('results'),
      remarks: v('remarks'),
      signerTitle: v('signer-title'),
      signerName: v('signer-name'),
      tally: _tally,
      photos: [for (final p in _photos) ReportPhoto(p.path, p.caption.text.trim())],
    );
  }

  String _snapshot() => _content.toJson().toString();

  bool get _dirty => _snapshot() != _saved;

  Future<void> _keep({bool send = false}) async {
    await AppScope.read(context).saveTournamentReport(t.id!, _content, send: send, uploaded: {..._uploaded});
    _uploaded.clear();
    _saved = _snapshot();
  }

  Future<bool> _save({bool quiet = false}) async {
    setState(() => _busy = true);
    final ok = await runWithFeedback(context, _keep, success: quiet ? null : 'Đã lưu bản nháp báo cáo.');
    if (mounted) setState(() => _busy = false);
    return ok;
  }

  Future<void> _refill() async {
    final state = AppScope.read(context);
    final ok = await confirmDialog(context,
        title: 'Lấy lại số liệu từ web',
        message: 'Mục 3, 4, 5 và bảng tổng sắp được viết lại theo số liệu hiện có trên web. Phần bạn đã sửa ở các mục đó sẽ mất.',
        confirmLabel: 'Lấy lại số liệu');
    if (!ok || !mounted) return;
    final fresh = withReportFigures(state, t, _content);
    setState(() {
      _c['units']!.text = fresh.units;
      _c['categories']!.text = fresh.categories;
      _c['results']!.text = fresh.results;
      _tally = fresh.tally;
    });
  }

  Future<void> _addPhoto() async {
    final state = AppScope.read(context);
    final picked = await pickImageFile(context, maxWidth: 1600, maxHeight: 1600, kind: PictureKind.document);
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    await runWithFeedback(context, () async {
      if (LetterPhoto.of(picked.bytes, '') == null) throw const AppException('Không đọc được ảnh này. Hãy chọn ảnh JPG hoặc PNG.');
      final path = await state.uploadReportPhoto(t.id!, PickedFile(picked.bytes, 'anh.jpg', picked.mimeType));
      _uploaded.add(path);
      _photos.add(_Photo(path, picked.bytes));
    });
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _preview() async {
    if (_dirty && !await _save(quiet: true)) return;
    if (!mounted) return;
    final missing = _content.missing;
    setState(() => _asked = true);
    var sent = false;
    await showLetterPreview(
      context,
      letter: tournamentReportLetter(_content, wording: AppScope.read(context).formWording, photos: [
        for (final p in _photos)
          if (p.bytes != null) ?LetterPhoto.of(p.bytes!, p.caption.text),
      ]),
      fileName: exportFileName(['bao cao ket qua giai', t.name]),
      keyPrefix: 'treport',
      note: missing.isEmpty
          ? 'Khổ A4 đứng. Con dấu và chữ ký không in sẵn: in ra, ký và đóng dấu. "Gửi Liên đoàn" gửi bản này cho Văn phòng Liên đoàn trên web.'
          : 'Chưa gửi được, còn thiếu: ${missing.join(', ')}.',
      send: missing.isNotEmpty
          ? null
          : (_) async {
              await _keep(send: true);
              sent = true;
            },
      sendLabel: 'Gửi Liên đoàn',
    );
    if (!mounted) return;
    setState(() {});
    if (sent) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã gửi báo cáo cho Liên đoàn.')));
    }
  }

  Future<void> _close() async {
    if (_dirty) {
      final ok = await confirmDialog(context,
          title: 'Bỏ các thay đổi?', message: 'Phần báo cáo vừa sửa chưa được lưu sẽ mất.', confirmLabel: 'Bỏ thay đổi');
      if (!ok || !mounted) return;
    }
    if (_uploaded.isNotEmpty) AppScope.read(context).discardReportPhotos(_uploaded);
    Navigator.of(context).pop();
  }

  Widget _field(String key, String label, {int lines = 1, int max = 200, String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppTextField(
          key: ValueKey('treport-$key'),
          label: label,
          controller: _c[key]!,
          maxLines: lines,
          maxLength: max,
          hint: hint,
        ),
      );

  Widget _pair(Widget a, Widget b) => isPhone(context)
      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, b])
      : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);

  Widget _heading(String text) => Padding(padding: const EdgeInsets.only(top: 8, bottom: 8), child: Text(text, style: AppTextStyle.h3));

  Widget _photoRow(int i, _Photo p) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 104,
              height: 70,
              child: p.bytes == null
                  ? const ColoredBox(color: UIColor.iconBg, child: Icon(Icons.broken_image_outlined, color: UIColor.iconMuted))
                  : Image.memory(p.bytes!, fit: BoxFit.cover, cacheWidth: 320),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: AppTextField(key: ValueKey('treport-caption:$i'), label: 'Chú thích ảnh ${i + 1}', controller: p.caption, maxLength: 200)),
          IconButton(
            key: ValueKey('treport-photo-remove:$i'),
            tooltip: 'Bỏ ảnh này',
            icon: const Icon(Icons.close_rounded, size: 18, color: UIColor.iconMuted),
            onPressed: _busy ? null : () => setState(() => _photos.removeAt(i)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final report = state.reportOf(t.id);
    final missing = _loading ? const <String>[] : _content.missing;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AppDialog(
        key: const ValueKey('tournament-report-dialog'),
        title: 'Báo cáo gửi Liên đoàn',
        subtitle: t.name,
        maxWidth: 860,
        body: _loading
            ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (report?.sent != null) ...[
                  AppNotice('${reportSentLabel(report!.sentAt)}. Sửa rồi gửi lại thì Liên đoàn nhận bản mới.', key: const ValueKey('treport-sent')),
                  const SizedBox(height: 10),
                ],
                if (state.resultsArchived(t)) ...[
                  const AppNotice(
                    'Kết quả giải đã ẩn sau 7 ngày nên web không tự điền được huy chương. Hãy liên hệ admin Liên đoàn để lấy số liệu.',
                    error: true,
                  ),
                  const SizedBox(height: 10),
                ],
                Text(
                  'Web điền sẵn tên giải, thời gian, số đoàn, số VĐV, nội dung thi đấu và kết quả toàn đoàn. '
                  'Chỗ nào còn "${ReportContent.blank}" thì Ban tổ chức điền thêm. Mỗi dòng in thành một đoạn.',
                  style: AppTextStyle.muted,
                ),
                _heading('Đầu trang'),
                Text('Phía trên luôn ghi "LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG", bên dưới là đơn vị tổ chức.', style: AppTextStyle.small),
                const SizedBox(height: 8),
                _pair(_field('organizer', 'Đơn vị tổ chức *', max: 120), _field('number', 'Số báo cáo', max: 40, hint: 'Để trống nếu chưa có')),
                _pair(
                  _field('place', 'Nơi ký *', max: 60),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: DateField(key: const ValueKey('treport-date'), label: 'Ngày ký *', controller: _c['date']!),
                  ),
                ),
                _field('name', 'Tên giải *', lines: 2, max: 300),
                _field('grounds', 'Căn cứ', lines: 4, max: 3000),
                _heading('1. Thời gian và địa điểm'),
                _pair(_field('time', 'Thời gian *'), _field('location', 'Địa điểm *', max: 300)),
                _heading('2. Ban Tổ chức và Trọng tài'),
                _field('committee', 'Thành phần Ban Tổ chức *', lines: 5, max: 5000),
                _field('referees', 'Trọng tài điều hành *', lines: 5, max: 5000),
                if (state.refereesOf(t.id).isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppOutlineButton(
                      key: const ValueKey('treport-referees-fill'),
                      label: 'Lấy từ danh sách trọng tài của giải (${state.refereesOf(t.id).length})',
                      icon: Icons.sports_rounded,
                      compact: true,
                      onPressed: _busy ? null : () => setState(() => _c['referees']!.text = refereeReportText(state.refereesOf(t.id))),
                    ),
                  ),
                Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  _heading('Số liệu giải'),
                  AppOutlineButton(
                    key: const ValueKey('treport-refill'),
                    label: 'Lấy lại số liệu từ web',
                    icon: Icons.refresh_rounded,
                    compact: true,
                    onPressed: _busy ? null : _refill,
                  ),
                ]),
                _field('units', '3. Số lượng đoàn và vận động viên *', lines: 4, max: 5000),
                _field('categories', '4. Các lứa tuổi và nội dung thi đấu *', lines: 8, max: 5000),
                _field('results', '5. Kết quả toàn đoàn *', lines: 5, max: 5000),
                Text(
                  _tally.isEmpty
                      ? 'Chưa có kết quả nên báo cáo không kèm bảng tổng sắp huy chương.'
                      : 'Kèm theo bảng tổng sắp huy chương của ${_tally.length} đơn vị.',
                  key: const ValueKey('treport-tally'),
                  style: AppTextStyle.small,
                ),
                const SizedBox(height: 10),
                _field('remarks', '6. Đánh giá, kiến nghị (nếu có)', lines: 4, max: 5000, hint: 'Để trống thì mục này không in.'),
                _heading('Người ký'),
                _pair(
                  _field('signer-title', 'Chức danh *', lines: 2, max: 120),
                  _field('signer-name', 'Họ và tên *', max: 80),
                ),
                _heading('Hình ảnh (${_photos.length}/${ReportContent.maxPhotos})'),
                for (final (i, p) in _photos.indexed) _photoRow(i, p),
                if (_photos.length < ReportContent.maxPhotos)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppOutlineButton(
                      key: const ValueKey('treport-photo-add'),
                      label: 'Thêm ảnh',
                      icon: Icons.add_photo_alternate_outlined,
                      compact: true,
                      onPressed: _busy ? null : _addPhoto,
                    ),
                  ),
                if (_asked && missing.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  AppNotice('Còn thiếu: ${missing.join(', ')}.', key: const ValueKey('treport-missing'), error: true),
                ],
              ]),
        actions: [
          AppOutlineButton(label: 'Đóng', onPressed: _busy ? null : _close),
          AppOutlineButton(key: const ValueKey('treport-save'), label: 'Lưu nháp', onPressed: _busy || _loading ? null : () => _save()),
          AppButton(
            key: const ValueKey('treport-preview'),
            label: 'Xem và gửi',
            icon: Icons.description_outlined,
            loading: _busy,
            onPressed: _busy || _loading ? null : _preview,
          ),
        ],
      ),
    );
  }
}

/// The reports the federation received, for the office and whoever views the tournament.
class TournamentReportsPanel extends StatelessWidget {
  const TournamentReportsPanel({super.key});

  Future<void> _open(BuildContext context, TournamentReport r) async {
    final state = AppScope.read(context);
    final c = r.sent!;
    final bytes = await Future.wait([for (final p in c.photos) state.documentBytes(p.path)]);
    if (!context.mounted) return;
    final photos = [
      for (final (i, p) in c.photos.indexed)
        if (bytes[i] != null) ?LetterPhoto.of(bytes[i]!, p.caption),
    ];
    final lost = c.photos.length - photos.length;
    await showLetterPreview(
      context,
      letter: tournamentReportLetter(c, photos: photos, wording: state.formWording, createdAt: r.sentAt),
      fileName: exportFileName(['bao cao ket qua giai', c.tournamentName]),
      keyPrefix: 'treport-sent',
      note: '${reportSentLabel(r.sentAt)}.${lost > 0 ? ' Không tải được $lost ảnh, hãy mở lại sau.' : ''}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final reports = AppScope.of(context).sentReports;
    return AppPanel(
      key: const ValueKey('tournament-reports-panel'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const AppIconBadge(Icons.summarize_outlined, red: true),
          const SizedBox(width: 12),
          Expanded(child: Text('Báo cáo của Ban tổ chức giải (${reports.length})', style: AppTextStyle.h3)),
        ]),
        for (final r in reports)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(spacing: 12, runSpacing: 6, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.sent!.tournamentName, style: AppTextStyle.bodyStrong),
                Text('${r.sent!.organizer} · ${reportSentLabel(r.sentAt)}', style: AppTextStyle.small),
              ]),
              AppOutlineButton(
                key: ValueKey('treport-open:${r.tournamentId}'),
                label: 'Xem báo cáo',
                icon: Icons.description_outlined,
                compact: true,
                onPressed: () => _open(context, r),
              ),
            ]),
          ),
      ]),
    );
  }
}
