import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:presentation/widgets/vip_plans.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Quản lý · VIP": what the page does and, when a master allows buying, the prices. A Trưởng CLB picks a
/// plan there, pays by its QR code and sends the bill; [renew] is for a club that is VIP already.
Future<void> showVipOrderDialog(BuildContext context, {bool renew = false}) =>
    showDialog(context: context, builder: (_) => _VipOrderDialog(renew: renew));

class _VipOrderDialog extends StatefulWidget {
  final bool renew;

  const _VipOrderDialog({required this.renew});

  @override
  State<_VipOrderDialog> createState() => _VipOrderDialogState();
}

class _VipOrderDialogState extends State<_VipOrderDialog> {
  VipPlan? _picked;
  int? _months;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final until = state.clubVipUntil;
    // another plan would hold for the time left too: that one is settled with a master
    final held = state.clubIsVip ? state.clubVipPlan ?? VipPlan.basic : null;
    final plan = held ?? _picked;
    final months = _months;
    final waiting = state.waitingVipPayment();
    final refused = state.webPayments.where((p) => p.kind == WebPaymentKind.vip && p.clubId == state.activeClubId).firstOrNull;
    final open = state.webPrices.vipOpen;
    return AppDialog(
      title: widget.renew ? 'Gia hạn VIP' : 'Quản lý câu lạc bộ (VIP)',
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (held != null) ...[
          Text(
            'Đang dùng ${held.label} đến ${formatDate(until!.toLocal())}; thời gian mới được cộng tiếp. Muốn đổi gói giữa chừng: liên hệ admin Liên đoàn.',
            style: AppTextStyle.body,
          ),
          const SizedBox(height: 16),
        ] else if (until != null) ...[
          AppNotice('VIP của câu lạc bộ đã hết hạn lúc ${formatDateTime(until.toLocal())}.', error: true),
          const SizedBox(height: 16),
        ],
        Text('Tính năng', style: AppTextStyle.h3),
        const VipFeatureList(),
        const SizedBox(height: 20),
        if (open) ...[
          Text(until == null ? 'Bảng giá' : 'Tiền gia hạn', style: AppTextStyle.h3),
          const SizedBox(height: 10),
          const VipPriceTable(),
          const SizedBox(height: 16),
        ],
        if (!state.isClubHead)
          Text('Trưởng CLB đăng ký và gửi bill chuyển khoản tại đây.', style: AppTextStyle.body)
        else if (waiting != null)
          AppNotice(
            key: const ValueKey('vip-bill-waiting'),
            'Đã gửi bill ${waiting.label} (${formatVnd(waiting.amount)}) ngày ${formatDate(waiting.createdAt.toLocal())}. '
            'VIP mở khi admin Liên đoàn xác nhận đã nhận tiền.',
          )
        else if (!open)
          Text('Trang dành cho câu lạc bộ VIP: liên hệ admin Liên đoàn để được kích hoạt.', key: const ValueKey('vip-closed'), style: AppTextStyle.body)
        else ...[
          if (refused?.status == WebPaymentStatus.rejected) ...[
            AppNotice('Bill ${refused!.label} chưa được chấp nhận. Lý do: ${refused.rejectReason ?? ''}', error: true),
            const SizedBox(height: 14),
          ],
          if (held == null) ...[
            Text('1. Chọn gói', style: AppTextStyle.bodyStrong),
            const SizedBox(height: 6),
            VipPlanChips(selected: plan, onSelected: (p) => setState(() => _picked = p)),
            const SizedBox(height: 14),
          ],
          Text('${held == null ? '2. ' : ''}Chọn thời gian', style: AppTextStyle.bodyStrong),
          const SizedBox(height: 6),
          VipMonthChips(selected: months, onSelected: (m) => setState(() => _months = m)),
          if (plan != null && months != null) ...[
            const SizedBox(height: 18),
            WebPayView(
              key: ValueKey('vip-pay:${plan.id}:$months'),
              amount: state.webPrices.vipPrice(plan, months),
              content: vipTransferContent(plan, months, state.clubName(state.activeClubId)),
              onSend: (bill, amount) => state.sendWebPayment(WebPaymentKind.vip, bill: bill, amount: amount, plan: plan, months: months),
            ),
          ],
        ],
      ]),
      actions: [AppButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}

/// The website fee of a club's tournament request: its QR code and the bill.
Future<void> showWebFeeDialog(BuildContext context, TournamentRequest request) => showDialog(
      context: context,
      builder: (ctx) {
        final state = AppScope.of(ctx);
        final paid = state.webPaymentOfRequest(request.id);
        return AppDialog(
          key: const ValueKey('web-fee-dialog'),
          title: 'Phí sử dụng web cho giải',
          subtitle: request.name,
          maxWidth: 640,
          body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (paid != null)
              AppNotice('Đã gửi bill ${formatVnd(paid.amount)}. Admin Liên đoàn sẽ xác nhận khi nhận được tiền.')
            else ...[
              if (request.pending) ...[
                const AppNotice('Tờ trình đang chờ duyệt: có thể chuyển khoản ngay, hoặc đợi được duyệt rồi đóng ở nút "Đóng phí web".'),
                const SizedBox(height: 16),
              ],
              WebPayView(
                amount: request.webFee!,
                content: webFeeTransferContent(request, state.clubName(request.clubId)),
                onSend: (bill, amount) => state.sendWebPayment(WebPaymentKind.tournament, bill: bill, amount: amount, requestId: request.id),
              ),
            ],
          ]),
          actions: [AppButton(label: paid == null ? 'Để sau' : 'Đóng', onPressed: () => Navigator.of(ctx).pop())],
        );
      },
    );

/// State of a tournament request's website fee, for the club and the staff; null without one.
String? webFeeStatus(AppState state, TournamentRequest r) {
  if (r.useWeb != true) return null;
  final paid = state.webPaymentOfRequest(r.id);
  // more athletes were announced after the payment
  final short = paid == null ? 0 : (r.webFee ?? 0) - paid.amount;
  return switch (paid?.status) {
        WebPaymentStatus.confirmed => 'Phí web: đã thu',
        WebPaymentStatus.pending => 'Phí web: đã gửi bill, chờ admin xác nhận',
        _ => 'Phí web: chưa đóng',
      } +
      (short > 0 ? ' · ${formatVnd(paid!.amount)}, thấp hơn mức phí ${formatVnd(short)}' : '');
}

/// The QR code of the account the masters gave, then the bill to send once the transfer is made.
class WebPayView extends StatefulWidget {
  final int amount;
  final String content;
  final Future<void> Function(PickedFile bill, int amount) onSend;

  /// Replaced in tests.
  static Future<PickedImage?> Function(BuildContext context) pickBill =
      (context) => pickImageFile(context, maxWidth: 1600, maxHeight: 2400, kind: PictureKind.document);

  const WebPayView({super.key, required this.amount, required this.content, required this.onSend});

  @override
  State<WebPayView> createState() => _WebPayViewState();
}

class _WebPayViewState extends State<WebPayView> {
  PickedImage? _bill;
  bool _sending = false;

  Future<void> _pick() async {
    final bill = await WebPayView.pickBill(context);
    if (bill != null && mounted) setState(() => _bill = bill);
  }

  Future<void> _send() async {
    final bill = _bill!;
    setState(() => _sending = true);
    await runWithFeedback(context, () => widget.onSend(PickedFile(bill.bytes, 'bill.jpg', bill.mimeType), widget.amount),
        success: 'Đã gửi bill cho admin Liên đoàn.');
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final account = AppScope.of(context).webPaymentAccount;
    if (account == null) {
      return AppNotice('Số tiền: ${formatVnd(widget.amount)}. Chưa có mã QR: admin Liên đoàn chưa nhập số tài khoản nhận tiền.');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TransferQrView(account: account, amount: widget.amount, content: widget.content, fileName: 'qr ${widget.content}'),
      const SizedBox(height: 18),
      Text('Chuyển khoản xong, gửi ảnh bill', style: AppTextStyle.bodyStrong),
      const SizedBox(height: 8),
      if (_bill case final bill?) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.memory(bill.bytes, height: 180, fit: BoxFit.contain, semanticLabel: 'Ảnh bill'),
          ),
        ),
        const SizedBox(height: 10),
      ],
      Wrap(spacing: 8, runSpacing: 8, children: [
        AppOutlineButton(
          key: const ValueKey('web-bill-pick'),
          label: _bill == null ? 'Chọn ảnh bill' : 'Chọn ảnh khác',
          icon: Icons.receipt_long_outlined,
          onPressed: _sending ? null : _pick,
        ),
        AppButton(
          key: const ValueKey('web-bill-send'),
          label: 'Gửi bill cho admin',
          icon: Icons.send_rounded,
          loading: _sending,
          onPressed: _bill == null || _sending ? null : _send,
        ),
      ]),
    ]);
  }
}
