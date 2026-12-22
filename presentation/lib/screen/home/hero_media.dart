import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/web_frame.dart';
import 'package:ui_kit/ui_kit.dart';

/// Seconds between two home photos when they slide by themselves.
const Duration kHeroInterval = Duration(seconds: 5);

/// The home photos and, left of them, the masters' short portrait clip. The photo frame takes the
/// first photo's proportions (capped at [maxHeight]); every photo is shown whole inside it, never
/// cropped or covered. The clip is as tall as the frame, at 9:16. On narrow widths the clip goes
/// below the photos. With neither photos nor a clip it shows nothing: there is no built-in photo.
class HeroMedia extends StatefulWidget {
  final double maxHeight;

  const HeroMedia({super.key, required this.maxHeight});

  @override
  State<HeroMedia> createState() => _HeroMediaState();
}

class _HeroMediaState extends State<HeroMedia> {
  /// Width / height of the first photo, once known.
  double? _aspect;
  String? _measured;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  static const _defaultAspect = 1.6;
  static const _gap = 14.0;

  void _measure(ImageProvider image, String key) {
    if (_measured == key) return;
    _measured = key;
    _stopListening();
    final stream = image.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((info, _) {
      final a = info.image.width / info.image.height;
      if (mounted && a.isFinite && a > 0 && a != _aspect) setState(() => _aspect = a.clamp(0.6, 3.2));
    }, onError: (_, _) {});
    stream.addListener(listener);
    _stream = stream;
    _listener = listener;
  }

  void _stopListening() {
    final l = _listener;
    if (l != null) _stream?.removeListener(l);
    _stream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final f = state.federation;
    final photos = f.heroImages;
    final clip = state.homeClipUrl;
    if (photos.isEmpty && clip == null) return const SizedBox.shrink();
    if (photos.isNotEmpty) _measure(NetworkImage(state.publicImageUrl(photos.first)), photos.first);
    final phone = isPhone(context);
    final radius = BorderRadius.circular(phone ? 12 : 16);
    return LayoutBuilder(builder: (context, c) {
      final a = _aspect ?? _defaultAspect;
      final width = c.maxWidth;
      Widget carousel(double w, double h) => SizedBox(
            width: w,
            height: h,
            child: ClipRRect(
              borderRadius: radius,
              child: HeroCarousel(
                photos: [for (final p in photos) state.publicImageUrl(p)],
                autoplay: f.heroAutoplay,
              ),
            ),
          );
      Widget clipBox(double w, double h) => SizedBox(
            key: const ValueKey('home-clip'),
            width: w,
            height: h,
            child: ClipRRect(borderRadius: radius, child: ColoredBox(color: UIColor.boardBlack, child: webClip(clip!))),
          );
      if (photos.isEmpty) {
        // only the clip, as tall as the frame allows
        final h = math.min(widget.maxHeight, width * 16 / 9);
        return Center(child: clipBox(h * 9 / 16, h));
      }
      if (clip == null) {
        final h = (width / a).clamp(120.0, widget.maxHeight);
        return Align(alignment: Alignment.centerRight, child: carousel(width, h));
      }
      // side by side: clip (9:16) and photos share the height
      if (width >= 520) {
        var photoW = (width - _gap) / (1 + 9 / 16 / a);
        var h = photoW / a;
        if (h > widget.maxHeight) {
          h = widget.maxHeight;
          photoW = h * a;
        }
        return Align(
          alignment: Alignment.centerRight,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            clipBox(h * 9 / 16, h),
            const SizedBox(width: _gap),
            carousel(photoW, h),
          ]),
        );
      }
      final h = (width / a).clamp(120.0, widget.maxHeight);
      final clipW = (width * 0.62).clamp(150.0, 240.0);
      return Column(children: [
        carousel(width, h),
        const SizedBox(height: _gap),
        clipBox(clipW, clipW * 16 / 9),
      ]);
    });
  }
}

/// The home photos one at a time: swipe (or drag with the mouse) sideways, the arrows on wide
/// screens, or the dots; with [autoplay] the next one comes every [kHeroInterval], pausing while
/// the pointer is over the photos.
class HeroCarousel extends StatefulWidget {
  final List<String> photos;
  final bool autoplay;

  const HeroCarousel({super.key, required this.photos, required this.autoplay});

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> {
  final _pages = PageController();
  Timer? _timer;
  int _index = 0;
  bool _hover = false;

  int get _count => widget.photos.isEmpty ? 1 : widget.photos.length;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(HeroCarousel old) {
    super.didUpdateWidget(old);
    if (_index >= _count) _index = 0;
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = widget.autoplay && _count > 1 ? Timer.periodic(kHeroInterval, (_) => _next()) : null;
  }

  void _next() {
    if (_hover || !_pages.hasClients) return;
    _go((_index + 1) % _count);
  }

  void _go(int i) {
    if (!_pages.hasClients) return;
    // from the last photo the carousel jumps back to the first without running through the others
    if ((i - _index).abs() > 1) {
      _pages.jumpToPage(i);
    } else {
      _pages.animateToPage(i, duration: const Duration(milliseconds: 550), curve: Curves.easeInOutCubic);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  Widget _photo(int i) {
    Widget loading(BuildContext context, Widget child, int? frame, bool sync) =>
        sync || frame != null ? child : const ColoredBox(color: UIColor.homeBlackSoft, child: SizedBox.expand());
    // a photo that cannot load leaves the dark frame empty
    return ColoredBox(
      color: UIColor.homeBlackSoft,
      child: widget.photos.isEmpty
          ? const SizedBox.expand()
          : Image.network(widget.photos[i], fit: BoxFit.contain, frameBuilder: loading, errorBuilder: (_, _, _) => const SizedBox.expand()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final many = _count > 1;
    final wide = !isPhone(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Stack(fit: StackFit.expand, children: [
        ScrollConfiguration(
          // the mouse drags the photos too, like a finger on a phone
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus},
            scrollbars: false,
          ),
          child: PageView.builder(
            key: const ValueKey('home-photos'),
            controller: _pages,
            itemCount: _count,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => _photo(i),
          ),
        ),
        if (many && wide) ...[
          Positioned(left: 10, top: 0, bottom: 0, child: Center(child: _Arrow(left: true, visible: _hover, onTap: () => _go((_index - 1 + _count) % _count)))),
          Positioned(right: 10, top: 0, bottom: 0, child: Center(child: _Arrow(left: false, visible: _hover, onTap: () => _go((_index + 1) % _count)))),
        ],
        if (many)
          Positioned(
            left: 0,
            right: 0,
            bottom: 10,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < _count; i++)
                GestureDetector(
                  key: ValueKey('home-photo-dot:$i'),
                  onTap: () => _go(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 20 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _index ? UIColor.white : UIColor.onDarkMuted,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: const [BoxShadow(color: UIColor.homeShadeSoft, blurRadius: 4)],
                    ),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}

class _Arrow extends StatelessWidget {
  final bool left;
  final bool visible;
  final VoidCallback onTap;

  const _Arrow({required this.left, required this.visible, required this.onTap});

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: visible ? 1 : 0.55,
        duration: const Duration(milliseconds: 200),
        child: Material(
          color: UIColor.homeShadeSoft,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(left ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: UIColor.white, size: 26),
            ),
          ),
        ),
      );
}
