import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

// Pieces shared by the admin lists ("CLB & tài khoản").

/// Search box and filter chips above a list. A chip with nothing to show is left out, except
/// the first ("Tất cả") and the one chosen.
class AdminListTools<T> extends StatelessWidget {
  final TextEditingController search;
  final String hint;
  final List<(T, String, int)> filters;
  final T selected;
  final ValueChanged<T> onFilter;
  final VoidCallback onSearch;

  const AdminListTools({
    super.key,
    required this.search,
    required this.hint,
    required this.filters,
    required this.selected,
    required this.onFilter,
    required this.onSearch,
  });

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
          width: isPhone(context) ? double.infinity : 300,
          child: AppTextField(controller: search, hint: hint, prefixIcon: Icons.search_rounded, onChanged: (_) => onSearch()),
        ),
        for (final (i, (value, label, count)) in filters.indexed)
          if (i == 0 || count > 0 || value == selected)
            ChoiceChip(
              label: Text(
                '$label ($count)',
                style: AppTextStyle.label.copyWith(color: value == selected ? UIColor.white : UIColor.textLabel),
              ),
              selected: value == selected,
              showCheckmark: false,
              selectedColor: UIColor.ink,
              backgroundColor: UIColor.white,
              side: const BorderSide(color: UIColor.line),
              onSelected: (_) => onFilter(value),
            ),
      ]);
}

/// One bordered row: details on the left, buttons on the right (below them on narrow screens).
class AdminListRow extends StatelessWidget {
  final Widget info;
  final Widget actions;

  const AdminListRow({super.key, required this.info, required this.actions});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 9),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
        child: LayoutBuilder(
          builder: (context, c) => c.maxWidth < 560
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [info, const SizedBox(height: 10), actions])
              : Row(children: [Expanded(child: info), const SizedBox(width: 12), actions]),
        ),
      );
}

/// "⋯" button holding a row's less frequent actions: (label, icon, action, danger).
class AdminMoreMenu extends StatelessWidget {
  final List<(String, IconData, VoidCallback, bool)> items;

  const AdminMoreMenu({super.key, required this.items});

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
        tooltip: 'Thêm thao tác',
        color: UIColor.white,
        elevation: 4,
        shadowColor: UIColor.shadow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: UIColor.line)),
        style: IconButton.styleFrom(
          backgroundColor: UIColor.white,
          fixedSize: const Size(34, 34),
          padding: EdgeInsets.zero,
          side: const BorderSide(color: UIColor.line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        icon: const Icon(Icons.more_horiz_rounded, size: 18, color: UIColor.textLabel),
        onSelected: (i) => items[i].$3(),
        itemBuilder: (_) => [
          for (final (i, (label, icon, _, danger)) in items.indexed)
            PopupMenuItem(
              key: ValueKey('menu:$label'),
              value: i,
              child: Row(children: [
                Icon(icon, size: 17, color: danger ? UIColor.redText : UIColor.iconMuted),
                const SizedBox(width: 10),
                // Flexible: a menu is at most 280 px wide, so a long label wraps.
                Flexible(child: Text(label, style: danger ? AppTextStyle.body.copyWith(color: UIColor.redText) : AppTextStyle.body)),
              ]),
            ),
        ],
      );
}
