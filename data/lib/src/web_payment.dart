/// What clubs pay for the website itself: VIP plans and tournaments run on it. Apart from "Thu chi".
library;

import 'club_management.dart';
import 'exam_decision.dart' show ExamDecision;
import 'payment.dart';
import 'tournament_request.dart' show TournamentRequest;

enum WebPaymentKind {
  vip,
  tournament;

  static WebPaymentKind of(Object? v) => v == 'tournament' ? tournament : vip;
}

enum WebPaymentStatus {
  pending('Chờ xác nhận'),
  confirmed('Đã thu'),
  rejected('Không chấp nhận');

  final String label;

  const WebPaymentStatus(this.label);

  static WebPaymentStatus of(Object? v) => values.where((s) => s.name == v).firstOrNull ?? pending;
}

/// One payment: a bill sent by a club, or a sale a master wrote down.
class WebPayment {
  final String id;
  final WebPaymentKind kind;
  final String? clubId;
  final String clubName;

  /// The Trưởng CLB account whose VIP it pays for, or who sent the tournament's bill.
  final String? userId;
  final String? payerName;
  final VipPlan? plan;
  final int? months;
  final String? requestId;

  /// "VIP Gói 1 · 6 tháng", or the tournament's name.
  final String label;
  final int amount;
  final String? billPath;
  final String? note;
  final WebPaymentStatus status;
  final String? rejectReason;
  final DateTime createdAt;
  final DateTime? decidedAt;

  const WebPayment({
    required this.id,
    required this.kind,
    this.clubId,
    required this.clubName,
    this.userId,
    this.payerName,
    this.plan,
    this.months,
    this.requestId,
    required this.label,
    required this.amount,
    this.billPath,
    this.note,
    this.status = WebPaymentStatus.pending,
    this.rejectReason,
    required this.createdAt,
    this.decidedAt,
  });

  bool get pending => status == WebPaymentStatus.pending;
  bool get confirmed => status == WebPaymentStatus.confirmed;

  /// The day the money counts: when a master confirmed it, else when it was sent.
  DateTime get day => (decidedAt ?? createdAt).toLocal();

  factory WebPayment.fromJson(Map<String, dynamic> j) => WebPayment(
        id: j['id'] as String,
        kind: WebPaymentKind.of(j['kind']),
        clubId: j['club_id'] as String?,
        clubName: j['club_name'] as String,
        userId: j['user_id'] as String?,
        payerName: j['payer_name'] as String?,
        plan: j['plan'] == null ? null : VipPlan.of(j['plan']),
        months: j['months'] as int?,
        requestId: j['request_id'] as String?,
        label: j['label'] as String,
        amount: j['amount'] as int,
        billPath: j['bill_path'] as String?,
        note: j['note'] as String?,
        status: WebPaymentStatus.of(j['status']),
        rejectReason: j['reject_reason'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String),
        decidedAt: DateTime.tryParse('${j['decided_at']}'),
      );
}

String _note(String head, String club) {
  final full = '$head ${transferText(ExamDecision.shortClubName(club))}'.trim();
  return full.length <= 25 ? full : full.substring(0, 25).trim();
}

/// Transfer note of a VIP plan, at most 25 characters: "VIP G2 6T QUANG TRUNG".
String vipTransferContent(VipPlan plan, int months, String club) => _note('VIP G${plan.id} ${months}T', club);

/// Transfer note of a tournament's website fee: "WEB GIAI 2012 QUANG TRUNG".
String webFeeTransferContent(TournamentRequest r, String club) {
  String two(int n) => '$n'.padLeft(2, '0');
  return _note('WEB GIAI ${two(r.startDate.day)}${two(r.startDate.month)}', club);
}

/// Money and number of sales of one month.
class WebSales {
  final int month;
  final Map<VipPlan, int> plans;
  final int tournaments;
  final int amount;

  const WebSales(this.month, this.plans, this.tournaments, this.amount);
}

/// Confirmed payments of [year], month by month; months without any are left out.
List<WebSales> webSalesOf(List<WebPayment> payments, int year) {
  final paid = [for (final p in payments) if (p.confirmed && p.day.year == year) p];
  return [
    for (var m = 1; m <= 12; m++)
      if ([for (final p in paid) if (p.day.month == m) p] case final list when list.isNotEmpty)
        WebSales(
          m,
          {for (final plan in VipPlan.values) plan: list.where((p) => p.plan == plan).length},
          list.where((p) => p.kind == WebPaymentKind.tournament).length,
          list.fold(0, (n, p) => n + p.amount),
        ),
  ];
}
