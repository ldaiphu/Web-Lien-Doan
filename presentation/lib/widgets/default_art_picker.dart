import 'package:flutter/material.dart';
import 'package:presentation/utils/default_art.dart';
import 'package:ui_kit/ui_kit.dart';

/// A row of built-in pictures to pick one from ([DefaultArt]): each a thumbnail with its name, the
/// chosen one framed in red with a tick. Keys: `<keyPrefix>:<art key>`.
class DefaultArtPicker extends StatelessWidget {
  final String title;
  final String? note;
  final List<DefaultArt> items;

  /// Stored key; empty or unknown = the first picture.
  final String? selected;
  final ValueChanged<String> onChanged;
  final String keyPrefix;
  final double thumbWidth;
  final double thumbHeight;

  const DefaultArtPicker({
    super.key,
    required this.title,
    this.note,
    required this.items,
    required this.selected,
    required this.onChanged,
    required this.keyPrefix,
    required this.thumbWidth,
    required this.thumbHeight,
  });

  @override
  Widget build(BuildContext context) {
    final chosen = pickArt(items, selected).key;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(title, style: AppTextStyle.label),
      if (note != null) ...[
        const SizedBox(height: 2),
        Text(note!, style: AppTextStyle.small),
      ],
      const SizedBox(height: 8),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final a in items) _thumb(a, a.key == chosen),
      ]),
    ]);
  }

  Widget _thumb(DefaultArt a, bool on) => Semantics(
        selected: on,
        button: true,
        label: a.label,
        child: InkWell(
          key: ValueKey('$keyPrefix:${a.key}'),
          borderRadius: BorderRadius.circular(8),
          onTap: on ? null : () => onChanged(a.key),
          child: SizedBox(
            width: thumbWidth + 6,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Stack(children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: on ? UIColor.red : UIColor.fieldLine, width: on ? 2.5 : 1),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: Image.asset(a.asset, width: thumbWidth, height: thumbHeight, fit: BoxFit.cover),
                  ),
                ),
                if (on)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      decoration: const BoxDecoration(color: UIColor.red, shape: BoxShape.circle),
                      padding: const EdgeInsets.all(2),
                      child: const Icon(Icons.check_rounded, size: 14, color: UIColor.white),
                    ),
                  ),
              ]),
              const SizedBox(height: 4),
              Text(
                a.label,
                style: on ? AppTextStyle.small.copyWith(color: UIColor.red, fontWeight: FontWeight.w600) : AppTextStyle.small,
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
            ]),
          ),
        ),
      );
}
