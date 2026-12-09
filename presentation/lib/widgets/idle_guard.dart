import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

/// Automatic sign-out of unused accounts (brief "điều chỉnh lần 5"): every click, tap, scroll or
/// key press anywhere in the app (dialogs too) counts as use. Once a second it lets [AppState]
/// check the idle time, and in the last minute it shows a countdown with "Tiếp tục làm việc".
class IdleGuard extends StatefulWidget {
  final AppState state;
  final Widget child;

  const IdleGuard({super.key, required this.state, required this.child});

  @override
  State<IdleGuard> createState() => _IdleGuardState();
}

class _IdleGuardState extends State<IdleGuard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.state.idleLimit != null) _timer = Timer.periodic(const Duration(seconds: 1), (_) => widget.state.checkIdle());
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    _timer?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    widget.state.noteActivity();
    return false; // the key still goes where it was going
  }

  void _used([Object? _]) => widget.state.noteActivity();

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _used,
        onPointerMove: _used,
        onPointerHover: _used,
        onPointerSignal: _used,
        onPointerPanZoomStart: _used,
        child: Stack(children: [
          widget.child,
          ValueListenableBuilder<int?>(
            valueListenable: widget.state.idleCountdown,
            builder: (context, seconds, _) =>
                seconds == null ? const SizedBox.shrink() : _IdleWarning(seconds: seconds, onContinue: _used),
          ),
        ]),
      );
}

class _IdleWarning extends StatelessWidget {
  final int seconds;
  final VoidCallback onContinue;

  const _IdleWarning({required this.seconds, required this.onContinue});

  @override
  Widget build(BuildContext context) => Positioned(
        left: 12,
        right: 12,
        bottom: 16,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Material(
              key: const ValueKey('idle-warning'),
              color: UIColor.ink,
              elevation: 8,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.timer_outlined, color: UIColor.white, size: 20),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Sắp tự đăng xuất sau $seconds giây vì không sử dụng.',
                          style: AppTextStyle.bodyStrong.copyWith(color: UIColor.white),
                        ),
                      ),
                    ]),
                    AppButton(label: 'Tiếp tục làm việc', onPressed: onContinue),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
