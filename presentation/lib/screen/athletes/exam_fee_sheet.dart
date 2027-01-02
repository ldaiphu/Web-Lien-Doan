import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/management_export.dart';
import 'package:presentation/screen/athletes/tuition_sheet.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// Largest fee the server keeps (SQL club_exam_fees, club_exam_payments).
const _maxFee = 100000000;

/// A typed fee, null when it is not one.
int? _parseFee(String text) => switch (parseAmount(text)) { final n? when n <= _maxFee => n, _ => null };

/// "Lệ phí thi đai" of a VIP club (Trưởng CLB and masters): what the club collects from each of its belt
/// exam candidates, who has paid, and the QR code to its own account, for the fee alone or with the tuition.
/// What the club pays the federation is on the exam's page.
class ExamFeeSheet extends StatefulWidget {
  final ClubBook book;

  /// Reads the club's rows again after a change.
  final Future<void> Function() onReload;

  const ExamFeeSheet({super.key, required this.book, required this.onReload});

  @override
  State<ExamFeeSheet> createState() => _ExamFeeSheetState();
}

class _ExamFeeSheetState extends State<ExamFeeSheet> {
  String? _examId;

  /// Only those who still owe the fee.
  bool _owingOnly = false;

  /// "Cộng cả học phí" as last ticked: the next candidates open the same way.
  bool _withTuition = false;

  ClubBook get _book => widget.book;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final club = _book.clubId;
    final own = [for (final e in state.examEntries) if (e.clubId == club) e];
    final entered = {for (final e in own) e.examId};
    final exams = [
      for (final x in state.beltExams)
        if (x.clubId == club || x.invites(club) || entered.contains(x.id)) x,
    ]..sort((a, b) => b.examDate.compareTo(a.examDate));
    if (exams.isEmpty) {
      return const AppPanel(
        child: AppEmptyState(
          icon: Icons.workspace_premium_outlined,
          title: 'Chưa có kỳ thi',
          message: 'Mở kỳ thi và thêm thí sinh ở trang Thi thăng đai, rồi theo dõi lệ phí của từng em tại đây.',
        ),
      );
    }
    // the one picked, else the next to come, else the last one held
    final exam = exams.where((x) => x.id == _examId).firstOrNull ??
        exams.lastWhere((x) => !x.examDate.isBefore(_book.today), orElse: () => exams.first);
    final list = [for (final e in own) if (e.examId == exam.id) e]..sort((a, b) => compareVi(a.fullName, b.fullName));
    final fee = _book.examFees[exam.id] ?? 0;
    final paid = [for (final e in list) if (_book.examPaidOn(e) != null) e];
    final owing = [for (final e in list) if (_book.owesExamFee(e)) e];
    final free = list.length - paid.length - owing.length;
    int sum(List<BeltExamEntry> of) => of.fold(0, (n, e) => n + _book.examFeeOf(e));
    final started = fee > 0 || paid.isNotEmpty || owing.isNotEmpty;
    final shown = _owingOnly ? owing : list;
    final students = {for (final a in state.studentsOf(club)) a.id};

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppDropdown<String>(
            key: const ValueKey('club-exam'),
            label: 'Kỳ thi',
            value: exam.id,
            items: [for (final x in exams) (x.id!, '${formatDate(x.examDate)} · ${x.name}')],
            onChanged: (id) => setState(() => _examId = id),
          ),
          const SizedBox(height: 18),
          AppSectionHeader(
            title: fee == 0 ? 'Chưa đặt lệ phí thi' : 'Lệ phí thi: ${formatVnd(fee)} mỗi em',
            note: 'Tiền câu lạc bộ thu của từng thí sinh. Lệ phí câu lạc bộ nộp Liên đoàn tính riêng, ở trang Thi thăng đai.',
            trailing: AppButton(
              key: const ValueKey('club-exam-fee-set'),
              label: 'Đặt lệ phí',
              icon: Icons.tune_rounded,
              onPressed: () => showDialog(context: context, builder: (_) => _RateDialog(book: _book, exam: exam, onReload: widget.onReload)),
            ),
          ),
          const SizedBox(height: 14),
          AccountBar(
            account: _book.account,
            label: 'Tài khoản nhận tiền (dùng chung với học phí)',
            missing: 'Chưa có số tài khoản nhận tiền: nhập để tạo mã QR cho phụ huynh chuyển khoản.',
            onEdit: () => editClubAccount(context, _book, widget.onReload),
          ),
        ]),
      ),
      if (started && list.isNotEmpty) ...[
        const SizedBox(height: 16),
        AppStatRow(stats: [
          AppStatCard(
            label: 'Đã đóng',
            value: '${paid.length}/${paid.length + owing.length}',
            icon: Icons.fact_check_outlined,
            caption: free == 0 ? null : '$free em miễn lệ phí',
          ),
          AppStatCard(label: 'Đã thu', value: formatVnd(sum(paid)), textValue: true, icon: Icons.savings_outlined),
          AppStatCard(
            label: 'Còn thiếu',
            value: formatVnd(sum(owing)),
            textValue: true,
            icon: Icons.warning_amber_rounded,
            red: owing.isNotEmpty,
            caption: owing.isEmpty ? 'Đã thu đủ' : '${owing.length} em chưa đóng',
          ),
        ]),
      ],
      const SizedBox(height: 16),
      AppPanel(
        child: list.isEmpty
            ? const AppEmptyState(
                icon: Icons.groups_outlined,
                title: 'Chưa có thí sinh',
                message: 'Thêm thí sinh của câu lạc bộ vào kỳ thi này ở trang Thi thăng đai.',
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final only in const [false, true])
                        ChoiceChip(
                          key: ValueKey('club-exam-filter:${only ? 'owing' : 'all'}'),
                          label: Text(only ? 'Chưa đóng (${owing.length})' : 'Tất cả (${list.length})'),
                          selected: _owingOnly == only,
                          selectedColor: UIColor.redSoft,
                          backgroundColor: UIColor.white,
                          labelStyle: AppTextStyle.label.copyWith(color: _owingOnly == only ? UIColor.redText : UIColor.textBody),
                          side: BorderSide(color: _owingOnly == only ? UIColor.redLine : UIColor.inputLine),
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _owingOnly = only),
                        ),
                    ]),
                    ExportButtons(
                      table: () => clubExamFeeExport(state, _book, exam, list),
                      fileName: exportFileName(['le phi thi dai', state.clubName(club), formatDate(exam.examDate)]),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(started ? 'Không còn em nào chưa đóng.' : 'Bấm “Đặt lệ phí” để bắt đầu theo dõi.', style: AppTextStyle.muted),
                  )
                else
                  PagedItems<BeltExamEntry>(
                    key: ValueKey('club-exam-fees|${exam.id}|$_owingOnly'),
                    id: 'club-exam-fees',
                    unit: 'thí sinh',
                    searchHint: 'Tìm theo tên, năm sinh, cấp đai…',
                    perPage: 10,
                    items: shown,
                    searchOf: shown.length > 10 ? (e) => '${e.fullName} ${e.birthYear} ${e.currentBelt ?? ''} ${e.targetBelt}' : null,
                    builder: (page) => Column(children: [
                      for (final e in page) _row(exam, e, charged: started, student: students.contains(e.athleteId) ? e.athleteId : null),
                    ]),
                  ),
              ]),
      ),
    ]);
  }

  /// [student]: the profile of [e] when the club keeps its tuition.
  Widget _row(BeltExam exam, BeltExamEntry e, {required bool charged, required String? student}) {
    final fee = _book.examFeeOf(e);
    final paid = _book.examPaidOn(e) != null;
    final debt = student == null ? 0 : _book.chargesOf(student, _book.dueMonths(student));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.lineSoft))),
      child: Wrap(
        spacing: 14,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('${e.fullName} (${e.birthYear})', style: AppTextStyle.bodyStrong),
            const SizedBox(height: 2),
            Text('${e.currentBelt ?? 'Chưa có đai'} · cấp đai thi: ${e.targetBelt}', style: AppTextStyle.small),
            if (debt > 0) Text('Còn nợ học phí: ${formatVnd(debt)}', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
          ]),
          if (charged)
            AppOutlineButton(
              key: ValueKey('club-exam-fee:${e.id}'),
              label: fee == 0 ? 'Miễn lệ phí' : '${paid ? 'Đã đóng' : 'Chưa đóng'} ${formatVnd(fee)}',
              icon: fee == 0 || paid ? Icons.check_circle_outline_rounded : Icons.qr_code_2_rounded,
              danger: fee > 0 && !paid,
              compact: true,
              onPressed: () => showDialog(
                context: context,
                builder: (_) => _PaymentDialog(
                  book: _book,
                  exam: exam,
                  entry: e,
                  student: student,
                  withTuition: _withTuition,
                  onWithTuition: (v) => _withTuition = v,
                  onReload: widget.onReload,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The club's own fee for one exam.
class _RateDialog extends StatefulWidget {
  final ClubBook book;
  final BeltExam exam;
  final Future<void> Function() onReload;

  const _RateDialog({required this.book, required this.exam, required this.onReload});

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  late final _amount = TextEditingController(
    text: switch (widget.book.examFees[widget.exam.id]) { final n? => groupThousands(n), null => '' },
  );
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save(int amount) async {
    final state = AppScope.read(context);
    final nav = Navigator.of(context);
    setState(() => _saving = true);
    final ok = await runWithFeedback(context, () async {
      await state.saveClubExamFee(widget.book.clubId, widget.exam.id!, amount);
      await widget.onReload();
    }, success: 'Đã đặt lệ phí thi ${formatVnd(amount)} mỗi em.');
    if (!mounted) return;
    if (ok) {
      nav.pop();
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final amount = _parseFee(_amount.text);
    return AppDialog(
      title: 'Đặt lệ phí thi đai',
      subtitle: widget.exam.name,
      maxWidth: 460,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppTextField(
          key: const ValueKey('club-exam-fee-amount'),
          label: 'Câu lạc bộ thu mỗi em (đồng)',
          controller: _amount,
          hint: 'VD: 150.000',
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Text('Em đã đóng, được giảm hoặc miễn thì giữ số tiền đã ghi cho em đó.', style: AppTextStyle.small),
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('club-exam-fee-save'),
          label: 'Lưu lệ phí',
          icon: Icons.check_rounded,
          loading: _saving,
          onPressed: amount == null ? null : () => _save(amount),
        ),
      ],
    );
  }
}

/// One candidate's fee: reduced or free, with the tuition added when the parents pay both at once, the QR code
/// for them, and "Đã đóng".
class _PaymentDialog extends StatefulWidget {
  final ClubBook book;
  final BeltExam exam;
  final BeltExamEntry entry;

  /// The candidate's profile, null when the club keeps no tuition for them.
  final String? student;

  /// Opens with the tuition owed added.
  final bool withTuition;
  final ValueChanged<bool> onWithTuition;
  final Future<void> Function() onReload;

  const _PaymentDialog({
    required this.book,
    required this.exam,
    required this.entry,
    required this.student,
    required this.withTuition,
    required this.onWithTuition,
    required this.onReload,
  });

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  late final int _fee = widget.book.examFeeOf(widget.entry);
  late final _amount = TextEditingController(text: groupThousands(_fee));

  /// Months of tuition owed, those that can be added (next month too), and those added.
  late final List<DateTime> _owed = switch (widget.student) { final id? => widget.book.dueMonths(id), null => const [] };
  late final List<DateTime> _months = [..._owed, if (widget.student case final id?) ?widget.book.payableAhead(id)];
  late List<DateTime> _added = widget.withTuition ? _owed : const [];
  late final _tuition = TextEditingController(text: groupThousands(_cost(_added)));
  bool _saving = false;

  bool get _both => _added.isNotEmpty;

  int _cost(List<DateTime> months) => months.isEmpty ? 0 : widget.book.chargesOf(widget.student!, months);

  @override
  void dispose() {
    _amount.dispose();
    _tuition.dispose();
    super.dispose();
  }

  void _add(List<DateTime> months) {
    setState(() {
      _added = months;
      _tuition.text = groupThousands(_cost(months));
    });
    widget.onWithTuition(_both);
  }

  Future<void> _save(int amount, {required bool paid, int tuition = 0, required String done}) async {
    final state = AppScope.read(context);
    final nav = Navigator.of(context);
    final note = '$kPaidWithExamNote ${formatDate(widget.exam.examDate)}';
    setState(() => _saving = true);
    final ok = await runWithFeedback(context, () async {
      await state.saveClubExamPayment(
        widget.book,
        widget.entry,
        amount: amount,
        paid: paid,
        tuition: tuition == 0 ? const [] : widget.book.monthlyPayments(widget.student!, _added, tuition, note: note),
      );
      await widget.onReload();
    }, success: done);
    if (!mounted) return;
    if (ok) {
      nav.pop();
    } else {
      setState(() => _saving = false);
    }
  }

  String _list(Iterable<DateTime> months) => months.map(monthLabel).join(', ');

  String _paidText(DateTime day) {
    final tuition = widget.book.paidWithExam(widget.entry);
    if (tuition.isEmpty) return 'Đã đóng ${formatVnd(_fee)} ngày ${formatDate(day)}.';
    return 'Ngày ${formatDate(day)} đã đóng lệ phí thi ${formatVnd(_fee)} và học phí tháng ${_list(tuition.map((p) => p.fromMonth))}: '
        '${formatVnd(tuition.fold<int>(0, (n, p) => n + p.amount))}. Ghi lại là chưa đóng thì bỏ cả hai khoản.';
  }

  /// Sent to the parents with the code.
  String _message(PaymentAccount account, String content, int amount, int tuition) {
    final name = widget.entry.fullName;
    final club = AppScope.read(context).clubName(widget.book.clubId);
    final day = formatDate(widget.exam.examDate);
    final due = tuition == 0
        ? '$club: lệ phí thi thăng đai ngày $day của $name là ${formatVnd(amount)}.'
        : '$club: các khoản cần đóng của $name:\n'
            '- Lệ phí thi thăng đai ngày $day: ${formatVnd(amount)}\n'
            '- Học phí tháng ${_list(_added)}: ${formatVnd(tuition)}\n'
            'Tổng cộng: ${formatVnd(amount + tuition)}.';
    return '$due\n'
        'Chuyển khoản: ${account.bankName}, số tài khoản ${account.accountNo}, ${account.accountName}.\n'
        'Nội dung: $content';
  }

  /// "Cộng cả học phí": every month owed at first, or next month when nothing is.
  List<Widget> _tuitionPart() {
    final book = widget.book;
    // a per-day rate: the running month is not among them
    final running = book.currentRate?.mode == TuitionMode.day ? ' Học phí tháng này tính theo buổi, thu khi hết tháng.' : '';
    if (_months.isEmpty) {
      final why = book.rates.isEmpty
          ? 'Muốn cộng cả học phí vào mã QR, hãy đặt học phí ở tab “Học phí” trước.'
          : widget.student == null
              ? 'Không cộng học phí được: thí sinh này không lấy từ hồ sơ võ sinh của câu lạc bộ.'
              : 'Em này không còn nợ học phí.$running';
      return [const SizedBox(height: 8), Text(why, style: AppTextStyle.small)];
    }
    return [
      const SizedBox(height: 10),
      CheckboxListTile(
        key: const ValueKey('club-exam-with-tuition'),
        value: _both,
        contentPadding: EdgeInsets.zero,
        dense: true,
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: UIColor.red,
        title: Text('Cộng cả học phí để đóng cùng lúc', style: AppTextStyle.bodyStrong),
        subtitle: Text(
          _owed.isEmpty
              ? 'Em này không còn nợ học phí, có thể thu trước tháng ${monthLabel(_months.first)}.'
              : 'Còn nợ ${formatVnd(_cost(_owed))} (${_owed.length} tháng).$running',
          style: AppTextStyle.small,
        ),
        onChanged: (v) => _add(!v! ? const [] : (_owed.isEmpty ? _months : _owed)),
      ),
      if (_both) ...[
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in _months)
            FilterChip(
              key: ValueKey('club-exam-tuition:${toSqlDate(m)}'),
              label: Text(monthLabel(m)),
              selected: _added.contains(m),
              selectedColor: UIColor.redSoft,
              backgroundColor: UIColor.white,
              labelStyle: AppTextStyle.label.copyWith(color: _added.contains(m) ? UIColor.redText : UIColor.textBody),
              side: BorderSide(color: _added.contains(m) ? UIColor.redLine : UIColor.inputLine),
              checkmarkColor: UIColor.redText,
              onSelected: (on) => _add([for (final x in _months) if (x == m ? on : _added.contains(x)) x]),
            ),
        ]),
        const SizedBox(height: 14),
        AppTextField(
          key: const ValueKey('club-exam-tuition-amount'),
          label: 'Học phí (được giảm thì sửa)',
          controller: _tuition,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final paidOn = widget.book.examPaidOn(e);
    final amount = _parseFee(_amount.text);
    final tuition = _both ? _parseFee(_tuition.text) ?? 0 : 0;
    // nothing to show or to record before every amount is typed
    final ready = amount != null && amount > 0 && (!_both || tuition > 0);
    final account = widget.book.account;
    final content = examFeeTransferContent(e.fullName, tuition: _added);
    return AppDialog(
      key: const ValueKey('club-exam-payment'),
      title: 'Lệ phí thi của ${e.fullName}',
      subtitle: widget.exam.name,
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (paidOn != null)
          AppNotice(_paidText(paidOn))
        else ...[
          AppTextField(
            key: const ValueKey('club-exam-pay-amount'),
            label: 'Lệ phí thi (được giảm thì sửa, được miễn thì ghi 0)',
            controller: _amount,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
          if (amount != null && amount > 0) ..._tuitionPart(),
          if (ready) ...[
            const SizedBox(height: 16),
            if (_both) ...[
              Text('Tổng cộng: ${formatVnd(amount + tuition)}', style: AppTextStyle.h3),
              const SizedBox(height: 12),
            ],
            if (account == null)
              const AppNotice('Chưa có mã QR: nhập số tài khoản nhận tiền ở đầu mục Lệ phí thi đai trước.')
            else ...[
              TransferQrView(
                account: account,
                amount: amount + tuition,
                content: content,
                fileName: 'qr le phi thi ${e.fullName}',
                message: _message(account, content, amount, tuition),
              ),
              const SizedBox(height: 14),
              AppNotice(_both
                  ? 'Khi nhận được tiền, hãy bấm “Đã đóng cả hai”: học phí được ghi luôn vào tab “Học phí”. Trang web không tự biết khoản chuyển đã đến.'
                  : 'Khi nhận được tiền, hãy bấm “Đã đóng”: trang web không tự biết khoản chuyển đã đến.'),
            ],
          ],
        ],
      ]),
      actions: paidOn != null
          ? [
              AppOutlineButton(
                key: const ValueKey('club-exam-pay-undo'),
                label: 'Ghi lại là chưa đóng',
                onPressed: _saving ? null : () => _save(_fee, paid: false, done: 'Đã ghi lại ${e.fullName} là chưa đóng.'),
              ),
            ]
          : [
              AppOutlineButton(
                key: const ValueKey('club-exam-pay-save'),
                label: 'Lưu lệ phí thi',
                onPressed: _saving || amount == null ? null : () => _save(amount, paid: false, done: 'Đã lưu lệ phí của ${e.fullName}.'),
              ),
              AppButton(
                key: const ValueKey('club-exam-paid'),
                label: _both ? 'Đã đóng cả hai' : 'Đã đóng',
                icon: Icons.check_rounded,
                loading: _saving,
                onPressed: !ready
                    ? null
                    : () => _save(amount,
                        paid: true,
                        tuition: tuition,
                        done: _both
                            ? 'Đã ghi lệ phí thi ${formatVnd(amount)} và học phí ${formatVnd(tuition)} của ${e.fullName}.'
                            : 'Đã ghi ${formatVnd(amount)} của ${e.fullName}.'),
              ),
            ],
    );
  }
}
