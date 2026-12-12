import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Tên đơn vị tham gia" of [clubId] in [tournament] (brief "điều chỉnh lần 5"): the club's name
/// by default, or another name the club types in. It prints on that tournament's cards, lists,
/// results and certificates.
class UnitNameRow extends StatelessWidget {
  final Tournament tournament;
  final String clubId;

  const UnitNameRow({super.key, required this.tournament, required this.clubId});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final name = state.unitName(tournament.id, clubId);
    final club = state.clubName(clubId);
    final custom = name != club;
    final canRename = state.canRenameUnit(tournament, clubId);
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Tên đơn vị tham gia giải', style: AppTextStyle.small),
      const SizedBox(height: 2),
      Text(name, key: const ValueKey('unit-name'), style: AppTextStyle.bodyStrong),
      Text(
        custom ? 'Câu lạc bộ: $club' : 'Mặc định là tên câu lạc bộ; có thể ghi tên khác cho giải này.',
        style: AppTextStyle.small,
      ),
    ]);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UIColor.fieldLine),
      ),
      child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          const AppIconBadge(Icons.flag_outlined, size: 34),
          const SizedBox(width: 10),
          Flexible(child: text),
        ]),
        if (canRename)
          AppOutlineButton(
            key: const ValueKey('unit-name-edit'),
            label: 'Đổi tên đơn vị',
            icon: Icons.edit_outlined,
            compact: true,
            onPressed: () => showDialog(
              context: context,
              builder: (_) => _UnitNameDialog(tournament: tournament, clubId: clubId, current: custom ? name : null),
            ),
          ),
      ]),
    );
  }
}

class _UnitNameDialog extends StatefulWidget {
  final Tournament tournament;
  final String clubId;
  final String? current;

  const _UnitNameDialog({required this.tournament, required this.clubId, this.current});

  @override
  State<_UnitNameDialog> createState() => _UnitNameDialogState();
}

class _UnitNameDialogState extends State<_UnitNameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.current);
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save(String? name) async {
    if (name != null && !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final state = AppScope.read(context);
    final club = state.clubName(widget.clubId);
    final ok = await runWithFeedback(
      context,
      () => state.setUnitName(widget.tournament, widget.clubId, name),
      success: (name?.trim().isEmpty ?? true) ? 'Đơn vị dùng lại tên câu lạc bộ $club.' : 'Đã lưu tên đơn vị tham gia giải.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final club = AppScope.of(context).clubName(widget.clubId);
    return AppDialog(
      title: 'Tên đơn vị tham gia giải',
      subtitle: widget.tournament.name,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            key: const ValueKey('unit-name-field'),
            label: 'Tên đơn vị',
            controller: _name,
            maxLength: 120,
            hint: club,
            validator: (v) {
              final t = v?.trim() ?? '';
              return t.isNotEmpty && t.length < 2 ? 'Tên đơn vị cần 2–120 ký tự.' : null;
            },
          ),
          const SizedBox(height: 8),
          Text(
            'Để trống thì dùng tên câu lạc bộ ($club). Tên này in trên thẻ, danh sách, kết quả và giấy chứng nhận của giải này; '
            'câu lạc bộ sửa được đến hết hạn đăng ký.',
            style: AppTextStyle.small,
          ),
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        if (widget.current != null) AppOutlineButton(label: 'Dùng tên CLB', onPressed: _saving ? null : () => _save(null)),
        AppButton(label: 'Lưu', icon: Icons.check_rounded, loading: _saving, onPressed: () => _save(_name.text)),
      ],
    );
  }
}
