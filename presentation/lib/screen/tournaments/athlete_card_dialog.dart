import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// 9.5 × 13.5 cm athlete card at 96 dpi (1 cm ≈ 37.8 px).
const double _cardW = 359;
const double _cardH = 510;

/// Emblem position on athlete_card_bg.png (627 × 799 px), as fractions of the card.
const double _logoCenterX = 125.75 / 627;
const double _logoCenterY = 119.75 / 799;
const double _logoSize = 88;

/// Shows the printable athlete (VĐV) or coach (HLV) card for one person's registrations
/// in a tournament, on the tournament's own card template when the federation uploaded one.
Future<void> showAthleteCard(BuildContext context, List<Registration> group) =>
    showDialog(context: context, builder: (_) => _AthleteCardDialog(group: group));

class _AthleteCardDialog extends StatefulWidget {
  final List<Registration> group;

  const _AthleteCardDialog({required this.group});

  @override
  State<_AthleteCardDialog> createState() => _AthleteCardDialogState();
}

class _AthleteCardDialogState extends State<_AthleteCardDialog> {
  final _boundary = GlobalKey();
  bool _busy = false;

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final render = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final name = widget.group.first.fullName.trim().replaceAll(RegExp(r'\s+'), '_');
      final kind = widget.group.first.isCoach ? 'hlv' : 'vdv';
      downloadBytes(png!.buffer.asUint8List(), 'the_${kind}_$name.png', 'image/png');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không thể tạo ảnh thẻ. Vui lòng thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final first = widget.group.first;
    final photo = widget.group.map((r) => r.portraitPath).whereType<String>().firstOrNull ??
        state.athleteById(first.athleteId)?.portraitPath;
    final coach = first.isCoach;
    final tournament = state.tournamentById(first.tournamentId);
    final template = coach ? tournament?.coachCardPath : tournament?.athleteCardPath;
    final categories = {for (final r in widget.group) coach ? r.category : (tournament?.categoryLabel(r.category) ?? r.category)}
        .join(', ');
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$label: ', style: AppTextStyle.cardStrong),
            TextSpan(text: value, style: AppTextStyle.card),
          ])),
        );

    final card = RepaintBoundary(
      key: _boundary,
      child: SizedBox(
        width: _cardW,
        height: _cardH,
        child: Stack(children: [
          const Positioned.fill(child: ColoredBox(color: UIColor.cardBg)),
          if (template != null)
            Positioned.fill(
              child: Image.network(
                state.publicImageUrl(template),
                fit: BoxFit.fill,
                errorBuilder: (_, _, _) => Image.asset('assets/images/athlete_card_bg.png', fit: BoxFit.fill),
              ),
            )
          else ...[
            Positioned.fill(child: Image.asset('assets/images/athlete_card_bg.png', fit: BoxFit.fill)),
            // The background carries a redrawn emblem; cover it with the official one, kept round
            // (the background is stretched to the card ratio, so its own badge is slightly oval).
            Positioned(
              left: _cardW * _logoCenterX - _logoSize / 2,
              top: _cardH * _logoCenterY - _logoSize / 2,
              child: const FederationLogo(size: _logoSize),
            ),
            // The default background says "VẬN ĐỘNG VIÊN"; coaches get their own label over it.
            if (coach)
              Positioned(
                left: _cardW * 0.08,
                right: _cardW * 0.08,
                top: _cardH * 0.845,
                height: _cardH * 0.085,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: UIColor.white, borderRadius: BorderRadius.circular(10)),
                  child: Text('HUẤN LUYỆN VIÊN', style: AppTextStyle.banner.copyWith(fontSize: 24, color: UIColor.red)),
                ),
              ),
          ],
          Positioned(
            left: _cardW * 0.07,
            right: _cardW * 0.07,
            top: _cardH * 0.29 + 28,
            bottom: _cardH * 0.15,
            child: Column(children: [
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: UIColor.white, width: 2),
                  boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 12, offset: Offset(0, 3))],
                ),
                child: StorageImage(path: photo, width: 91, height: 121, placeholder: 'Chưa có\nảnh 3×4', radius: 0),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(color: UIColor.cardInfoBg, borderRadius: BorderRadius.circular(8)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  row('Họ và tên', first.fullName),
                  row('Năm sinh', '${first.birthYear}'),
                  row('Đơn vị', state.clubName(first.clubId)),
                  row(coach ? 'Chức danh' : 'Nội dung', categories),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );

    return AppDialog(
      title: coach ? 'Thẻ huấn luyện viên' : 'Thẻ vận động viên',
      subtitle: tournament?.name,
      maxWidth: 470,
      body: Column(children: [
        FittedBox(child: card),
        const SizedBox(height: 12),
        Text('Kích thước in: 9,5 × 13,5 cm. Tải ảnh PNG rồi in ở khổ giấy tương ứng.', style: AppTextStyle.small, textAlign: TextAlign.center),
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppButton(label: 'Tải ảnh thẻ (PNG)', icon: Icons.download_rounded, loading: _busy, onPressed: _download),
      ],
    );
  }
}
