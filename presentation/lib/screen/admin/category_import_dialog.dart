import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/pdf_text.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Lấy nội dung từ điều lệ": reads the categories of a regulation (a Word file, a PDF with text, or text
/// pasted in) and returns the ones ticked to add. Categories the tournament already has are shown but
/// can't be ticked. [regulation] is the regulation file picked in the tournament form, if any.
Future<List<ImportedCategory>?> showCategoryImportDialog(
  BuildContext context, {
  required List<String> categories,
  required Map<String, AgeGroup> ages,
  required Map<String, CategoryKind> kinds,
  required Map<String, String> genders,
  PickedFile? regulation,
}) =>
    showDialog<List<ImportedCategory>>(
      context: context,
      builder: (_) => _CategoryImportDialog(
        categories: categories,
        ages: ages,
        kinds: kinds,
        genders: genders,
        regulation: regulation,
      ),
    );

class _CategoryImportDialog extends StatefulWidget {
  final List<String> categories;
  final Map<String, AgeGroup> ages;
  final Map<String, CategoryKind> kinds;
  final Map<String, String> genders;
  final PickedFile? regulation;

  const _CategoryImportDialog({
    required this.categories,
    required this.ages,
    required this.kinds,
    required this.genders,
    this.regulation,
  });

  @override
  State<_CategoryImportDialog> createState() => _CategoryImportDialogState();
}

class _CategoryImportDialogState extends State<_CategoryImportDialog> {
  final _text = TextEditingController();
  List<ImportedCategory>? _found;
  final _picked = <String>{};
  String? _error;
  bool _reading = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String? _existing(ImportedCategory c) =>
      existingCategory(c, categories: widget.categories, ages: widget.ages, kinds: widget.kinds, genders: widget.genders);

  void _read() {
    final found = readRegulationCategories(_text.text);
    setState(() {
      _found = found;
      _picked
        ..clear()
        ..addAll([for (final c in found) if (_existing(c) == null) c.name]);
      _error = found.isEmpty
          ? 'Không tìm thấy nội dung thi đấu nào. Mỗi nội dung cần có chữ "Kata" / "Quyền" hoặc "Kumite" / '
              '"Đối kháng". Hãy kiểm tra phần đã dán, hoặc thêm nội dung bằng tay.'
          : null;
    });
  }

  Future<void> _load(PickedFile file) async {
    setState(() {
      _reading = true;
      _error = null;
    });
    String? text;
    String? problem;
    final name = file.name.toLowerCase();
    try {
      if (name.endsWith('.docx')) {
        text = docxText(file.bytes);
        if (text == null) problem = 'Không đọc được file Word này. Hãy mở file và dán phần "Nội dung thi đấu" vào ô bên dưới.';
      } else if (name.endsWith('.pdf')) {
        text = await pdfText(file.bytes);
        if (text == null || text.trim().isEmpty) {
          text = null;
          problem = 'File PDF này là bản scan (ảnh chụp), không có chữ để đọc. Hãy dùng file Word gốc, hoặc mở PDF '
              'bằng Google Drive, chọn "Mở bằng Google Tài liệu" để lấy chữ rồi dán vào ô bên dưới.';
        }
      } else if (name.endsWith('.txt')) {
        text = String.fromCharCodes(file.bytes);
      } else if (name.endsWith('.doc')) {
        problem = 'Web chưa đọc được file .doc (Word 97–2003). Hãy lưu lại thành .docx, hoặc dán chữ vào ô bên dưới.';
      } else {
        problem = 'Chỉ đọc được file Word (.docx) hoặc PDF có chữ.';
      }
    } catch (_) {
      problem = 'Không đọc được file này. Hãy dán phần "Nội dung thi đấu" vào ô bên dưới.';
    }
    if (!mounted) return;
    setState(() => _reading = false);
    if (text != null) {
      _text.text = text;
      _read();
    } else {
      setState(() => _error = problem);
    }
  }

  Future<void> _pick() async {
    final file = await pickFile(
      accept: '.docx,.pdf,.txt,.doc,application/pdf,application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      maxBytes: 20 * 1024 * 1024,
    );
    if (file != null) await _load(file);
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final fresh = found == null ? const <ImportedCategory>[] : [for (final c in found) if (_existing(c) == null) c];
    return AppDialog(
      key: const ValueKey('category-import-dialog'),
      title: 'Lấy nội dung từ điều lệ',
      subtitle: 'Web tự tách nhóm tuổi, Kata / Kumite, cá nhân / đồng đội, nam / nữ và hạng cân. Soát lại trước khi thêm.',
      maxWidth: 720,
      body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppOutlineButton(
            key: const ValueKey('category-import-file'),
            icon: Icons.upload_file_rounded,
            label: 'Tải file điều lệ (Word / PDF)',
            loading: _reading,
            onPressed: _pick,
          ),
          if (widget.regulation != null)
            AppOutlineButton(
              key: const ValueKey('category-import-regulation'),
              icon: Icons.description_outlined,
              label: 'Đọc file điều lệ đã chọn',
              onPressed: _reading ? null : () => _load(widget.regulation!),
            ),
        ]),
        const SizedBox(height: 10),
        AppTextField(
          key: const ValueKey('category-import-text'),
          controller: _text,
          maxLines: 7,
          hint: 'Hoặc dán phần "Nội dung thi đấu" của điều lệ vào đây, ví dụ:\n'
              '1. Nhóm 1: đến 10 tuổi\n'
              '- Kumite cá nhân nam: đến 30kg, 35kg, trên 35kg.\n'
              '2. Nhóm 2: 11-15 tuổi\n'
              '- Kata cá nhân nam, nữ.',
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: AppOutlineButton(
            key: const ValueKey('category-import-read'),
            icon: Icons.auto_fix_high_rounded,
            label: 'Đọc nội dung',
            onPressed: _reading ? null : _read,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'PDF scan (ảnh chụp) không có chữ: mở bằng Google Drive, chọn "Mở bằng Google Tài liệu" để lấy chữ, rồi dán vào ô trên.',
          style: AppTextStyle.small,
        ),
        if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
        if (found != null && found.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Tìm thấy ${found.length} nội dung: ${fresh.length} mới'
            '${found.length > fresh.length ? ', ${found.length - fresh.length} giải đã có' : ''}.',
            key: const ValueKey('category-import-summary'),
            style: AppTextStyle.bodyStrong,
          ),
          const SizedBox(height: 6),
          if (fresh.isNotEmpty)
            Wrap(spacing: 8, runSpacing: 8, children: [
              AppOutlineButton(
                key: const ValueKey('category-import-all'),
                compact: true,
                icon: _picked.length == fresh.length ? Icons.check_box_outlined : Icons.check_box_outline_blank_rounded,
                label: _picked.length == fresh.length ? 'Bỏ chọn tất cả' : 'Chọn tất cả nội dung mới (${fresh.length})',
                onPressed: () => setState(() => _picked.length == fresh.length
                    ? _picked.clear()
                    : _picked.addAll([for (final c in fresh) c.name])),
              ),
            ]),
          const SizedBox(height: 8),
          for (final c in found) CategoryPickRow(c, existing: _existing(c), picked: _picked.contains(c.name), onTap: () {
            setState(() => _picked.contains(c.name) ? _picked.remove(c.name) : _picked.add(c.name));
          }),
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('category-import-add'),
          icon: Icons.add_rounded,
          label: _picked.isEmpty ? 'Thêm nội dung' : 'Thêm ${_picked.length} nội dung',
          onPressed: _picked.isEmpty || found == null
              ? null
              : () => Navigator.of(context).pop([for (final c in found) if (_picked.contains(c.name)) c]),
        ),
      ],
    );
  }
}

/// The tournament's category that [c] matches, or null for a new one.
String? existingCategory(
  ImportedCategory c, {
  required List<String> categories,
  required Map<String, AgeGroup> ages,
  required Map<String, CategoryKind> kinds,
  required Map<String, String> genders,
}) {
  for (final e in categories) {
    if (e == c.name || c.sameAs(e, age: ages[e], kind: kinds[e] ?? CategoryKind.individual, gender: genders[e])) return e;
  }
  return null;
}

/// One category to add, with its tick and what it holds.
class CategoryPickRow extends StatelessWidget {
  final ImportedCategory c;

  /// The tournament's category this one matches; the row can't be ticked then.
  final String? existing;
  final bool picked;
  final VoidCallback onTap;

  const CategoryPickRow(this.c, {super.key, this.existing, required this.picked, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final details = [
      c.kind.isTeam ? 'Đồng đội, tối đa ${c.kind.maxPeople} người' : 'Cá nhân',
      c.gender ?? 'Nam và nữ',
      c.age?.label ?? 'Mọi lứa tuổi',
    ].join(' · ');
    final has = existing != null;
    return InkWell(
      key: ValueKey('category-import:${c.name}'),
      borderRadius: BorderRadius.circular(8),
      onTap: has ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 22,
            height: 22,
            child: Checkbox(
              value: has ? true : picked,
              onChanged: has ? null : (_) => onTap(),
              activeColor: UIColor.red,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: has ? AppTextStyle.body.copyWith(color: UIColor.textMuted) : AppTextStyle.bodyStrong),
              Text(has ? 'Giải đã có: $existing' : details, style: AppTextStyle.small),
            ]),
          ),
        ]),
      ),
    );
  }
}
