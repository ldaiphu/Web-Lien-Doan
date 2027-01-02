/// Printed draw sheets ("In sơ đồ"), laid out like the draws SET prints: A4 landscape, a grey
/// header with the category and the event, AKA (red) above AO (blue) on every pair, an entrant
/// with a bye moved straight into the second round, the final, the medal box and the referees.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'bracket.dart';
import 'export_pdf.dart';
import 'vi_text.dart';

const _red = PdfColor.fromInt(0xFFD7262F);
const _redFill = PdfColor.fromInt(0xFFF8C4C7);
const _blue = PdfColor.fromInt(0xFF2F57C8);
const _blueFill = PdfColor.fromInt(0xFFC9D4F6);
const _ink = PdfColor.fromInt(0xFF1D2B33);
const _grey = PdfColor.fromInt(0xFFC4C4C4);
const _faint = PdfColor.fromInt(0xFF6E7B83);

/// How an entrant reads on a sheet: "Name (Unit)", or the team's name.
String bracketLabel(BracketEntrant e) {
  // a seed prints as SET prints it: "(*1) Name (Unit)"
  final seed = e.seed == null ? '' : '(*${e.seed}) ';
  final unit = e.unit?.trim();
  if (e.isTeam || unit == null || unit.isEmpty || e.name.contains(unit)) return '$seed${e.name}';
  return '$seed${e.name} (${shortUnitName(unit)})';
}

/// A unit's name without the words every unit has ("Câu lạc bộ", "CLB", "Karate", "Võ đường"), as
/// SET prints the short name: "CLB Karate Đà Lạt" -> "Đà Lạt". A name that would be left empty stays.
String shortUnitName(String unit) {
  final words = composeVi(unit).trim().split(RegExp(r'\s+'));
  const drop = {'clb', 'karate', 'karatedo', 'karate-do'};
  var i = 0;
  while (i < words.length) {
    final w = words[i].toLowerCase();
    if (drop.contains(w)) {
      i++;
    } else if (i + 2 < words.length && w == 'câu' && words[i + 1].toLowerCase() == 'lạc' && words[i + 2].toLowerCase() == 'bộ') {
      i += 3;
    } else if (i + 1 < words.length && w == 'võ' && words[i + 1].toLowerCase() == 'đường') {
      i += 2;
    } else {
      break;
    }
  }
  final rest = words.sublist(i).join(' ');
  return rest.isEmpty ? unit.trim() : rest;
}

/// One page per bracket, in the order given. [matOf] gives the mat ("Thảm") of a category when the
/// schedule has one; [printedAt] goes into the footer. [qrLink] adds one first page with a QR code
/// to all the brackets on the site; [forUnit] names the unit a copy is printed for.
Future<Uint8List> bracketsPdf(
  List<TournamentBracket> brackets, {
  required String eventTitle,
  required ExportFonts fonts,
  required DateTime printedAt,
  int? Function(String category)? matOf,
  String? qrLink,
  String? forUnit,
}) async {
  final base = pw.Font.ttf(fonts.regular);
  final bold = pw.Font.ttf(fonts.bold);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: base, bold: bold));
  if (qrLink != null) {
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(20),
      build: (ctx) => pw.Center(
        child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
          pw.Text(composeVi('SƠ ĐỒ THI ĐẤU'), style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: _ink)),
          pw.SizedBox(height: 6),
          pw.Text(composeVi(eventTitle), style: const pw.TextStyle(fontSize: 13, color: _ink), textAlign: pw.TextAlign.center),
          if (forUnit != null) pw.Text(composeVi('Bản in cho đơn vị: $forUnit'), style: const pw.TextStyle(fontSize: 11, color: _ink)),
          pw.SizedBox(height: 18),
          pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qrLink, width: 240, height: 240, drawText: false),
          pw.SizedBox(height: 14),
          pw.Text(composeVi('Quét mã để xem toàn bộ sơ đồ trên web (đăng nhập tài khoản CLB).'),
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _ink)),
          pw.SizedBox(height: 4),
          pw.Text(qrLink, style: const pw.TextStyle(fontSize: 9, color: _faint)),
          pw.SizedBox(height: 4),
          pw.Text(composeVi('${brackets.length} sơ đồ'), style: const pw.TextStyle(fontSize: 10, color: _ink)),
        ]),
      ),
    ));
  }
  for (final b in brackets) {
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(20),
      build: (ctx) => _sheet(b, eventTitle, matOf?.call(b.category), printedAt, forUnit: forUnit),
    ));
  }
  return doc.save();
}

pw.Widget _sheet(TournamentBracket t, String eventTitle, int? mat, DateTime printedAt, {String? forUnit}) {
  const w = 802.0, h = 555.0;
  final play = t.play;
  final size = math.max(2, t.size);
  final rounds = play.rounds.length;
  final kids = <pw.Widget>[];

  void at(double x, double y, pw.Widget child, {double? width, double? height}) =>
      kids.add(pw.Positioned(left: x, top: y, child: width == null && height == null ? child : pw.SizedBox(width: width, height: height, child: child)));
  void hLine(double x, double y, double len, PdfColor c, [double th = 0.8]) => at(x, y, pw.Container(color: c), width: len, height: th);
  void vLine(double x, double y, double len, [PdfColor c = _ink]) => at(x, y, pw.Container(color: c), width: 0.6, height: len);

  // header
  at(0, 0, pw.Container(color: _grey), width: w, height: 30);
  at(6, 2, pw.Text(composeVi(t.category), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _ink)), width: 640);
  at(6, 18, pw.Text(composeVi(forUnit == null ? eventTitle : "$eventTitle · Bản in cho đơn vị: $forUnit"), style: const pw.TextStyle(fontSize: 7.5, color: _ink)), width: 640);
  for (final (i, label, value) in [(0, 'Thảm', mat == null ? '' : '$mat'), (1, 'Bảng', '1/1')]) {
    final x = w - 120 + i * 60.0;
    vLine(x, 0, 30, PdfColors.white);
    at(x + 4, 2, pw.Text(composeVi(label), style: const pw.TextStyle(fontSize: 7, color: _ink)));
    at(x + 4, 14, pw.Text(value, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _ink)));
  }

  // bracket
  const top = 42.0, left = 0.0;
  final bottom = h - 46;
  final pitch = (bottom - top) / size;
  final fs = math.min(8.5, math.max(4.6, pitch * 0.42));
  final boxH = math.min(14.0, pitch * 0.62);
  final cols = rounds + 1;
  // the first round holds the most names, the champion's box the fewest
  final weights = [for (var c = 0; c < cols; c++) c == 0 ? 1.35 : (c == cols - 1 ? 0.8 : 1.0)];
  final unit = math.min(150.0, (w - 196) / weights.fold(0.0, (a, b) => a + b));
  final colX = <double>[left];
  for (final wt in weights) {
    colX.add(colX.last + wt * unit);
  }
  double boxW(int col) => colX[col + 1] - colX[col] - 14;

  String nameOf(int side) => side >= 0 && side < t.entrants.length ? bracketLabel(t.entrants[side]) : '';
  // long names get smaller instead of being cut (bold Be Vietnam Pro is about 0.56 em a letter)
  double fit(String text, int col) => text.isEmpty ? fs : math.max(5.0, math.min(fs, (boxW(col) - 4) / (0.6 * text.length)));

  void slot(int col, double yc, int side, bool red) {
    final x = colX[col];
    final y = yc - boxH / 2;
    at(x, y, pw.Container(
      decoration: pw.BoxDecoration(gradient: pw.LinearGradient(colors: [red ? _redFill : _blueFill, PdfColors.white])),
      padding: const pw.EdgeInsets.only(left: 2),
      alignment: pw.Alignment.centerLeft,
      child: pw.Text(composeVi(nameOf(side)), maxLines: 1, overflow: pw.TextOverflow.clip, style: pw.TextStyle(fontSize: fit(nameOf(side), col), fontWeight: pw.FontWeight.bold, color: _ink)),
    ), width: boxW(col), height: boxH);
    hLine(x, yc + boxH / 2, boxW(col), red ? _red : _blue);
  }

  // column 0: the first round (a pair with a bye stays empty, its entrant goes on in column 1)
  final ys = <double>[for (var i = 0; i < size; i++) top + (i + 0.5) * pitch];
  final first = rounds == 0 ? const <BracketBout>[] : play.rounds.first;
  for (var j = 0; j < size ~/ 2; j++) {
    final bout = j < first.length ? first[j] : null;
    final bye = bout == null || bout.isBye;
    slot(0, ys[2 * j], bye ? kBracketBye : bout.a, true);
    slot(0, ys[2 * j + 1], bye ? kBracketBye : bout.b, false);
  }
  var level = ys;
  for (var k = 1; k <= rounds; k++) {
    final bouts = play.rounds[k - 1];
    final next = <double>[];
    for (var j = 0; j < level.length ~/ 2; j++) {
      final a = level[2 * j] + boxH / 2, b = level[2 * j + 1] + boxH / 2;
      final xr = colX[k - 1] + boxW(k - 1);
      hLine(xr, a, 4, _ink, 0.6);
      hLine(xr, b, 4, _ink, 0.6);
      vLine(xr + 4, a, b - a);
      final m = (level[2 * j] + level[2 * j + 1]) / 2;
      hLine(xr + 4, m, colX[k] - xr - 4, _ink, 0.6);
      final bout = j < bouts.length ? bouts[j] : null;
      final winner = bout == null ? kBracketPending : bout.winner;
      slot(k, m, winner, j.isEven);
      next.add(m);
    }
    if (k == rounds && next.length == 1) {
      // above the final's box, where the two finalists meet
      at(colX[k], next[0] - boxH / 2 - 13, pw.Text(composeVi('Chung kết'), style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _ink)));
    }
    level = next;
  }

  // medals
  final mx = w - 182;
  final my = top + 150;
  at(mx, my - 14, pw.Text(composeVi('Huy chương'), style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _ink)));
  final places = [1, 2, 3, 4];
  for (var i = 0; i < places.length; i++) {
    final who = play.podium[places[i]];
    at(mx, my + i * 18, pw.Container(
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _ink, width: 0.6)),
      padding: const pw.EdgeInsets.symmetric(horizontal: 4),
      alignment: pw.Alignment.centerLeft,
      child: pw.Row(children: [
        pw.SizedBox(width: 14, child: pw.Text(i < 3 ? '${places[i]}' : '3', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold))),
        pw.Expanded(child: pw.Text(composeVi(who == null ? '' : bracketLabel(t.entrants[who])), maxLines: 1, style: const pw.TextStyle(fontSize: 8))),
      ]),
    ), width: 182, height: 18);
  }
  if (t.entrants.any((e) => e.seed != null)) {
    at(mx, my + 4 * 18 + 12, pw.Text('*Seeded', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: _ink)), width: 182);
  }
  if (t.mode == BracketMode.bronzePair) {
    at(mx, my + 4 * 18 + 3, pw.Text(composeVi('Hai VĐV thua bán kết cùng hạng ba.'), style: const pw.TextStyle(fontSize: 6.5, color: _faint)), width: 182);
  }

  // referees
  final ry = h - 36;
  at(w - 372, ry, pw.Container(decoration: pw.BoxDecoration(border: pw.Border.all(color: _ink, width: 0.6))), width: 372, height: 32);
  at(w - 372, ry, pw.Container(color: _grey, padding: const pw.EdgeInsets.all(3), child: pw.Text(composeVi('Trọng tài:'), style: const pw.TextStyle(fontSize: 7.5))), width: 90, height: 16);
  for (var i = 1; i < 4; i++) {
    vLine(w - 372 + 90.0 * i + (i > 1 ? (i - 1) * 4 : 0), ry, 32);
  }
  hLine(w - 372, ry + 16, 372, _ink, 0.6);

  // footer
  String two(int v) => v.toString().padLeft(2, '0');
  final when = '${two(printedAt.day)}/${two(printedAt.month)}/${printedAt.year} ${two(printedAt.hour)}:${two(printedAt.minute)}';
  at(0, h - 10, pw.Text(composeVi('sovoduong.pages.dev · in lúc $when · ${t.entrants.length} VĐV · bốc thăm lần ${t.drawNo}'),
      style: const pw.TextStyle(fontSize: 6.5, color: _faint)), width: 420);

  return pw.SizedBox(width: w, height: h, child: pw.Stack(children: kids));
}
