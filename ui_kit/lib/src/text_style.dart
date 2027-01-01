import 'package:flutter/material.dart';
import 'package:ui_kit/src/colors.dart';

/// Font family bundled in ui_kit (Be Vietnam Pro, good Vietnamese coverage).
const String kFontFamily = 'be_vietnam_pro';

/// Display face of the athlete / official cards (Paytone One, Vietnamese included).
const String kCardFontFamily = 'paytone_one';

/// Strong condensed display face of the home page (Anton, Vietnamese included).
const String kDisplayFontFamily = 'anton';

/// Path to use in `ThemeData(fontFamily: ...)`.
const String kThemeFontFamily = 'packages/ui_kit/$kFontFamily';

/// Type scale, modelled on the Canva design.
class AppTextStyle {
  static TextStyle _base(double size, FontWeight weight, Color color, {double? height, double? spacing}) => TextStyle(
        fontFamily: kFontFamily,
        package: 'ui_kit',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: spacing,
      );

  /// Big uppercase banner on the home page.
  static TextStyle get banner => _base(38, FontWeight.w800, UIColor.red, height: 1.2, spacing: 4);

  /// Page title (Tổng quan, Hồ sơ…).
  static TextStyle get h1 => _base(30, FontWeight.w800, UIColor.ink, height: 1.2, spacing: -1);

  /// Section title.
  static TextStyle get h2 => _base(18, FontWeight.w700, UIColor.ink, height: 1.3, spacing: -0.4);

  /// Home page display type (Anton, one weight): titles in the Karate style.
  static TextStyle display(double size, Color color, {double height = 1.2, double spacing = 0.8}) => TextStyle(
        fontFamily: kDisplayFontFamily,
        package: 'ui_kit',
        fontSize: size,
        fontWeight: FontWeight.w400,
        color: color,
        height: height,
        letterSpacing: spacing,
      );

  /// Section titles on the home page ("LỊCH SẮP TỚI", "DÀNH CHO HUẤN LUYỆN VIÊN").
  static TextStyle get homeSection => display(24, UIColor.boardBlack);

  /// "Tin tức" heading on the home page: [homeSection] 15% larger.
  static TextStyle get newsTitle => display(27.6, UIColor.boardBlack);

  /// Card / dialog title.
  static TextStyle get h3 => _base(15, FontWeight.w700, UIColor.ink, height: 1.35);

  /// Small red uppercase line above a page title.
  static TextStyle get eyebrow => _base(11, FontWeight.w800, UIColor.red, spacing: 1.3);

  static TextStyle get body => _base(13, FontWeight.w400, UIColor.textBody, height: 1.6);
  static TextStyle get bodyStrong => _base(13, FontWeight.w600, UIColor.ink, height: 1.5);
  static TextStyle get muted => _base(12, FontWeight.w400, UIColor.textMuted, height: 1.6);
  static TextStyle get small => _base(12, FontWeight.w400, UIColor.textMuted, height: 1.5);
  static TextStyle get label => _base(12, FontWeight.w700, UIColor.textLabel);
  static TextStyle get input => _base(13, FontWeight.w400, UIColor.ink);
  static TextStyle get hint => _base(13, FontWeight.w400, UIColor.textFaint);
  static TextStyle get meta => _base(11.5, FontWeight.w700, UIColor.red);

  /// Table header cell.
  static TextStyle get th => _base(11.5, FontWeight.w700, UIColor.textMuted, spacing: 0.8);
  static TextStyle get td => _base(12, FontWeight.w400, UIColor.textBody, height: 1.4);

  /// Number on a stat card.
  static TextStyle get statValue => _base(29, FontWeight.w800, UIColor.ink, height: 1.15, spacing: -1);
  static TextStyle get statText => _base(19, FontWeight.w800, UIColor.ink, height: 1.3, spacing: -0.4);
  static TextStyle get statLabel => _base(12, FontWeight.w600, UIColor.textMuted);

  static TextStyle get button => _base(13, FontWeight.w700, UIColor.white);
  static TextStyle get buttonOutline => _base(13, FontWeight.w700, UIColor.textBody);
  static TextStyle get pill => _base(11, FontWeight.w700, UIColor.pillText);

  // sidebar
  static TextStyle get brand => _base(13, FontWeight.w700, UIColor.white, height: 1.35, spacing: 0.3);
  static TextStyle get brandSub => _base(12, FontWeight.w400, UIColor.sidebarMuted, height: 1.3);
  static TextStyle get navLabel => _base(11, FontWeight.w700, UIColor.sidebarLabel, spacing: 1.3);
  static TextStyle get nav => _base(13, FontWeight.w600, UIColor.sidebarText);
  static TextStyle get sideFooter => _base(12, FontWeight.w400, UIColor.sidebarMuted, height: 1.8);

  // athlete card
  static TextStyle get card => _base(11.5, FontWeight.w400, UIColor.cardInk, height: 1.45);
  static TextStyle get cardStrong => _base(11.5, FontWeight.w700, UIColor.cardInk, height: 1.45);

  /// Printed card text (Paytone One); sizes are set by the card painter.
  static TextStyle cardDisplay(Color color, {double size = 12, double height = 1.1}) => TextStyle(
        fontFamily: kCardFontFamily,
        package: 'ui_kit',
        fontSize: size,
        color: color,
        height: height,
      );

  /// Outline drawn under [cardDisplay] text (white stroke on the printed cards).
  static TextStyle cardStroke(Color color, double width, {double size = 12, double height = 1.1}) => TextStyle(
        fontFamily: kCardFontFamily,
        package: 'ui_kit',
        fontSize: size,
        height: height,
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      );

  /// Big slogan over the home page photo.
  static TextStyle get heroSlogan => display(56, UIColor.white, height: 1.25, spacing: 1.5).copyWith(
        shadows: const [Shadow(color: UIColor.homeShade, blurRadius: 18, offset: Offset(0, 3))],
      );

  /// Group buttons of the executive board ("CHỦ TỊCH LIÊN ĐOÀN" …).
  static TextStyle get boardButton => _base(14, FontWeight.w800, UIColor.white, height: 1.25, spacing: 1.1);

  /// Club name and account line of the club bar, 25% larger than body text.
  static TextStyle get clubBarName => _base(16.25, FontWeight.w700, UIColor.ink, height: 1.35);
  static TextStyle get clubBarSub => _base(13.75, FontWeight.w400, UIColor.textMuted, height: 1.45);

  /// The home slogan in Be Vietnam Pro (one of the faces masters pick).
  static TextStyle sloganText(double size, Color color, {double height = 1.2}) =>
      _base(size, FontWeight.w800, color, height: height, spacing: size * 0.01);

  /// Scoreboard figures (scores, the clock): heavy, with digits of equal width so the clock does not jump.
  static TextStyle scoreDigits(double size, Color color) =>
      _base(size, FontWeight.w800, color, height: 1.0, spacing: 0).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// Federation name centred at the top of the home page.
  static TextStyle get heroTitle => display(40, UIColor.white, height: 1.25, spacing: 2.4).copyWith(
        shadows: const [Shadow(color: UIColor.homeShade, blurRadius: 14, offset: Offset(0, 2))],
      );
}
