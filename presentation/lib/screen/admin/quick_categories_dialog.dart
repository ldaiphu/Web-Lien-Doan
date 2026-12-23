import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/category_import_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Tạo nhanh nội dung": ticks what each age group holds, types the weight classes, and returns the
/// categories made from it, all named the same way. Ones the tournament already has are left out.
Future<List<ImportedCategory>?> showQuickCategoriesDialog(
  BuildContext context, {
  required List<String> categories,
  required Map<String, AgeGroup> ages,
  required Map<String, CategoryKind> kinds,
  required Map<String, String> genders,
}) =>
    showDialog<List<ImportedCategory>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _QuickCategoriesDialog(
        existing: (c) => existingCategory(c, categories: categories, ages: ages, kinds: kinds, genders: genders),
      ),
    );

typedef _Kind = (CategoryDiscipline, bool, String);

/// The typed and ticked state of one age group.
class _Group {
  final int id;
  final age = TextEditingController();
  final weights = {kGenderMale: TextEditingController(), kGenderFemale: TextEditingController()};
  final Set<_Kind> kinds;
  bool openClass = true;

  _Group(this.id, this.kinds);

  QuickCategoryGroup get value => QuickCategoryGroup(
        age: age.text,
        kinds: kinds,
        weights: {for (final w in weights.entries) w.key: w.value.text},
        openClass: openClass,
      );

  void dispose() {
    age.dispose();
    for (final c in weights.values) {
      c.dispose();
    }
  }
}

class _QuickCategoriesDialog extends StatefulWidget {
  /// The tournament's category that matches, or null for a new one.
  final String? Function(ImportedCategory c) existing;

  const _QuickCategoriesDialog({required this.existing});

  @override
  State<_QuickCategoriesDialog> createState() => _QuickCategoriesDialogState();
}

class _QuickCategoriesDialogState extends State<_QuickCategoriesDialog> {
  final _groups = <_Group>[];
  final _unticked = <String>{};
  int _next = 0;

  @override
  void initState() {
    super.initState();
    _groups.add(_Group(_next++, {
      for (final d in [CategoryDiscipline.kata, CategoryDiscipline.kumite])
        for (final g in [kGenderMale, kGenderFemale]) (d, false, g),
    }));
  }

  @override
  void dispose() {
    for (final g in _groups) {
      g.dispose();
    }
    super.dispose();
  }

  void _remove(_Group g) {
    setState(() => _groups.remove(g));
    // its fields leave the tree at the end of this frame
    WidgetsBinding.instance.addPostFrameCallback((_) => g.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final made = quickCategories(_groups.map((g) => g.value));
    final fresh = [for (final c in made) if (widget.existing(c) == null) c];
    final picked = [for (final c in fresh) if (!_unticked.contains(c.name)) c];
    return AppDialog(
      key: const ValueKey('quick-categories-dialog'),
      title: 'Tạo nhanh nội dung',
      subtitle: 'Mỗi khung là một lứa tuổi. Chọn nội dung cho nam, nữ và gõ hạng cân, web tự đặt tên thống nhất.',
      maxWidth: 720,
      body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, g) in _groups.indexed) ...[_group(context, i, g), const SizedBox(height: 10)],
        Align(
          alignment: Alignment.centerLeft,
          child: AppOutlineButton(
            key: const ValueKey('quick-add-age'),
            icon: Icons.add_rounded,
            label: 'Thêm lứa tuổi',
            onPressed: () => setState(() => _groups.add(_Group(_next++, {..._groups.lastOrNull?.kinds ?? const {}}))),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          made.isEmpty
              ? 'Chưa có nội dung nào.'
              : 'Sẽ tạo ${made.length} nội dung: ${fresh.length} mới'
                  '${made.length > fresh.length ? ', ${made.length - fresh.length} giải đã có' : ''}. Bỏ chọn nội dung không tổ chức.',
          key: const ValueKey('quick-summary'),
          style: AppTextStyle.bodyStrong,
        ),
        const SizedBox(height: 6),
        for (final c in made)
          CategoryPickRow(
            c,
            key: ValueKey('quick:${c.name}'),
            existing: widget.existing(c),
            picked: !_unticked.contains(c.name),
            onTap: () => setState(() => _unticked.contains(c.name) ? _unticked.remove(c.name) : _unticked.add(c.name)),
          ),
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('quick-save'),
          icon: Icons.add_rounded,
          label: picked.isEmpty ? 'Thêm nội dung' : 'Thêm ${picked.length} nội dung',
          onPressed: picked.isEmpty || _groups.any((g) => !g.value.ageValid) ? null : () => Navigator.of(context).pop(picked),
        ),
      ],
    );
  }

  Widget _chip(String key, String label, bool on, ValueChanged<bool> onSelected) => FilterChip(
        key: ValueKey(key),
        label: Text(label),
        labelStyle: on ? AppTextStyle.label.copyWith(color: UIColor.white) : AppTextStyle.label,
        selected: on,
        showCheckmark: false,
        selectedColor: UIColor.red,
        backgroundColor: UIColor.white,
        side: BorderSide(color: on ? UIColor.red : UIColor.fieldLine),
        visualDensity: VisualDensity.compact,
        onSelected: (v) => setState(() => onSelected(v)),
      );

  Widget _group(BuildContext context, int i, _Group g) {
    final weighted = [for (final x in [kGenderMale, kGenderFemale]) if (g.kinds.contains((CategoryDiscipline.kumite, false, x))) x];
    return Container(
      key: ValueKey('quick-group:${g.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        border: Border.all(color: UIColor.fieldLine),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: AppTextField(
              key: ValueKey('quick-age:$i'),
              controller: g.age,
              label: 'Lứa tuổi',
              hint: 'đến 10  ·  11-15  ·  trên 15',
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (_groups.length > 1) ...[
            const SizedBox(width: 8),
            AppIconButton(
              key: ValueKey('quick-remove:$i'),
              icon: Icons.delete_outline_rounded,
              tooltip: 'Bỏ lứa tuổi này',
              onPressed: () => _remove(g),
            ),
          ],
        ]),
        if (!g.value.ageValid) ...[
          const SizedBox(height: 6),
          Text(
            'Chưa hiểu lứa tuổi này. Gõ như: đến 10, 11-15, trên 15, từ 16 trở lên.',
            style: AppTextStyle.small.copyWith(color: UIColor.redText),
          ),
        ] else if (g.age.text.trim().isEmpty) ...[
          const SizedBox(height: 6),
          Text('Để trống: nội dung không giới hạn lứa tuổi.', style: AppTextStyle.small),
        ],
        const SizedBox(height: 10),
        for (final d in [CategoryDiscipline.kata, CategoryDiscipline.kumite])
          for (final team in [false, true])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Expanded(child: Text('${d.label} ${team ? 'đồng đội' : 'cá nhân'}', style: AppTextStyle.body)),
                for (final x in [kGenderMale, kGenderFemale])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: _chip('quick-kind:$i:${d.name}:${team ? 'team' : 'single'}:$x', x, g.kinds.contains((d, team, x)), (on) => on ? g.kinds.add((d, team, x)) : g.kinds.remove((d, team, x))),
                  ),
              ]),
            ),
        if (weighted.isNotEmpty) ...[
          const SizedBox(height: 4),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final x in weighted)
              SizedBox(
                width: 300,
                child: AppTextField(
                  key: ValueKey('quick-weights:$i:$x'),
                  controller: g.weights[x]!,
                  label: 'Hạng cân Kumite ${x.toLowerCase()} (kg)',
                  hint: x == kGenderMale ? '30, 35, 40, 45' : '25, 30, 35, 40',
                  onChanged: (_) => setState(() {}),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: _chip('quick-open-class:$i', 'Tự thêm hạng "trên" ở cuối', g.openClass, (on) => g.openClass = on),
          ),
        ],
      ]),
    );
  }
}
