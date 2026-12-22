import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

/// One tab of a [TabStrip]: its value, icon and label.
typedef TabItem = (String value, IconData icon, String label);

/// Tabs in a grey box, like the admin page's: the chosen one white and raised. They wrap onto
/// more lines on narrow screens instead of scrolling sideways. Each tab has the key
/// `<keyPrefix>:<value>`.
class TabStrip extends StatelessWidget {
  final List<TabItem> tabs;
  final String selected;
  final ValueChanged<String> onSelect;
  final String keyPrefix;

  const TabStrip({super.key, required this.tabs, required this.selected, required this.onSelect, required this.keyPrefix});

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(12)),
      child: Wrap(spacing: 2, runSpacing: 2, children: [
        for (final (value, icon, label) in tabs)
          Material(
            key: ValueKey('$keyPrefix:$value'),
            color: value == selected ? UIColor.white : UIColor.transparent,
            elevation: value == selected ? 1 : 0,
            shadowColor: UIColor.shadow,
            borderRadius: BorderRadius.circular(9),
            child: InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: () => onSelect(value),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: phone ? 11 : 14, vertical: phone ? 9 : 10),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 17, color: value == selected ? UIColor.red : UIColor.iconMuted),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(label, style: AppTextStyle.label.copyWith(color: value == selected ? UIColor.ink : UIColor.textMuted)),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}
