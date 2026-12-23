import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

// Made-up unit and people only.
Map<String, List<int>> _unzip(List<int> bytes) {
  int u16(int o) => bytes[o] | (bytes[o + 1] << 8);
  int u32(int o) => u16(o) | (u16(o + 2) << 16);
  final files = <String, List<int>>{};
  var o = 0;
  while (u32(o) == 0x04034b50) {
    final size = u32(o + 18);
    final nameLen = u16(o + 26);
    final name = utf8.decode(bytes.sublist(o + 30, o + 30 + nameLen));
    final start = o + 30 + nameLen + u16(o + 28);
    files[name] = bytes.sublist(start, start + size);
    o = start + size;
  }
  return files;
}

/// A made-up signature: a dark stroke on white paper.
Uint8List _signature() {
  final page = img.Image(width: 400, height: 160)..clear(img.ColorRgb8(240, 240, 236));
  for (var x = 80; x < 320; x++) {
    img.fillCircle(page, x: x, y: 80 + (x % 40) - 20, radius: 3, color: img.ColorRgb8(20, 30, 120));
  }
  return signatureFromPicture(Uint8List.fromList(img.encodeJpg(page)))!;
}

TournamentEntryList _list({Uint8List? signature, String leader = 'Trần Văn Đoàn'}) => TournamentEntryList(
      tournamentName: 'Giải Karate mở rộng mẫu năm 2027',
      unitName: 'CLB Karate Mẫu Một',
      leaderName: leader,
      leaderPhone: '0123 456 789',
      signerName: 'Nguyễn Văn Mẫu',
      signature: signature,
      createdAt: DateTime(2026, 12, 23),
      sections: const [
        EntryListSection('DANH SÁCH NAM', [
          EntryListGroup('Nhóm 2: từ 11 đến 15 tuổi', [
            EntryListRow('Kata cá nhân nam', [(name: 'Võ Sinh Một', year: 2014, gender: 'Nam')]),
            EntryListRow('Kumite cá nhân nam 35kg', [(name: 'Võ Sinh Một', year: 2014, gender: 'Nam')]),
            EntryListRow('Kumite đồng đội nam 1', [
              (name: 'Võ Sinh Một', year: 2014, gender: 'Nam'),
              (name: 'Võ Sinh Năm', year: 2013, gender: 'Nam'),
              (name: 'Võ Sinh Ba', year: 2012, gender: 'Nam'),
            ]),
          ]),
          EntryListGroup('Từ 16 tuổi trở lên', [
            EntryListRow('Kata cá nhân nam', [(name: 'Võ Sinh Bốn', year: 2010, gender: 'Nam')]),
          ]),
        ]),
        EntryListSection('DANH SÁCH NỮ', [
          EntryListGroup('Nhóm 2: từ 11 đến 15 tuổi', [
            EntryListRow('Kata cá nhân nữ', [(name: 'Võ Sinh Hai', year: 2013, gender: 'Nữ')]),
          ]),
        ]),
      ],
    );

void main() {
  test('the list counts entries and people, and says who leads and signs', () {
    final l = _list();
    expect(l.entries, 5);
    expect(l.athletes, 5); // "Võ Sinh Một" entered three times counts once
    expect((l.men, l.women), (4, 1));
    expect(l.totalLine, 'Tổng cộng: 5 vận động viên (4 nam, 1 nữ).');
    expect(l.tournamentLine, 'GIẢI KARATE MỞ RỘNG MẪU NĂM 2027');
    expect([l.unitLine, l.leaderLine, l.phoneLine], ['ĐƠN VỊ: CLB Karate Mẫu Một', 'TRƯỞNG ĐOÀN: Trần Văn Đoàn', 'SĐT: 0123 456 789']);
    expect(_list(leader: '').leaderLine, startsWith('TRƯỞNG ĐOÀN: …'));
  });

  test('Word: the men and women lists apart, a heading across each table, a team numbered once over its members', () {
    final doc = utf8.decode(_unzip(_list().toDocx())['word/document.xml']!);
    expect(doc.indexOf('DANH SÁCH NAM'), lessThan(doc.indexOf('DANH SÁCH NỮ')));
    expect('<w:tbl>'.allMatches(doc).length, 3); // the two lists, then the signature's layout grid
    expect(doc, isNot(contains('Lâm Đồng, ngày')));
    expect(doc, contains('Tổng cộng: 5 vận động viên (4 nam, 1 nữ).'));
    expect(doc, contains('<w:gridSpan w:val="4"/>'));
    expect(doc.indexOf('Nhóm 2: từ 11 đến 15 tuổi'), lessThan(doc.indexOf('Từ 16 tuổi trở lên')));
    // the team's number and category start a merge that its two other members continue, in both columns
    expect('<w:vMerge w:val="restart"/>'.allMatches(doc).length, 2);
    expect('<w:vMerge/>'.allMatches(doc).length, 4);
    expect(doc, contains('TRƯỞNG CÂU LẠC BỘ'));
    // a name is printed, so no note asks for one
    expect(doc, isNot(contains('(Ký, ghi rõ họ tên)')));
  });

  test('the signature goes between the title and the name, in Word and in the PDF', () async {
    final signed = _unzip(_list(signature: _signature()).toDocx());
    expect(signed.keys, contains('word/media/signature.png'));
    final doc = utf8.decode(signed['word/document.xml']!);
    expect(doc.indexOf('rIdSig'), allOf(greaterThan(doc.indexOf('TRƯỞNG CÂU LẠC BỘ')), lessThan(doc.indexOf('Nguyễn Văn Mẫu'))));
    expect(_unzip(_list().toDocx()).keys, isNot(contains('word/media/signature.png')));

    ByteData load(String name) => ByteData.sublistView(File('../ui_kit/assets/fonts/decision/tinos_$name.ttf').readAsBytesSync());
    final fonts = DecisionFonts(regular: load('regular'), bold: load('bold'), italic: load('italic'), boldItalic: load('bold_italic'));
    final plain = await _list().toPdf(fonts);
    final withSignature = await _list(signature: _signature()).toPdf(fonts);
    expect(plain.sublist(0, 5), utf8.encode('%PDF-'));
    expect(withSignature.length - plain.length, greaterThan(500));
  });
}
