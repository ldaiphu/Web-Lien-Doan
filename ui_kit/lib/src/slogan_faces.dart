import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ui_kit/src/text_style.dart';

/// Display faces masters pick for the home slogan. Anton, Be Vietnam Pro and Paytone One are
/// bundled fonts; the others (SIL Open Font License, Vietnamese included) are plain assets loaded the
/// first time they are shown, so visitors only download the one in use.
enum SloganFace {
  anton('anton'),
  beVietnam('be_vietnam'),
  paytone('paytone'),
  oswald('oswald', variable: true, weight: 700),
  bungee('bungee'),
  playfair('playfair', variable: true, weight: 800),
  dancing('dancing', variable: true, weight: 700),
  pacifico('pacifico');

  /// Same value as the data package's `SloganFont`.
  final String value;

  /// Variable font: [weight] is set on its weight axis.
  final bool variable;
  final int weight;

  const SloganFace(this.value, {this.variable = false, this.weight = 400});

  static SloganFace parse(String? v) => values.firstWhere((f) => f.value == v, orElse: () => anton);

  bool get bundled => this == anton || this == beVietnam || this == paytone;

  /// Family name registered by [loadSloganFace] for the extra faces.
  String get _family => 'slogan_$value';

  static final _loading = <SloganFace, Future<void>>{};

  /// Whether the face can be drawn now (bundled, or already loaded).
  bool get ready => bundled || _done.contains(this);
  static final _done = <SloganFace>{};

  /// Loads an extra face once; bundled faces are ready at once. A failed load leaves the face
  /// falling back to the default font.
  Future<void> load() {
    if (bundled) return Future.value();
    return _loading[this] ??= () async {
      try {
        final loader = FontLoader(_family)..addFont(rootBundle.load('packages/ui_kit/assets/fonts/slogan/$value.ttf'));
        await loader.load();
        _done.add(this);
      } catch (_) {
        _loading.remove(this);
      }
    }();
  }

  /// Slogan type in this face.
  TextStyle style(double size, Color color, {double height = 1.2}) => switch (this) {
        anton => AppTextStyle.display(size, color, height: height, spacing: size * 0.027),
        beVietnam => AppTextStyle.sloganText(size, color, height: height),
        paytone => AppTextStyle.cardDisplay(color, size: size, height: height),
        _ => TextStyle(
            fontFamily: _family,
            fontSize: size,
            color: color,
            height: height,
            fontWeight: variable ? FontWeight.values[(weight ~/ 100) - 1] : FontWeight.w400,
            fontVariations: variable ? [FontVariation('wght', weight.toDouble())] : null,
            letterSpacing: this == bungee ? 0.5 : 0.2,
          ),
      };
}
