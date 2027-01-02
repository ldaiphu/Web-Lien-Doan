/// SET's draw sheets (sơ đồ) arranged for the mats (2026-12-25): the user lets SET make the draws and
/// prints them as one PDF ("All draws as PDF", one page per category and pool, the category's name at
/// the top, an empty "Tatami" box). The web reads the name on each page, finds the category in the
/// schedule and gives one PDF per mat, in the schedule's order. Nothing about the athletes is read.
library;

import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'category_order.dart';
import 'models.dart';
import 'schedule.dart';
import 'set_export.dart';

/// A text run of a PDF page: x and y from the bottom left in points, its height in points.
typedef DrawTextItem = ({String text, double x, double y, double size});

/// The text of one page of SET's draws PDF.
class DrawPageText {
  final double width;
  final double height;
  final List<DrawTextItem> items;

  const DrawPageText({required this.width, required this.height, required this.items});
}

/// The category's name printed at the top of a SET draw sheet: the largest text in the top fifth of
/// the page, its runs on one baseline joined left to right. Null on a page without one.
String? drawPageTitle(DrawPageText page) {
  final top = [for (final i in page.items) if (i.y >= page.height * 0.8 && i.text.trim().isNotEmpty) i];
  if (top.isEmpty) return null;
  final size = top.map((i) => i.size).reduce((a, b) => a > b ? a : b);
  final big = [for (final i in top) if (i.size >= size - 0.5) i];
  final y = big.map((i) => i.y).reduce((a, b) => a > b ? a : b);
  final line = [for (final i in big) if ((i.y - y).abs() < size / 2) i]..sort((a, b) => a.x.compareTo(b.x));
  final text = line.map((i) => i.text).join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return text.isEmpty ? null : text;
}

String _key(String s) => categoryWords(s).join(' ');

/// The tournament's category a SET sheet titled [title] is for: the same words as the category, or as
/// the name the SET files gave it (age spaces, characters SET refuses), whatever the case and accents;
/// else the one category sharing nearly all its words. Null when none or several fit.
String? matchDrawTitle(Tournament t, String title) {
  final key = _key(title);
  if (key.isEmpty) return null;
  for (final c in t.categories) {
    if (_key(c) == key || _key(SetEntryExport.categoryName(c)) == key) return c;
  }
  final words = key.split(' ').toSet();
  String? best;
  var score = 0.0;
  var tie = false;
  for (final c in t.categories) {
    final other = _key(c).split(' ').toSet();
    final s = words.intersection(other).length / words.union(other).length;
    if (s > score) {
      score = s;
      best = c;
      tie = false;
    } else if (s == score) {
      tie = true;
    }
  }
  return score >= 0.8 && !tie ? best : null;
}

/// One page of the mat's PDF: the page of SET's PDF (0 first), the category, its place on the mat
/// (1 first) and its expected start.
typedef DrawSheetPage = ({int page, String category, int order, int start});

/// The pages of SET's PDF for each mat (index 0 is mat 1), in the schedule's order; a category's
/// pages (pools) stay in SET's order. [categoryOf] gives each page's category (null: not on the web).
/// Pages of a category no mat holds are left out ([unplacedDrawPages] lists them).
List<List<DrawSheetPage>> drawSheets(List<List<ScheduledCategory>> timeline, List<String?> categoryOf) {
  return [
    for (final mat in timeline)
      [
        for (final (n, c) in mat.indexed)
          for (final (page, cat) in categoryOf.indexed)
            if (cat == c.category) (page: page, category: c.category, order: n + 1, start: c.start),
      ],
  ];
}

/// Pages whose category is unknown or on no mat.
List<int> unplacedDrawPages(List<List<ScheduledCategory>> timeline, List<String?> categoryOf) {
  final placed = {for (final mat in timeline) for (final c in mat) c.category};
  return [for (final (page, cat) in categoryOf.indexed) if (cat == null || !placed.contains(cat)) page];
}

/// A ZIP of [files] (name → bytes), for downloading every mat's sheets at once.
Uint8List zipFiles(Map<String, Uint8List> files) {
  final archive = Archive();
  for (final MapEntry(key: name, value: bytes) in files.entries) {
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
