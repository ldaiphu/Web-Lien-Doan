import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

/// One step of a form in steps: its number and name, a tick once the step is complete; tapping it
/// opens the step.
class StepChip extends StatelessWidget {
  final int number;
  final String label;
  final bool current;

  /// Everything the step needs is filled in.
  final bool done;
  final VoidCallback? onTap;

  const StepChip({super.key, required this.number, required this.label, required this.current, required this.done, this.onTap});

  @override
  Widget build(BuildContext context) {
    final fg = current ? UIColor.white : UIColor.ink;
    return Material(
      color: current ? UIColor.red : UIColor.white,
      shape: StadiumBorder(side: BorderSide(color: current ? UIColor.red : UIColor.fieldLine)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: current ? UIColor.white : (done ? UIColor.success : UIColor.iconBg),
              ),
              child: done && !current
                  ? const Icon(Icons.check_rounded, size: 14, color: UIColor.white)
                  : Text('$number', style: AppTextStyle.label.copyWith(fontSize: 11, color: current ? UIColor.red : UIColor.ink)),
            ),
            const SizedBox(width: 6),
            Text(label, style: AppTextStyle.label.copyWith(color: fg)),
          ]),
        ),
      ),
    );
  }
}
