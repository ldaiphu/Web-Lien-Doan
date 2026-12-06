import 'package:flutter/painting.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

/// Belt color guessed from the free-text rank, e.g. "Đai nâu 1 Kyu" → brown,
/// "Huyền đai 2 Đẳng" → black. Returns [UIColor.beltNone] when unknown.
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

/// Common Karate ranks (kyu → dan), offered as suggestions in forms.
const List<String> kBeltRanks = [
  'Đai trắng',
  'Đai vàng 8 Kyu',
  'Đai cam 7 Kyu',
  'Đai xanh lá 6 Kyu',
  'Đai xanh dương 5 Kyu',
  'Đai tím 4 Kyu',
  'Đai nâu 3 Kyu',
  'Đai nâu 2 Kyu',
  'Đai nâu 1 Kyu',
  'Huyền đai 1 Đẳng',
  'Huyền đai 2 Đẳng',
  'Huyền đai 3 Đẳng',
  'Huyền đai 4 Đẳng',
  'Huyền đai 5 Đẳng',
];

/// The rank after [current] in [kBeltRanks] (exact match after folding), or null.
String? nextBeltRank(String? current) {
  final c = foldVietnamese(current?.trim() ?? '');
  if (c.isEmpty) return kBeltRanks.first;
  for (var i = 0; i < kBeltRanks.length - 1; i++) {
    if (foldVietnamese(kBeltRanks[i]) == c) return kBeltRanks[i + 1];
  }
  return null;
}
