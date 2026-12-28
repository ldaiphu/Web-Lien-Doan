import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Biểu mẫu": every paper the site makes, to read with made-up data and to reword. Masters and the
/// office edit; the chủ tịch and the tổng thư ký only read.
class FormsAdmin extends StatelessWidget {
  const FormsAdmin({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const AppSectionHeader(title: 'Biểu mẫu'),
        const SizedBox(height: 4),
        Text(
          state.canManageForms
              ? 'Các giấy tờ web tự tạo. Sửa câu chữ ở đây thì giấy tờ tạo từ lúc đó dùng câu mới; tệp đã gửi hoặc đã tải giữ nguyên.'
              : 'Các giấy tờ web tự tạo. Bạn được xem; câu chữ do Văn phòng Liên đoàn sửa.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 10),
        const _FormRow(form: null),
        for (final f in OfficialForm.values) _FormRow(form: f),
      ]),
    );
  }
}

/// One paper; null: the passages several papers share.
class _FormRow extends StatelessWidget {
  final OfficialForm? form;

  const _FormRow({required this.form});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final f = form;
    final id = f?.name ?? 'shared';
    final passages = f?.passages ?? FormPassage.sharedPassages;
    final changed = passages.where(state.formWording.changed).toList();
    final dates = [for (final p in changed) ?state.formWording.changedAt[p]]..sort();
    final about = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(f?.label ?? 'Câu dùng chung cho nhiều giấy tờ', style: AppTextStyle.bodyStrong),
      const SizedBox(height: 2),
      Text(f == null ? 'Căn cứ Quy chế, Căn cứ Chương trình thi, người đề nghị, điều khoản hiệu lực' : '${f.maker} tạo ở: ${f.place}',
          style: AppTextStyle.small),
      if (changed.isNotEmpty) ...[
        const SizedBox(height: 6),
        AppPill('Đã sửa ${changed.length} đoạn${dates.isEmpty ? '' : ' · ${formatDate(dates.last)}'}', key: ValueKey('form-changed:$id')),
      ],
    ]);
    final buttons = Wrap(spacing: 8, runSpacing: 8, children: [
      if (f != null)
        AppOutlineButton(
          key: ValueKey('form-view:$id'),
          label: 'Xem mẫu',
          icon: Icons.visibility_outlined,
          onPressed: () => showFormSample(context, form: f, wording: state.formWording, info: state.federation),
        ),
      if (state.canManageForms)
        AppOutlineButton(
          key: ValueKey('form-edit:$id'),
          label: 'Sửa câu chữ',
          icon: Icons.edit_outlined,
          onPressed: () => showDialog(context: context, barrierDismissible: false, builder: (_) => _WordingDialog(form: f)),
        ),
    ]);
    return Container(
      key: ValueKey('form:$id'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.line))),
      child: isPhone(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [about, const SizedBox(height: 10), buttons])
          : Row(children: [Expanded(child: about), const SizedBox(width: 12), buttons]),
    );
  }
}

/// Rewrites the passages of one paper (null: the shared ones).
class _WordingDialog extends StatefulWidget {
  final OfficialForm? form;

  const _WordingDialog({required this.form});

  @override
  State<_WordingDialog> createState() => _WordingDialogState();
}

class _WordingDialogState extends State<_WordingDialog> {
  late final FormWording _saved = AppScope.read(context).formWording;
  late final List<FormPassage> _passages = widget.form?.passages ?? FormPassage.sharedPassages;
  late final _texts = {for (final p in _passages) p: TextEditingController(text: _saved.of(p))};
  bool _busy = false;
  bool _asked = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _texts.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// What differs from the wording kept now; null puts a passage back to its original.
  Map<FormPassage, String?> get _changes => {
        for (final MapEntry(key: p, value: c) in _texts.entries)
          if (p.tidy(c.text) != _saved.of(p)) p: p.tidy(c.text) == p.original ? null : p.tidy(c.text),
      };

  bool get _dirty => _changes.isNotEmpty;

  bool get _valid => _passages.every((p) => p.problemOf(_texts[p]!.text) == null);

  void _insert(FormPassage p, String field) {
    final c = _texts[p]!;
    final sel = c.selection;
    final start = sel.isValid ? sel.start : c.text.length, end = sel.isValid ? sel.end : c.text.length;
    final word = '{$field}';
    setState(() => c.value = TextEditingValue(
        text: c.text.replaceRange(start, end, word), selection: TextSelection.collapsed(offset: start + word.length)));
  }

  bool _check() {
    if (_valid) return true;
    setState(() {
      _asked = true;
      _error = 'Còn đoạn chưa đúng, xem dòng chữ đỏ bên dưới từng đoạn.';
    });
    return false;
  }

  Future<void> _close() async {
    if (_busy) return;
    if (_dirty) {
      final ok = await confirmDialog(context,
          title: 'Bỏ các thay đổi?', message: 'Câu chữ vừa sửa chưa được lưu sẽ mất.', confirmLabel: 'Bỏ thay đổi');
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _preview(OfficialForm form) async {
    if (!_check()) return;
    await showFormSample(context, form: form, wording: _saved.withChanges(_changes), info: AppScope.read(context).federation);
  }

  Future<void> _save() async {
    if (!_check()) return;
    final lost = [for (final p in _changes.keys) for (final f in p.missingIn(_texts[p]!.text)) '${p.label}: {$f}'];
    if (lost.isNotEmpty) {
      final ok = await confirmDialog(context,
          title: 'Bỏ bớt chỗ web tự điền?',
          message: 'Giấy tờ sẽ không còn in: ${lost.join('; ')}.',
          confirmLabel: 'Vẫn lưu');
      if (!ok || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.read(context).saveFormWording(_changes);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text('Đã lưu câu chữ. Giấy tờ tạo từ bây giờ dùng câu mới.')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = AppException.from(e).message;
        });
      }
    }
  }

  Widget _passage(FormPassage p) {
    final c = _texts[p]!;
    final problem = p.problemOf(c.text);
    final missing = problem == null ? p.missingIn(c.text) : const <String>[];
    final original = p.tidy(c.text) == p.original;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppTextField(
          key: ValueKey('wording:${p.id}'),
          label: '${p.label}${p.lines ? ' (mỗi dòng một nơi)' : ''}',
          controller: c,
          maxLines: 4,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (p.fields.isNotEmpty) Text('Web tự điền:', style: AppTextStyle.small),
          for (final f in p.fields)
            ActionChip(
              key: ValueKey('wording-field:${p.id}:$f'),
              visualDensity: VisualDensity.compact,
              tooltip: 'Bấm để chèn vào chỗ con trỏ',
              label: Text('{$f}', style: AppTextStyle.small),
              onPressed: _busy ? null : () => _insert(p, f),
            ),
          if (!original)
            TextButton.icon(
              key: ValueKey('wording-original:${p.id}'),
              onPressed: _busy ? null : () => setState(() => c.text = p.original),
              icon: const Icon(Icons.undo_rounded, size: 16),
              label: Text('Về câu gốc', style: AppTextStyle.small),
            ),
        ]),
        if (problem != null && (_asked || c.text.trim().isNotEmpty))
          Text(problem, key: ValueKey('wording-problem:${p.id}'), style: AppTextStyle.small.copyWith(color: UIColor.red))
        else if (missing.isNotEmpty)
          Text('Đã bỏ {${missing.join('}, {')}}: giấy tờ sẽ không in phần này.',
              key: ValueKey('wording-missing:${p.id}'), style: AppTextStyle.small.copyWith(color: UIColor.red)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.form;
    return PopScope(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: AppDialog(
        key: const ValueKey('wording-dialog'),
        title: f == null ? 'Sửa câu dùng chung' : 'Sửa câu chữ: ${f.label}',
        subtitle: 'Phần trong ngoặc { } do web tự điền tên, ngày, số. Tiêu đề, bảng, Quốc hiệu và số điều giữ cố định.',
        maxWidth: 820,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_error != null) ...[AppNotice(_error!, error: true), const SizedBox(height: 12)],
          for (final p in _passages) _passage(p),
          if (f != null && f.shared.isNotEmpty)
            Text(
              'Giấy này còn dùng câu chung: ${f.shared.map((p) => p.label).join(', ')}. Sửa ở dòng "Câu dùng chung cho nhiều giấy tờ".',
              style: AppTextStyle.small,
            ),
          if (f == null)
            Text('Sửa ở đây thì mọi quyết định và tờ trình có câu đó đều đổi theo.', style: AppTextStyle.small),
        ]),
        actions: [
          AppOutlineButton(label: 'Đóng', onPressed: _busy ? null : _close),
          AppOutlineButton(
            key: const ValueKey('wording-preview'),
            label: 'Xem thử',
            icon: Icons.visibility_outlined,
            onPressed: _busy ? null : () => _preview(f ?? OfficialForm.examBoard),
          ),
          AppButton(
            key: const ValueKey('wording-save'),
            label: _busy ? 'Đang lưu…' : 'Lưu',
            icon: Icons.check_rounded,
            onPressed: _busy || !_dirty ? null : _save,
          ),
        ],
      ),
    );
  }
}
