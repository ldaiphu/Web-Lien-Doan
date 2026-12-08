import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/tournaments/card_painter.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:ui_kit/ui_kit.dart';

/// Lets a master move the details area of a tournament's cards (top / bottom edge,
/// margins, QR size and place) with a live preview on the tournament's template.
/// Returns the new layout, or null when cancelled.
Future<CardLayout?> showCardLayoutDialog(
  BuildContext context, {
  required CardLayout layout,
  required String title,
  required List<String> categories,
  PickedImage? athleteTemplate,
  String? athleteTemplatePath,
  PickedImage? coachTemplate,
  String? coachTemplatePath,
}) =>
    showDialog<CardLayout>(
      context: context,
      builder: (_) => _CardLayoutDialog(
        layout: layout,
        title: title,
        categories: categories,
        athleteTemplate: athleteTemplate,
        athleteTemplatePath: athleteTemplatePath,
        coachTemplate: coachTemplate,
        coachTemplatePath: coachTemplatePath,
      ),
    );

class _CardLayoutDialog extends StatefulWidget {
  final CardLayout layout;
  final String title;
  final List<String> categories;
  final PickedImage? athleteTemplate;
  final String? athleteTemplatePath;
  final PickedImage? coachTemplate;
  final String? coachTemplatePath;

  const _CardLayoutDialog({
    required this.layout,
    required this.title,
    required this.categories,
    this.athleteTemplate,
    this.athleteTemplatePath,
    this.coachTemplate,
    this.coachTemplatePath,
  });

  @override
  State<_CardLayoutDialog> createState() => _CardLayoutDialogState();
}

class _CardLayoutDialogState extends State<_CardLayoutDialog> {
  late CardLayout _layout = widget.layout;
  final _images = CardImages();
  final List<ui.Image> _decoded = [];
  late final Future<(CardData, CardData)> _samples = _load();

  @override
  void dispose() {
    _images.dispose();
    for (final i in _decoded) {
      i.dispose();
    }
    super.dispose();
  }

  Future<ui.Image?> _template(PickedImage? picked, String? path) async {
    if (picked != null) {
      final codec = await ui.instantiateImageCodec(picked.bytes);
      final image = (await codec.getNextFrame()).image;
      _decoded.add(image);
      return image;
    }
    if (path != null) return _images.network(AppScope.read(context).publicImageUrl(path));
    return null;
  }

  Future<(CardData, CardData)> _load() async {
    final state = AppScope.read(context);
    final fallback = await _images.asset(kDefaultCardBackground);
    final logo = await cardLogo(state, _images);
    final athleteBg = await _template(widget.athleteTemplate, widget.athleteTemplatePath);
    final coachBg = await _template(widget.coachTemplate, widget.coachTemplatePath);
    final title = widget.title.trim().isEmpty ? 'Giải vô địch các câu lạc bộ' : widget.title.trim();
    final qr = cardLink('MAU000000000');
    return (
      CardData(
        title: title,
        official: false,
        role: 'Vận động viên',
        fullName: 'Nguyễn Văn A',
        birthYear: 2010,
        club: 'CLB Karate mẫu',
        categories: widget.categories.isEmpty ? const ['Kata cá nhân nam', 'Kumite cá nhân nam -55kg'] : widget.categories.take(4).toList(),
        qrData: qr,
        background: athleteBg ?? fallback,
        customTemplate: athleteBg != null,
        logo: athleteBg != null ? null : logo,
      ),
      CardData(
        title: title,
        official: true,
        role: 'Huấn luyện viên',
        fullName: 'Trần Thị B',
        birthYear: 1990,
        club: 'CLB Karate mẫu',
        qrData: qr,
        background: coachBg ?? fallback,
        customTemplate: coachBg != null,
        logo: coachBg != null ? null : logo,
      ),
    );
  }

  Widget _slider(String label, double value, double min, double max, ValueChanged<double> onChanged) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: Text(label, style: AppTextStyle.label)),
            Text('${value.toStringAsFixed(0)} mm', style: AppTextStyle.small.copyWith(color: UIColor.ink)),
          ]),
          Slider(value: value.clamp(min, max), min: min, max: max, divisions: (max - min).round(), onChanged: onChanged),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final l = _layout;
    final controls = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text(
        'Thẻ A6 cao 148 mm. Kéo để đặt vùng ảnh và thông tin vào phần trống của phôi; chữ tự co cho vừa.',
        style: AppTextStyle.small,
      ),
      const SizedBox(height: 10),
      _slider('Mép trên vùng thông tin', l.infoTop, 10, 70, (v) {
        setState(() => _layout = l.copyWith(
              infoTop: v,
              infoBottom: l.infoBottom - v < CardLayout.minInfoHeight ? v + CardLayout.minInfoHeight : null,
            ));
      }),
      _slider('Mép dưới vùng thông tin', l.infoBottom, 90, 145, (v) {
        setState(() => _layout = l.copyWith(
              infoBottom: v,
              infoTop: v - l.infoTop < CardLayout.minInfoHeight ? v - CardLayout.minInfoHeight : null,
            ));
      }),
      _slider('Lề hai bên', l.margin, 2, 15, (v) => setState(() => _layout = l.copyWith(margin: v))),
      _slider('Cỡ mã QR', l.qrSize, 14, 28, (v) => setState(() => _layout = l.copyWith(qrSize: v))),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: l.qrTopRight,
        title: Text('Mã QR ở góc trên bên phải', style: AppTextStyle.label),
        subtitle: Text('Tắt: mã QR nằm trong vùng thông tin.', style: AppTextStyle.small),
        onChanged: (v) => setState(() => _layout = l.copyWith(qrTopRight: v)),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: AppOutlineButton(
          label: 'Về bố cục mặc định',
          icon: Icons.restart_alt_rounded,
          compact: true,
          onPressed: () => setState(() => _layout = CardLayout.standard),
        ),
      ),
    ]);
    final preview = FutureBuilder<(CardData, CardData)>(
      future: _samples,
      builder: (context, snap) {
        final data = snap.data;
        if (data == null) {
          return const SizedBox(height: 300, child: Center(child: CircularProgressIndicator()));
        }
        return LayoutBuilder(builder: (context, box) {
          final w = ((box.maxWidth - 12) / 2).clamp(120.0, 260.0);
          return Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
            CardView(data: data.$1.withLayout(_layout), width: w),
            CardView(data: data.$2.withLayout(_layout), width: w),
          ]);
        });
      },
    );
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return AppDialog(
      title: 'Vùng thông tin trên thẻ',
      subtitle: 'Áp dụng cho thẻ vận động viên và thẻ cán bộ của giải này.',
      maxWidth: 980,
      body: wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 330, child: controls),
              const SizedBox(width: 20),
              Expanded(child: preview),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [preview, const SizedBox(height: 16), controls]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(label: 'Dùng bố cục này', icon: Icons.check_rounded, onPressed: () => Navigator.of(context).pop(_layout)),
      ],
    );
  }
}
