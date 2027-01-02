import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/fee_payment.dart' show parseVnd;
import 'package:ui_kit/ui_kit.dart';

/// What "Quản lý" gives a VIP club: its tabs, and the list a club sees before it buys.
enum VipFeature {
  attendance(Icons.fact_check_outlined, 'Điểm danh', 'Theo lịch tập, HLV và trợ giảng cùng điểm danh; tải bảng tổng hợp tháng.'),
  tuition(Icons.payments_outlined, 'Học phí', 'Theo tháng hoặc theo buổi; mã QR gửi phụ huynh, số tiền còn nợ từng em.'),
  examFees(Icons.workspace_premium_outlined, 'Lệ phí thi đai', 'Tiền thu mỗi em ở từng kỳ thi; mã QR gửi phụ huynh, em nào chưa đóng.'),
  photos(Icons.photo_library_outlined, 'Kho ảnh', 'Lưu ảnh của câu lạc bộ, tải về khi cần; khách vào web không xem được.', VipPlan.album);

  final IconData icon;
  final String label;
  final String about;

  /// The first plan that has it.
  final VipPlan from;

  const VipFeature(this.icon, this.label, this.about, [this.from = VipPlan.basic]);

  /// "Gói 1, Gói 2".
  String get plans => [for (final p in VipPlan.values) if (p.id >= from.id) p.label].join(', ');
}

/// The features of "Quản lý", each with the plans that have it.
class VipFeatureList extends StatelessWidget {
  const VipFeatureList({super.key});

  @override
  Widget build(BuildContext context) => Column(key: const ValueKey('vip-features'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final f in VipFeature.values)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AppIconBadge(f.icon, red: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(f.label, style: AppTextStyle.bodyStrong),
                    AppPill(f.plans),
                  ]),
                  const SizedBox(height: 2),
                  Text(f.about, style: AppTextStyle.small),
                ]),
              ),
            ]),
          ),
      ]);
}

String _term(int months) => months == 1 ? 'Từng tháng' : '$months tháng';

/// "Gói 1: 1 tháng 119.000 đ · 6 tháng 654.000 đ · 12 tháng 1.188.000 đ"; a line breaks between the lengths only.
String vipPriceLine(WebPrices prices, VipPlan plan) =>
    '${plan.label}: ${[for (final m in kVipMonths) '$m tháng ${formatVnd(prices.vipPrice(plan, m))}'.replaceAll(' ', '\u00a0')].join(' · ')}';

/// Prices of the VIP plans: one row per length paid at once, the cheapest month first.
class VipPriceTable extends StatelessWidget {
  const VipPriceTable({super.key});

  @override
  Widget build(BuildContext context) {
    final prices = AppScope.of(context).webPrices;
    Widget cell(List<Widget> lines) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: lines),
        );
    return Table(
      key: const ValueKey('vip-prices'),
      border: TableBorder.all(color: UIColor.line),
      columnWidths: {0: FlexColumnWidth(isPhone(context) ? 0.62 : 0.8)},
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
                FittedBox(fit: BoxFit.scaleDown, child: Text('${formatVnd(prices.vipMonthly(p, m))}/tháng', style: AppTextStyle.bodyStrong)),
                if (m > 1) Text('đóng một lần ${formatVnd(prices.vipPrice(p, m))}', style: AppTextStyle.small),
              ]),
          ]),
      ],
    );
  }
}

/// Choice of a plan.
class VipPlanChips extends StatelessWidget {
  final VipPlan? selected;
  final ValueChanged<VipPlan> onSelected;

  const VipPlanChips({super.key, required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in VipPlan.values)
          ChoiceChip(
            key: ValueKey('vip-plan:${p.id}'),
            label: Text('${p.label}: ${p.includes.toLowerCase()}', style: AppTextStyle.small),
            selected: selected == p,
            onSelected: (_) => onSelected(p),
          ),
      ]);
}

/// Choice of the months paid at once.
class VipMonthChips extends StatelessWidget {
  final int? selected;
  final ValueChanged<int> onSelected;

  const VipMonthChips({super.key, required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in kVipMonths)
          ChoiceChip(
            key: ValueKey('vip-months:$m'),
            label: Text('$m tháng', style: AppTextStyle.small),
            selected: selected == m,
            onSelected: (_) => onSelected(m),
          ),
      ]);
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
  late final _prices = AppScope.read(context).webPrices;
  final _form = GlobalKey<FormState>();
  final _note = TextEditingController();
  late final _amount = TextEditingController(text: groupThousands(_prices.vipPrice(_plan, _months)));

  void _fillAmount() => _amount.text = groupThousands(_prices.vipPrice(_plan, _months));

  @override
  void dispose() {
    _note.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).recordWebPayment(
        WebPaymentKind.vip,
        amount: parseVnd(_amount.text)!,
        userId: widget.head.userId,
        plan: _plan,
        months: _months,
        note: _note.text,
      ),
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
    final waiting = AppScope.of(context).waitingVipPayment(widget.head.userId);
    return AppDialog(
      title: old == null ? 'Kích hoạt VIP' : 'Gia hạn VIP',
      subtitle: widget.head.fullName,
      maxWidth: 480,
      body: Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (waiting != null) ...[
          AppNotice('Câu lạc bộ đã gửi bill ${waiting.label}: xác nhận ở tab "VIP & phí web", không kích hoạt ở đây.', error: true),
          const SizedBox(height: 14),
        ],
        if (old != null) ...[
          Text('Đang dùng ${old.plan.label} đến ${formatDate(old.expiresAt.toLocal())}. Thời gian mới được cộng tiếp.', style: AppTextStyle.body),
          const SizedBox(height: 14),
        ],
        Text('Gói', style: AppTextStyle.bodyStrong),
        const SizedBox(height: 6),
        VipPlanChips(selected: _plan, onSelected: (p) => setState(() {
          _plan = p;
          _fillAmount();
        })),
        const SizedBox(height: 14),
        Text('Thời gian', style: AppTextStyle.bodyStrong),
        const SizedBox(height: 6),
        VipMonthChips(selected: _months, onSelected: (m) => setState(() {
          _months = m;
          _fillAmount();
        })),
        const SizedBox(height: 16),
        AppTextField(
          key: const ValueKey('vip-amount'),
          label: 'Số tiền đã thu (đ) *',
          controller: _amount,
          keyboardType: TextInputType.number,
          maxLength: 12,
          validator: (v) => switch (parseVnd(v ?? '')) { final n? when n <= 100000000 => null, _ => 'Nhập số tiền; tặng thì nhập 0.' },
        ),
        Text('Điền sẵn theo bảng giá (${formatVnd(_prices.vipMonthly(_plan, _months))}/tháng). Khoản này được ghi vào sổ "VIP & phí web".', style: AppTextStyle.small),
        const SizedBox(height: 12),
        AppTextField(key: const ValueKey('vip-note'), label: 'Ghi chú (tiền mặt, chuyển khoản, tặng…)', controller: _note, maxLength: 300),
        if (old != null && old.plan != _plan) ...[
          const SizedBox(height: 12),
          AppNotice('Đổi sang ${_plan.label} có hiệu lực ngay, cho cả thời gian còn lại của ${old.plan.label}. Số tiền trên chưa tính phần chênh lệch này.'),
        ],
      ])),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(key: const ValueKey('vip-save'), label: old == null ? 'Kích hoạt' : 'Gia hạn', loading: _saving, onPressed: _saving || waiting != null ? null : _save),
      ],
    );
  }
}
