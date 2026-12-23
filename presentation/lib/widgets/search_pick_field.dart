import 'package:flutter/material.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

/// A field whose value comes from a long list (provinces, communes): a tap opens the list with a
/// search box that ignores accents ("xuan huong" finds "Phường Xuân Hương - Đà Lạt").
class SearchPickField extends StatelessWidget {
  final String label;
  final String? value;
  final List<String> options;
  final String hint;

  /// Title of the list dialog.
  final String title;
  final ValueChanged<String?> onChanged;

  /// Off: greyed out and does not open.
  final bool enabled;

  const SearchPickField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint = 'Chọn',
    this.enabled = true,
    String? title,
  }) : title = title ?? label;

  Future<void> _open(BuildContext context) async {
    final picked = await showDialog<_Pick>(
      context: context,
      builder: (_) => _SearchPickDialog(title: title, options: options, value: value),
    );
    if (picked != null) onChanged(picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final v = value;
    return AppField(
      label: label,
      child: Semantics(
        button: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: enabled ? () => _open(context) : null,
          child: InputDecorator(
            decoration: appInputDecoration(prefixIcon: Icons.search_rounded).copyWith(
              enabled: enabled,
              suffixIcon: v == null
                  ? const Icon(Icons.keyboard_arrow_down_rounded, size: 19, color: UIColor.textMuted)
                  : IconButton(
                      tooltip: 'Bỏ chọn',
                      icon: const Icon(Icons.close_rounded, size: 17, color: UIColor.textMuted),
                      onPressed: () => onChanged(null),
                    ),
            ),
            child: Text(v ?? hint, style: v == null ? AppTextStyle.hint : AppTextStyle.input, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    );
  }
}

/// Result of the list dialog (null value = cleared).
class _Pick {
  final String? value;

  const _Pick(this.value);
}

class _SearchPickDialog extends StatefulWidget {
  final String title;
  final List<String> options;
  final String? value;

  const _SearchPickDialog({required this.title, required this.options, required this.value});

  @override
  State<_SearchPickDialog> createState() => _SearchPickDialogState();
}

class _SearchPickDialogState extends State<_SearchPickDialog> {
  final _query = TextEditingController();
  late final _folded = [for (final o in widget.options) foldVietnamese(o)];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = foldVietnamese(_query.text).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final shown = [
      for (final (i, o) in widget.options.indexed)
        if (words.every(_folded[i].contains)) o,
    ];
    final height = (MediaQuery.sizeOf(context).height * 0.5).clamp(220.0, 460.0);
    return AppDialog(
      title: widget.title,
      maxWidth: 520,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _query,
          autofocus: true,
          style: AppTextStyle.input,
          decoration: appInputDecoration(hint: 'Gõ để tìm (không cần dấu)', prefixIcon: Icons.search_rounded),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            if (shown.length == 1) Navigator.of(context).pop(_Pick(shown.first));
          },
        ),
        const SizedBox(height: 10),
        Text('${shown.length} kết quả', style: AppTextStyle.small),
        const SizedBox(height: 6),
        SizedBox(
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(8)),
            child: shown.isEmpty
                ? Center(child: Text('Không tìm thấy.', style: AppTextStyle.muted))
                : ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final o = shown[i];
                      final selected = o == widget.value;
                      return ListTile(
                        dense: true,
                        selected: selected,
                        selectedColor: UIColor.redText,
                        selectedTileColor: UIColor.redSoft,
                        title: Text(o, style: selected ? AppTextStyle.bodyStrong.copyWith(color: UIColor.redText) : AppTextStyle.body),
                        trailing: selected ? const Icon(Icons.check_rounded, size: 18, color: UIColor.redText) : null,
                        onTap: () => Navigator.of(context).pop(_Pick(o)),
                      );
                    },
                  ),
          ),
        ),
      ]),
      actions: [
        if (widget.value != null) AppOutlineButton(label: 'Bỏ chọn', onPressed: () => Navigator.of(context).pop(const _Pick(null))),
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
