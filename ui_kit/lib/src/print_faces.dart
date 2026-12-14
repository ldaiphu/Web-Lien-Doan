import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ui_kit/src/text_style.dart';

/// The text the site prints onto certificate forms, as it looks on screen: Be Vietnam Pro bold
/// (bundled) or Tinos bold, a Times New Roman lookalike loaded the first time it is shown. The PDF
/// uses the same two font files.
class PrintFaces {
  static const _serifFamily = 'print_serif';
  static Future<void>? _serif;
  static bool _serifReady = false;

  /// Whether the serif face can be drawn now.
  static bool get serifReady => _serifReady;

  /// Loads the serif face once; a failed load leaves the default font in its place.
  static Future<void> loadSerif() => _serif ??= () async {
        try {
          final loader = FontLoader(_serifFamily)
            ..addFont(rootBundle.load('packages/ui_kit/assets/fonts/decision/tinos_bold.ttf'));
          await loader.load();
          _serifReady = true;
        } catch (_) {
          _serif = null;
        }
      }();

  /// Bold print type of [size] logical pixels.
  static TextStyle style({required bool serif, required double size, required Color color}) => serif
      ? TextStyle(fontFamily: _serifFamily, fontSize: size, fontWeight: FontWeight.w700, color: color, height: 1)
      : TextStyle(fontFamily: kFontFamily, package: 'ui_kit', fontSize: size, fontWeight: FontWeight.w700, color: color, height: 1);
}
