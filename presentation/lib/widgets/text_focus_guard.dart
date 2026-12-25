import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Keeps the typing cursor when the user goes to another tab or window and comes back.
///
/// On the web the engine closes the text connection as soon as the window loses the focus, which
/// unfocuses the field before Flutter notes what to restore: the user came back to a field without
/// its cursor. This gives the field its focus and its selection back. Only on computers: on a phone
/// it would open the keyboard by itself.
class TextFocusGuard extends StatefulWidget {
  final Widget child;

  const TextFocusGuard({super.key, required this.child});

  @override
  State<TextFocusGuard> createState() => _TextFocusGuardState();
}

class _TextFocusGuardState extends State<TextFocusGuard> with WidgetsBindingObserver {
  /// The field loses the focus just before the window reports it: a loss this recent belongs to it.
  static const _justBefore = Duration(milliseconds: 300);

  /// The field with the focus now.
  EditableTextState? _field;

  /// The field that lost the focus last, with its selection, and since when.
  EditableTextState? _lost;
  TextEditingValue? _lostValue;
  final _sinceLost = Stopwatch();

  bool _away = false;
  bool _restoring = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _onComputer => switch (defaultTargetPlatform) {
        TargetPlatform.android || TargetPlatform.iOS => false,
        _ => true,
      };

  void _focusChanged() {
    final field = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>();
    if (field == _field) return;
    final left = _field;
    _field = field;
    if (field != null) {
      // Taking the focus selects the whole text: put the cursor back where it was.
      final value = _lostValue;
      if (_restoring && field == _lost && value != null && value.text == field.widget.controller.text) {
        field.widget.controller.selection = value.selection;
      }
      _forget();
    } else if (left != null && left.mounted) {
      _lost = left;
      _lostValue = left.widget.controller.value;
      _sinceLost
        ..reset()
        ..start();
    }
  }

  void _forget() {
    _lost = null;
    _lostValue = null;
    _restoring = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      if (!_away && _sinceLost.elapsed > _justBefore) _forget(); // left by the user before, not by the window
      _away = true;
      return;
    }
    if (!_away) return;
    _away = false;
    // After Flutter's own restore, which only knows the page around the field.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final field = _lost;
      if (!mounted || !_onComputer || _away || _field != null || field == null || !field.mounted) return;
      if (ModalRoute.of(field.context)?.isCurrent == false) return; // a dialog opened over it meanwhile
      _restoring = true;
      field.widget.focusNode.requestFocus();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
