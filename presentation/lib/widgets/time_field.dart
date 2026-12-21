import 'package:data/data.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

String _two(int v) => v.toString().padLeft(2, '0');

/// HH:MM (24 hours) text field with a clock button, like [DateField]. Typed times are read by
/// [parseExamTime] ("7h30", "14g" …); the button opens [showTimeWheelDialog]. Empty is allowed.
class TimeField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hint;

  const TimeField({super.key, required this.label, required this.controller, this.hint = 'VD: 07:30'});

  Future<void> _pick(BuildContext context) async {
    final t = await showTimeWheelDialog(context, parseExamTime(controller.text));
    if (t != null) controller.text = t;
  }

  @override
  Widget build(BuildContext context) => AppField(
        label: label,
        child: TextFormField(
          controller: controller,
          style: AppTextStyle.input,
          keyboardType: TextInputType.datetime,
          validator: (v) => (v ?? '').trim().isEmpty || parseExamTime(v!) != null
              ? null
              : 'Giờ theo dạng 24 giờ, VD 07:30 hoặc 14:00.',
          decoration: appInputDecoration(hint: hint).copyWith(
            suffixIcon: IconButton(
              tooltip: 'Chọn giờ',
              icon: const Icon(Icons.schedule_rounded, size: 18, color: UIColor.iconMuted),
              onPressed: () => _pick(context),
            ),
          ),
        ),
      );
}

/// A time picker in 24 hours: a text box to type the time in, and an hour wheel and a minute
/// wheel to scroll (mouse wheel, drag or touch). Each follows the other. Returns "HH:MM".
Future<String?> showTimeWheelDialog(BuildContext context, String? initial) =>
    showDialog<String>(context: context, builder: (_) => _TimeWheelDialog(initial: initial ?? '07:00'));

class _TimeWheelDialog extends StatefulWidget {
  final String initial;

  const _TimeWheelDialog({required this.initial});

  @override
  State<_TimeWheelDialog> createState() => _TimeWheelDialogState();
}

class _TimeWheelDialogState extends State<_TimeWheelDialog> {
  late int _hour = int.parse(widget.initial.substring(0, 2));
  late int _minute = int.parse(widget.initial.substring(3, 5));
  late final _hours = FixedExtentScrollController(initialItem: _hour);
  late final _minutes = FixedExtentScrollController(initialItem: _minute);
  late final _text = TextEditingController(text: widget.initial);
  String? _error;

  /// True while the wheels move because of typing, so they don't rewrite the text being typed.
  bool _typing = false;

  String get _value => '${_two(_hour)}:${_two(_minute)}';

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    _text.dispose();
    super.dispose();
  }

  void _typed(String v) {
    final t = parseExamTime(v);
    setState(() => _error = v.trim().isEmpty || t != null ? null : 'Giờ theo dạng 24 giờ, VD 07:30.');
    if (t == null) return;
    _typing = true;
    _hour = int.parse(t.substring(0, 2));
    _minute = int.parse(t.substring(3, 5));
    // The wheels loop, so move each to the nearest item showing the value.
    _hours.jumpToItem(_nearest(_hours.selectedItem, _hour, 24));
    _minutes.jumpToItem(_nearest(_minutes.selectedItem, _minute, 60));
    _typing = false;
  }

  static int _nearest(int current, int value, int count) {
    final base = current - current % count + value;
    return (base - current).abs() <= count ~/ 2 ? base : (base > current ? base - count : base + count);
  }

  void _scrolled({int? hour, int? minute}) {
    if (_typing) return;
    setState(() {
      if (hour != null) _hour = hour % 24;
      if (minute != null) _minute = minute % 60;
      _text.text = _value;
      _error = null;
    });
  }

  void _done() {
    final t = parseExamTime(_text.text);
    if (_text.text.trim().isNotEmpty && t == null) return setState(() => _error = 'Giờ theo dạng 24 giờ, VD 07:30.');
    Navigator.of(context).pop(t ?? _value);
  }

  Widget _wheel(String key, String caption, FixedExtentScrollController c, int count, ValueChanged<int> onChanged) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text(caption, style: AppTextStyle.label),
        const SizedBox(height: 6),
        SizedBox(
          width: 86,
          height: 200,
          child: Stack(alignment: Alignment.center, children: [
            Container(
              height: 44,
              decoration: BoxDecoration(
                color: UIColor.redSoft,
                border: Border.all(color: UIColor.redLine),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            ListWheelScrollView.useDelegate(
              key: ValueKey(key),
              controller: c,
              itemExtent: 44,
              diameterRatio: 1.6,
              overAndUnderCenterOpacity: 0.45,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: onChanged,
              childDelegate: ListWheelChildLoopingListDelegate(children: [
                for (var i = 0; i < count; i++) Center(child: Text(_two(i), style: AppTextStyle.h2)),
              ]),
            ),
          ]),
        ),
      ]);

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Chọn giờ',
        subtitle: 'Gõ giờ vào ô, hoặc cuộn cột giờ và cột phút.',
        maxWidth: 360,
        body: ScrollConfiguration(
          // Let a mouse drag the wheels too, not only touch and the mouse wheel.
          behavior: ScrollConfiguration.of(context).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppField(
              label: 'Giờ (24 giờ)',
              child: TextField(
                key: const ValueKey('time-wheel-text'),
                controller: _text,
                style: AppTextStyle.input,
                keyboardType: TextInputType.datetime,
                onChanged: _typed,
                onSubmitted: (_) => _done(),
                decoration: appInputDecoration(hint: 'VD: 07:30').copyWith(errorText: _error),
              ),
            ),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
              _wheel('time-wheel-hour', 'Giờ', _hours, 24, (i) => _scrolled(hour: i)),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 86),
                child: Text(':', style: AppTextStyle.h2),
              ),
              _wheel('time-wheel-minute', 'Phút', _minutes, 60, (i) => _scrolled(minute: i)),
            ]),
          ]),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(key: const ValueKey('time-wheel-done'), label: 'Chọn $_value', icon: Icons.check_rounded, onPressed: _done),
        ],
      );
}
