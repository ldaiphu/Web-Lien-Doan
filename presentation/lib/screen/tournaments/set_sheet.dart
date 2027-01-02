import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

/// A bracket drawn the way SET's draw sheets look, for the projector: a grey title bar, the first
/// round on the left (AKA red above AO blue in each bout), the later rounds and the final to the
/// right, an entrant with a bye already in the second round. Names show only once [revealed]
/// holds their line, so the draw screen can bring them in one by one.
class SetSheet extends StatelessWidget {
  final String event;
  final String category;
  final int? mat;

  /// First-round lines top to bottom: the entrant's label, null for a bye.
  final List<String?> lines;

  /// Lines whose name is shown; [hot] is the one that just came in.
  final Set<int> revealed;
  final int? hot;

  /// Where the units see the brackets on the site (a QR code in the corner), if anywhere.
  final String? qrLink;

  /// "Nội dung 3/14" under the title, while a list of draws plays.
  final String? progress;

  const SetSheet({
    super.key,
    required this.event,
    required this.category,
    this.mat,
    required this.lines,
    required this.revealed,
    this.hot,
    this.qrLink,
    this.progress,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final scale = (min(w / 1600, h / 900)).clamp(0.45, 2.0);
        final head = 62 * scale;
        return ColoredBox(
          color: UIColor.white,
          child: Padding(
            padding: EdgeInsets.all(18 * scale),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                height: head,
                padding: EdgeInsets.symmetric(horizontal: 14 * scale),
                decoration: BoxDecoration(color: UIColor.lineSoft, border: Border.all(color: UIColor.ink)),
                child: Row(children: [
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(category,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.h1.copyWith(color: UIColor.ink, fontSize: 26 * scale, height: 1.15)),
                      Text([event, ?progress].join(' · '),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.small.copyWith(color: UIColor.textBody, fontSize: 14 * scale)),
                    ]),
                  ),
                  if (mat != null)
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 6 * scale),
                      decoration: BoxDecoration(color: UIColor.ink, borderRadius: BorderRadius.circular(6 * scale)),
                      child: Text('THẢM $mat', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.white, fontSize: 20 * scale)),
                    ),
                ]),
              ),
              SizedBox(height: 14 * scale),
              Expanded(child: LayoutBuilder(builder: (context, area) => _tree(area.maxWidth, area.maxHeight, scale))),
            ]),
          ),
        );
      });

  Widget _tree(double w, double h, double scale) {
    final size = max(1, lines.length);
    final rounds = size <= 1 ? 0 : (log(size) / ln2).round();
    final qr = qrLink == null ? 0.0 : min(h * 0.3, w * 0.16);
    // the first column holds the names; the others the later rounds, then the winner
    // and, when some entrants have a bye, the second round holds names as well
    final byes = rounds >= 2 && [for (var p = 0; p < size ~/ 2; p++) (lines[2 * p] == null) != (lines[2 * p + 1] == null)].contains(true);
    final first = rounds == 0 ? w * 0.45 : w * (byes ? 0.23 : (rounds <= 2 ? 0.34 : 0.27));
    final named = byes ? 2 : 1;
    final rest = rounds == 0 ? 0.0 : (w - named * first - qr - 12 * scale) / (rounds + 1 - named);
    double x(int r) => r < named ? r * first : named * first + (r - named) * rest;
    double colW(int r) => (r < named ? first : rest) - 14 * scale;
    final unit = h / size;
    final slotH = min(unit * 0.86, 44 * scale);
    final font = (slotH * 0.5).clamp(9.0, 26.0);

    // the round-1 line that stands for each slot of round 1 and 2 (byes skip to round 2)
    final children = <Widget>[];
    void slot(int r, int j, {String? name, bool shown = false, bool hot = false, bool faint = false}) {
      final cy = (j + 0.5) * unit * (1 << r);
      final aka = j.isEven;
      final color = aka ? UIColor.scoreAka : UIColor.scoreAo;
      final soft = aka ? UIColor.akaSoft : UIColor.aoSoft;
      children.add(Positioned(
        left: x(r),
        top: cy - slotH / 2,
        width: colW(r),
        height: slotH,
        child: AnimatedContainer(
          key: ValueKey('sheet-slot:$r:$j'),
          duration: const Duration(milliseconds: 350),
          padding: EdgeInsets.symmetric(horizontal: 8 * scale),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [faint ? UIColor.white : soft, UIColor.white]),
            border: hot
                ? Border.all(color: UIColor.boardGold, width: 3 * scale)
                : Border(bottom: BorderSide(color: faint ? color.withValues(alpha: 0.35) : color, width: 1.6 * scale)),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: const Offset(0.35, -0.8), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
                child: child,
              ),
            ),
            // a long name gets smaller instead of being cut
            child: FittedBox(
              key: ValueKey('$r:$j:$shown'),
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(shown ? name ?? '' : '', maxLines: 1, style: AppTextStyle.bodyStrong.copyWith(color: UIColor.ink, fontSize: font)),
            ),
          ),
        ),
      ));
    }

    if (rounds == 0) {
      slot(0, 0, name: lines.firstOrNull, shown: revealed.contains(0), hot: hot == 0);
    } else {
      for (var p = 0; p < size ~/ 2; p++) {
        final a = lines[2 * p], b = lines[2 * p + 1];
        final bye = (a == null) != (b == null);
        for (final i in [2 * p, 2 * p + 1]) {
          slot(0, i, name: lines[i], shown: !bye && revealed.contains(i), hot: !bye && hot == i, faint: bye);
        }
        final i = a != null ? 2 * p : 2 * p + 1;
        slot(1, p, name: bye ? lines[i] : null, shown: bye && revealed.contains(i), hot: bye && hot == i);
      }
      for (var r = 2; r <= rounds; r++) {
        for (var j = 0; j < size >> r; j++) {
          slot(r, j);
        }
      }
      // "Chung kết" above the final's top box
      final finalTop = 0.5 * unit * (1 << (rounds - 1));
      children.add(Positioned(
        left: x(rounds - 1),
        top: max(0, finalTop - slotH / 2 - font * 1.9),
        child: Text('Chung kết', style: AppTextStyle.h2.copyWith(color: UIColor.ink, fontSize: font * 1.05)),
      ));
    }
    if (qrLink != null) {
      children.add(Positioned(
        right: 0,
        bottom: 0,
        width: qr,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            key: const ValueKey('sheet-qr'),
            padding: EdgeInsets.all(6 * scale),
            color: UIColor.white,
            child: AspectRatio(aspectRatio: 1, child: CustomPaint(painter: _QrPainter(qrModules(qrLink!)))),
          ),
          Text('Quét mã để xem sơ đồ trên web', textAlign: TextAlign.center, maxLines: 2, style: AppTextStyle.small.copyWith(color: UIColor.ink, fontSize: 13 * scale)),
        ]),
      ));
    }
    return Stack(children: [
      Positioned.fill(child: CustomPaint(painter: _LinesPainter(size: size, rounds: rounds, unit: unit, x: x, colW: colW, width: 1.4 * scale))),
      ...children,
    ]);
  }
}

/// The lines joining the two boxes of each bout to the box of its winner.
class _LinesPainter extends CustomPainter {
  final int size;
  final int rounds;
  final double unit;
  final double Function(int) x;
  final double Function(int) colW;
  final double width;

  _LinesPainter({required this.size, required this.rounds, required this.unit, required this.x, required this.colW, required this.width});

  @override
  void paint(Canvas canvas, Size s) {
    final pen = Paint()
      ..color = UIColor.ink
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    for (var r = 0; r < rounds; r++) {
      final step = unit * (1 << r);
      final right = x(r) + colW(r);
      final next = x(r + 1);
      for (var j = 0; j < size >> (r + 1); j++) {
        final y1 = (2 * j + 0.5) * step, y2 = (2 * j + 1.5) * step;
        final mid = (y1 + y2) / 2;
        final elbow = right + (next - right) / 2;
        canvas.drawLine(Offset(right, y1), Offset(elbow, y1), pen);
        canvas.drawLine(Offset(right, y2), Offset(elbow, y2), pen);
        canvas.drawLine(Offset(elbow, y1), Offset(elbow, y2), pen);
        canvas.drawLine(Offset(elbow, mid), Offset(next, mid), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) => old.size != size || old.unit != unit || old.width != width;
}

class _QrPainter extends CustomPainter {
  final List<List<bool>> modules;

  _QrPainter(this.modules);

  @override
  void paint(Canvas canvas, Size s) {
    final cell = s.width / modules.length;
    final dark = Paint()
      ..color = UIColor.ink
      ..isAntiAlias = false;
    for (final (r, row) in modules.indexed) {
      for (final (c, on) in row.indexed) {
        if (on) canvas.drawRect(Rect.fromLTWH(c * cell, r * cell, cell + 0.5, cell + 0.5), dark);
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.modules != modules;
}
