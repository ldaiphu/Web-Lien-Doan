import 'dart:async';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/tournaments/card_painter.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

/// Shows the printable A6 card of one person (athlete or official) in a tournament.
Future<void> showAthleteCard(BuildContext context, List<Registration> group) =>
    showDialog(context: context, builder: (_) => _CardDialog(group: group));

/// Preview and export many cards at once (PDF with one A6 page per card, or a ZIP of images).
Future<void> showBulkCards(BuildContext context, Tournament tournament, {String? clubId}) =>
    showDialog(context: context, builder: (_) => _BulkCardsDialog(tournament: tournament, clubId: clubId));

String _feeNote(AppState s, Registration r) => s.feeConfirmed(FeeKind.tournament, r.tournamentId, r.clubId)
    ? 'Đơn vị đã được xác nhận nộp đủ lệ phí: quét mã QR trên thẻ sẽ báo thẻ hợp lệ.'
    : 'Lệ phí của đơn vị chưa được xác nhận: quét mã QR sẽ báo thẻ chưa hợp lệ cho tới khi '
        'Văn phòng Liên đoàn hoặc thư ký giải xác nhận đã nộp đủ lệ phí (không cần in lại thẻ).';

class _CardDialog extends StatefulWidget {
  final List<Registration> group;

  const _CardDialog({required this.group});

  @override
  State<_CardDialog> createState() => _CardDialogState();
}

class _CardDialogState extends State<_CardDialog> {
  final _images = CardImages();
  late final Future<CardData> _data = buildCardData(AppScope.read(context), widget.group, _images);
  String? _busy;

  @override
  void dispose() {
    _images.dispose();
    super.dispose();
  }

  Future<void> _save(String kind) async {
    setState(() => _busy = kind);
    try {
      final data = await _data;
      final name = cardFileName(widget.group);
      if (kind == 'png') {
        downloadBytes(await renderCardPng(data), '$name.png', 'image/png');
      } else {
        final pdf = await cardsPdf([await renderCardJpeg(data)], title: 'Thẻ ${widget.group.first.fullName}');
        downloadBytes(pdf, '$name.pdf', kPdfMime);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không thể tạo thẻ. Vui lòng thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final first = widget.group.first;
    final tournament = state.tournamentById(first.tournamentId);
    return AppDialog(
      title: first.isCoach ? 'Thẻ cán bộ đơn vị' : 'Thẻ vận động viên',
      subtitle: tournament?.name,
      maxWidth: 470,
      body: Column(children: [
        FutureBuilder<CardData>(
          future: _data,
          builder: (context, snap) {
            final d = snap.data;
            if (d == null) {
              return SizedBox(
                height: 300,
                child: Center(
                  child: snap.hasError
                      ? Text('Không tải được thẻ.', style: AppTextStyle.muted)
                      : const CircularProgressIndicator(),
                ),
              );
            }
            return LayoutBuilder(builder: (context, box) => CardView(data: d, width: box.maxWidth.clamp(200, 340)));
          },
        ),
        const SizedBox(height: 14),
        Text(
          'Khổ in A6 (10,5 × 14,8 cm). Tải PDF để in đúng kích thước, hoặc tải ảnh PNG (600 dpi).',
          style: AppTextStyle.small,
          textAlign: TextAlign.center,
        ),
        // Fee status: the club itself, masters and the thư ký giải.
        if (first.cardCode != null && state.canSeeTournamentFees(first.tournamentId)) ...[
          const SizedBox(height: 8),
          Text(_feeNote(state, first), style: AppTextStyle.small.copyWith(color: UIColor.textLabel), textAlign: TextAlign.center),
        ],
      ]),
      actions: [
        AppOutlineButton(
          label: 'Tải ảnh (PNG)',
          icon: Icons.image_outlined,
          loading: _busy == 'png',
          onPressed: _busy == null ? () => _save('png') : null,
        ),
        AppButton(
          label: 'Tải PDF (A6)',
          icon: Icons.picture_as_pdf_outlined,
          loading: _busy == 'pdf',
          onPressed: _busy == null ? () => _save('pdf') : null,
        ),
      ],
    );
  }
}

enum _Who { all, athletes, officials }

class _BulkCardsDialog extends StatefulWidget {
  final Tournament tournament;
  final String? clubId;

  const _BulkCardsDialog({required this.tournament, this.clubId});

  @override
  State<_BulkCardsDialog> createState() => _BulkCardsDialogState();
}

class _BulkCardsDialogState extends State<_BulkCardsDialog> {
  static const _pageSize = 12;

  final _images = CardImages();
  final Map<String, Future<CardData>> _cards = {};
  late String? _clubId = widget.clubId;
  _Who _who = _Who.all;
  int _shown = _pageSize;
  String? _progress;
  bool _cancel = false;

  @override
  void dispose() {
    _cancel = true;
    _images.dispose();
    super.dispose();
  }

  List<List<Registration>> _groups(AppState s) {
    final regs = s.registrations.where((r) =>
        r.tournamentId == widget.tournament.id &&
        (_clubId == null || r.clubId == _clubId) &&
        switch (_who) {
          _Who.all => true,
          _Who.athletes => !r.isCoach,
          _Who.officials => r.isCoach,
        });
    return groupCards(regs)
      ..sort((a, b) {
        final c = compareVi(s.unitName(widget.tournament.id, a.first.clubId), s.unitName(widget.tournament.id, b.first.clubId));
        if (c != 0) return c;
        if (a.first.isCoach != b.first.isCoach) return a.first.isCoach ? -1 : 1;
        return compareVi(a.first.fullName, b.first.fullName);
      });
  }

  Future<CardData> _card(AppState s, List<Registration> g) =>
      _cards.putIfAbsent(g.first.personKey, () => buildCardData(s, g, _images));

  Future<void> _export(bool pdf) async {
    final s = AppScope.read(context);
    final groups = _groups(s);
    if (groups.isEmpty) return;
    setState(() {
      _cancel = false;
      _progress = 'Đang tạo thẻ 0/${groups.length}';
    });
    try {
      final base = exportFileName([
        'the',
        widget.tournament.name,
        if (_clubId != null) s.unitName(widget.tournament.id, _clubId),
        if (_who == _Who.athletes) 'vdv',
        if (_who == _Who.officials) 'can bo',
      ]);
      var files = <Uint8List>[];
      var names = <String>[];
      final used = <String, int>{};
      for (final (i, g) in groups.indexed) {
        if (_cancel || !mounted) return;
        final d = await _card(s, g);
        files.add(await renderCardJpeg(d));
        names.add(_unique(cardFileName(g), used));
        if (mounted) setState(() => _progress = 'Đang tạo thẻ ${i + 1}/${groups.length}');
        // let the page repaint between cards
        await Future<void>.delayed(Duration.zero);
        if (files.length < kCardsPerFile && i + 1 < groups.length) continue;
        if (_cancel || !mounted) return;
        final name = cardBatchName(base, i, groups.length);
        if (pdf) {
          downloadBytes(await cardsPdf(files, title: 'Thẻ ${widget.tournament.name}'), '$name.pdf', kPdfMime);
        } else {
          downloadBytes(buildZip({for (final (j, f) in files.indexed) '${names[j]}.jpg': f}), '$name.zip', 'application/zip');
        }
        files = [];
        names = [];
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không thể tạo tệp thẻ. Vui lòng thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  static String _unique(String name, Map<String, int> used) {
    final n = used.update(name, (v) => v + 1, ifAbsent: () => 1);
    return n == 1 ? name : '${name}_$n';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final clubIds = {
      for (final r in s.registrations)
        if (r.tournamentId == widget.tournament.id) r.clubId,
    }.toList()
      ..sort((a, b) => compareVi(s.unitName(widget.tournament.id, a), s.unitName(widget.tournament.id, b)));
    final groups = _groups(s);
    final busy = _progress != null;
    final phone = isPhone(context);
    final cardWidth = phone ? 150.0 : 180.0;
    return AppDialog(
      title: 'Xuất thẻ hàng loạt',
      subtitle: '${widget.tournament.name} · ${groups.length} thẻ · khổ A6 (10,5 × 14,8 cm)',
      maxWidth: 1000,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
          SizedBox(
            width: phone ? double.infinity : 320,
            child: AppDropdown<String?>(
              label: 'Đơn vị',
              value: _clubId,
              items: [(null, 'Tất cả đơn vị'), for (final id in clubIds) (id, s.unitName(widget.tournament.id, id))],
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                        _clubId = v;
                        _shown = _pageSize;
                      }),
            ),
          ),
          SegmentedButton<_Who>(
            segments: [
              ButtonSegment(value: _Who.all, label: Text('Tất cả', style: AppTextStyle.label)),
              ButtonSegment(value: _Who.athletes, label: Text('Vận động viên', style: AppTextStyle.label)),
              ButtonSegment(value: _Who.officials, label: Text('Cán bộ đơn vị', style: AppTextStyle.label)),
            ],
            selected: {_who},
            showSelectedIcon: false,
            onSelectionChanged: busy
                ? null
                : (v) => setState(() {
                      _who = v.first;
                      _shown = _pageSize;
                    }),
          ),
        ]),
        const SizedBox(height: 16),
        if (groups.isEmpty)
          const AppEmptyState(icon: Icons.badge_outlined, title: 'Chưa có thẻ nào', message: 'Chưa có đăng ký phù hợp với bộ lọc.')
        else ...[
          Wrap(spacing: 14, runSpacing: 14, alignment: WrapAlignment.center, children: [
            for (final g in groups.take(_shown))
              FutureBuilder<CardData>(
                future: _card(s, g),
                builder: (context, snap) => snap.data == null
                    ? Container(
                        width: cardWidth,
                        height: cardWidth * kCardHeightMm / kCardWidthMm,
                        color: UIColor.iconBg,
                        alignment: Alignment.center,
                        child: snap.hasError
                            ? Text(g.first.fullName, style: AppTextStyle.small, textAlign: TextAlign.center)
                            : const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : CardView(data: snap.data!, width: cardWidth),
              ),
          ]),
          if (groups.length > _shown) ...[
            const SizedBox(height: 14),
            Center(
              child: AppOutlineButton(
                label: 'Xem thêm (${groups.length - _shown} thẻ)',
                icon: Icons.expand_more_rounded,
                onPressed: () => setState(() => _shown += _pageSize),
              ),
            ),
          ],
        ],
        const SizedBox(height: 14),
        Text(
          'PDF: mỗi thẻ một trang A6, in đúng khổ. Ảnh: tệp ZIP chứa ảnh JPG 600 dpi của từng thẻ. '
          'Nhiều hơn $kCardsPerFile thẻ thì chia thành nhiều tệp: nếu trình duyệt hỏi, hãy cho phép tải nhiều tệp. '
          'Mã QR trên thẻ chỉ báo hợp lệ khi lệ phí của đơn vị đã được xác nhận.',
          style: AppTextStyle.small,
        ),
        if (busy) ...[
          const SizedBox(height: 10),
          Row(children: [
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text(_progress!, style: AppTextStyle.label),
          ]),
        ],
      ]),
      actions: [
        if (busy)
          AppOutlineButton(label: 'Dừng', icon: Icons.stop_rounded, onPressed: () => setState(() => _cancel = true))
        else
          AppOutlineButton(
            label: 'Tải ảnh (ZIP)',
            icon: Icons.folder_zip_outlined,
            onPressed: groups.isEmpty ? null : () => _export(false),
          ),
        AppButton(
          label: 'Tải PDF (A6)',
          icon: Icons.picture_as_pdf_outlined,
          loading: busy,
          onPressed: groups.isEmpty ? null : () => _export(true),
        ),
      ],
    );
  }
}
