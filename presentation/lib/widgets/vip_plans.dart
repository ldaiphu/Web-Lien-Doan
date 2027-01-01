import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

String _term(int months) => months == 1 ? 'Từng tháng' : '$months tháng';

/// Prices of the VIP plans: one row per length paid at once, the cheapest month first.
class VipPriceTable extends StatelessWidget {
  const VipPriceTable({super.key});

  @override
  Widget build(BuildContext context) {
    Widget cell(List<Widget> lines) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: lines),
        );
    return Table(
      key: const ValueKey('vip-prices'),
      border: TableBorder.all(color: UIColor.line),
      columnWidths: const {0: FlexColumnWidth(0.8)},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(decoration: const BoxDecoration(color: UIColor.iconBg), children: [
          cell([Text('Đóng', style: AppTextStyle.bodyStrong)]),
          for (final p in VipPlan.values) cell([Text(p.label, style: AppTextStyle.bodyStrong), Text(p.includes, style: AppTextStyle.small)]),
        ]),
        for (final m in kVipMonths.reversed)
          TableRow(children: [
            cell([Text(_term(m), style: AppTextStyle.body)]),
            for (final p in VipPlan.values)
              cell([
                Text('${formatVnd(p.monthly(m))}/tháng', style: AppTextStyle.bodyStrong),
                if (m > 1) Text('đóng một lần ${formatVnd(p.prices[m])}', style: AppTextStyle.small),
              ]),
          ]),
      ],
    );
  }
}

/// Masters: starts or extends the VIP of the Trưởng CLB account [head], by plan and months.
Future<void> showVipGrantDialog(BuildContext context, Coach head) =>
    showDialog(context: context, builder: (_) => _VipGrantDialog(head: head));

class _VipGrantDialog extends StatefulWidget {
  final Coach head;

  const _VipGrantDialog({required this.head});

  @override
  State<_VipGrantDialog> createState() => _VipGrantDialogState();
}

class _VipGrantDialogState extends State<_VipGrantDialog> {
  late final ClubVip? _old = AppScope.read(context).vipOf(widget.head.userId);
  late VipPlan _plan = _old?.plan ?? VipPlan.basic;
  int _months = 1;
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).setClubVip(widget.head.userId, _months, plan: _plan),
      success: '${_old == null ? 'Đã kích hoạt' : 'Đã gia hạn'} VIP ${_plan.label} $_months tháng cho ${widget.head.fullName}.',
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final old = _old;
    return AppDialog(
      title: old == null ? 'Kích hoạt VIP' : 'Gia hạn VIP',
      subtitle: widget.head.fullName,
      maxWidth: 480,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (old != null) ...[
          Text('Đang dùng ${old.plan.label} đến ${formatDate(old.expiresAt.toLocal())}. Thời gian mới được cộng tiếp.', style: AppTextStyle.body),
          const SizedBox(height: 14),
        ],
        Text('Gói', style: AppTextStyle.bodyStrong),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in VipPlan.values)
            ChoiceChip(
              key: ValueKey('vip-plan:${p.id}'),
              label: Text('${p.label}: ${p.includes.toLowerCase()}', style: AppTextStyle.small),
              selected: _plan == p,
              onSelected: (_) => setState(() => _plan = p),
            ),
        ]),
        const SizedBox(height: 14),
        Text('Thời gian', style: AppTextStyle.bodyStrong),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in kVipMonths)
            ChoiceChip(
              key: ValueKey('vip-months:$m'),
              label: Text('$m tháng', style: AppTextStyle.small),
              selected: _months == m,
              onSelected: (_) => setState(() => _months = m),
            ),
        ]),
        const SizedBox(height: 16),
        Text('Số tiền cần thu: ${formatVnd(_plan.prices[_months])}', key: const ValueKey('vip-amount'), style: AppTextStyle.h3),
        Text('${formatVnd(_plan.monthly(_months))}/tháng. Thu tiền trước rồi mới kích hoạt.', style: AppTextStyle.small),
        if (old != null && old.plan != _plan) ...[
          const SizedBox(height: 12),
          AppNotice('Đổi sang ${_plan.label} có hiệu lực ngay, cho cả thời gian còn lại của ${old.plan.label}. Số tiền trên chưa tính phần chênh lệch này.'),
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(key: const ValueKey('vip-save'), label: old == null ? 'Kích hoạt' : 'Gia hạn', loading: _saving, onPressed: _saving ? null : _save),
      ],
    );
  }
}
