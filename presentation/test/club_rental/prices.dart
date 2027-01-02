// "Bảng giá" of the operator and the fee a club pays to run a tournament, in the demo only.
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:ui_kit/ui_kit.dart';

import 'store.dart';

/// "Đến 100 VĐV 200.000 đ · 101 đến 300 VĐV …".
String feeTiers(RentalPrices p) => [for (final (i, t) in p.tiers.indexed) '$t ${formatVnd(p.fees[i])}'].join(' · ');

/// The operator's price list, and whether clubs may buy by themselves.
class PricesPanel extends StatelessWidget {
  final RentalStore store;

  const PricesPanel({super.key, required this.store});

  Widget _switch(String key, String label, String off, bool value, ValueChanged<bool> onChanged) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: MergeSemantics(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$label: ${value ? 'đang bật' : 'đang tắt'}', style: AppTextStyle.bodyStrong),
                Text(value ? 'Câu lạc bộ thấy giá và mã QR để chuyển khoản.' : off, style: AppTextStyle.small),
              ]),
            ),
            const SizedBox(width: 10),
            Switch(key: ValueKey(key), value: value, activeTrackColor: UIColor.red, onChanged: onChanged),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = store.prices;
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Bảng giá', style: AppTextStyle.h2),
        const SizedBox(height: 6),
        for (final plan in Plan.values)
          Text('${plan.label} (${plan.limit.toLowerCase()}): ${[for (final m in kTerms) '$m tháng ${formatVnd(p.price(plan, m))}'].join(' · ')}',
              style: AppTextStyle.body),
        Text('Giải đấu: ${feeTiers(p)}', style: AppTextStyle.body),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: AppOutlineButton(
            key: const ValueKey('prices-edit'),
            label: 'Sửa bảng giá',
            icon: Icons.edit_outlined,
            onPressed: () => showDialog(context: context, barrierDismissible: false, builder: (_) => _PricesDialog(store: store)),
          ),
        ),
        _switch('plans-open', 'Mua gói trên web', 'Câu lạc bộ không tự mua hay gia hạn được.', p.plansOpen,
            (v) => store.savePrices(p.copyWith(plansOpen: v))),
        _switch('tournaments-open', 'Phí tổ chức giải', 'Câu lạc bộ không thấy phí giải đấu.', p.tournamentsOpen,
            (v) => store.savePrices(p.copyWith(tournamentsOpen: v))),
      ]),
    );
  }
}

class _PricesDialog extends StatefulWidget {
  final RentalStore store;

  const _PricesDialog({required this.store});

  @override
  State<_PricesDialog> createState() => _PricesDialogState();
}

class _PricesDialogState extends State<_PricesDialog> {
  final _form = GlobalKey<FormState>();
  late final _old = widget.store.prices;
  late final _plans = {for (final p in Plan.values) p: TextEditingController(text: '${_old.monthly[p]}')};
  late final _off = {for (final m in const [6, 12]) m: TextEditingController(text: '${_old.discountOf(m)}')};
  late final _limits = [for (final n in _old.limits) TextEditingController(text: '$n')];
  late final _fees = [for (final n in _old.fees) TextEditingController(text: '$n')];

  @override
  void dispose() {
    for (final c in [..._plans.values, ..._off.values, ..._limits, ..._fees]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _int(TextEditingController c) => int.tryParse(c.text.trim());

  void _save() {
    if (!_form.currentState!.validate()) return;
    final now = widget.store.prices;
    widget.store.savePrices(RentalPrices(
      plansOpen: now.plansOpen,
      tournamentsOpen: now.tournamentsOpen,
      monthly: {for (final e in _plans.entries) e.key: parseVnd(e.value.text)!},
      discounts: {for (final e in _off.entries) e.key: _int(e.value)!},
      limits: [for (final c in _limits) _int(c)!],
      fees: [for (final c in _fees) parseVnd(c.text)!],
    ));
    Navigator.of(context).pop();
  }

  Widget _field(String key, String label, TextEditingController c, String? Function() check) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppTextField(
            key: ValueKey(key), label: label, controller: c, keyboardType: TextInputType.number, maxLength: 12, validator: (_) => check()),
      );

  Widget _money(String key, String label, TextEditingController c) => _field(key, label, c, () {
        final n = parseVnd(c.text);
        return n != null && n >= 1000 && n <= 100000000 ? null : 'Từ 1.000 đ đến 100.000.000 đ.';
      });

  @override
  Widget build(BuildContext context) {
    Widget grid(List<Widget> children) =>
        ResponsiveGrid(columns: isPhone(context) ? 1 : children.length, spacing: 12, children: children);
    return AppDialog(
      title: 'Sửa bảng giá',
      subtitle: 'Áp dụng từ lúc lưu. Khoản đang chờ xác nhận và đã thu giữ giá cũ.',
      maxWidth: 680,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          grid([for (final p in Plan.values) _money('price-plan:${p.name}', '${p.label}, mỗi tháng (đ) *', _plans[p]!)]),
          grid([
            for (final m in _off.keys)
              _field('price-off:$m', 'Trả $m tháng, giảm (%) *', _off[m]!, () {
                final n = _int(_off[m]!);
                return n != null && n >= 0 && n <= 90 ? null : 'Từ 0 đến 90.';
              }),
          ]),
          Text('Tổ chức giải, theo số VĐV', style: AppTextStyle.bodyStrong),
          const SizedBox(height: 8),
          grid([
            for (final (i, c) in _limits.indexed)
              _field('price-limit:${i + 1}', 'Mức ${i + 1}: đến bao nhiêu VĐV *', c, () {
                final n = _int(c);
                if (n == null || n < 1 || n > 5000) return 'Từ 1 đến 5000.';
                return i == 1 && n <= (_int(_limits[0]) ?? 0) ? 'Phải lớn hơn mức 1.' : null;
              }),
          ]),
          grid([for (final (i, c) in _fees.indexed) _money('price-fee:${i + 1}', i < 2 ? 'Phí mức ${i + 1} (đ) *' : 'Phí khi đông hơn mức 2 (đ) *', c)]),
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(key: const ValueKey('prices-save'), label: 'Lưu bảng giá', onPressed: _save),
      ],
    );
  }
}

/// The club pays for one tournament it runs here.
class TournamentFeePanel extends StatefulWidget {
  final RentalStore store;

  const TournamentFeePanel({super.key, required this.store});

  @override
  State<TournamentFeePanel> createState() => _TournamentFeePanelState();
}

class _TournamentFeePanelState extends State<TournamentFeePanel> {
  final _name = TextEditingController();
  int? _tier;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prices = widget.store.prices;
    final tier = _tier;
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Phí tổ chức giải', style: AppTextStyle.h2),
        const SizedBox(height: 4),
        Text('Trả theo từng giải: đăng ký, thẻ, bốc thăm, bảng điểm và kết quả. Giá minh họa, chưa phải giá chính thức.', style: AppTextStyle.small),
        const SizedBox(height: 14),
        AppTextField(key: const ValueKey('tournament-name'), label: 'Tên giải *', controller: _name, maxLength: 120, onChanged: (_) => setState(() {})),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, label) in prices.tiers.indexed)
            ChoiceChip(
              key: ValueKey('tier:$i'),
              label: Text('$label · ${formatVnd(prices.fees[i])}', style: AppTextStyle.small),
              selected: tier == i,
              selectedColor: UIColor.redSoft,
              onSelected: (_) => setState(() => _tier = i),
            ),
        ]),
        if (tier != null && _name.text.trim().isEmpty) ...[
          const SizedBox(height: 12),
          Text('Nhập tên giải để hiện mã QR.', style: AppTextStyle.small),
        ] else if (tier != null) ...[
          const SizedBox(height: 20),
          TransferQrView(account: kDemoAccount, amount: prices.fees[tier], content: 'SVD GIAI VO DUONG MAU', fileName: 'qr phi giai dau'),
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('tournament-paid'),
              label: 'Tôi đã chuyển khoản',
              icon: Icons.check_rounded,
              onPressed: () =>
                  widget.store.order(Order.tournament('${_name.text.trim()} · ${prices.tiers[tier]}', prices.fees[tier], DateTime.now())),
            ),
          ),
        ],
      ]),
    );
  }
}
