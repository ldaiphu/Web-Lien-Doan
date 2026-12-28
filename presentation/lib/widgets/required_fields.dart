import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

/// The fields a form cannot do without, in one box: amber with what is still missing, green once
/// everything is there. [fields] pairs each name with whether it is filled in.
class RequiredBox extends StatelessWidget {
  final List<(String, bool)> fields;
  final Widget child;

  const RequiredBox({super.key, required this.fields, required this.child});

  @override
  Widget build(BuildContext context) {
    final missing = [for (final (name, ok) in fields) if (!ok) name];
    final done = missing.isEmpty;
    final color = done ? UIColor.success : UIColor.deadlineText;
    return Container(
      decoration: BoxDecoration(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: done ? UIColor.success : UIColor.deadlineLine, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: done ? UIColor.successSoft : UIColor.deadlineBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(10.5)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(done ? Icons.check_circle_rounded : Icons.edit_note_rounded, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                done ? 'Đã đủ phần bắt buộc' : 'Cần điền: ${missing.join(', ')}',
                key: const ValueKey('required-box'),
                style: AppTextStyle.bodyStrong.copyWith(color: color),
              ),
            ),
          ]),
        ),
        Padding(padding: const EdgeInsets.all(14), child: child),
      ]),
    );
  }
}

/// The optional part of a form, folded until it is opened.
class OptionalSection extends StatelessWidget {
  final String title;
  final String? note;
  final bool open;
  final VoidCallback onToggle;
  final List<Widget> children;

  /// Key of the line that opens and folds it.
  final Key? toggleKey;

  const OptionalSection({
    super.key,
    required this.title,
    this.note,
    required this.open,
    required this.onToggle,
    required this.children,
    this.toggleKey,
  });

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Material(
          color: UIColor.surfaceSoft,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: UIColor.line)),
          child: InkWell(
            key: toggleKey,
            borderRadius: BorderRadius.circular(10),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: AppTextStyle.bodyStrong),
                    if (note != null) Text(note!, style: AppTextStyle.small),
                  ]),
                ),
                Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: UIColor.textMuted),
              ]),
            ),
          ),
        ),
        if (open) ...[const SizedBox(height: 14), ...children],
      ]);
}

/// What to do next, in amber: a request, not an error.
class NextStepNote extends StatelessWidget {
  final String message;

  const NextStepNote(this.message, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: UIColor.deadlineBg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: UIColor.deadlineLine),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: UIColor.deadlineText),
          const SizedBox(width: 9),
          Expanded(child: Text(message, style: AppTextStyle.body)),
        ]),
      );
}
