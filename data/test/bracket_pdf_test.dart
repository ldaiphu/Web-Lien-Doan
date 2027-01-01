import 'dart:io';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

ByteData _font(String f) => ByteData.sublistView(File('../ui_kit/assets/fonts/$f').readAsBytesSync());

void main() {
  test('unit names print short, as SET prints them', () {
    expect(shortUnitName('CLB Karate Đà Lạt'), 'Đà Lạt');
    expect(shortUnitName('Câu lạc bộ Karate-do Bảo Lộc'), 'Bảo Lộc');
    expect(shortUnitName('Võ đường Karate Mẫu Bốn'), 'Mẫu Bốn');
    expect(shortUnitName('CLB Karate'), 'CLB Karate');
    expect(bracketLabel(const BracketEntrant(name: 'Nguyễn Văn Mẫu', unit: 'CLB Karate Mẫu Một')), 'Nguyễn Văn Mẫu (Mẫu Một)');
    expect(bracketLabel(const BracketEntrant(name: 'Mẫu Một - Đội 1', unit: 'CLB Karate Mẫu Một', teamNo: 1)), 'Mẫu Một - Đội 1');
  });

  test('one A4 landscape page per bracket, any size', () async {
    TournamentBracket b(int n) => TournamentBracket(
          id: 'b$n',
          tournamentId: 't',
          category: 'Kumite cá nhân nam $n',
          seed: 1000 + n,
          entrants: [for (var i = 0; i < n; i++) BracketEntrant(clubId: 'c${i % 3}', name: 'VĐV mẫu $i', unit: 'CLB Mẫu ${i % 3}')],
        );
    final pdf = await bracketsPdf([b(2), b(7), b(16), b(33)],
        eventTitle: 'Giải mẫu',
        fonts: ExportFonts(regular: _font('be_vietnam_pro_regular.ttf'), bold: _font('be_vietnam_pro_bold.ttf')),
        printedAt: DateTime(2026, 12, 29));
    expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
    expect(RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(pdf)).length, 4);
    // A QR link adds one first page, not a code on every bracket.
    final withQr = await bracketsPdf([b(2), b(7)],
        eventTitle: 'Giải mẫu',
        fonts: ExportFonts(regular: _font('be_vietnam_pro_regular.ttf'), bold: _font('be_vietnam_pro_bold.ttf')),
        printedAt: DateTime(2026, 12, 29),
        qrLink: 'https://karatelamdong.com/giai-dau?giai=t1&so-do=1',
        forUnit: 'CLB Mẫu');
    expect(RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(withQr)).length, 3);
  });
}
