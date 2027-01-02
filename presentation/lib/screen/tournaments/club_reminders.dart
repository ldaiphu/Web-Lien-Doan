import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

/// What a reminder line is about; its button opens the part of the registration panel that settles it.
enum ClubReminderKind { deadline, entries, signed, fee }

/// One line of a club's reminders for a tournament.
class ClubReminder {
  final ClubReminderKind kind;
  final String text;

  /// Needs doing soon (the deadline is near, or something is missing).
  final bool urgent;

  /// Already settled (shown in green).
  final bool done;

  const ClubReminder(this.kind, this.text, {this.urgent = false, this.done = false});
}

/// Days before the deadline from which the reminders turn orange.
const kReminderUrgentDays = 3;

/// A club's reminders for tournament [t] at [now]: the deadline, its entries ([entries]: people and
/// officials it entered), the signed list ([signedSent]) and the fee ([feeDue] still owed, [feeOk] once the
/// organisers confirmed it in full). Nothing before registration opens or once the tournament is over.
List<ClubReminder> clubTournamentReminders({
  required Tournament t,
  required DateTime now,
  required int entries,
  required bool signedSent,
  required int feeDue,
  required bool feeOk,
}) {
  final over = now.isAfter(DateTime(t.endDate.year, t.endDate.month, t.endDate.day).add(const Duration(days: 1)));
  if (over) return const [];
  // not open yet: the form already says when it opens
  if (t.notYetOpenAt(now)) return const [];
  final out = <ClubReminder>[];
  final deadline = t.registrationDeadline;
  final open = t.isOpenAt(now);
  var near = false;
  if (deadline != null && open) {
    // counted in calendar days: a deadline the day after tomorrow is "còn 2 ngày" whatever the hour
    final d = deadline.toLocal(), n = now.toLocal();
    final days = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inDays;
    near = days <= kReminderUrgentDays;
    out.add(ClubReminder(
      ClubReminderKind.deadline,
      days == 0
          ? 'Hôm nay là hạn chót đăng ký và sửa danh sách: đến ${formatDateTime(deadline)}.'
          : 'Còn $days ngày để đăng ký và sửa danh sách: hạn chót ${formatDateTime(deadline)}.',
      urgent: near,
    ));
  } else if (deadline != null) {
    out.add(ClubReminder(
      ClubReminderKind.deadline,
      'Đã hết hạn đăng ký (${formatDateTime(deadline)}): muốn đăng ký thêm hay sửa, liên hệ thư ký giải.',
    ));
  }
  if (entries == 0) {
    if (open) {
      out.add(ClubReminder(ClubReminderKind.entries, 'Đơn vị chưa đăng ký vận động viên hay cán bộ nào.', urgent: near));
    }
    return out;
  }
  out.add(signedSent
      ? const ClubReminder(ClubReminderKind.signed, 'Đã gửi danh sách có chữ ký.', done: true)
      : const ClubReminder(ClubReminderKind.signed, 'Chưa gửi danh sách có chữ ký của đơn vị.', urgent: true));
  if (t.hasFees) {
    if (feeDue > 0) {
      out.add(ClubReminder(ClubReminderKind.fee, 'Lệ phí còn phải nộp: ${formatVnd(feeDue)}.', urgent: true));
    } else if (feeOk) {
      out.add(const ClubReminder(ClubReminderKind.fee, 'Ban tổ chức đã xác nhận nộp đủ lệ phí.', done: true));
    }
  }
  return out;
}

/// The reminders of the signed-in club for [tournament], above the registration tabs. [onOpen] opens the
/// part of the panel a line's button names.
class ClubRemindersPanel extends StatelessWidget {
  final Tournament tournament;
  final void Function(ClubReminderKind kind) onOpen;

  const ClubRemindersPanel({super.key, required this.tournament, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = tournament;
    final clubId = state.activeClubId;
    if (clubId == null || t.id == null) return const SizedBox.shrink();
    final mine = [for (final r in state.registrations) if (r.tournamentId == t.id && r.clubId == clubId) r];
    final signed = state.documents.any((d) => d.kind == DocumentKind.tournamentList && d.tournamentId == t.id && d.clubId == clubId);
    final total = TournamentFees.compute(t, state.registrations).of(clubId).total;
    final due = state.feeDue(FeeKind.tournament, t.id!, clubId, total);
    final lines = clubTournamentReminders(
      t: t,
      now: state.clock(),
      entries: mine.length,
      signedSent: signed,
      feeDue: due,
      feeOk: due == 0 && state.feeConfirmed(FeeKind.tournament, t.id, clubId),
    );
    if (lines.isEmpty) return const SizedBox.shrink();
    final urgent = lines.any((l) => l.urgent);
    final button = {
      ClubReminderKind.entries: 'Đăng ký',
      ClubReminderKind.signed: 'Gửi danh sách',
      ClubReminderKind.fee: 'Xem lệ phí',
    };
    return Container(
      key: const ValueKey('club-reminders'),
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: urgent ? UIColor.deadlineBg : UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: urgent ? UIColor.deadlineLine : UIColor.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Việc cần làm cho giải này', style: AppTextStyle.bodyStrong),
        for (final l in lines)
          Padding(
            key: ValueKey('club-reminder:${l.kind.name}'),
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(
                  l.done ? Icons.check_circle_outline : (l.kind == ClubReminderKind.deadline ? Icons.schedule : Icons.error_outline),
                  size: 18,
                  color: l.done ? UIColor.success : (l.urgent ? UIColor.deadlineText : UIColor.textMuted),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    l.text,
                    style: AppTextStyle.body.copyWith(color: l.done ? UIColor.success : (l.urgent ? UIColor.deadlineText : null)),
                  ),
                ),
              ]),
              if (!l.done && button[l.kind] != null && (l.kind != ClubReminderKind.entries || t.isOpenAt(state.clock())))
                AppOutlineButton(
                  key: ValueKey('club-reminder-open:${l.kind.name}'),
                  label: button[l.kind]!,
                  compact: true,
                  onPressed: () => onOpen(l.kind),
                ),
            ]),
          ),
      ]),
    );
  }
}
