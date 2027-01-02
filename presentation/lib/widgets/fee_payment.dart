import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/search_pick_field.dart';
import 'package:ui_kit/ui_kit.dart';

/// One club's fee for a belt exam or a tournament, as its payment QR code states it.
class FeePayment {
  final FeeKind kind;
  final String eventName;
  final DateTime day;
  final String clubName;
  final int amount;

  /// Null while nobody gave the receiving account.
  final PaymentAccount? account;

  const FeePayment({
    required this.kind,
    required this.eventName,
    required this.day,
    required this.clubName,
    required this.amount,
    required this.account,
  });

  /// What [clubId] still owes for [exam].
  factory FeePayment.exam(AppState state, BeltExam exam, String clubId) => FeePayment(
        kind: FeeKind.exam,
        eventName: exam.name,
        day: exam.examDate,
        clubName: state.clubName(clubId),
        amount: state.feeDue(FeeKind.exam, exam.id!, clubId, state.examFeeOf(exam, clubId)),
        account: state.paymentAccounts[null],
      );

  /// What [clubId] still owes for tournament [t], out of its [total].
  factory FeePayment.tournament(AppState state, Tournament t, String clubId, int total) => FeePayment(
        kind: FeeKind.tournament,
        eventName: t.name,
        day: t.startDate,
        clubName: state.unitName(t.id, clubId),
        amount: state.feeDue(FeeKind.tournament, t.id!, clubId, total),
        account: state.paymentAccounts[t.id],
      );

  String get content => feeTransferContent(kind, day, clubName);
}

/// The payment QR code of a club's fee, or why there is none yet.
class FeePaymentView extends StatelessWidget {
  final FeePayment payment;

  const FeePaymentView({super.key, required this.payment});

  @override
  Widget build(BuildContext context) {
    final a = payment.account;
    if (a == null) {
      return AppNotice(
        payment.kind == FeeKind.exam
            ? 'Chưa có mã QR: Văn phòng Liên đoàn chưa cập nhật số tài khoản nhận lệ phí.'
            : 'Chưa có mã QR: Liên đoàn chưa cập nhật số tài khoản nhận lệ phí của giải.',
      );
    }
    return TransferQrView(account: a, amount: payment.amount, content: payment.content, fileName: 'qr le phi ${payment.clubName}');
  }
}

/// A transfer QR code with the account, the amount and the note, each easy to copy.
class TransferQrView extends StatelessWidget {
  final PaymentAccount account;
  final int amount;
  final String content;

  /// Name of the downloaded picture, before it is made file safe.
  final String fileName;

  /// Text to send along with the picture; offers "Sao chép tin nhắn".
  final String? message;

  const TransferQrView({super.key, required this.account, required this.amount, required this.content, required this.fileName, this.message});

  Widget _line(BuildContext context, String label, String value, {String? copy}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 104, child: Text(label, style: AppTextStyle.muted)),
          Expanded(child: Text(value, style: AppTextStyle.bodyStrong)),
          if (copy != null)
            AppIconButton(
              icon: Icons.copy_rounded,
              tooltip: 'Sao chép ${label.toLowerCase()}',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: copy));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã sao chép: $copy')));
              },
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final a = account;
    final data = a.vietQr(amount: amount, content: content);
    final details = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _line(context, 'Ngân hàng', a.bankName),
      _line(context, 'Số tài khoản', a.accountNo, copy: a.accountNo),
      _line(context, 'Chủ tài khoản', a.accountName),
      _line(context, 'Số tiền', formatVnd(amount), copy: '$amount'),
      _line(context, 'Nội dung', content, copy: content),
      const SizedBox(height: 4),
      Text('BẢN CHẠY THỬ: mã QR mẫu, đừng chuyển tiền thật.', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.redText)),
      const SizedBox(height: 4),
      Text('Quét bằng ứng dụng ngân hàng; số tiền và nội dung đã điền sẵn. Kiểm tra tên người nhận trước khi chuyển.', style: AppTextStyle.small),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        AppOutlineButton(
          key: const ValueKey('fee-qr-download'),
          label: 'Tải ảnh QR',
          icon: Icons.download_rounded,
          compact: true,
          onPressed: () => downloadBytes(qrPng(data, scale: 12), '${exportFileName([fileName])}.png', 'image/png'),
        ),
        if (message case final text?)
          AppOutlineButton(
            key: const ValueKey('fee-qr-message'),
            label: 'Sao chép tin nhắn',
            icon: Icons.copy_rounded,
            compact: true,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép tin nhắn.')));
            },
          ),
      ]),
    ]);
    final code = Container(
      width: 208,
      height: 208,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: UIColor.certQrBg,
        border: Border.all(color: UIColor.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Image.memory(
        qrPng(data, scale: 6),
        key: ValueKey('fee-qr:$data'),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        gaplessPlayback: true,
        semanticLabel: 'Mã QR chuyển khoản',
      ),
    );
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 520
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Center(child: code), const SizedBox(height: 14), details])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [code, const SizedBox(width: 20), Expanded(child: details)]),
    );
  }
}

Future<void> showFeeQrDialog(BuildContext context, FeePayment payment) => showDialog(
      context: context,
      builder: (_) => AppDialog(
        key: const ValueKey('fee-qr-dialog'),
        title: payment.kind == FeeKind.exam ? 'Mã QR lệ phí thi thăng đai' : 'Mã QR lệ phí thi đấu',
        subtitle: '${payment.clubName} · ${payment.eventName}',
        maxWidth: 640,
        body: FeePaymentView(payment: payment),
      ),
    );

/// The receiving account in the staff's fee windows, with the button to enter or change it.
class PaymentAccountBar extends StatelessWidget {
  /// Null: the office's account for belt exam fees.
  final String? tournamentId;

  const PaymentAccountBar({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AccountBar(
      account: state.paymentAccounts[tournamentId],
      label: 'Tài khoản nhận lệ phí',
      missing: 'Chưa có số tài khoản nhận lệ phí: các đơn vị chưa thấy mã QR.',
      onEdit: !state.canEditPaymentAccount(tournamentId)
          ? null
          : () => editFeeAccount(context, tournamentId),
    );
  }
}

/// Enters or changes the account receiving fees: a tournament's, or the office's for belt exams (null).
Future<void> editFeeAccount(BuildContext context, String? tournamentId) {
  final state = AppScope.read(context);
  return showPaymentAccountDialog(
    context,
    title: 'Tài khoản nhận lệ phí',
    subtitle: tournamentId == null ? 'Dùng cho lệ phí của mọi kỳ thi thăng đai' : state.tournamentById(tournamentId)?.name,
    note: 'Mọi câu lạc bộ, đơn vị đã đăng nhập đều thấy tài khoản này.',
    tournamentId: tournamentId,
    current: state.paymentAccounts[tournamentId],
    onSave: state.savePaymentAccount,
  );
}

/// One line with the receiving [account], or a warning that it is [missing].
class AccountBar extends StatelessWidget {
  final PaymentAccount? account;
  final String label;
  final String missing;

  /// Null hides the button.
  final VoidCallback? onEdit;

  const AccountBar({super.key, required this.account, required this.label, required this.missing, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final a = account;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: a == null ? UIColor.deadlineBg : UIColor.surfaceSoft,
        border: Border.all(color: a == null ? UIColor.deadlineLine : UIColor.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            a == null
                ? missing
                : '$label: ${a.bankName} · ${a.accountNo} · ${a.accountName}',
            style: a == null ? AppTextStyle.body.copyWith(color: UIColor.deadlineText) : AppTextStyle.bodyStrong,
          ),
          if (onEdit != null)
            AppOutlineButton(
              key: const ValueKey('payment-account-edit'),
              label: a == null ? 'Nhập số tài khoản' : 'Đổi tài khoản',
              icon: Icons.account_balance_outlined,
              compact: true,
              onPressed: onEdit,
            ),
        ],
      ),
    );
  }
}

/// Enters or changes a receiving account; [note] says who will see it.
Future<void> showPaymentAccountDialog(
  BuildContext context, {
  required String title,
  required String? subtitle,
  required String note,
  String? tournamentId,
  required PaymentAccount? current,
  required Future<void> Function(PaymentAccount) onSave,
}) =>
    showDialog(
      context: context,
      builder: (_) => _PaymentAccountDialog(
        title: title,
        subtitle: subtitle,
        note: note,
        tournamentId: tournamentId,
        current: current,
        onSave: onSave,
      ),
    );

class _PaymentAccountDialog extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String note;
  final String? tournamentId;
  final PaymentAccount? current;
  final Future<void> Function(PaymentAccount) onSave;

  const _PaymentAccountDialog({
    required this.title,
    required this.subtitle,
    required this.note,
    required this.tournamentId,
    required this.current,
    required this.onSave,
  });

  @override
  State<_PaymentAccountDialog> createState() => _PaymentAccountDialogState();
}

class _PaymentAccountDialogState extends State<_PaymentAccountDialog> {
  final _form = GlobalKey<FormState>();
  late final _no = TextEditingController(text: widget.current?.accountNo);
  late final _name = TextEditingController(text: widget.current?.accountName);
  late String? _bank = widget.current?.bankName;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _no.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final bank = kVietQrBanks.where((b) => b.$2 == _bank).firstOrNull;
    final valid = _form.currentState!.validate();
    setState(() => _error = bank == null ? 'Vui lòng chọn ngân hàng.' : null);
    if (!valid || bank == null) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(PaymentAccount(
        tournamentId: widget.tournamentId,
        bankBin: bank.$1,
        accountNo: _no.text.replaceAll(RegExp(r'[\s.]'), ''),
        accountName: transferText(_name.text),
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: widget.title,
        subtitle: widget.subtitle,
        maxWidth: 520,
        body: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SearchPickField(
              key: const ValueKey('payment-bank'),
              label: 'Ngân hàng *',
              value: _bank,
              options: [for (final b in kVietQrBanks) b.$2],
              onChanged: (v) => setState(() => _bank = v),
            ),
            const SizedBox(height: 16),
            AppTextField(
              key: const ValueKey('payment-no'),
              label: 'Số tài khoản *',
              controller: _no,
              maxLength: 24,
              validator: (v) => RegExp(r'^[A-Za-z0-9]{4,19}$').hasMatch((v ?? '').replaceAll(RegExp(r'[\s.]'), ''))
                  ? null
                  : 'Số tài khoản gồm 4–19 chữ số hoặc chữ cái.',
            ),
            const SizedBox(height: 16),
            AppTextField(
              key: const ValueKey('payment-name'),
              label: 'Tên chủ tài khoản *',
              controller: _name,
              maxLength: 100,
              validator: (v) => transferText(v ?? '').length < 2 ? 'Nhập tên chủ tài khoản.' : null,
            ),
            const SizedBox(height: 12),
            Text(
              '${widget.note} Sau khi lưu, hãy quét thử một mã QR để chắc chắn đúng tên người nhận.',
              style: AppTextStyle.small,
            ),
            if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
          ]),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          AppButton(key: const ValueKey('payment-save'), label: 'Lưu tài khoản', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
        ],
      );
}

/// "1.200.000" / "1200000" / "" → 1200000 / null.
int? parseVnd(String text) {
  final digits = text.replaceAll(RegExp(r'[.,\s đ]'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}

/// The fee of [exam] per candidate, changed by those who confirm exam fees.
Future<void> showExamEntryFeeDialog(BuildContext context, BeltExam exam) =>
    showDialog(context: context, builder: (_) => _ExamEntryFeeDialog(exam: exam));

class _ExamEntryFeeDialog extends StatefulWidget {
  final BeltExam exam;

  const _ExamEntryFeeDialog({required this.exam});

  @override
  State<_ExamEntryFeeDialog> createState() => _ExamEntryFeeDialogState();
}

class _ExamEntryFeeDialogState extends State<_ExamEntryFeeDialog> {
  final _form = GlobalKey<FormState>();
  late final _fee = TextEditingController(text: groupThousands(widget.exam.entryFee));

  @override
  void dispose() {
    _fee.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveExamEntryFee(widget.exam.id!, parseVnd(_fee.text)!),
      success: 'Đã lưu mức lệ phí thi thăng đai.',
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Mức lệ phí thi thăng đai',
        subtitle: '${widget.exam.name} · ${formatDate(widget.exam.examDate)}',
        maxWidth: 460,
        body: Form(
          key: _form,
          child: AppTextField(
            key: const ValueKey('exam-fee-amount'),
            label: 'Lệ phí mỗi thí sinh (đ)',
            controller: _fee,
            keyboardType: TextInputType.number,
            maxLength: 12,
            validator: (v) {
              final n = parseVnd(v ?? '');
              return n == null || n < 0 || n > 100000000 ? 'Nhập số tiền, ví dụ 50.000.' : null;
            },
          ),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(key: const ValueKey('exam-fee-save'), label: 'Lưu', icon: Icons.check_rounded, onPressed: _save),
        ],
      );
}

/// Status of one club in the staff's fee windows: confirm, undo, and the QR code to send the club.
class FeeStatusCell extends StatelessWidget {
  final FeePayment payment;
  final bool paid;

  /// True to confirm the full payment, false to undo it.
  final ValueChanged<bool> onToggle;

  const FeeStatusCell({super.key, required this.payment, required this.paid, required this.onToggle});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (paid) ...[
          if (payment.amount > 0) AppPill('Thiếu ${formatVnd(payment.amount)}', red: true),
          if (payment.amount > 0) AppButton(label: 'Đã nộp bù', onPressed: () => onToggle(true)),
          AppOutlineButton(label: 'Đã nộp · Hủy', icon: Icons.verified_outlined, compact: true, onPressed: () => onToggle(false)),
        ] else
          AppButton(label: 'Xác nhận đã nộp đủ', onPressed: () => onToggle(true)),
        if (payment.amount > 0 && payment.account != null)
          AppOutlineButton(
            label: 'Mã QR',
            icon: Icons.qr_code_2_rounded,
            compact: true,
            onPressed: () => showFeeQrDialog(context, payment),
          ),
      ]);
}
