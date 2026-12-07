import 'package:flutter/painting.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

/// Belt color from the rank, e.g. "Đai nâu cấp 1" → brown, "Huyền đai Nhị đẳng" → black
/// (older free text like "Đai cam 7 Kyu" works too). Returns [UIColor.beltNone] when unknown.
Color beltColor(String? rank) {
  final s = foldVietnamese(rank ?? '');
  bool has(String pattern) => RegExp('(^|[^a-z])$pattern([^a-z]|\$)').hasMatch(s);
  if (has('den') || has('huyen') || has('dan') || has('dang')) return UIColor.beltBlack;
  if (has('nau')) return UIColor.beltBrown;
  if (has('tim')) return UIColor.beltPurple;
  if (has('xanh (duong|lam|bien|da troi|nuoc bien)')) return UIColor.beltBlue;
  if (has('xanh (la|luc|la cay)')) return UIColor.beltGreen;
  if (has('xanh')) return UIColor.beltBlue;
  if (has('cam')) return UIColor.beltOrange;
  if (has('vang')) return UIColor.beltYellow;
  if (has('do')) return UIColor.beltRed;
  if (has('trang')) return UIColor.beltWhite;
  return UIColor.beltNone;
}

/// Age in the current year (Vietnamese "tuổi" by birth year).
int ageFromBirthYear(int birthYear, [DateTime? now]) => (now ?? DateTime.now()).year - birthYear;
