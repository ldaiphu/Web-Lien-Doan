import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Cấp số": the next number of the federation's book of decisions for this decision, written into
/// [controller]. The year is that of [date] (the decision's date as typed), else this year; a
/// decision numbered before keeps its number. Shown to masters and the office, or when [allowed].
class DecisionNumberButton extends StatefulWidget {
  final String kind;
  final String? refId;
  final String title;
  final TextEditingController controller;
  final TextEditingController? date;
  final VoidCallback? onIssued;

  /// Also shown to others than masters and the office (a tournament's thư ký giải for its own decisions).
  final bool allowed;

  const DecisionNumberButton({
    super.key,
    required this.kind,
    required this.refId,
    required this.title,
    required this.controller,
    this.date,
    this.onIssued,
    this.allowed = false,
  });

  @override
  State<DecisionNumberButton> createState() => _DecisionNumberButtonState();
}

class _DecisionNumberButtonState extends State<DecisionNumberButton> {
  bool _busy = false;

  Future<void> _issue(AppState state) async {
    final year = (widget.date == null ? null : parseDate(widget.date!.text))?.year ?? DateTime.now().year;
    setState(() => _busy = true);
    DecisionNumber? d;
    await runWithFeedback(context, () async => d = await state.issueDecisionNumber(widget.kind, widget.refId, widget.title, year));
    if (!mounted) return;
    setState(() => _busy = false);
    if (d == null) return;
    widget.controller.text = '${d!.number}';
    widget.onIssued?.call();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Số quyết định: ${d!.label} (ghi trong sổ năm $year).')));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.canDecideTournamentRequests && !widget.allowed) return const SizedBox.shrink();
    return AppOutlineButton(
      key: ValueKey('decision-issue:${widget.kind}'),
      label: _busy ? 'Đang cấp số…' : 'Cấp số từ sổ',
      icon: Icons.pin_outlined,
      compact: true,
      onPressed: _busy ? null : () => _issue(state),
    );
  }
}
