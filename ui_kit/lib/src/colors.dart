import 'package:flutter/material.dart';

/// Shared color palette, taken from the federation's Canva design.
class UIColor {
  // brand
  static const ink = Color(0xFF183039);
  static const red = Color(0xFFC8463D);
  static const redDark = Color(0xFFAD382F);
  static const redSoft = Color(0xFFFFF0ED);
  static const redText = Color(0xFFA6372E);
  static const redLine = Color(0xFFE4D2CF);
  static const focus = Color(0xFFE88C76);

  // sidebar
  static const sidebar = Color(0xFF18323A);
  static const sidebarActive = Color(0xFF29464D);
  static const sidebarText = Color(0xFFB5C6C8);
  static const sidebarMuted = Color(0xFF9EB3B5);
  static const sidebarLabel = Color(0xFF839DA1);
  static const sidebarLine = Color(0x33FFFFFF);
  static const brandRing = Color(0xFFE8B7A7);

  // background & surfaces
  static const page = Color(0xFFF7F8F6);
  static const white = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFFBFCFB);
  static const iconBg = Color(0xFFF1F5F3);
  static const iconFg = Color(0xFF4B7572);
  static const overlay = Color(0xB810252A);
  static const shadow = Color(0x0D1C3435);
  static const gateTint = Color(0xCCE8EEEB);
  static const transparent = Color(0x00000000);

  // text
  static const text = Color(0xFF183039);
  static const textBody = Color(0xFF56676D);
  static const textLabel = Color(0xFF42575C);
  static const textMuted = Color(0xFF5E6D75); // at least 4.5:1 on white, the page and iconBg (WCAG AA)
  static const textFaint = Color(0xFF89969B);
  static const iconMuted = Color(0xFF8B999B);

  // borders
  static const line = Color(0xFFE7E9E7);
  static const lineSoft = Color(0xFFEDF0EE);
  static const inputLine = Color(0xFFDFE4E3);

  /// Thin but clearly visible frame of every form field (federation brief, round 3).
  static const fieldLine = Color(0xFFAEBAB8);
  static const fieldLineDisabled = Color(0xFFD3DAD8);
  static const dashed = Color(0xFFCBD5D1);

  // status
  static const success = Color(0xFF286E4A);
  static const successSoft = Color(0xFFEAF5EE);
  static const pillText = Color(0xFF39845C);
  static const warning = Color(0xFFA86B32);

  // Attendance sheet: strong fills that differ clearly from each other, with white letters.
  static const attendPresent = Color(0xFF2E9E57);
  static const attendExcused = Color(0xFF2F69B0);
  static const attendAbsent = Color(0xFFD52B1E);
  static const attendOff = Color(0xFFC5CDD0);

  // athlete card
  static const cardInk = Color(0xFF153744);
  static const cardBg = Color(0xFFEAF6FB);
  static const cardInfoBg = Color(0xEBFFFFFF);

  // printed A6 cards (VĐV / cán bộ đơn vị), as in the federation's samples
  static const cardNavy = Color(0xFF0E3A78);
  static const cardRed = Color(0xFFE3221B);
  static const cardOutline = Color(0xFFFFFFFF);
  static const cardSkyTop = Color(0xFFCFE6F7);
  static const cardSkyBottom = Color(0xFFF4FAFE);
  static const cardBlue = Color(0xFF0B5CB8);
  static const cardBlueDeep = Color(0xFF08407F);
  static const cardGreen = Color(0xFF2F9E4F);
  static const cardGreenDeep = Color(0xFF1E7A3B);
  static const cardQr = Color(0xFF000000);
  static const cardPanel = Color(0xB3FFFFFF);
  static const cardPanelLine = Color(0xFF6C7F95);

  // electronic copies of the federation's papers, drawn over the picture of the blank form: the QR
  // code and its caption as the PDF prints them, and the mark of a revoked or not yet valid one
  static const certNote = Color(0xFF424242);
  static const certQr = Color(0xFF000000);
  static const certQrBg = Color(0xFFFFFFFF);
  static const certStamp = Color(0xFFC8102E);
  static const certStampBg = Color(0xD9FFFFFF);
  static const certWatermark = Color(0x40C8102E); // "BẢN XEM" across the clubs' view copies

  // photo overlays (home hero, tournament covers)
  static const heroShade = Color(0xD90B1622);
  static const heroShadeSoft = Color(0x590B1622);
  static const heroShadeClear = Color(0x000B1622);
  static const heroShadeTop = Color(0xA60B1622);
  static const boardShade = Color(0x8C0B1622);
  static const coverShade = Color(0xE60B1622);
  static const coverShadeTop = Color(0x330B1622);
  static const deadlineBg = Color(0xFFFFF3E6);
  static const deadlineLine = Color(0xFFF0C9A0);
  static const deadlineText = Color(0xFFB24A12);

  // executive board on "Tổng quan": black belt, red and a gold trim
  static const boardBlack = Color(0xFF15181A);
  static const boardRed = Color(0xFFB0241C);
  static const boardRedDeep = Color(0xFF7E1912);
  static const boardGold = Color(0xFFD9A93A);
  static const boardGoldSoft = Color(0xFFFFF6E0);

  // Karate style: black-belt shades (over club card photos), red and gold
  static const homeShade = Color(0xE615181A);
  static const homeShadeSoft = Color(0x7315181A);
  static const homeRed = Color(0xFFD52B1E);
  static const homeBlackSoft = Color(0xFF23282B);
  static const homeLine = Color(0x33FFFFFF);

  // mat scoreboards: AKA (red) and AO (blue) corners on a black screen
  static const scoreBg = Color(0xFF0A0D0F);
  static const scoreBar = Color(0xFF181D20);
  static const scoreAka = Color(0xFFD7261E);
  static const scoreAkaDeep = Color(0xFF7A110C);
  static const scoreAo = Color(0xFF1D5FD0);
  static const scoreAoDeep = Color(0xFF0C2D6B);
  static const scoreAkaLight = Color(0xFFFF7A70); // AKA text on the black screen
  static const scoreAoLight = Color(0xFF7DB2FF); // AO text on the black screen
  static const scoreDim = Color(0x99FFFFFF);
  static const scoreOff = Color(0x33FFFFFF);
  static const scoreWarn = Color(0xFFFFC53D);
  static const scoreAlarm = Color(0xFFFF5A4E);

  // karate belts (kyu / dan)
  static const beltWhite = Color(0xFFF3F1EA);
  static const beltYellow = Color(0xFFE9C243);
  static const beltOrange = Color(0xFFE2843A);
  static const beltRed = Color(0xFFC8463D);
  static const beltGreen = Color(0xFF3E8C58);
  static const beltBlue = Color(0xFF2F69B0);
  // the red (AKA) and blue (AO) sides of a bout
  static const akaSoft = Color(0xFFFBE1E3);
  static const aoSoft = Color(0xFFE1E8FA);
  static const beltPurple = Color(0xFF7550A0);
  static const beltBrown = Color(0xFF7A4A2B);
  static const beltBlack = Color(0xFF1D2224);
  static const beltNone = Color(0xFFD5DCDA);

  // medals
  static const medalGold = Color(0xFFD4A017);
  static const medalSilver = Color(0xFF9AA5AD);
  static const medalBronze = Color(0xFFB46A3C);
  static const medalMerit = Color(0xFF4B7572);

  // camera capture
  static const cameraStage = Color(0xFF0F1D22);
  static const cameraDim = Color(0x8C0F1D22);
  static const cameraGuide = Color(0xE6FFFFFF);
  static const cameraGuideSoft = Color(0x59FFFFFF);

  // certificate verification page (opened from a QR code)
  static const verifyNavy = Color(0xFF14284B);
  static const verifyGreen = Color(0xFF2E9E57);
  static const verifyGreenSoft = Color(0xFFE6F6E9);
  static const verifySlateSoft = Color(0xFFE9EDF6);
  static const verifyCheck = Color(0x4D2E9E57);

  // background presets a master picks from for the "Liên hệ" page and the home page
  // (any #RRGGBB can be typed too)
  static const backgroundPresets = <Color>[
    page,
    Color(0xFFFBF3E4), // rice paper
    Color(0xFFFCE9E6), // red tint
    Color(0xFFF6EED6), // gold tint
    Color(0xFFE7F1EE), // green tint
    Color(0xFFE9EDF3), // slate tint
    Color(0xFF1D3A40), // sidebar teal
    Color(0xFF15181A), // black belt
    Color(0xFF7A1712), // dark red
    Color(0xFF14284B), // navy
  ];

  // text and lines on a dark page background
  static const onDark = Color(0xFFFFFFFF);
  static const onDarkMuted = Color(0xCCFFFFFF);
  static const onDarkLine = Color(0x33FFFFFF);

  /// `#RRGGBB` (as stored by the app) to an opaque colour; null for anything else.
  static Color? fromHex(String? hex) {
    final m = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(hex?.trim() ?? '');
    return m == null ? null : Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
  }

  /// `#RRGGBB` of [c] (alpha dropped).
  static String toHex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  /// Whether text on [c] should be light.
  static bool isDark(Color c) => c.computeLuminance() < 0.3;
}
