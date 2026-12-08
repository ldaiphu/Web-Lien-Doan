import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

/// Most training slots a club can list (keeps the readable text within 300 characters).
const int kMaxTrainingSlots = 5;

/// One slot being edited: weekdays and a 24-hour time range, possibly incomplete.
class TrainingSlotDraft {
  final Set<int> days;
  int? start;
  int? end;

  TrainingSlotDraft({Set<int>? days, this.start, this.end}) : days = days ?? {};

  factory TrainingSlotDraft.of(TrainingSlot s) => TrainingSlotDraft(days: {...s.days}, start: s.start, end: s.end);

  /// The finished slot, or null while a day or a time is missing or the range is reversed.
  TrainingSlot? get slot =>
      days.isEmpty || start == null || end == null || start! >= end! ? null : TrainingSlot(days: days, start: start!, end: end!);
}

/// First problem of the drafts, or null when every slot is complete.
String? trainingSlotsProblem(List<TrainingSlotDraft> drafts) {
  for (final (i, d) in drafts.indexed) {
    final n = drafts.length == 1 ? '' : ' ${i + 1}';
    if (d.days.isEmpty) return 'Khung giờ$n: chọn ít nhất một thứ trong tuần.';
    if (d.start == null || d.end == null) return 'Khung giờ$n: chọn giờ bắt đầu và giờ kết thúc.';
    if (d.start! >= d.end!) return 'Khung giờ$n: giờ kết thúc phải sau giờ bắt đầu.';
  }
  return null;
}

/// "Lịch tập": weekday chips and from–to times (24-hour clock), one or more slots.
/// [legacy] is the free text typed before the picker existed, shown until replaced.
class TrainingScheduleEditor extends StatelessWidget {
  final List<TrainingSlotDraft> slots;
  final String? legacy;
  final VoidCallback onChanged;
  final VoidCallback onClearLegacy;

  const TrainingScheduleEditor({
    super.key,
    required this.slots,
    required this.legacy,
    required this.onChanged,
    required this.onClearLegacy,
  });

  Future<void> _pickTime(BuildContext context, TrainingSlotDraft d, {required bool start}) async {
    final current = start ? d.start : d.end;
    final fallback = start ? 17 * 60 + 30 : (d.start == null ? 19 * 60 : (d.start! + 90).clamp(0, 23 * 60 + 59));
    final m = current ?? fallback;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
      helpText: start ? 'Giờ bắt đầu tập (24 giờ)' : 'Giờ kết thúc (24 giờ)',
      cancelText: 'Hủy',
      confirmText: 'Chọn',
      hourLabelText: 'Giờ',
      minuteLabelText: 'Phút',
      errorInvalidText: 'Giờ chưa đúng',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    final v = picked.hour * 60 + picked.minute;
    if (start) {
      d.start = v;
    } else {
      d.end = v;
    }
    onChanged();
  }

  Widget _timeButton(BuildContext context, TrainingSlotDraft d, {required bool start}) {
    final v = start ? d.start : d.end;
    return OutlinedButton.icon(
      onPressed: () => _pickTime(context, d, start: start),
      icon: const Icon(Icons.schedule_rounded, size: 17),
      label: Text(v == null ? (start ? 'Giờ bắt đầu' : 'Giờ kết thúc') : formatClock(v),
          style: v == null ? AppTextStyle.hint : AppTextStyle.bodyStrong),
      style: OutlinedButton.styleFrom(
        foregroundColor: UIColor.textBody,
        side: const BorderSide(color: UIColor.fieldLine),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppField(
        label: 'Lịch tập',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (legacy != null) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              decoration: BoxDecoration(color: UIColor.deadlineBg, border: Border.all(color: UIColor.deadlineLine), borderRadius: BorderRadius.circular(8)),
              child: Row(children: [
                Expanded(
                  child: Text('Lịch đang ghi: "$legacy". Chọn thứ và giờ bên dưới để thay thế.', style: AppTextStyle.small),
                ),
                TextButton(onPressed: onClearLegacy, child: Text('Xóa lịch cũ', style: AppTextStyle.label.copyWith(color: UIColor.redText))),
              ]),
            ),
            const SizedBox(height: 10),
          ],
          for (final (i, d) in slots.indexed)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 12),
              decoration: BoxDecoration(border: Border.all(color: UIColor.fieldLine), borderRadius: BorderRadius.circular(10)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('Khung giờ ${i + 1}', style: AppTextStyle.label)),
                  IconButton(
                    tooltip: 'Bỏ khung giờ này',
                    icon: const Icon(Icons.close_rounded, size: 18, color: UIColor.iconMuted),
                    onPressed: () {
                      slots.removeAt(i);
                      onChanged();
                    },
                  ),
                ]),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (var day = DateTime.monday; day <= DateTime.sunday; day++)
                    FilterChip(
                      label: Text(weekdayLabel(day)),
                      labelStyle: d.days.contains(day) ? AppTextStyle.label.copyWith(color: UIColor.white) : AppTextStyle.label,
                      selected: d.days.contains(day),
                      showCheckmark: false,
                      selectedColor: UIColor.red,
                      backgroundColor: UIColor.white,
                      side: BorderSide(color: d.days.contains(day) ? UIColor.red : UIColor.fieldLine),
                      visualDensity: VisualDensity.compact,
                      onSelected: (on) {
                        on ? d.days.add(day) : d.days.remove(day);
                        onChanged();
                      },
                    ),
                ]),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('Từ', style: AppTextStyle.body),
                  _timeButton(context, d, start: true),
                  Text('đến', style: AppTextStyle.body),
                  _timeButton(context, d, start: false),
                ]),
              ]),
            ),
          if (slots.length < kMaxTrainingSlots)
            Align(
              alignment: Alignment.centerLeft,
              child: AppOutlineButton(
                label: slots.isEmpty ? 'Chọn lịch tập' : 'Thêm khung giờ',
                icon: Icons.add_rounded,
                compact: true,
                onPressed: () {
                  slots.add(TrainingSlotDraft());
                  onChanged();
                },
              ),
            ),
        ]),
      );
}
