import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

/// The home slogan as a master set it: the first line, then the second on a slanted red band like
/// a belt, in the chosen face and size, played in with the chosen effect. [size] is the letter size
/// already fitted to the screen; [onDark] turns the first line white (the red band keeps white).
/// The effect plays again whenever the settings change, so the editor's preview shows it.
///
/// The one-time entrance plays even when the system asks for less motion: Windows with "Animation
/// effects" off (a common performance setting) makes Chrome report reduced motion, and the slogan
/// then never moved for the master who picked the effect. Only the endless marquee honours it.
class SloganView extends StatefulWidget {
  final HomeSlogan slogan;
  final double size;
  final bool onDark;

  /// Bumped by the editor's "Xem lại hiệu ứng" to play the effect again.
  final int replay;

  const SloganView({super.key, required this.slogan, required this.size, required this.onDark, this.replay = 0});

  /// Whether this browser asks for less motion (on Windows: "Animation effects" turned off).
  static bool lessMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  State<SloganView> createState() => _SloganViewState();
}

class _SloganViewState extends State<SloganView> with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(vsync: this, duration: _durationOf(widget.slogan.effect));
  AnimationController? _marquee;

  static Duration _durationOf(SloganEffect e) => switch (e) {
        SloganEffect.typewriter => const Duration(milliseconds: 2200),
        SloganEffect.bounce => const Duration(milliseconds: 1500),
        _ => const Duration(milliseconds: 1200),
      };

  SloganFace get _face => SloganFace.parse(widget.slogan.font.value);

  @override
  void initState() {
    super.initState();
    _loadFace();
    _play();
  }

  @override
  void didUpdateWidget(SloganView old) {
    super.didUpdateWidget(old);
    if (old.slogan.font != widget.slogan.font) _loadFace();
    final changed = old.slogan.effect != widget.slogan.effect ||
        old.replay != widget.replay ||
        old.slogan.line1 != widget.slogan.line1 ||
        old.slogan.line2 != widget.slogan.line2;
    if (changed) {
      _enter.duration = _durationOf(widget.slogan.effect);
      _play();
    }
  }

  Future<void> _loadFace() async {
    final face = _face;
    if (face.ready) return;
    await face.load();
    if (mounted) setState(() {});
  }

  void _play() {
    final effect = widget.slogan.effect;
    if (effect == SloganEffect.marquee) {
      _enter.value = 1;
      _marquee ??= AnimationController(vsync: this);
      return;
    }
    _marquee?.dispose();
    _marquee = null;
    if (effect == SloganEffect.none) {
      _enter.value = 1;
    } else {
      _enter.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    _marquee?.dispose();
    super.dispose();
  }

  String _cased(String s) => widget.slogan.uppercase ? s.toUpperCase() : s;

  TextAlign get _textAlign => switch (widget.slogan.align) {
        SloganAlign.start => TextAlign.left,
        SloganAlign.center => TextAlign.center,
        SloganAlign.end => TextAlign.right,
      };

  CrossAxisAlignment get _cross => switch (widget.slogan.align) {
        SloganAlign.start => CrossAxisAlignment.start,
        SloganAlign.center => CrossAxisAlignment.center,
        SloganAlign.end => CrossAxisAlignment.end,
      };

  Alignment get _origin => switch (widget.slogan.align) {
        SloganAlign.start => Alignment.centerLeft,
        SloganAlign.center => Alignment.center,
        SloganAlign.end => Alignment.centerRight,
      };

  @override
  Widget build(BuildContext context) {
    final s = widget.slogan;
    final size = widget.size;
    // visitors who asked their system for less motion get a standing slogan instead of the endless
    // marquee; the short entrance effects play for everyone (see the class comment)
    final still = s.effect == SloganEffect.marquee && SloganView.lessMotion(context);
    final base = _face.style(size, UIColor.white, height: 1.25).copyWith(
          shadows: widget.onDark ? const [Shadow(color: UIColor.homeShade, blurRadius: 18, offset: Offset(0, 3))] : const [],
        );
    final first = widget.onDark ? base : base.copyWith(color: UIColor.boardBlack);
    final line1 = _cased(s.line1.trim());
    final line2 = _cased(s.line2.trim());

    if (s.effect == SloganEffect.marquee && !still) {
      return _Marquee(
        controller: _marquee!,
        height: size * 1.55,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (line1.isNotEmpty) Text(line1, style: first, maxLines: 1, softWrap: false),
          if (line1.isNotEmpty && line2.isNotEmpty) SizedBox(width: size * 0.6),
          if (line2.isNotEmpty) _Band(text: line2, style: base, size: size, single: true),
          SizedBox(width: size * 2),
        ]),
      );
    }

    final typing = s.effect == SloganEffect.typewriter && !still;
    Widget lineOne(double t) => Text(
          typing ? _typed(line1, t) : line1,
          style: first,
          textAlign: _textAlign,
        );
    Widget lineTwo(double t) => _Band(text: typing ? _typed(line2, t) : line2, style: base, size: size);

    final children = <Widget>[
      if (line1.isNotEmpty) _animated(0, line1.isEmpty || line2.isEmpty ? 1 : 0.7, still, lineOne),
      if (line1.isNotEmpty && line2.isNotEmpty) SizedBox(height: size * 0.12),
      // the slant pushes the band's lower left corner out: keep it inside the column
      if (line2.isNotEmpty)
        Padding(
          padding: EdgeInsets.only(left: size * 0.14, right: size * 0.14),
          child: _animated(line1.isEmpty ? 0 : (typing ? 0.55 : 0.3), 1, still, lineTwo),
        ),
    ];
    return ClipRect(
      child: Column(crossAxisAlignment: _cross, mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  /// [text] with the first part shown for typing progress [t] (0 … 1).
  static String _typed(String text, double t) => text.substring(0, (text.length * t).round().clamp(0, text.length));

  /// One line played in between [from] and [to] of the entrance (0 … 1).
  Widget _animated(double from, double to, bool still, Widget Function(double t) line) {
    final effect = widget.slogan.effect;
    if (still || effect == SloganEffect.none) return line(1);
    final curve = switch (effect) {
      SloganEffect.bounce => Curves.elasticOut,
      SloganEffect.zoomIn => Curves.easeOutBack,
      SloganEffect.typewriter => Curves.linear,
      _ => Curves.easeOutCubic,
    };
    final a = CurvedAnimation(parent: _enter, curve: Interval(from, to, curve: curve));
    final fade = CurvedAnimation(parent: _enter, curve: Interval(from, math.min(1, to), curve: Curves.easeOut));
    return AnimatedBuilder(
      animation: _enter,
      builder: (context, _) {
        final t = a.value;
        return switch (effect) {
          SloganEffect.slideRight => FractionalTranslation(translation: Offset(1.1 * (1 - t), 0), child: line(1)),
          SloganEffect.slideLeft => FractionalTranslation(translation: Offset(-1.1 * (1 - t), 0), child: line(1)),
          SloganEffect.slideUp => Opacity(
              opacity: fade.value,
              child: FractionalTranslation(translation: Offset(0, 0.9 * (1 - t)), child: line(1)),
            ),
          SloganEffect.zoomIn => Opacity(
              opacity: fade.value,
              child: Transform.scale(scale: 0.25 + 0.75 * t, alignment: _origin, child: line(1)),
            ),
          SloganEffect.zoomOut => Opacity(
              opacity: fade.value,
              child: Transform.scale(scale: 1 + 1.4 * (1 - t), alignment: _origin, child: line(1)),
            ),
          SloganEffect.bounce => Opacity(
              opacity: fade.value,
              child: Transform.scale(scale: 0.3 + 0.7 * t, alignment: _origin, child: line(1)),
            ),
          SloganEffect.typewriter => Opacity(opacity: t > 0 ? 1 : 0, child: line(t)),
          _ => Opacity(opacity: fade.value, child: line(1)),
        };
      },
    );
  }
}

/// The second line in white on the slanted red band; the text inside stays upright.
class _Band extends StatelessWidget {
  final String text;
  final TextStyle style;
  final double size;

  /// One line that never wraps (the running text).
  final bool single;

  const _Band({required this.text, required this.style, required this.size, this.single = false});

  @override
  Widget build(BuildContext context) => Transform(
        transform: Matrix4.skewX(-0.2),
        alignment: Alignment.center,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: size * 0.3, vertical: size * 0.04),
          color: UIColor.homeRed,
          child: Transform(
            transform: Matrix4.skewX(0.2),
            alignment: Alignment.center,
            child: single
                ? Text(text, style: style.copyWith(shadows: const []), maxLines: 1, softWrap: false)
                : Text(text, style: style.copyWith(shadows: const []), textAlign: TextAlign.center),
          ),
        ),
      );
}

/// Runs [child] from the right edge to beyond the left one, again and again, at a steady speed.
class _Marquee extends StatefulWidget {
  final AnimationController controller;
  final double height;
  final Widget child;

  const _Marquee({required this.controller, required this.height, required this.child});

  @override
  State<_Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<_Marquee> {
  final _key = GlobalKey();
  double? _childWidth;
  double _viewport = 0;

  static const _speed = 90.0; // pixels per second

  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final box = _key.currentContext?.findRenderObject() as RenderBox?;
        if (!mounted || box == null || !box.hasSize) return;
        final w = box.size.width;
        if (w == _childWidth) return;
        setState(() => _childWidth = w);
        _start();
      });

  void _start() {
    final w = _childWidth;
    if (w == null || _viewport <= 0) return;
    final c = widget.controller;
    c.duration = Duration(milliseconds: ((w + _viewport) / _speed * 1000).round());
    c.repeat();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (box.maxWidth != _viewport) {
          _viewport = box.maxWidth;
          if (_childWidth != null) WidgetsBinding.instance.addPostFrameCallback((_) => _start());
        }
        _measure();
        return SizedBox(
          width: box.maxWidth,
          height: widget.height,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: widget.controller,
              builder: (context, child) {
                final w = _childWidth ?? 0;
                final x = _viewport - (_viewport + w) * widget.controller.value;
                return Stack(clipBehavior: Clip.hardEdge, children: [
                  Positioned(left: _childWidth == null ? _viewport : x, top: 0, bottom: 0, child: child!),
                ]);
              },
              child: Center(child: KeyedSubtree(key: _key, child: widget.child)),
            ),
          ),
        );
      });
}
