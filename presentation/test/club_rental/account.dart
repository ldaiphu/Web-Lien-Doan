// One account, several clubs: the club on screen, the plan that fits them all, and changing to a larger one.
import 'package:data/data.dart' show AppException, formatVnd;
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:ui_kit/ui_kit.dart';

import 'store.dart';

/// The club whose pages are shown, as a menu of the account's clubs.
class ClubPicker extends StatefulWidget {
  final Color color;

  /// After another club was opened.
  final VoidCallback onChanged;

  const ClubPicker({super.key, required this.color, required this.onChanged});

  @override
  State<ClubPicker> createState() => _ClubPickerState();
}

class _ClubPickerState extends State<ClubPicker> {
  bool _busy = false;

  Future<void> _pick(String id) async {
    final state = AppScope.read(context) as RentalState;
    if (id == state.activeClubId) return;
    if (id.isEmpty) {
      final added = await showDialog<bool>(context: context, builder: (_) => const _AddClubDialog());
      if (added == true && mounted) widget.onChanged();
      return;
    }
    setState(() => _busy = true);
    final ok = await runWithFeedback(context, () => state.switchHeadClub(id), success: 'Đã chuyển sang ${state.ownClubs.firstWhere((c) => c.id == id).name}.');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context) as RentalState;
    return PopupMenuButton<String>(
      key: const ValueKey('club-picker'),
      tooltip: 'Chọn câu lạc bộ',
      enabled: !_busy && state.isClub,
      color: UIColor.white,
      surfaceTintColor: UIColor.transparent,
      position: PopupMenuPosition.under,
      onSelected: _pick,
      itemBuilder: (_) => [
        for (final c in state.ownClubs)
          PopupMenuItem(
            key: ValueKey('club-pick:${c.id}'),
            value: c.id,
            child: Row(children: [
              Icon(Icons.check_rounded, size: 18, color: c.id == state.activeClubId ? UIColor.success : UIColor.transparent),
              const SizedBox(width: 8),
              Flexible(child: Text('${c.name} · ${c.students} em', style: c.id == state.activeClubId ? AppTextStyle.bodyStrong : AppTextStyle.body)),
            ]),
          ),
        if (state.canEdit) ...[
          const PopupMenuDivider(),
          PopupMenuItem(
            key: const ValueKey('club-add'),
            value: '',
            child: Row(children: [
              const Icon(Icons.add_rounded, size: 18, color: UIColor.red),
              const SizedBox(width: 8),
              Flexible(child: Text('Thêm câu lạc bộ', style: AppTextStyle.bodyStrong)),
            ]),
          ),
        ],
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(state.isClub ? state.clubName(state.activeClubId) : 'Ban tổ chức giải', style: AppTextStyle.bodyStrong.copyWith(color: widget.color))),
          if (state.isClub) Icon(Icons.expand_more_rounded, size: 20, color: widget.color),
        ]),
      ),
    );
  }
}

class _AddClubDialog extends StatefulWidget {
  const _AddClubDialog();

  @override
  State<_AddClubDialog> createState() => _AddClubDialogState();
}

class _AddClubDialogState extends State<_AddClubDialog> {
  final _name = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.read(context) as RentalState, name = _name.text.trim();
    setState(() => _saving = true);
    final ok = await runWithFeedback(context, () {
      if (name.length < 2) throw const AppException('Nhập tên câu lạc bộ.');
      if (state.ownClubs.any((c) => foldVietnamese(c.name) == foldVietnamese(name))) throw const AppException('Tài khoản đã có câu lạc bộ tên này.');
      return state.addClub(name);
    }, success: 'Đã thêm $name.');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Thêm câu lạc bộ',
        subtitle: 'Hồ sơ, điểm danh, học phí riêng. Dùng chung gói của tài khoản.',
        maxWidth: 480,
        body: AppTextField(key: const ValueKey('club-name'), label: 'Tên câu lạc bộ *', controller: _name, maxLength: 120),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(key: const ValueKey('club-save'), label: 'Thêm câu lạc bộ', loading: _saving, onPressed: _save),
        ],
      );
}

/// "Võ đường A 30 em + Võ đường B 25 em = 55 em, nên dùng Gói Vừa."
String planAdvice(RentalState state) {
  final clubs = state.ownClubs, total = state.store.mine.students;
  final sum = clubs.length == 1 ? '${clubs.single.name} có $total em' : '${[for (final c in clubs) '${c.name} ${c.students} em'].join(' + ')} = $total em';
  return '$sum, nên dùng ${Plan.fitting(total).label}.';
}

/// The account is over its plan, or close to it; nothing while there is room.
class PlanNotice extends StatelessWidget {
  /// During the try-out, or once it ended: the plans to choose from.
  final VoidCallback? onPlans;

  const PlanNotice({super.key, this.onPlans});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context) as RentalState;
    final mine = state.store.mine, max = mine.plan.maxStudents;
    if (max == null || mine.expired || !mine.over && !mine.nearlyFull) return const SizedBox();
    final color = mine.over ? UIColor.redText : UIColor.text;
    final VoidCallback? act = !state.store.prices.plansOpen || mine.pending != null
        ? null
        : mine.canUpgrade
            ? () => showUpgradeDialog(context, state.store)
            : onPlans;
    return Container(
      key: const ValueKey('plan-notice'),
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: mine.over ? UIColor.redSoft : UIColor.white,
        border: Border.all(color: mine.over ? UIColor.redLine : UIColor.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          mine.over ? 'Vượt mức ${mine.plan.label}: ${mine.students}/$max võ sinh' : '${mine.plan.label} sắp đầy: ${mine.students}/$max võ sinh',
          style: AppTextStyle.h3.copyWith(color: color),
        ),
        const SizedBox(height: 4),
        Text(
          mine.over ? '${planAdvice(state)} Vẫn thêm được võ sinh, dữ liệu không bị khóa.' : 'Khi vượt mức vẫn thêm được võ sinh, web sẽ nhắc nâng gói.',
          style: AppTextStyle.body,
        ),
        if (mine.over && mine.pending != null) ...[
          const SizedBox(height: 8),
          Text('Đang chờ xác nhận: ${mine.pending!.label}.', style: AppTextStyle.bodyStrong),
        ],
        if (mine.over && act != null) ...[
          const SizedBox(height: 12),
          AppButton(key: const ValueKey('plan-upgrade'), label: mine.canUpgrade ? 'Nâng gói' : 'Chọn gói', icon: Icons.trending_up_rounded, onPressed: act),
        ],
      ]),
    );
  }
}

Future<void> showUpgradeDialog(BuildContext context, RentalStore store) => showDialog(context: context, builder: (_) => _UpgradeDialog(store: store));

/// A larger plan for the days left: the sum line by line, and its QR code.
class _UpgradeDialog extends StatefulWidget {
  final RentalStore store;

  const _UpgradeDialog({required this.store});

  @override
  State<_UpgradeDialog> createState() => _UpgradeDialogState();
}

class _UpgradeDialogState extends State<_UpgradeDialog> {
  late Plan _plan = widget.store.mine.nextPlan;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context) as RentalState;
    final store = widget.store, mine = store.mine;
    final u = mine.upgradeTo(_plan, store.prices);
    Widget line(String label, String value, {bool total = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(label, style: total ? AppTextStyle.h3 : AppTextStyle.body)),
            const SizedBox(width: 12),
            Text(value, style: total ? AppTextStyle.h3.copyWith(color: UIColor.redText) : AppTextStyle.bodyStrong),
          ]),
        );
    return AppDialog(
      key: const ValueKey('upgrade-dialog'),
      title: 'Nâng gói',
      subtitle: 'Đang dùng ${mine.plan.label}, còn ${mine.daysLeft} ngày. Ngày hết hạn ${formatDate(mine.expires)} giữ nguyên.',
      maxWidth: 600,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(planAdvice(state), style: AppTextStyle.body),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in Plan.values.skip(mine.plan.index + 1))
            ChoiceChip(
              key: ValueKey('upgrade:${p.name}'),
              label: Text('${p.label} · ${p.limit}', style: AppTextStyle.small),
              selected: p == _plan,
              selectedColor: UIColor.redSoft,
              onSelected: (_) => setState(() => _plan = p),
            ),
        ]),
        const SizedBox(height: 14),
        line('${_plan.label} cho ${mine.daysLeft} ngày còn lại', formatVnd(u.next)),
        line('Trừ phần ${mine.plan.label} đã trả, chưa dùng', '-${formatVnd(u.credit)}'),
        const Divider(color: UIColor.line),
        line('Còn phải trả', formatVnd(u.due), total: true),
        const SizedBox(height: 16),
        if (!_plan.holds(mine.students))
          AppNotice('Tài khoản có ${mine.students} võ sinh, vượt mức của ${_plan.label}. Hãy chọn gói lớn hơn.', error: true)
        else if (u.due > 0)
          TransferQrView(account: kDemoAccount, amount: u.due, content: 'VDS NANG ${_plan.code} VO DUONG MAU', fileName: 'qr nang goi'),
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        if (_plan.holds(mine.students))
          AppButton(
            key: const ValueKey('upgrade-paid'),
            label: 'Tôi đã chuyển khoản',
            icon: Icons.check_rounded,
            onPressed: () {
              store.order(Order.upgrade(u, DateTime.now()));
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã báo chuyển khoản. Gói đổi ngay khi bên cung cấp xác nhận.')));
            },
          ),
      ],
    );
  }
}
