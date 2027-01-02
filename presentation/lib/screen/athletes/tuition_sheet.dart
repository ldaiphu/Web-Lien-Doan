import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/management_export.dart';
import 'package:presentation/screen/athletes/management_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// Digits of a typed amount ("1.250.000 đ" → 1250000), null when there are none.
int? parseAmount(String text) {
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty || digits.length > 10 ? null : int.parse(digits);
}

/// Months offered in the pickers: two years back to one year ahead of [today].
List<DateTime> _monthChoices(DateTime today, [DateTime? include]) {
  final first = DateTime(today.year - 2, 1);
  final months = [for (var i = 0; i < 48; i++) addMonths(first, i)];
  if (include != null && !months.contains(monthOf(include))) months.insert(0, monthOf(include));
  return months;
}

/// One student's unpaid months, earlier years included, and what they come to.
typedef TuitionDebt = ({Athlete student, List<DateTime> months, int amount});

/// Who of [students] still owes, the largest sum first.
List<TuitionDebt> tuitionDebts(ClubBook book, List<Athlete> students) => [
      for (final a in students)
        if (book.owedMonths(a.id!) case final months when months.isNotEmpty) (student: a, months: months, amount: book.debtOf(a.id!)),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

/// The payment QR code of [student]'s tuition for [months], to show or to send to
/// the parents. The money received is still recorded by hand.
Future<void> showTuitionQr(
  BuildContext context, {
  required ClubBook book,
  required Athlete student,
  required List<DateTime> months,
  required int amount,
}) {
  final club = AppScope.read(context).clubName(book.clubId);
  final account = book.account;
  final content = tuitionTransferContent(months, student.fullName);
  final period = 'tháng ${months.map(monthLabel).join(', ')}';
  final parent = [?student.parentName, ?student.parentPhone].join(' · ');
  return showDialog(
    context: context,
    builder: (_) => AppDialog(
      key: const ValueKey('tuition-qr-dialog'),
      title: 'Mã QR học phí',
      subtitle: '${student.fullName} · $period',
      maxWidth: 640,
      body: account == null
          ? const AppNotice('Chưa có mã QR: nhập số tài khoản nhận học phí ở đầu trang Học phí trước.')
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.family_restroom_rounded, size: 18, color: UIColor.iconMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    parent.isEmpty ? 'Hồ sơ chưa có tên và số điện thoại phụ huynh.' : 'Gửi phụ huynh: $parent',
                    key: const ValueKey('tuition-qr-parent'),
                    style: parent.isEmpty ? AppTextStyle.body : AppTextStyle.bodyStrong,
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              TransferQrView(
                account: account,
                amount: amount,
                content: content,
                fileName: 'qr hoc phi ${student.fullName}',
                message: '$club: học phí $period của ${student.fullName} là ${formatVnd(amount)}.\n'
                    'Chuyển khoản: ${account.bankName}, số tài khoản ${account.accountNo}, ${account.accountName}.\n'
                    'Nội dung: $content',
              ),
              const SizedBox(height: 14),
              const AppNotice('Khi nhận được tiền, hãy bấm “Ghi nhận đóng học phí”: trang web không tự biết khoản chuyển đã đến.'),
            ]),
    ),
  );
}

/// Width of one month of the year table.
const double _monthW = 64;

/// Tuition of a VIP club (Trưởng CLB and masters): the rate, the year table of every student
/// and the payments, each covering 1, 3 or 6 months with the amount actually received.
class TuitionSheet extends StatefulWidget {
  final ClubBook book;

  /// Reads the club's rows again after a change.
  final Future<void> Function() onReload;

  const TuitionSheet({super.key, required this.book, required this.onReload});

  @override
  State<TuitionSheet> createState() => _TuitionSheetState();
}

class _TuitionSheetState extends State<TuitionSheet> {
  late int _year = widget.book.currentMonth.year;
  final _scroll = ScrollController();

  ClubBook get _book => widget.book;

  @override
  void initState() {
    super.initState();
    _showMonth();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// After the next frame, scrolls the year table to the current month (this year) or January.
  void _showMonth() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final now = _book.currentMonth;
        final offset = _year == now.year ? math.max(0, now.month - 4) * _monthW : 0.0;
        _scroll.jumpTo(math.min(offset, _scroll.position.maxScrollExtent));
      });

  void _step(int years) {
    setState(() => _year += years);
    _showMonth();
  }

  Future<void> _deleteRate(TuitionRate r) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa mức học phí',
      message: 'Xóa mức ${r.label} áp dụng từ tháng ${monthLabel(r.fromMonth)}? Các tháng đó sẽ tính theo mức trước nó (nếu có).',
    );
    if (!ok || !mounted) return;
    final state = AppScope.read(context);
    await runWithFeedback(context, () async {
      await state.deleteTuitionRate(r);
      await widget.onReload();
    }, success: 'Đã xóa mức học phí.');
  }

  void _editAccount() {
    final state = AppScope.read(context);
    showPaymentAccountDialog(
      context,
      title: 'Tài khoản nhận học phí',
      subtitle: state.clubName(_book.clubId),
      note: 'Tài khoản không hiện công khai trên web; phụ huynh thấy khi bạn đưa mã QR.',
      current: _book.account,
      onSave: (a) async {
        await state.saveClubPaymentAccount(_book.clubId, a);
        await widget.onReload();
      },
    );
  }

  void _pay(Athlete a, [DateTime? from]) => showDialog(
        context: context,
        builder: (_) => _PaymentDialog(book: _book, student: a, from: from ?? _book.nextUnpaidMonth(a.id!), onReload: widget.onReload),
      );

  void _openStudent(Athlete a) => showDialog(
        context: context,
        builder: (_) => _StudentDialog(book: _book, student: a, onReload: widget.onReload, onPay: () => _pay(a)),
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final phone = isPhone(context);
    final students = state.studentsOf(_book.clubId);
    final rate = _book.currentRate;
    var due = 0, paid = 0, debt = 0, owing = 0;
    for (final a in students) {
      final d = _book.debtOf(a.id!);
      paid += _book.paidTotal(a.id!);
      due += _book.dueTotal(a.id!);
      debt += d;
      if (d > 0) owing++;
    }

    final debts = tuitionDebts(_book, students);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (debts.isNotEmpty) ...[
        AppPanel(
          key: const ValueKey('tuition-debts'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppSectionHeader(title: 'Còn nợ: ${debts.length} em, ${formatVnd(debt)}', note: 'Mọi tháng chưa đóng đến nay, kể cả năm trước.'),
            const SizedBox(height: 6),
            PagedItems<TuitionDebt>(
              id: 'tuition-debts',
              unit: 'võ sinh',
              items: debts,
              perPage: 6,
              builder: (shown) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final d in shown) _debtRow(d)]),
            ),
          ]),
        ),
        const SizedBox(height: 16),
      ],
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(
            title: rate == null ? 'Chưa đặt học phí' : 'Học phí: ${rate.label}',
            note: rate == null
                ? 'Đặt học phí theo tháng hoặc theo buổi tập để tính số tiền phải đóng của từng võ sinh.'
                : rate.mode == TuitionMode.day
                    ? 'Theo buổi tập: đơn giá × (buổi có mặt + buổi vắng không phép); vắng có phép không tính tiền.'
                    : 'Theo tháng: mỗi tháng học tính một lần học phí. Gói 3 hoặc 6 tháng ghi theo số tiền thực thu.',
            trailing: AppButton(
              label: 'Đặt học phí',
              icon: Icons.tune_rounded,
              onPressed: () => showDialog(context: context, builder: (_) => _RateDialog(book: _book, onReload: widget.onReload)),
            ),
          ),
          if (_book.rates.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final r in _book.rates.reversed)
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                  decoration: BoxDecoration(
                    color: r == rate ? UIColor.successSoft : UIColor.iconBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: Text('Từ ${monthLabel(r.fromMonth)}: ${r.label}', style: AppTextStyle.small.copyWith(color: UIColor.textLabel))),
                    const SizedBox(width: 2),
                    AppIconButton(icon: Icons.close_rounded, tooltip: 'Xóa mức này', onPressed: () => _deleteRate(r)),
                  ]),
                ),
            ]),
          ],
          const SizedBox(height: 14),
          AccountBar(
            account: _book.account,
            label: 'Tài khoản nhận học phí',
            missing: 'Chưa có số tài khoản nhận học phí: nhập để tạo mã QR cho phụ huynh chuyển khoản.',
            onEdit: _editAccount,
          ),
        ]),
      ),
      const SizedBox(height: 16),
      ResponsiveGrid(
columns: phone ? 1 : 3, children: [
        AppStatCard(
          label: 'Phải đóng',
          value: formatVnd(due),
          textValue: true,
          icon: Icons.receipt_long_outlined,
          caption: 'Các tháng đã đóng và các tháng còn nợ',
        ),
        AppStatCard(label: 'Đã thu', value: formatVnd(paid), textValue: true, icon: Icons.savings_outlined),
        AppStatCard(
          label: 'Còn nợ',
          value: formatVnd(debt),
          textValue: true,
          icon: Icons.warning_amber_rounded,
          red: debt > 0,
          caption: owing == 0 ? 'Không võ sinh nào còn nợ' : '$owing võ sinh còn nợ',
        ),
      ]),
      const SizedBox(height: 16),
      AppPanel(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  MonthStepper(
                    label: 'Năm $_year',
                    onPrevious: () => _step(-1),
                    onNext: _year <= _book.currentMonth.year ? () => _step(1) : null,
                  ),
                  ExportButtons(
                    table: () => tuitionExport(state, _book, _year),
                    fileName: exportFileName(['hoc phi', state.clubName(_book.clubId), '$_year']),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(spacing: 16, runSpacing: 8, children: const [
                LegendItem(icon: Icons.check_rounded, background: UIColor.successSoft, color: UIColor.success, label: 'Đã đóng'),
                LegendItem(mark: '', background: UIColor.redSoft, label: 'Còn nợ (số tiền theo đơn giá)'),
                LegendItem(mark: '–', background: UIColor.surfaceSoft, color: UIColor.textFaint, label: 'Không tính'),
              ]),
              const SizedBox(height: 8),
              Text(
                'Chạm vào tên võ sinh để xem các lần đóng và thời gian học; chạm vào tháng chưa đóng để ghi nhận hoặc lấy mã QR.',
                style: AppTextStyle.small,
              ),
            ]),
          ),
          const Divider(height: 1, color: UIColor.line),
          if (students.isEmpty)
            const AppEmptyState(
              icon: Icons.groups_outlined,
              title: 'Chưa có võ sinh',
              message: 'Thêm hồ sơ với chức vụ “Võ sinh” ở trang Hồ sơ thành viên để theo dõi học phí.',
            )
          else
            _grid(context, students),
        ]),
      ),
    ]);
  }

  Widget _debtRow(TuitionDebt d) {
    final id = d.student.id!;
    return Container(
      key: ValueKey('debt:$id'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.lineSoft))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(d.student.fullName, style: AppTextStyle.h3)),
          const SizedBox(width: 12),
          Text(formatVnd(d.amount), style: AppTextStyle.h3.copyWith(color: UIColor.redText)),
        ]),
        const SizedBox(height: 3),
        Text([for (final m in d.months) 'Tháng ${monthLabel(m)}: ${formatVnd(_book.chargeOf(id, m) ?? 0)}'].join(' · '), style: AppTextStyle.body),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppOutlineButton(
            key: ValueKey('debt-qr:$id'),
            label: 'Mã QR và tin nhắn',
            icon: Icons.qr_code_2_rounded,
            compact: true,
            onPressed: () => showTuitionQr(context, book: _book, student: d.student, months: d.months, amount: d.amount),
          ),
          AppOutlineButton(
            key: ValueKey('debt-pay:$id'),
            label: 'Ghi nhận đóng',
            icon: Icons.add_card_outlined,
            compact: true,
            onPressed: () => _pay(d.student),
          ),
        ]),
      ]),
    );
  }

  Widget _grid(BuildContext context, List<Athlete> students) {
    final phone = isPhone(context);
    final nameW = phone ? 128.0 : 180.0;
    // 12 months + debt + action fit next to the names at 1440 wide
    const rowH = 46.0, headH = 40.0, cellW = _monthW, debtW = 88.0, actionW = 44.0;
    const line = BorderSide(color: UIColor.lineSoft);
    final current = _book.currentMonth;

    Widget head(String text, double width, {bool now = false}) => Container(
          width: width,
          height: headH,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: now ? UIColor.redSoft : UIColor.surfaceSoft,
            border: const Border(left: line, bottom: BorderSide(color: UIColor.line)),
          ),
          child: Text(text, style: AppTextStyle.th),
        );

    Widget cell(Athlete a, DateTime m) {
      final id = a.id!;
      final s = _book.stateOf(id, m);
      final (background, text, color) = switch (s) {
        TuitionMonthState.paid => (UIColor.successSoft, '', UIColor.success),
        TuitionMonthState.owed => (UIColor.redSoft, groupThousands(_book.chargeOf(id, m) ?? 0), UIColor.redText),
        TuitionMonthState.upcoming => (UIColor.white, '', UIColor.textFaint),
        TuitionMonthState.none => (UIColor.surfaceSoft, '–', UIColor.textFaint),
      };
      final box = Container(
        width: cellW,
        height: rowH,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, border: const Border(left: line, bottom: line)),
        child: s == TuitionMonthState.paid
            ? Icon(Icons.check_rounded, size: 18, color: color, semanticLabel: 'Đã đóng')
            : Text(text, style: AppTextStyle.bodyStrong.copyWith(color: color, fontSize: 11.5)),
      );
      final VoidCallback? onTap = switch (s) {
        TuitionMonthState.paid => () => _openStudent(a),
        TuitionMonthState.owed || TuitionMonthState.upcoming => () => _pay(a, m),
        TuitionMonthState.none => null,
      };
      if (onTap == null) return box;
      return InkWell(key: ValueKey('tuition:$id:${toSqlDate(m)}'), onTap: onTap, child: box);
    }

    final names = Column(children: [
      Container(
        height: headH,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.centerLeft,
        decoration: const BoxDecoration(color: UIColor.surfaceSoft, border: Border(bottom: BorderSide(color: UIColor.line))),
        child: Text('VÕ SINH (${students.length})', style: AppTextStyle.th),
      ),
      for (final a in students)
        InkWell(
          key: ValueKey('tuition-student:${a.id}'),
          onTap: () => _openStudent(a),
          child: Container(
            height: rowH,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.centerLeft,
            decoration: const BoxDecoration(border: Border(bottom: line)),
            child: Text(
              a.fullName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.bodyStrong.copyWith(decoration: TextDecoration.underline, decorationColor: UIColor.line),
            ),
          ),
        ),
    ]);

    final sheet = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        for (var m = 1; m <= 12; m++) head('T$m', cellW, now: DateTime(_year, m) == current),
        head('CÒN NỢ', debtW),
        head('', actionW),
      ]),
      for (final a in students)
        Row(children: [
          for (var m = 1; m <= 12; m++) cell(a, DateTime(_year, m)),
          Container(
            width: debtW,
            height: rowH,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: const BoxDecoration(border: Border(left: line, bottom: line)),
            child: Builder(builder: (_) {
              final d = _book.debtOf(a.id!);
              return Text(d == 0 ? '0' : groupThousands(d), style: AppTextStyle.bodyStrong.copyWith(color: d > 0 ? UIColor.redText : UIColor.textFaint));
            }),
          ),
          Container(
            width: actionW,
            height: rowH,
            alignment: Alignment.center,
            decoration: const BoxDecoration(border: Border(left: line, bottom: line)),
            child: AppIconButton(icon: Icons.add_card_outlined, tooltip: 'Ghi nhận đóng học phí', onPressed: () => _pay(a)),
          ),
        ]),
    ]);

    return LayoutBuilder(builder: (context, c) {
      final width = 12 * cellW + debtW + actionW;
      final nameWidth = math.max(nameW, c.maxWidth - width);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: math.min(nameWidth, phone ? nameW : 320), child: names),
        Expanded(
          child: Scrollbar(
            controller: _scroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 10),
              child: sheet,
            ),
          ),
        ),
      ]);
    });
  }
}

/// New tuition rate from a month on (a rate of the same month is replaced).
class _RateDialog extends StatefulWidget {
  final ClubBook book;
  final Future<void> Function() onReload;

  const _RateDialog({required this.book, required this.onReload});

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  final _form = GlobalKey<FormState>();
  late final _rate = widget.book.currentRate;
  late TuitionMode _mode = _rate?.mode ?? TuitionMode.month;
  late final _amount = TextEditingController(text: _rate == null ? '' : groupThousands(_rate.amount));
  late DateTime _from = widget.book.currentMonth;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final state = AppScope.read(context);
    final nav = Navigator.of(context);
    setState(() => _saving = true);
    final rate = TuitionRate(clubId: widget.book.clubId, fromMonth: _from, mode: _mode, amount: parseAmount(_amount.text)!);
    final ok = await runWithFeedback(context, () async {
      await state.saveTuitionRate(rate);
      await widget.onReload();
    }, success: 'Đã đặt học phí ${rate.label} từ tháng ${monthLabel(_from)}.');
    if (!mounted) return;
    if (ok) {
      nav.pop();
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Đặt học phí',
        subtitle: 'Mức mới áp dụng từ tháng đã chọn; các tháng trước giữ mức cũ.',
        maxWidth: 520,
        body: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppDropdown<TuitionMode>(
              label: 'Cách tính',
              value: _mode,
              items: [for (final m in TuitionMode.values) (m, m.label)],
              onChanged: (v) => setState(() => _mode = v ?? _mode),
            ),
            const SizedBox(height: 6),
            Text(
              _mode == TuitionMode.day
                  ? 'Mỗi tháng: đơn giá × (buổi có mặt + buổi vắng không phép). Buổi vắng có phép không tính tiền.'
                  : 'Mỗi tháng học tính một lần đơn giá, không phụ thuộc số buổi.',
              style: AppTextStyle.small,
            ),
            const SizedBox(height: 16),
            FormRow(children: [
              AppTextField(
                label: _mode == TuitionMode.day ? 'Đơn giá một buổi (đồng)' : 'Học phí một tháng (đồng)',
                controller: _amount,
                hint: _mode == TuitionMode.day ? 'VD: 50.000' : 'VD: 300.000',
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = parseAmount(v ?? '');
                  if (n == null) return 'Nhập số tiền.';
                  return n > 100000000 ? 'Số tiền quá lớn.' : null;
                },
              ),
              AppDropdown<DateTime>(
                label: 'Áp dụng từ tháng',
                value: _from,
                items: [for (final m in _monthChoices(widget.book.today)) (m, monthLabel(m))],
                onChanged: (v) => setState(() => _from = v ?? _from),
              ),
            ]),
          ]),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(label: 'Lưu học phí', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
        ],
      );
}

/// Records money received from one student for 1, 3 or 6 months.
class _PaymentDialog extends StatefulWidget {
  final ClubBook book;
  final Athlete student;
  final DateTime from;
  final Future<void> Function() onReload;

  const _PaymentDialog({required this.book, required this.student, required this.from, required this.onReload});

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _form = GlobalKey<FormState>();
  int _months = 1;
  late DateTime _from = monthOf(widget.from);
  final _amount = TextEditingController();
  late final _paidOn = TextEditingController(text: formatDate(widget.book.today));
  final _note = TextEditingController();

  /// The amount was typed by hand: stop suggesting.
  bool _typed = false;
  bool _saving = false;

  String get _id => widget.student.id!;

  @override
  void initState() {
    super.initState();
    _suggest();
  }

  @override
  void dispose() {
    _amount.dispose();
    _paidOn.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _suggested => widget.book.suggestedAmount(_id, _from, _months);

  void _suggest() {
    if (_typed) return;
    final s = _suggested;
    _amount.text = s == null ? '' : groupThousands(s);
  }

  /// For the amount as typed, so a discount is in the code too.
  void _showQr() {
    final amount = parseAmount(_amount.text) ?? 0;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nhập số tiền trước khi tạo mã QR.')));
      return;
    }
    showTuitionQr(
      context,
      book: widget.book,
      student: widget.student,
      months: [for (var i = 0; i < _months; i++) addMonths(_from, i)],
      amount: amount,
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final state = AppScope.read(context);
    final nav = Navigator.of(context);
    setState(() => _saving = true);
    final p = TuitionPayment(
      clubId: widget.book.clubId,
      athleteId: _id,
      fromMonth: _from,
      months: _months,
      amount: parseAmount(_amount.text)!,
      paidOn: parseDate(_paidOn.text)!,
      note: _note.text,
    );
    final ok = await runWithFeedback(context, () async {
      await state.saveTuitionPayment(p);
      await widget.onReload();
    }, success: 'Đã ghi nhận ${formatVnd(p.amount)} của ${widget.student.fullName} (${p.periodLabel}).');
    if (!mounted) return;
    if (ok) {
      nav.pop();
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final covered = [for (var i = 0; i < _months; i++) addMonths(_from, i)];
    final already = [for (final m in covered) if (book.paid(_id, m)) monthLabel(m)];
    final period = TuitionPayment(clubId: '', athleteId: '', fromMonth: _from, months: _months, amount: 0, paidOn: book.today).periodLabel;
    final suggested = _suggested;
    return AppDialog(
      title: 'Ghi nhận đóng học phí',
      subtitle: '${widget.student.fullName} · năm sinh ${widget.student.birthYear}',
      maxWidth: 540,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppField(
            label: 'Gói đóng',
            child: Wrap(spacing: 8, children: [
              for (final n in kTuitionPaymentMonths)
                ChoiceChip(
                  label: Text('$n tháng'),
                  selected: _months == n,
                  selectedColor: UIColor.redSoft,
                  backgroundColor: UIColor.white,
                  labelStyle: AppTextStyle.label.copyWith(color: _months == n ? UIColor.redText : UIColor.textBody),
                  side: BorderSide(color: _months == n ? UIColor.redLine : UIColor.inputLine),
                  showCheckmark: false,
                  onSelected: (_) => setState(() {
                    _months = n;
                    _suggest();
                  }),
                ),
            ]),
          ),
          const SizedBox(height: 16),
          FormRow(children: [
            AppDropdown<DateTime>(
              label: 'Từ tháng',
              value: _from,
              items: [for (final m in _monthChoices(book.today, _from)) (m, monthLabel(m))],
              onChanged: (v) => setState(() {
                _from = v ?? _from;
                _suggest();
              }),
            ),
            AppField(
              label: 'Gồm các tháng',
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(period, style: AppTextStyle.bodyStrong),
              ),
            ),
          ]),
          if (already.isNotEmpty) ...[
            const SizedBox(height: 12),
            AppNotice('Đã có khoản đóng cho tháng ${already.join(', ')}. Kiểm tra lại trước khi lưu.', error: true),
          ],
          const SizedBox(height: 16),
          FormRow(children: [
            AppTextField(
              label: 'Số tiền thực thu (đồng)',
              controller: _amount,
              keyboardType: TextInputType.number,
              onChanged: (_) => _typed = true,
              validator: (v) {
                final n = parseAmount(v ?? '');
                if (n == null) return 'Nhập số tiền đã thu.';
                return n > 1000000000 ? 'Số tiền quá lớn.' : null;
              },
            ),
            DateField(label: 'Ngày đóng', controller: _paidOn, required: true, lastDate: DateTime(book.today.year + 1, 12, 31)),
          ]),
          const SizedBox(height: 6),
          Text(
            suggested == null
                ? 'Chưa tính được số tiền theo đơn giá: nhập số tiền thực thu.'
                : 'Theo đơn giá: ${formatVnd(suggested)}. Nếu có giảm giá cho gói, nhập số tiền thực thu.',
            style: AppTextStyle.small,
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: AppOutlineButton(
              key: const ValueKey('tuition-qr'),
              label: 'Mã QR chuyển khoản',
              icon: Icons.qr_code_2_rounded,
              compact: true,
              onPressed: _showQr,
            ),
          ),
          const SizedBox(height: 16),
          AppTextField(label: 'Ghi chú', controller: _note, maxLength: 200, hint: 'VD: chuyển khoản, giảm giá anh chị em…'),
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(label: 'Lưu khoản đóng', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}

/// One student's tuition: totals, unpaid months, payments (deletable) and training months.
class _StudentDialog extends StatefulWidget {
  final ClubBook book;
  final Athlete student;
  final Future<void> Function() onReload;
  final VoidCallback onPay;

  const _StudentDialog({required this.book, required this.student, required this.onReload, required this.onPay});

  @override
  State<_StudentDialog> createState() => _StudentDialogState();
}

class _StudentDialogState extends State<_StudentDialog> {
  late final StudentTerm? _term = widget.book.terms[widget.student.id];
  late DateTime? _start = _term?.startMonth;
  late DateTime? _stop = _term?.stopMonth;
  bool _saving = false;

  String get _id => widget.student.id!;

  Future<void> _saveTerm() async {
    if (_start != null && _stop != null && _stop!.isBefore(_start!)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Tháng kết thúc phải sau tháng bắt đầu.'),
        backgroundColor: UIColor.redText,
      ));
      return;
    }
    final state = AppScope.read(context);
    final nav = Navigator.of(context);
    setState(() => _saving = true);
    final ok = await runWithFeedback(context, () async {
      await state.saveStudentTerm(StudentTerm(athleteId: _id, clubId: widget.book.clubId, startMonth: _start, stopMonth: _stop));
      await widget.onReload();
    }, success: 'Đã lưu thời gian học của ${widget.student.fullName}.');
    if (!mounted) return;
    if (ok) {
      nav.pop();
    } else {
      setState(() => _saving = false);
    }
  }

  Future<void> _delete(TuitionPayment p) async {
    final state = AppScope.read(context);
    final nav = Navigator.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Xóa khoản đóng',
      message: 'Xóa khoản ${formatVnd(p.amount)} (${p.periodLabel}) đóng ngày ${formatDate(p.paidOn)} của ${widget.student.fullName}?',
    );
    if (!ok || !mounted) return;
    final done = await runWithFeedback(context, () async {
      await state.deleteTuitionPayment(p);
      await widget.onReload();
    }, success: 'Đã xóa khoản đóng.');
    if (done && mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final payments = book.paymentsOf(_id);
    final owed = book.owedMonths(_id);
    final months = _monthChoices(book.today);
    Widget figure(String label, int value, {bool red = false}) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: AppTextStyle.small),
            const SizedBox(height: 3),
            Text(formatVnd(value), style: AppTextStyle.h3.copyWith(color: red && value > 0 ? UIColor.redText : null)),
          ]),
        );

    return AppDialog(
      title: widget.student.fullName,
      subtitle: 'Năm sinh ${widget.student.birthYear} · học phí và thời gian học',
      maxWidth: 600,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          figure('Phải đóng', book.dueTotal(_id)),
          figure('Đã đóng', book.paidTotal(_id)),
          figure('Còn nợ', book.debtOf(_id), red: true),
        ]),
        if (owed.isNotEmpty) ...[
          const SizedBox(height: 12),
          AppNotice(
            'Tháng còn nợ: ${[for (final m in owed) '${monthLabel(m)} (${formatVnd(book.chargeOf(_id, m))})'].join(', ')}.',
            error: true,
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: AppOutlineButton(
              key: const ValueKey('tuition-qr-debt'),
              label: 'Mã QR số còn nợ',
              icon: Icons.qr_code_2_rounded,
              compact: true,
              onPressed: () => showTuitionQr(
                context,
                book: book,
                student: widget.student,
                months: owed,
                amount: book.debtOf(_id),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text('Các lần đóng', style: AppTextStyle.h3),
        const SizedBox(height: 8),
        if (payments.isEmpty)
          Text('Chưa có khoản đóng nào.', style: AppTextStyle.muted)
        else
          for (final p in payments)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p.periodLabel} · ${formatVnd(p.amount)}', style: AppTextStyle.bodyStrong),
                    Text(
                      ['${p.months} tháng', 'đóng ngày ${formatDate(p.paidOn)}', if (p.note?.isNotEmpty ?? false) p.note!].join(' · '),
                      style: AppTextStyle.small,
                    ),
                  ]),
                ),
                AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa khoản đóng', onPressed: () => _delete(p)),
              ]),
            ),
        const SizedBox(height: 16),
        Text('Thời gian học', style: AppTextStyle.h3),
        const SizedBox(height: 4),
        Text(
          'Điểm danh và học phí chỉ tính trong các tháng này. Để trống tháng bắt đầu: tính từ lần điểm danh đầu tiên '
          '(chưa điểm danh: từ tháng bắt đầu áp dụng học phí).',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 10),
        FormRow(children: [
          AppDropdown<DateTime?>(
            label: 'Bắt đầu học từ tháng',
            value: _start,
            items: [(null, 'Tự động'), for (final m in months) (m, monthLabel(m))],
            onChanged: (v) => setState(() => _start = v),
          ),
          AppDropdown<DateTime?>(
            label: 'Học đến hết tháng',
            value: _stop,
            items: [(null, 'Đang học'), for (final m in months) (m, monthLabel(m))],
            onChanged: (v) => setState(() => _stop = v),
          ),
        ]),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: AppOutlineButton(
            label: 'Lưu thời gian học',
            icon: Icons.event_available_outlined,
            compact: true,
            loading: _saving,
            onPressed: _start == _term?.startMonth && _stop == _term?.stopMonth ? null : _saveTerm,
          ),
        ),
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          label: 'Ghi nhận đóng học phí',
          icon: Icons.add_card_outlined,
          onPressed: () {
            Navigator.of(context).pop();
            widget.onPay();
          },
        ),
      ],
    );
  }
}
