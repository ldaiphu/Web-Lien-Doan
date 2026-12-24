import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/fee_payment.dart' show parseVnd;
import 'package:presentation/widgets/tab_strip.dart';
import 'package:ui_kit/ui_kit.dart';

/// Income and expenses of the federation office by quarter: the kế toán and masters type in
/// sponsorships and expenses, belt exam fees come from the confirmed fees; the chủ tịch reads.
class FinanceAdmin extends StatefulWidget {
  const FinanceAdmin({super.key});

  @override
  State<FinanceAdmin> createState() => _FinanceAdminState();
}

class _FinanceAdminState extends State<FinanceAdmin> {
  FinanceQuarter _quarter = FinanceQuarter.of(DateTime.now());
  bool _summary = false;

  Future<void> _delete(FinanceEntry e) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa khoản ${e.kind.label.toLowerCase()}',
      message: 'Xóa "${e.description}" (${formatVnd(e.amount)}, ngày ${formatDate(e.date)}) khỏi sổ thu chi?',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteFinanceEntry(e.id!), success: 'Đã xóa khoản này.');
  }

  void _open(FinanceKind kind, [FinanceEntry? entry]) =>
      showDialog(context: context, builder: (_) => _FinanceEntryDialog(kind: kind, entry: entry, quarter: _quarter));

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final lines = state.financeLines;
    final report = FinanceReport.compute(_quarter, lines);
    final edit = state.canManageFinance;
    final now = DateTime.now().year;
    final years = {now, now - 1, _quarter.year, for (final l in lines) l.line.date.year}.toList()..sort((a, b) => b.compareTo(a));
    final stats = [
      AppStatCard(label: 'Tồn đầu quý', value: formatVnd(report.opening), icon: Icons.savings_outlined, textValue: true),
      AppStatCard(label: 'Tổng thu', value: formatVnd(report.totalIncome), icon: Icons.south_west_rounded, textValue: true),
      AppStatCard(label: 'Tổng chi', value: formatVnd(report.totalExpense), icon: Icons.north_east_rounded, red: true, textValue: true),
      AppStatCard(label: 'Tồn cuối quý', value: formatVnd(report.closing), icon: Icons.account_balance_wallet_outlined, textValue: true),
    ];
    final phone = isPhone(context);
    return AppPanel(
      padding: EdgeInsets.all(phone ? 16 : 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Thu chi ${_quarter.label}',
          note: 'Lệ phí thi thăng đai tự vào sổ theo ngày xác nhận đã nộp. Lệ phí giải đấu không tính ở đây.',
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 130,
            child: AppDropdown<int>(
              key: const ValueKey('finance-year'),
              value: _quarter.year,
              items: [for (final y in years) (y, 'Năm $y')],
              onChanged: (y) => setState(() => _quarter = FinanceQuarter(y ?? now, _quarter.quarter)),
            ),
          ),
          TabStrip(
            keyPrefix: 'finance-quarter',
            selected: '${_quarter.quarter}',
            onSelect: (q) => setState(() => _quarter = FinanceQuarter(_quarter.year, int.parse(q))),
            tabs: [for (var q = 1; q <= 4; q++) ('$q', Icons.date_range_outlined, 'Quý ${const ['I', 'II', 'III', 'IV'][q - 1]}')],
          ),
        ]),
        const SizedBox(height: 14),
        if (!isWide(context)) ...[
          AppStatRow(stats: stats.sublist(0, 2)),
          const SizedBox(height: 10),
          AppStatRow(stats: stats.sublist(2)),
        ] else
          AppStatRow(stats: stats),
        const SizedBox(height: 16),
        if (edit)
          Wrap(spacing: 10, runSpacing: 10, children: [
            AppButton(
              key: const ValueKey('finance-add-income'),
              label: 'Thêm khoản thu',
              icon: Icons.add_rounded,
              onPressed: () => _open(FinanceKind.income),
            ),
            AppOutlineButton(
              key: const ValueKey('finance-add-expense'),
              label: 'Thêm khoản chi',
              icon: Icons.add_rounded,
              onPressed: () => _open(FinanceKind.expense),
            ),
          ])
        else
          const AppNotice('Chế độ chỉ xem: Văn phòng Liên đoàn và admin Liên đoàn nhập thu chi.'),
        const SizedBox(height: 16),
        Wrap(spacing: 14, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          TabStrip(
            keyPrefix: 'finance-view',
            selected: _summary ? 'summary' : 'detail',
            onSelect: (v) => setState(() => _summary = v == 'summary'),
            tabs: const [
              ('detail', Icons.list_alt_rounded, 'Liệt kê từng khoản'),
              ('summary', Icons.summarize_outlined, 'Tổng hợp'),
            ],
          ),
          ExportButtons(
            table: () => financeExport(state, report, summary: _summary),
            fileName: exportFileName(['bao cao thu chi', _summary ? 'tong hop' : 'chi tiet', 'quy ${_quarter.quarter}', '${_quarter.year}']),
          ),
        ]),
        const SizedBox(height: 14),
        if (report.isEmpty)
          AppEmptyState(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Chưa có khoản nào trong ${_quarter.label}',
            message: edit ? 'Bấm "Thêm khoản thu" hoặc "Thêm khoản chi" để bắt đầu.' : 'Văn phòng Liên đoàn chưa nhập khoản nào.',
          )
        else if (_summary) ...[
          _sums('Thu', report.incomeByCategory, report.totalIncome),
          const SizedBox(height: 18),
          _sums('Chi', report.expensesByCategory, report.totalExpense),
        ] else ...[
          if (report.openingLines.isNotEmpty) ...[_lines('Số dư ban đầu', report.openingLines, edit), const SizedBox(height: 18)],
          _lines('Thu', report.income, edit),
          const SizedBox(height: 18),
          _lines('Chi', report.expenses, edit),
        ],
      ]),
    );
  }

  Widget _title(String title, String? total) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(child: Text(title, style: AppTextStyle.h3)),
          if (total != null) Text(total, style: AppTextStyle.h3),
        ]),
      );

  Widget _sums(String title, List<FinanceSum> sums, int total) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _title(title, formatVnd(total)),
        if (sums.isEmpty)
          Text('Không có khoản nào.', style: AppTextStyle.muted)
        else
          AppTable(
            minWidth: 420,
            columnWidths: const {0: FlexColumnWidth(5), 1: FlexColumnWidth(2), 2: FlexColumnWidth(3)},
            columns: const ['Khoản mục', 'Số khoản', 'Số tiền'],
            rows: [
              for (final s in sums)
                [
                  Text(s.category, style: AppTextStyle.bodyStrong),
                  Text('${s.count}', style: AppTextStyle.td),
                  Text(formatVnd(s.amount), style: AppTextStyle.bodyStrong),
                ],
            ],
          ),
      ]);

  Widget _actions(FinanceEntry line, bool auto, bool edit) => auto
      ? const AppPill('Tự động')
      : !edit
          ? const SizedBox.shrink()
          : Wrap(spacing: 4, children: [
              AppIconButton(
                key: ValueKey('finance-edit:${line.id}'),
                icon: Icons.edit_outlined,
                tooltip: 'Sửa',
                onPressed: () => _open(line.kind, line),
              ),
              AppIconButton(
                key: ValueKey('finance-delete:${line.id}'),
                icon: Icons.delete_outline_rounded,
                tooltip: 'Xóa',
                onPressed: () => _delete(line),
              ),
            ]);

  /// A line on phones, where the table would hide the amount behind a sideways scroll.
  Widget _phoneLine(FinanceLine l, bool edit) {
    final e = l.line;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(e.description, style: AppTextStyle.bodyStrong)),
          const SizedBox(width: 10),
          Text(formatVnd(e.amount), style: AppTextStyle.bodyStrong),
        ]),
        Row(children: [
          Expanded(
            child: Text([formatDate(e.date), e.category, ?e.party, ?e.note].where((s) => s.isNotEmpty).join(' · '), style: AppTextStyle.small),
          ),
          const SizedBox(width: 10),
          _actions(e, l.auto, edit),
        ]),
      ]),
    );
  }

  Widget _lines(String title, List<FinanceLine> lines, bool edit) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _title(title, formatVnd(lines.fold<int>(0, (s, l) => s + l.line.amount))),
        if (lines.isEmpty)
          Text('Không có khoản nào.', style: AppTextStyle.muted)
        else if (isPhone(context))
          for (final l in lines) _phoneLine(l, edit)
        else
          AppTable(
            minWidth: 820,
            columnWidths: const {
              0: FixedColumnWidth(112),
              1: FlexColumnWidth(6),
              2: FlexColumnWidth(3),
              3: FlexColumnWidth(3),
              4: FlexColumnWidth(3),
              5: FlexColumnWidth(2),
            },
            columns: const ['Ngày', 'Nội dung', 'Người nộp / nhận', 'Khoản mục', 'Số tiền', ''],
            rows: [
              for (final FinanceLine(:line, :auto) in lines)
                [
                  Text(formatDate(line.date), style: AppTextStyle.td),
                  Text('${line.description}${line.note == null ? '' : '\n${line.note}'}', style: AppTextStyle.td),
                  Text(line.party ?? '—', style: AppTextStyle.td),
                  Text(line.category, style: AppTextStyle.td),
                  Text(formatVnd(line.amount), style: AppTextStyle.bodyStrong),
                  _actions(line, auto, edit),
                ],
            ],
          ),
      ]);
}

/// One income or expense: date, category, what for, who, how much.
class _FinanceEntryDialog extends StatefulWidget {
  final FinanceKind kind;
  final FinanceEntry? entry;
  final FinanceQuarter quarter;

  const _FinanceEntryDialog({required this.kind, required this.entry, required this.quarter});

  @override
  State<_FinanceEntryDialog> createState() => _FinanceEntryDialogState();
}

class _FinanceEntryDialogState extends State<_FinanceEntryDialog> {
  final _form = GlobalKey<FormState>();
  late final FinanceEntry? _e = widget.entry;
  late final _date = TextEditingController(text: formatDate(_e?.date ?? _firstDate()));
  late final _category = TextEditingController(text: _e?.category ?? (_income ? kIncomeCategories.first : ''));
  late final _description = TextEditingController(text: _e?.description);
  late final _party = TextEditingController(text: _e?.party);
  late final _amount = TextEditingController(text: _e == null ? '' : groupThousands(_e.amount));
  late final _note = TextEditingController(text: _e?.note);
  bool _saving = false;
  String? _error;

  bool get _income => widget.kind == FinanceKind.income;

  /// Today, or the last day of the quarter being filled in when that is another one.
  DateTime _firstDate() {
    final now = DateTime.now();
    return widget.quarter.contains(now) ? now : widget.quarter.lastDay;
  }

  @override
  void dispose() {
    for (final c in [_date, _category, _description, _party, _amount, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AppScope.read(context).saveFinanceEntry(FinanceEntry(
        id: _e?.id,
        kind: widget.kind,
        date: parseDate(_date.text)!,
        category: _category.text.trim(),
        description: _description.text.trim(),
        party: _party.text,
        amount: parseVnd(_amount.text)!,
        note: _note.text,
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String? needed(String? v) => v == null || v.trim().isEmpty ? 'Không được để trống.' : null;
    final word = _income ? 'thu' : 'chi';
    final typed = parseVnd(_amount.text);
    return AppDialog(
      key: const ValueKey('finance-dialog'),
      title: _e == null ? 'Thêm khoản $word' : 'Sửa khoản $word',
      maxWidth: 600,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormRow(children: [
            DateField(label: 'Ngày $word *', controller: _date, required: true),
            AppTextField(
              key: const ValueKey('finance-amount'),
              label: 'Số tiền (đ) *${typed == null ? '' : ' · ${formatVnd(typed)}'}',
              controller: _amount,
              keyboardType: TextInputType.number,
              maxLength: 18,
              onChanged: (_) => setState(() {}),
              validator: (v) {
                final n = parseVnd(v ?? '');
                return n == null || n <= 0 || n > 100000000000 ? 'Nhập số tiền, ví dụ 2.000.000.' : null;
              },
            ),
          ]),
          const SizedBox(height: 16),
          AppTextField(
            key: const ValueKey('finance-description'),
            label: _income ? 'Nội dung thu *' : 'Chi cho công việc gì *',
            controller: _description,
            maxLength: 300,
            hint: _income ? 'VD: Tài trợ giải trẻ năm 2027' : 'VD: In giấy chứng nhận thi thăng đai',
            validator: needed,
          ),
          const SizedBox(height: 16),
          AppTextField(
            key: const ValueKey('finance-category'),
            label: 'Khoản mục * (để cộng vào bảng tổng hợp)',
            controller: _category,
            maxLength: 80,
            hint: 'Chọn bên dưới hoặc tự gõ',
            onChanged: (_) => setState(() {}),
            validator: (v) =>
                needed(v) ?? (v!.trim() == kExamFeeCategory && _income ? 'Lệ phí thi thăng đai đã tự vào sổ khi xác nhận.' : null),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in _income ? kIncomeCategories : kExpenseCategories)
              ChoiceChip(
                key: ValueKey('finance-category:$c'),
                label: Text(c, style: AppTextStyle.small),
                selected: _category.text.trim() == c,
                onSelected: (_) => setState(() => _category.text = c),
              ),
          ]),
          if (_income && _category.text.trim() == kOpeningCategory) ...[
            const SizedBox(height: 8),
            Text('Tiền quỹ có sẵn trước khi dùng sổ này: tính vào "Tồn đầu quý", không tính là khoản thu.', style: AppTextStyle.small),
          ],
          const SizedBox(height: 16),
          AppTextField(
            key: const ValueKey('finance-party'),
            label: _income ? 'Nhà tài trợ / người nộp' : 'Người nhận / đơn vị nhận',
            controller: _party,
            maxLength: 150,
          ),
          const SizedBox(height: 16),
          AppTextField(label: 'Ghi chú', controller: _note, maxLength: 500, maxLines: 2, hint: 'VD: số phiếu, số hóa đơn'),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(key: const ValueKey('finance-save'), label: 'Lưu', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}
