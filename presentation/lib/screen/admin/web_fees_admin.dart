import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// "VIP & phí web" (masters): the receiving account, the bills to confirm, who is VIP and until when,
/// and the book of every sale with the money of each month.
class WebFeesAdmin extends StatefulWidget {
  const WebFeesAdmin({super.key});

  @override
  State<WebFeesAdmin> createState() => _WebFeesAdminState();
}

class _WebFeesAdminState extends State<WebFeesAdmin> {
  int _year = DateTime.now().year;

  Future<void> _refuse(WebPayment p) async {
    final reason = await showDialog<String>(context: context, builder: (_) => _RefuseDialog(payment: p));
    if (reason == null || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).decideWebPayment(p.id, confirm: false, reason: reason),
        success: p.confirmed ? 'Đã đưa khoản này ra khỏi sổ.' : 'Đã báo lý do cho câu lạc bộ.');
  }

  Future<void> _confirm(WebPayment p) async {
    final ok = await confirmDialog(
      context,
      title: 'Xác nhận đã nhận tiền',
      message: '${p.clubName} · ${p.label} · ${formatVnd(p.amount)}.\n'
          'Hãy kiểm tra tiền đã vào tài khoản, không chỉ nhìn ảnh bill.${p.kind == WebPaymentKind.vip ? ' VIP mở ngay sau khi xác nhận.' : ''}',
      confirmLabel: 'Đã nhận tiền',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).decideWebPayment(p.id, confirm: true),
        success: p.kind == WebPaymentKind.vip ? 'Đã xác nhận và mở VIP.' : 'Đã xác nhận phí web.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final now = DateTime.now();
    final pending = state.webPayments.where((p) => p.pending).toList();
    final years = {now.year, _year, for (final p in state.webPayments) p.day.year}.toList()..sort((a, b) => b.compareTo(a));
    final book = [for (final p in state.webPayments) if (!p.pending && p.day.year == _year) p]..sort((a, b) => b.day.compareTo(a.day));
    final sales = webSalesOf(state.webPayments, _year);
    final vips = state.clubVips.values.where((v) => v.active).toList()..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));
    final ending = [for (final v in vips) if (v.expiresAt.difference(now).inDays < 30) v];
    final stats = [
      for (final plan in VipPlan.values)
        AppStatCard(label: 'Đang dùng ${plan.label}', value: '${vips.where((v) => v.plan == plan).length}', icon: Icons.workspace_premium_outlined),
      AppStatCard(label: 'Hết hạn trong 30 ngày', value: '${ending.length}', icon: Icons.hourglass_bottom_rounded, red: ending.isNotEmpty),
      AppStatCard(
        label: 'Đã thu năm $_year',
        value: formatVnd(sales.fold<int>(0, (n, s) => n + s.amount)),
        icon: Icons.payments_outlined,
        textValue: true,
      ),
    ];
    return AppPanel(
      padding: EdgeInsets.all(isPhone(context) ? 16 : 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const AppSectionHeader(
          title: 'VIP & phí sử dụng web',
          note: 'Chỉ admin Liên đoàn thấy trang này. Các khoản ở đây không cộng vào "Thu chi".',
        ),
        const SizedBox(height: 14),
        AccountBar(
          account: state.webPaymentAccount,
          label: 'Tài khoản nhận tiền',
          missing: 'Chưa có số tài khoản: câu lạc bộ chưa thấy mã QR.',
          onEdit: () => showPaymentAccountDialog(
            context,
            title: 'Tài khoản nhận phí web',
            subtitle: 'Dùng cho gói VIP và phí dùng web của giải',
            note: 'Các câu lạc bộ đã đăng nhập thấy tài khoản này trong mã QR.',
            current: state.webPaymentAccount,
            onSave: state.saveWebPaymentAccount,
          ),
        ),
        const SizedBox(height: 14),
        _switch('web-open:vip', 'Câu lạc bộ mua VIP trên web', 'Câu lạc bộ thấy bảng giá, tiền gia hạn, mã QR và nút gửi bill ở "Quản lý · VIP".',
            'Câu lạc bộ chỉ thấy các tính năng, không thấy giá; admin vẫn kích hoạt VIP trực tiếp được.', state.webPrices.vipOpen,
            (v) => state.webPrices.copyWith(vipOpen: v)),
        const SizedBox(height: 10),
        _switch('web-open:tournament', 'Phí web của giải đấu', 'Tờ trình xin tổ chức giải hỏi có dùng web không, tính phí và hiện mã QR.',
            'Tờ trình không hỏi dùng web và không nói đến phí.', state.webPrices.tournamentOpen,
            (v) => state.webPrices.copyWith(tournamentOpen: v)),
        if (state.webPaymentAccount == null && (state.webPrices.vipOpen || state.webPrices.tournamentOpen)) ...[
          const SizedBox(height: 10),
          const AppNotice('Đang bật nhưng chưa có số tài khoản: câu lạc bộ chưa chuyển khoản được.', error: true),
        ],
        const SizedBox(height: 14),
        _PriceList(state: state),
        const SizedBox(height: 14),
        if (isWide(context))
          AppStatRow(stats: stats)
        else ...[
          AppStatRow(stats: stats.sublist(0, 2)),
          const SizedBox(height: 10),
          AppStatRow(stats: stats.sublist(2)),
        ],
        const SizedBox(height: 22),
        Text('Bill chờ xác nhận (${pending.length})', style: AppTextStyle.h3),
        if (pending.isEmpty)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('Không có bill nào đang chờ.', style: AppTextStyle.small)),
        for (final p in pending) ...[const SizedBox(height: 10), _row(p)],
        if (ending.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text('Sắp hết hạn VIP', style: AppTextStyle.h3),
          for (final v in ending)
            if (state.coaches.where((c) => c.userId == v.userId).firstOrNull case final c?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('${state.clubName(c.clubId)} · ${c.fullName} · ${v.plan.label} · đến ${formatDate(v.expiresAt.toLocal())}',
                    key: ValueKey('vip-ending:${v.userId}'), style: AppTextStyle.body),
              ),
        ],
        const SizedBox(height: 22),
        Wrap(spacing: 14, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Sổ thu', style: AppTextStyle.h3),
          SizedBox(
            width: 130,
            child: AppDropdown<int>(
              key: const ValueKey('web-fees-year'),
              value: _year,
              items: [for (final y in years) (y, 'Năm $y')],
              onChanged: (y) => setState(() => _year = y ?? now.year),
            ),
          ),
          if (book.isNotEmpty)
            ExportButtons(table: () => webFeesExport(state, _year), fileName: exportFileName(['vip va phi web', '$_year'])),
        ]),
        if (book.isEmpty)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('Chưa có khoản nào trong năm $_year.', style: AppTextStyle.small))
        else ...[
          for (final s in sales)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'Tháng ${s.month}: ${formatVnd(s.amount)}', style: AppTextStyle.bodyStrong),
                  TextSpan(
                    text: '  ·  ${[for (final plan in VipPlan.values) '${plan.label}: ${s.plans[plan]} lượt', 'giải: ${s.tournaments}'].join('  ·  ')}',
                    style: AppTextStyle.small,
                  ),
                ]),
                key: ValueKey('web-sales:${s.month}'),
              ),
            ),
          const SizedBox(height: 14),
          PagedItems<WebPayment>(
            id: 'web-fees',
            unit: 'khoản',
            searchHint: 'Tìm câu lạc bộ, gói, giải',
            items: book,
            searchOf: (p) => '${p.clubName} ${p.payerName ?? ''} ${p.label}',
            builder: (shown) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final p in shown) ...[_row(p), const SizedBox(height: 10)],
            ]),
          ),
        ],
      ]),
    );
  }

  /// One feature clubs see, turned on or off at once; [prices] gives the list with the new value.
  Widget _switch(String key, String label, String on, String off, bool value, WebPrices Function(bool) prices) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
        child: MergeSemantics(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$label: ${value ? 'đang bật' : 'đang tắt'}', style: AppTextStyle.bodyStrong),
                Text(value ? on : off, style: AppTextStyle.small),
              ]),
            ),
            const SizedBox(width: 10),
            Switch(
              key: ValueKey(key),
              value: value,
              onChanged: (v) => runWithFeedback(context, () => AppScope.read(context).saveWebPrices(prices(v)),
                  success: v ? 'Đã bật: $label.' : 'Đã tắt: $label.'),
            ),
          ]),
        ),
      );

  Widget _row(WebPayment p) => Container(
        key: ValueKey('web-payment:${p.id}'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text('${p.clubName} · ${formatVnd(p.amount)}', style: AppTextStyle.bodyStrong)),
            const SizedBox(width: 8),
            AppPill(p.status.label, red: !p.confirmed),
          ]),
          const SizedBox(height: 4),
          Text('${p.kind == WebPaymentKind.vip ? p.label : 'Phí web cho giải: ${p.label}'}${p.payerName == null ? '' : ' · ${p.payerName}'}',
              style: AppTextStyle.body),
          Text(
            '${p.pending ? 'Gửi lúc ${formatDateTime(p.createdAt.toLocal())}' : formatDate(p.day)}'
            '${p.billPath == null ? ' · admin ghi trực tiếp' : ''}'
            '${p.note == null ? '' : ' · ${p.note}'}${p.rejectReason == null ? '' : ' · Lý do: ${p.rejectReason}'}',
            style: AppTextStyle.small,
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (p.pending)
              AppButton(key: ValueKey('web-confirm:${p.id}'), label: 'Đã nhận tiền', icon: Icons.check_rounded, onPressed: () => _confirm(p)),
            if (p.billPath case final path?)
              AppOutlineButton(
                key: ValueKey('web-bill:${p.id}'),
                label: 'Xem bill',
                icon: Icons.receipt_long_outlined,
                compact: true,
                onPressed: () => showDialog(context: context, builder: (_) => _BillDialog(payment: p, path: path)),
              ),
            if (p.status != WebPaymentStatus.rejected)
              AppOutlineButton(
                key: ValueKey('web-refuse:${p.id}'),
                label: p.pending ? 'Không chấp nhận' : 'Hủy ghi nhận',
                icon: Icons.close_rounded,
                compact: true,
                onPressed: () => _refuse(p),
              ),
          ]),
        ]),
      );
}

/// The price list, with the button to change it.
class _PriceList extends StatelessWidget {
  final AppState state;

  const _PriceList({required this.state});

  @override
  Widget build(BuildContext context) {
    final p = state.webPrices;
    return Container(
      key: const ValueKey('web-prices'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Bảng giá', style: AppTextStyle.bodyStrong),
        const SizedBox(height: 4),
        for (final plan in VipPlan.values)
          Text('VIP ${plan.label}: ${[for (final m in kVipMonths) '$m tháng ${formatVnd(p.vipPrice(plan, m))}'].join(' · ')}',
              style: AppTextStyle.body),
        Text('Giải đấu: ${[for (final (i, l) in p.tierLabels.indexed) '$l ${formatVnd(p.tournamentFees[i])}'].join(' · ')}',
            style: AppTextStyle.body),
        const SizedBox(height: 8),
        AppOutlineButton(
          key: const ValueKey('web-prices-edit'),
          label: 'Sửa bảng giá',
          icon: Icons.edit_outlined,
          compact: true,
          onPressed: () => showDialog(context: context, barrierDismissible: false, builder: (_) => const _PricesDialog()),
        ),
      ]),
    );
  }
}

class _PricesDialog extends StatefulWidget {
  const _PricesDialog();

  @override
  State<_PricesDialog> createState() => _PricesDialogState();
}

class _PricesDialogState extends State<_PricesDialog> {
  final _form = GlobalKey<FormState>();
  late final _old = AppScope.read(context).webPrices;
  late final _vip = {
    for (final p in VipPlan.values)
      p: {for (final m in kVipMonths) m: TextEditingController(text: groupThousands(_old.vipPrice(p, m)))},
  };
  late final _fees = [for (final n in _old.tournamentFees) TextEditingController(text: groupThousands(n))];
  late final _limits = [for (final n in _old.athleteLimits) TextEditingController(text: '$n')];
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [for (final m in _vip.values) ...m.values, ..._fees, ..._limits]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _limit(int i) => int.tryParse(_limits[i].text.trim());

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final now = AppScope.read(context).webPrices;
    final prices = WebPrices(
      vipOpen: now.vipOpen,
      tournamentOpen: now.tournamentOpen,
      vip: {for (final e in _vip.entries) e.key: {for (final m in e.value.entries) m.key: parseVnd(m.value.text)!}},
      athleteLimits: [_limit(0)!, _limit(1)!],
      tournamentFees: [for (final c in _fees) parseVnd(c.text)!],
    );
    final ok = await runWithFeedback(context, () => AppScope.read(context).saveWebPrices(prices), success: 'Đã lưu bảng giá.');
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
    }
  }

  Widget _money(String key, String label, TextEditingController c) => AppTextField(
        key: ValueKey(key),
        label: label,
        controller: c,
        keyboardType: TextInputType.number,
        maxLength: 12,
        validator: (v) => switch (parseVnd(v ?? '')) { final n? when n >= 1000 && n <= 100000000 => null, _ => 'Từ 1.000 đ đến 100.000.000 đ.' },
      );

  @override
  Widget build(BuildContext context) => AppDialog(
        key: const ValueKey('web-prices-dialog'),
        title: 'Sửa bảng giá',
        subtitle: 'Áp dụng cho bill và tờ trình gửi từ lúc lưu. Khoản đã ghi sổ và tờ trình đã gửi giữ mức cũ.',
        maxWidth: 680,
        body: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final p in VipPlan.values) ...[
              Text('VIP ${p.label}: ${p.includes.toLowerCase()}', style: AppTextStyle.bodyStrong),
              const SizedBox(height: 8),
              FormRow(children: [for (final m in kVipMonths) _money('price-vip:${p.id}:$m', '$m tháng (đ) *', _vip[p]![m]!)]),
              const SizedBox(height: 14),
            ],
            Text('Dùng web cho giải đấu, theo số VĐV dự kiến', style: AppTextStyle.bodyStrong),
            const SizedBox(height: 8),
            FormRow(children: [
              for (var i = 0; i < 2; i++)
                AppTextField(
                  key: ValueKey('price-limit:${i + 1}'),
                  label: 'Mức ${i + 1}: đến bao nhiêu VĐV *',
                  controller: _limits[i],
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  validator: (_) {
                    final n = _limit(i);
                    if (n == null || n < 1 || n > 5000) return 'Từ 1 đến 5000.';
                    return i == 1 && n <= (_limit(0) ?? 0) ? 'Phải lớn hơn mức 1.' : null;
                  },
                ),
            ]),
            const SizedBox(height: 8),
            FormRow(children: [
              for (var i = 0; i < 3; i++) _money('price-fee:${i + 1}', i < 2 ? 'Phí mức ${i + 1} (đ) *' : 'Phí khi đông hơn mức 2 (đ) *', _fees[i]),
            ]),
          ]),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          AppButton(key: const ValueKey('web-prices-save'), label: 'Lưu bảng giá', loading: _saving, onPressed: _saving ? null : _save),
        ],
      );
}

class _BillDialog extends StatefulWidget {
  final WebPayment payment;
  final String path;

  const _BillDialog({required this.payment, required this.path});

  @override
  State<_BillDialog> createState() => _BillDialogState();
}

class _BillDialogState extends State<_BillDialog> {
  late final _bytes = AppScope.read(context).repo.webBillBytes(widget.path);

  @override
  Widget build(BuildContext context) => AppDialog(
        key: const ValueKey('web-bill-dialog'),
        title: 'Bill chuyển khoản',
        subtitle: '${widget.payment.clubName} · ${widget.payment.label} · ${formatVnd(widget.payment.amount)}',
        maxWidth: 560,
        body: FutureBuilder(
          future: _bytes,
          builder: (context, s) => s.hasData
              ? Image.memory(s.data!, fit: BoxFit.contain, semanticLabel: 'Ảnh bill')
              : s.hasError
                  ? AppNotice(AppException.from(s.error!).message, error: true)
                  : const SizedBox(height: 160, child: Center(child: CircularProgressIndicator())),
        ),
        actions: [AppButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
      );
}

class _RefuseDialog extends StatefulWidget {
  final WebPayment payment;

  const _RefuseDialog({required this.payment});

  @override
  State<_RefuseDialog> createState() => _RefuseDialogState();
}

class _RefuseDialogState extends State<_RefuseDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paid = widget.payment.confirmed;
    return AppDialog(
      title: paid ? 'Hủy ghi nhận khoản thu' : 'Không chấp nhận bill',
      subtitle: paid
          ? 'Khoản này ra khỏi sổ thu. VIP đã mở vẫn giữ: muốn dừng thì dùng "Hủy VIP" ở tab CLB & tài khoản.'
          : 'Câu lạc bộ nhận lý do và có thể gửi bill khác.',
      maxWidth: 480,
      body: Form(
        key: _form,
        child: AppTextField(
          key: const ValueKey('web-refuse-reason'),
          label: 'Lý do *',
          controller: _reason,
          maxLines: 3,
          maxLength: 500,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Nhập lý do.' : null,
        ),
      ),
      actions: [
        AppOutlineButton(label: 'Quay lại', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('web-refuse-confirm'),
          label: paid ? 'Hủy ghi nhận' : 'Gửi lý do',
          onPressed: () {
            if (_form.currentState!.validate()) Navigator.of(context).pop(_reason.text.trim());
          },
        ),
      ],
    );
  }
}
