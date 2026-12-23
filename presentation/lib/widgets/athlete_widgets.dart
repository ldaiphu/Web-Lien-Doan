import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/belt.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

Color medalColor(Medal m) => switch (m) {
      Medal.gold => UIColor.medalGold,
      Medal.silver => UIColor.medalSilver,
      Medal.bronze => UIColor.medalBronze,
      Medal.merit => UIColor.medalMerit,
      Medal.participation => UIColor.iconMuted,
    };

/// Small medal icon in the medal color.
class MedalDot extends StatelessWidget {
  final Medal medal;
  final double size;

  const MedalDot(this.medal, {super.key, this.size = 15});

  @override
  Widget build(BuildContext context) => Icon(Icons.military_tech_rounded, size: size, color: medalColor(medal));
}

/// Belt rank with a small belt-colored knot, e.g. "▬ Đai nâu 1 Kyu".
class BeltBadge extends StatelessWidget {
  final String? rank;

  /// Light text, for dark backgrounds.
  final bool onDark;

  const BeltBadge(this.rank, {super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final color = beltColor(rank);
    final text = (rank?.trim().isEmpty ?? true) ? 'Chưa có cấp đai' : rank!.trim();
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 4, 10, 4),
      decoration: BoxDecoration(
        color: onDark ? UIColor.white.withValues(alpha: 0.12) : UIColor.iconBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        BeltKnot(color: color, size: 14),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.pill.copyWith(color: onDark ? UIColor.white : UIColor.textLabel),
          ),
        ),
      ]),
    );
  }
}

/// A tiny belt: a band with a knot, painted in the belt color.
class BeltKnot extends StatelessWidget {
  final Color color;
  final double size;

  const BeltKnot({super.key, required this.color, this.size = 14});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size * 1.5,
        height: size,
        child: CustomPaint(painter: _BeltPainter(color)),
      );
}

class _BeltPainter extends CustomPainter {
  final Color color;

  _BeltPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    final edge = Paint()
      ..color = color == UIColor.beltWhite || color == UIColor.beltNone ? UIColor.dashed : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final h = size.height;
    final band = RRect.fromRectAndRadius(Rect.fromLTWH(0, h * 0.3, size.width, h * 0.36), Radius.circular(h * 0.1));
    canvas.drawRRect(band, fill);
    canvas.drawRRect(band, edge);
    // The two hanging ends of the knot.
    for (final dir in [-1.0, 1.0]) {
      final x = size.width / 2;
      final tail = Path()
        ..moveTo(x, h * 0.48)
        ..lineTo(x + dir * h * 0.42, h)
        ..lineTo(x + dir * h * 0.12, h)
        ..close();
      canvas.drawPath(tail, fill);
      canvas.drawPath(tail, edge);
    }
    final knot = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(size.width / 2, h * 0.48), width: h * 0.5, height: h * 0.5),
      Radius.circular(h * 0.12),
    );
    canvas.drawRRect(knot, fill);
    canvas.drawRRect(knot, edge);
  }

  @override
  bool shouldRepaint(_BeltPainter old) => old.color != color;
}

/// Portrait framed like an ID photo, with a belt-colored band along its bottom edge.
class FramedPortrait extends StatelessWidget {
  final String? path;
  final String? beltRank;
  final double width;

  const FramedPortrait({super.key, required this.path, required this.beltRank, required this.width});

  @override
  Widget build(BuildContext context) {
    final height = width * 4 / 3;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(children: [
          StorageImage(path: path, width: width, height: height, radius: 0, fallback: _NoPhoto(width: width, height: height)),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(height: 7, color: beltColor(beltRank)),
          ),
        ]),
      ),
    );
  }
}

class _NoPhoto extends StatelessWidget {
  final double width;
  final double height;

  const _NoPhoto({required this.width, required this.height});

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        color: UIColor.iconBg,
        alignment: Alignment.center,
        child: Icon(Icons.person_rounded, size: width * 0.55, color: UIColor.dashed),
      );
}

/// Grid card for one athlete: portrait, name, age, club and belt.
class AthleteProfileCard extends StatelessWidget {
  final Athlete athlete;
  final double width;
  final bool showClub;
  final VoidCallback onOpen;

  /// Null for read-only roles.
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const AthleteProfileCard({
    super.key,
    required this.athlete,
    required this.width,
    required this.showClub,
    required this.onOpen,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final a = athlete;
    final medals = state.achievementsOf(a.id).where((x) => x.medal.index <= Medal.bronze.index).length;
    final meta = [a.positionLabel, '${a.birthYear} · ${ageFromBirthYear(a.birthYear)} tuổi', ?a.gender].join(' · ');
    return Material(
      color: UIColor.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen,
        child: Container(
          width: width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: UIColor.line),
          ),
          padding: const EdgeInsets.all(10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Builder(builder: (context) {
              // Card width minus padding (10 × 2) and border (1 × 2).
              final w = width - 22;
              return Stack(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Stack(children: [
                    StorageImage(path: a.portraitPath, width: w, height: w * 4 / 3, radius: 0, fallback: _NoPhoto(width: w, height: w * 4 / 3)),
                    Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 6, color: beltColor(a.beltRank))),
                  ]),
                ),
                if (a.isCertified)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Tooltip(
                      message: 'Có chứng nhận cấp đai',
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(color: UIColor.white, shape: BoxShape.circle),
                        child: const Icon(Icons.workspace_premium_rounded, size: 16, color: UIColor.red),
                      ),
                    ),
                  ),
                Positioned(
                  right: 4,
                  top: 4,
                  child: _CardMenu(onOpen: onOpen, onEdit: onEdit, onDelete: onDelete),
                ),
                if (medals > 0)
                  Positioned(
                    left: 8,
                    bottom: 14,
                    child: Tooltip(
                      message: '$medals huy chương',
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
                        decoration: BoxDecoration(color: UIColor.white, borderRadius: BorderRadius.circular(20)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.military_tech_rounded, size: 15, color: UIColor.medalGold),
                          const SizedBox(width: 3),
                          Text('$medals', style: AppTextStyle.pill.copyWith(color: UIColor.ink)),
                        ]),
                      ),
                    ),
                  ),
              ]);
            }),
            const SizedBox(height: 10),
            Text(a.fullName, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTextStyle.h3),
            const SizedBox(height: 3),
            Text(meta, style: AppTextStyle.small),
            if (showClub) Text(state.clubName(a.clubId), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.small),
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerLeft, child: BeltBadge(a.beltRank)),
          ]),
        ),
      ),
    );
  }
}

class _CardMenu extends StatelessWidget {
  final VoidCallback onOpen;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _CardMenu({required this.onOpen, this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'Thao tác',
        style: IconButton.styleFrom(backgroundColor: UIColor.white, fixedSize: const Size(30, 30), padding: EdgeInsets.zero),
        icon: const Icon(Icons.more_horiz_rounded, size: 18, color: UIColor.textLabel),
        onSelected: (v) => switch (v) {
          'view' => onOpen(),
          'edit' => onEdit?.call(),
          _ => onDelete?.call(),
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'view', child: Text('Xem hồ sơ')),
          if (onEdit != null) const PopupMenuItem(value: 'edit', child: Text('Chỉnh sửa')),
          if (onDelete != null) const PopupMenuItem(value: 'delete', child: Text('Xóa')),
        ],
      );
}

/// Full-screen view of a stored image (pinch / scroll to zoom).
Future<void> showImageViewer(BuildContext context, String path, String title) => showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: UIColor.cameraStage,
        insetPadding: const EdgeInsets.all(16),
        child: LayoutBuilder(builder: (ctx, c) {
          final w = c.maxWidth.clamp(200.0, 900.0);
          final h = (MediaQuery.sizeOf(ctx).height * 0.85).clamp(200.0, 1200.0);
          return SizedBox(
            width: w,
            height: h,
            child: Stack(children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Center(
                    child: StorageImage(path: path, width: w, height: h, fit: BoxFit.contain, radius: 0, placeholder: title),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded, color: UIColor.white),
                  style: IconButton.styleFrom(backgroundColor: UIColor.cameraDim),
                ),
              ),
            ]),
          );
        }),
      ),
    );

/// Order of a list of people ([PersonSort]): by belt or by birth year.
class PersonSortDropdown extends StatelessWidget {
  final PersonSort value;
  final ValueChanged<PersonSort> onChanged;

  const PersonSortDropdown({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => AppDropdown<PersonSort>(
        value: value,
        items: [for (final s in PersonSort.values) (s, s.label)],
        onChanged: (v) => onChanged(v ?? value),
      );
}
