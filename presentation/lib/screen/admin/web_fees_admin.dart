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
