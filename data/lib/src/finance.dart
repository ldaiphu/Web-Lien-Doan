/// Income and expense book of the federation office and its quarterly report. The office types in
/// sponsorships, other income and expenses; belt exam fees come by themselves from the confirmed
/// fees ([FinanceLine.auto]). Tournament fees belong to each tournament and are not counted here.
library;

import 'models.dart' show toSqlDate;

enum FinanceKind {
  income('income', 'Thu'),
  expense('expense', 'Chi');

  final String value;
  final String label;

  const FinanceKind(this.value, this.label);

  static FinanceKind parse(Object? v) => v == 'expense' ? expense : income;
}

const String kExamFeeCategory = 'Lệ phí thi thăng đai';

/// Money already in the fund when the book starts: it counts as the opening balance, not as income.
const String kOpeningCategory = 'Số dư ban đầu';

const kIncomeCategories = ['Tài trợ', 'Thu khác', kOpeningCategory];

/// Suggestions; the office may type another.
const kExpenseCategories = [
  'Tổ chức thi thăng đai',
  'Tổ chức giải đấu',
  'Tập huấn, đào tạo',
  'Khen thưởng',
  'Thiết bị, dụng cụ',
  'Văn phòng phẩm, in ấn',
  'Họp, tiếp khách',
  'Đi lại, công tác',
  'Chi khác',
];

/// One line the office typed in.
class FinanceEntry {
  final String? id;
  final FinanceKind kind;
  final DateTime date;
  final String category;

  /// What the money is for, or where it comes from.
  final String description;

  /// Who paid or received it.
  final String? party;
  final int amount;
  final String? note;

  const FinanceEntry({
    this.id,
    required this.kind,
    required this.date,
    required this.category,
    required this.description,
    this.party,
    required this.amount,
    this.note,
  });

  factory FinanceEntry.fromJson(Map<String, dynamic> j) => FinanceEntry(
        id: j['id'] as String,
        kind: FinanceKind.parse(j['kind']),
        date: DateTime.parse(j['entry_date'] as String),
        category: j['category'] as String,
        description: j['description'] as String,
        party: j['party'] as String?,
        amount: (j['amount'] as num).toInt(),
        note: j['note'] as String?,
      );

  Map<String, dynamic> toJson() {
    String? blank(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
    return {
      'kind': kind.value,
      'entry_date': toSqlDate(date),
      'category': category.trim(),
      'description': description.trim(),
      'party': blank(party),
      'amount': amount,
      'note': blank(note),
    };
  }
}

/// One line of the report: an entry of the book, or a confirmed belt exam fee ([entry] null).
class FinanceLine {
  final FinanceEntry line;
  final bool auto;

  const FinanceLine(this.line, {this.auto = false});
}

class FinanceQuarter {
  final int year;

  /// 1 to 4.
  final int quarter;

  const FinanceQuarter(this.year, this.quarter);

  factory FinanceQuarter.of(DateTime d) => FinanceQuarter(d.year, (d.month + 2) ~/ 3);

  DateTime get start => DateTime(year, quarter * 3 - 2);

  /// First day after the quarter.
  DateTime get end => DateTime(year, quarter * 3 + 1);
  DateTime get lastDay => DateTime(year, quarter * 3 + 1, 0);

  String get label => 'Quý ${const ['I', 'II', 'III', 'IV'][quarter - 1]}/$year';

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);

  @override
  bool operator ==(Object other) => other is FinanceQuarter && other.year == year && other.quarter == quarter;
  @override
  int get hashCode => Object.hash(year, quarter);
}

/// Sum of one category.
typedef FinanceSum = ({String category, int count, int amount});

class FinanceReport {
  final FinanceQuarter quarter;

  /// Balance at the start: everything before the quarter, plus the "Số dư ban đầu" typed in within it.
  final int opening;

  /// By date.
  final List<FinanceLine> income;
  final List<FinanceLine> expenses;

  /// "Số dư ban đầu" lines of the quarter, already in [opening].
  final List<FinanceLine> openingLines;

  const FinanceReport._(this.quarter, this.opening, this.income, this.expenses, this.openingLines);

  static int _sum(Iterable<FinanceLine> l) => l.fold(0, (s, x) => s + x.line.amount);

  int get totalIncome => _sum(income);
  int get totalExpense => _sum(expenses);
  int get closing => opening + totalIncome - totalExpense;
  bool get isEmpty => income.isEmpty && expenses.isEmpty && openingLines.isEmpty;

  List<FinanceSum> get incomeByCategory => _byCategory(income);
  List<FinanceSum> get expensesByCategory => _byCategory(expenses);

  /// Largest first.
  static List<FinanceSum> _byCategory(List<FinanceLine> lines) {
    final sums = <String, FinanceSum>{};
    for (final l in lines) {
      final c = l.line.category;
      final old = sums[c];
      sums[c] = (category: c, count: (old?.count ?? 0) + 1, amount: (old?.amount ?? 0) + l.line.amount);
    }
    return sums.values.toList()..sort((a, b) => b.amount != a.amount ? b.amount.compareTo(a.amount) : a.category.compareTo(b.category));
  }

  static FinanceReport compute(FinanceQuarter q, Iterable<FinanceLine> lines) {
    var opening = 0;
    final income = <FinanceLine>[], expenses = <FinanceLine>[], opened = <FinanceLine>[];
    for (final l in lines) {
      final e = l.line;
      final isIncome = e.kind == FinanceKind.income;
      if (e.date.isBefore(q.start)) {
        opening += isIncome ? e.amount : -e.amount;
      } else if (q.contains(e.date)) {
        if (isIncome && e.category == kOpeningCategory) {
          opening += e.amount;
          opened.add(l);
        } else {
          (isIncome ? income : expenses).add(l);
        }
      }
    }
    int byDate(FinanceLine a, FinanceLine b) {
      final c = a.line.date.compareTo(b.line.date);
      return c != 0 ? c : a.line.description.compareTo(b.line.description);
    }
    return FinanceReport._(q, opening, income..sort(byDate), expenses..sort(byDate), opened..sort(byDate));
  }
}
