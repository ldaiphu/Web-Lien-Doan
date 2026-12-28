import 'package:flutter/material.dart';
import 'package:ui_kit/src/colors.dart';
import 'package:ui_kit/src/responsive.dart';
import 'package:ui_kit/src/text_style.dart';

// ------------------------------------------------------------------ surfaces

/// Tells the widgets below whether they sit straight on a dark page background, so headers and
/// empty states turn light by themselves. [AppPanel] resets it: its content is on white.
class AppBackdrop extends InheritedWidget {
  final bool dark;

  const AppBackdrop({super.key, required this.dark, required super.child});

  static bool isDark(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppBackdrop>()?.dark ?? false;

  @override
  bool updateShouldNotify(AppBackdrop oldWidget) => oldWidget.dark != dark;
}

/// White rounded panel with a thin border and soft shadow.
class AppPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const AppPanel({super.key, required this.child, this.padding = const EdgeInsets.all(20)});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: UIColor.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: UIColor.line),
          boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 18, offset: Offset(0, 5))],
        ),
        child: AppBackdrop(dark: false, child: child),
      );
}

/// Eyebrow + big title + optional subtitle, with an optional trailing action.
class AppPageHeader extends StatelessWidget {
  final String? eyebrow;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  /// Light text, for a dark page background (also when an [AppBackdrop] above says it is dark).
  final bool onDark;

  const AppPageHeader({super.key, this.eyebrow, required this.title, this.subtitle, this.trailing, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final onDark = this.onDark || AppBackdrop.isDark(context);
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (eyebrow != null) ...[
        Text(eyebrow!.toUpperCase(), style: onDark ? AppTextStyle.eyebrow.copyWith(color: UIColor.onDarkMuted) : AppTextStyle.eyebrow),
        const SizedBox(height: 8),
      ],
      Text(title, style: AppTextStyle.h1.copyWith(fontSize: isPhone(context) ? 24 : 30, color: onDark ? UIColor.onDark : null)),
      if (subtitle != null) ...[
        const SizedBox(height: 10),
        Text(subtitle!, style: onDark ? AppTextStyle.muted.copyWith(color: UIColor.onDarkMuted) : AppTextStyle.muted),
      ],
    ]);
    if (trailing == null) return text;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 16,
      runSpacing: 14,
      children: [text, trailing!],
    );
  }
}

/// Section title + note, with an optional trailing widget (filter, button).
class AppSectionHeader extends StatelessWidget {
  final String title;
  final String? note;
  final Widget? trailing;

  /// Defaults to [AppTextStyle.h2].
  final TextStyle? titleStyle;

  /// Light text, for a dark page background (also when an [AppBackdrop] above says it is dark).
  final bool onDark;

  const AppSectionHeader({super.key, required this.title, this.note, this.trailing, this.titleStyle, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final onDark = this.onDark || AppBackdrop.isDark(context);
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(title, style: onDark ? (titleStyle ?? AppTextStyle.h2).copyWith(color: UIColor.onDark) : (titleStyle ?? AppTextStyle.h2)),
      if (note != null) ...[
        const SizedBox(height: 5),
        Text(note!, style: onDark ? AppTextStyle.small.copyWith(color: UIColor.onDarkMuted) : AppTextStyle.small),
      ],
    ]);
    if (trailing == null) return text;
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 560) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [text, const SizedBox(height: 12), trailing!]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: text),
        const SizedBox(width: 16),
        trailing!,
      ]);
    });
  }
}

// ------------------------------------------------------------------ stats

/// Rounded square icon badge (stat cards, empty states).
class AppIconBadge extends StatelessWidget {
  final IconData icon;
  final bool red;
  final double size;

  const AppIconBadge(this.icon, {super.key, this.red = false, this.size = 34});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: red ? UIColor.redSoft : UIColor.iconBg,
          borderRadius: BorderRadius.circular(size * 0.27),
        ),
        child: Icon(icon, size: size * 0.5, color: red ? UIColor.red : UIColor.iconFg),
      );
}

/// White card with a label, an icon and a big value.
class AppStatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool red;
  final String? caption;

  /// Shows [value] as a title rather than a big number (e.g. a tournament name).
  final bool textValue;

  const AppStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.red = false,
    this.caption,
    this.textValue = false,
  });

  @override
  Widget build(BuildContext context) => AppPanel(
        padding: const EdgeInsets.fromLTRB(22, 21, 22, 21),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 88),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, style: AppTextStyle.statLabel)),
              AppIconBadge(icon, red: red),
            ]),
            const SizedBox(height: 14),
            Text(value, style: textValue ? AppTextStyle.statText : AppTextStyle.statValue),
            if (caption != null) Text(caption!, style: AppTextStyle.small),
          ]),
        ),
      );
}

/// A row of [AppStatCard]s; on phones the figures share one low panel instead of stacking
/// a tall card each.
class AppStatRow extends StatelessWidget {
  final List<AppStatCard> stats;

  const AppStatRow({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    if (!isPhone(context)) return ResponsiveGrid(columns: stats.length, children: stats);
    return AppPanel(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, s) in stats.indexed) ...[
            if (i > 0) const VerticalDivider(width: 1, thickness: 1, color: UIColor.line),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(children: [
                  Icon(s.icon, size: 18, color: s.red ? UIColor.red : UIColor.iconFg),
                  const SizedBox(height: 4),
                  Text(
                    s.value,
                    textAlign: TextAlign.center,
                    maxLines: s.textValue ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: s.textValue ? AppTextStyle.statText.copyWith(fontSize: 14) : AppTextStyle.statValue.copyWith(fontSize: 22),
                  ),
                  const SizedBox(height: 2),
                  Text(s.label, textAlign: TextAlign.center, style: AppTextStyle.statLabel),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ buttons

/// Red filled button (primary action).
class AppButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool loading;
  final bool expand;

  const AppButton({super.key, required this.label, this.icon, this.onPressed, this.loading = false, this.expand = false});

  @override
  Widget build(BuildContext context) {
    final child = Row(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (loading)
        const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: UIColor.white))
      else if (icon != null)
        Icon(icon, size: 17, color: UIColor.white),
      if (loading || icon != null) const SizedBox(width: 9),
      Flexible(child: Text(label, style: AppTextStyle.button, overflow: TextOverflow.ellipsis)),
    ]);
    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: UIColor.red,
        disabledBackgroundColor: UIColor.red.withValues(alpha: 0.55),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        elevation: 0,
      ).copyWith(overlayColor: const WidgetStatePropertyAll(UIColor.redDark)),
      child: child,
    );
  }
}

/// White outlined button (secondary action).
class AppOutlineButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool danger;
  final bool loading;
  final bool compact;

  const AppOutlineButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.danger = false,
    this.loading = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger ? UIColor.red : UIColor.textBody;
    return OutlinedButton(
      onPressed: loading ? null : onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: UIColor.white,
        foregroundColor: color,
        side: BorderSide(color: danger ? UIColor.redLine : UIColor.inputLine),
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 9)
            : const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
        minimumSize: Size.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (loading)
          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: color))
        else if (icon != null)
          Icon(icon, size: compact ? 14 : 16, color: color),
        if (loading || icon != null) const SizedBox(width: 7),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.buttonOutline.copyWith(color: color, fontSize: compact ? 11.5 : 13),
          ),
        ),
      ]),
    );
  }
}

/// Small square icon button used in table rows.
class AppIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const AppIconButton({super.key, required this.icon, required this.tooltip, this.onPressed});

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, size: 16),
        color: UIColor.iconMuted,
        hoverColor: UIColor.redSoft,
        highlightColor: UIColor.redSoft,
        style: IconButton.styleFrom(
          minimumSize: const Size(32, 32),
          fixedSize: const Size(32, 32),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ).copyWith(
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.hovered) ? UIColor.red : UIColor.iconMuted,
          ),
        ),
      );
}

// ------------------------------------------------------------------ inputs

/// Theme for fields built without [appInputDecoration]: the same thin visible frame.
InputDecorationTheme appInputTheme() {
  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
  return InputDecorationTheme(
    isDense: true,
    filled: true,
    fillColor: UIColor.white,
    hintStyle: AppTextStyle.hint,
    border: border(UIColor.fieldLine),
    enabledBorder: border(UIColor.fieldLine),
    focusedBorder: border(UIColor.red, 1.4),
    errorBorder: border(UIColor.red),
    focusedErrorBorder: border(UIColor.red, 1.4),
    disabledBorder: border(UIColor.fieldLineDisabled),
  );
}

/// Shared input decoration (thin border, red focus ring).
InputDecoration appInputDecoration({String? hint, IconData? prefixIcon, String? helper}) {
  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
  return InputDecoration(
    hintText: hint,
    hintStyle: AppTextStyle.hint,
    helperText: helper,
    helperStyle: AppTextStyle.small,
    helperMaxLines: 3,
    isDense: true,
    filled: true,
    fillColor: UIColor.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 17, color: UIColor.iconMuted),
    prefixIconConstraints: const BoxConstraints(minWidth: 40),
    border: border(UIColor.fieldLine),
    enabledBorder: border(UIColor.fieldLine),
    focusedBorder: border(UIColor.red, 1.4),
    errorBorder: border(UIColor.red),
    focusedErrorBorder: border(UIColor.red, 1.4),
    disabledBorder: border(UIColor.fieldLineDisabled),
    errorStyle: AppTextStyle.small.copyWith(color: UIColor.redText),
  );
}

/// Label above a form control.
class AppField extends StatelessWidget {
  final String label;
  final Widget child;

  const AppField({super.key, required this.label, required this.child});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        // a field straight on a dark page background gets a light label
        AppFieldLabel(label),
        const SizedBox(height: 7),
        child,
      ]);
}

/// The label of a field; the "*" of a required one stands out in red.
class AppFieldLabel extends StatelessWidget {
  final String label;

  const AppFieldLabel(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final style = AppBackdrop.isDark(context) ? AppTextStyle.label.copyWith(color: UIColor.onDark) : AppTextStyle.label;
    final star = label.indexOf(' *');
    if (star < 0) return Text(label, style: style);
    return Text.rich(TextSpan(style: style, children: [
      TextSpan(text: label.substring(0, star)),
      TextSpan(
        text: ' *',
        style: style.copyWith(color: UIColor.red, fontWeight: FontWeight.w800, fontSize: (style.fontSize ?? 12) + 3, height: 1),
      ),
      TextSpan(text: label.substring(star + 2)),
    ]));
  }
}

/// Labelled text input.
class AppTextField extends StatelessWidget {
  final String? label;
  final TextEditingController controller;
  final String? hint;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final bool obscure;
  final int? maxLength;
  final bool enabled;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final List<String>? autofillHints;

  /// More than 1 for a multi-line field.
  final int maxLines;

  const AppTextField({
    super.key,
    this.label,
    required this.controller,
    this.hint,
    this.prefixIcon,
    this.keyboardType,
    this.obscure = false,
    this.maxLength,
    this.enabled = true,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.autofillHints,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final field = TextFormField(
      controller: controller,
      style: AppTextStyle.input,
      keyboardType: keyboardType,
      obscureText: obscure,
      maxLength: maxLength,
      maxLines: obscure ? 1 : maxLines,
      minLines: 1,
      enabled: enabled,
      validator: validator,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      autofillHints: autofillHints,
      buildCounter: (_, {required currentLength, required isFocused, required maxLength}) => null,
      decoration: appInputDecoration(hint: hint, prefixIcon: prefixIcon),
    );
    return label == null ? field : AppField(label: label!, child: field);
  }
}

/// Labelled dropdown. [items] maps value → display text.
class AppDropdown<T> extends StatelessWidget {
  final String? label;
  final T? value;
  final List<(T, String)> items;
  final String? hint;
  final ValueChanged<T?>? onChanged;
  final String? Function(T?)? validator;

  const AppDropdown({
    super.key,
    this.label,
    required this.value,
    required this.items,
    this.hint,
    this.onChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = items.any((e) => e.$1 == value);
    final field = DropdownButtonFormField<T>(
      initialValue: hasValue ? value : null,
      key: ValueKey(Object.hash(value, items.length)),
      isExpanded: true,
      validator: validator,
      onChanged: onChanged,
      style: AppTextStyle.input,
      borderRadius: BorderRadius.circular(10),
      dropdownColor: UIColor.white,
      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 19, color: UIColor.textMuted),
      hint: hint == null ? null : Text(hint!, style: AppTextStyle.hint, overflow: TextOverflow.ellipsis),
      decoration: appInputDecoration(),
      items: [
        for (final (v, text) in items)
          DropdownMenuItem<T>(value: v, child: Text(text, overflow: TextOverflow.ellipsis)),
      ],
    );
    return label == null ? field : AppField(label: label!, child: field);
  }
}

// ------------------------------------------------------------------ feedback

/// Green pill (belt rank, status).
class AppPill extends StatelessWidget {
  final String text;
  final bool red;

  const AppPill(this.text, {super.key, this.red = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: red ? UIColor.redSoft : UIColor.successSoft,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text, style: AppTextStyle.pill.copyWith(color: red ? UIColor.red : null)),
      );
}

/// Inline success / error banner.
class AppNotice extends StatelessWidget {
  final String message;
  final bool error;
  final VoidCallback? onClose;

  const AppNotice(this.message, {super.key, this.error = false, this.onClose});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        decoration: BoxDecoration(
          color: error ? UIColor.redSoft : UIColor.successSoft,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(children: [
          Expanded(
            child: Text(message,
                style: AppTextStyle.muted.copyWith(color: error ? UIColor.redText : UIColor.success)),
          ),
          if (onClose != null)
            InkWell(
              onTap: onClose,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close_rounded, size: 16, color: error ? UIColor.redText : UIColor.success),
              ),
            ),
        ]),
      );
}

/// Centered icon + title + text for empty lists.
class AppEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  /// White text, on a dark background.
  final bool light;

  const AppEmptyState({super.key, required this.icon, required this.title, required this.message, this.light = false});

  @override
  Widget build(BuildContext context) {
    final light = this.light || AppBackdrop.isDark(context);
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
        child: Column(children: [
          AppIconBadge(icon, size: 52),
          const SizedBox(height: 14),
          Text(
            title,
            style: light ? AppTextStyle.bodyStrong.copyWith(color: UIColor.white) : AppTextStyle.bodyStrong,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: light ? AppTextStyle.muted.copyWith(color: UIColor.sidebarText) : AppTextStyle.muted,
            textAlign: TextAlign.center,
          ),
        ]),
      );
  }
}

/// Grey box with dashed-looking border, used where an image is missing.
class AppImagePlaceholder extends StatelessWidget {
  final double width;
  final double height;
  final String text;

  const AppImagePlaceholder({super.key, required this.width, required this.height, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: UIColor.white,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: UIColor.dashed),
        ),
        child: Text(text, style: AppTextStyle.small, textAlign: TextAlign.center),
      );
}

// ------------------------------------------------------------------ table

/// Simple data table that scrolls horizontally when narrower than [minWidth].
class AppTable extends StatelessWidget {
  final List<String> columns;
  final List<List<Widget>> rows;
  final double minWidth;
  final Map<int, TableColumnWidth>? columnWidths;

  const AppTable({super.key, required this.columns, required this.rows, this.minWidth = 800, this.columnWidths});

  @override
  Widget build(BuildContext context) {
    Widget cell(Widget child, {bool header = false}) => Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: header ? 14 : 12),
          child: child,
        );
    return LayoutBuilder(builder: (context, c) {
      final width = c.maxWidth < minWidth ? minWidth : c.maxWidth;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          child: Table(
            columnWidths: columnWidths,
            defaultColumnWidth: const FlexColumnWidth(),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(
                decoration: const BoxDecoration(color: UIColor.surfaceSoft),
                children: [for (final h in columns) cell(Text(h.toUpperCase(), style: AppTextStyle.th), header: true)],
              ),
              for (final r in rows)
                TableRow(
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.lineSoft))),
                  children: [for (final w in r) cell(DefaultTextStyle(style: AppTextStyle.td, child: w))],
                ),
            ],
          ),
        ),
      );
    });
  }
}

// ------------------------------------------------------------------ dialog

/// Dialog shell: header with title/subtitle and close button, scrollable body, footer actions.
class AppDialog extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget> actions;
  final double maxWidth;

  const AppDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.body,
    this.actions = const [],
    this.maxWidth = 670,
  });

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    final hPad = phone ? 18.0 : 26.0;
    return Dialog(
      backgroundColor: UIColor.white,
      surfaceTintColor: UIColor.transparent,
      insetPadding: EdgeInsets.all(phone ? 12 : 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: MediaQuery.sizeOf(context).height * 0.9),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 22, hPad - 8, 16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: AppTextStyle.h2),
                  if (subtitle != null) ...[const SizedBox(height: 6), Text(subtitle!, style: AppTextStyle.small)],
                ]),
              ),
              IconButton(
                // maybePop: a dialog that guards its closing (PopScope) asks first
                onPressed: () => Navigator.of(context).maybePop(),
                tooltip: 'Đóng',
                icon: const Icon(Icons.close_rounded, size: 18, color: UIColor.textMuted),
                style: IconButton.styleFrom(backgroundColor: UIColor.iconBg, fixedSize: const Size(32, 32)),
              ),
            ]),
          ),
          const Divider(height: 1, color: UIColor.line),
          Flexible(
            child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 20), child: body),
          ),
          if (actions.isNotEmpty) ...[
            const Divider(height: 1, color: UIColor.line),
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 15, hPad, 20),
              child: Wrap(alignment: WrapAlignment.end, spacing: 10, runSpacing: 10, children: actions),
            ),
          ],
        ]),
      ),
    );
  }
}
