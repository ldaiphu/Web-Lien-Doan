import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Gửi thông báo" (masters): a notice in the bell of every club, or of the clubs ticked.
Future<void> showNoticeDialog(BuildContext context) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => const _NoticeDialog());

class _NoticeDialog extends StatefulWidget {
  const _NoticeDialog();

  @override
  State<_NoticeDialog> createState() => _NoticeDialogState();
}

class _NoticeDialogState extends State<_NoticeDialog> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _search = TextEditingController();
  final _picked = <String>{};
  bool _all = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    if (!_all && _picked.isEmpty) {
      setState(() => _error = 'Chọn ít nhất một câu lạc bộ.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final n = await AppScope.read(context).sendNotice(_title.text.trim(), _body.text.trim(), clubIds: _all ? null : _picked.toList());
      messenger.showSnackBar(SnackBar(content: Text('Đã gửi thông báo tới $n câu lạc bộ.')));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final clubs = [for (final c in AppScope.of(context).clubs) if (!c.guest) c]..sort((a, b) => compareVi(a.name, b.name));
    final q = foldVietnamese(_search.text.trim());
    Widget target(bool all, String label) => ChoiceChip(
          key: ValueKey('notice-target:${all ? 'all' : 'some'}'),
          label: Text(label, style: AppTextStyle.label.copyWith(color: _all == all ? UIColor.white : UIColor.textLabel)),
          selected: _all == all,
          showCheckmark: false,
          selectedColor: UIColor.ink,
          backgroundColor: UIColor.white,
          side: const BorderSide(color: UIColor.line),
          onSelected: (_) => setState(() => _all = all),
        );
    return AppDialog(
      key: const ValueKey('notice-dialog'),
      title: 'Gửi thông báo',
      subtitle: 'Hiện ở chuông thông báo của Trưởng CLB, HLV và trợ giảng. Người chưa có câu lạc bộ được xác thực không nhận '
          'được; gửi rồi không thu hồi được.',
      maxWidth: 560,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            key: const ValueKey('notice-title'),
            label: 'Tiêu đề *',
            controller: _title,
            maxLength: kNoticeTitleMax,
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null,
          ),
          const SizedBox(height: 14),
          AppTextField(
            key: const ValueKey('notice-body'),
            label: 'Nội dung (tối đa $kNoticeBodyMax ký tự)',
            controller: _body,
            maxLength: kNoticeBodyMax,
            maxLines: 5,
          ),
          const SizedBox(height: 14),
          AppField(
            label: 'Gửi tới',
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              target(true, 'Tất cả câu lạc bộ (${clubs.length})'),
              target(false, 'Chọn câu lạc bộ (${_picked.length})'),
            ]),
          ),
          if (!_all) ...[
            const SizedBox(height: 12),
            AppTextField(
              key: const ValueKey('notice-search'),
              controller: _search,
              hint: 'Tìm câu lạc bộ',
              prefixIcon: Icons.search_rounded,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: Material(
                color: UIColor.transparent,
                child: ListView(shrinkWrap: true, children: [
                  for (final c in clubs)
                    if (foldVietnamese(c.name).contains(q))
                      CheckboxListTile(
                        key: ValueKey('notice-club:${c.id}'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: UIColor.red,
                        title: Text(c.name, style: AppTextStyle.body),
                        value: _picked.contains(c.id),
                        onChanged: (on) => setState(() => on! ? _picked.add(c.id) : _picked.remove(c.id)),
                      ),
                ]),
              ),
            ),
          ],
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('notice-send'),
          label: 'Gửi',
          icon: Icons.send_rounded,
          loading: _saving,
          onPressed: _saving ? null : _send,
        ),
      ],
    );
  }
}
