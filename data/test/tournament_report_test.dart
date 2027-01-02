import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

ByteData _font(String name) => File('../ui_kit/assets/fonts/decision/$name').readAsBytesSync().buffer.asByteData();

void main() {
  final content = ReportContent(
    organizer: 'Công ty CP Thể thao Mẫu',
    place: 'Xã Mẫu',
    date: DateTime(2026, 12, 22),
    tournamentName: 'Giải Karate Mẫu mở rộng',
    grounds: 'Căn cứ Điều lệ Giải Karate Mẫu mở rộng;',
    time: 'ngày 20/12/2026',
    location: 'Nhà thi đấu Mẫu',
    committee: '- Trưởng ban: Ông Người Mẫu Một;',
    referees: '- Số lượng: 22 trọng tài.',
    units: '- Tổng số đoàn tham dự: 11 đoàn;',
    categories: '- Các lứa tuổi: 03 lứa tuổi.',
    results: '- Giải Nhất toàn đoàn: CLB Mẫu Một;',
    signerTitle: 'TM. BAN TỔ CHỨC\nTRƯỞNG BAN',
    signerName: 'Người Mẫu Một',
    tally: [for (var i = 1; i <= 60; i++) ReportMedalRow(rank: i, name: 'CLB Mẫu $i', gold: 2, silver: 1, bronze: 3)],
    photos: const [ReportPhoto('tournament-reports/t1/a.jpg', 'Khai mạc giải')],
  );

  test('reads back what it saves, and names what is missing', () {
    final back = ReportContent.fromJson(jsonDecode(jsonEncode(content.toJson())) as Map<String, dynamic>);
    expect(back.toJson(), content.toJson());
    expect(back.missing, isEmpty);
    expect(const ReportContent(referees: '- Số lượng: …… trọng tài').missing, containsAll(['Trọng tài', 'Ngày ký', 'Địa điểm']));
  });

  test('stands under the federation\'s heading, with the standings and pictures behind the signature', () async {
    final jpg = img.encodeJpg(img.Image(width: 300, height: 200));
    final bmp = img.encodeBmp(img.Image(width: 100, height: 300));
    expect(LetterPhoto.of(Uint8List.fromList([1, 2, 3]), 'x'), isNull);
    final letter = tournamentReportLetter(content, photos: [LetterPhoto.of(jpg, 'Khai mạc giải')!, LetterPhoto.of(bmp, 'Trao cúp')!]);
    expect(letter.issuer, ['LIÊN ĐOÀN KARATE', 'TỈNH LÂM ĐỒNG', 'CÔNG TY CP THỂ THAO MẪU']);
    expect(letter.dateLine, 'Xã Mẫu, ngày 22 tháng 12 năm 2026');
    expect(letter.texts, contains('5. Kết quả toàn đoàn'));
    expect(letter.texts, isNot(contains('6. Đánh giá, kiến nghị')), reason: 'nothing was written there');
    expect(letter.texts, contains('(Kèm theo bảng tổng sắp huy chương và các hình ảnh)'));

    final docx = ZipDecoder().decodeBytes(letter.toDocx());
    final names = [for (final f in docx.files) f.name];
    expect(names, containsAll(['word/media/photo0.jpg', 'word/media/photo1.jpg']));
    final rels = utf8.decode(docx.files.firstWhere((f) => f.name == 'word/_rels/document.xml.rels').content as List<int>);
    expect('rIdPhoto'.allMatches(rels).length, 2);

    final pdf = await letter.toPdf(DecisionFonts(
      regular: _font('tinos_regular.ttf'),
      bold: _font('tinos_bold.ttf'),
      italic: _font('tinos_italic.ttf'),
      boldItalic: _font('tinos_bold_italic.ttf'),
    ));
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    const out = String.fromEnvironment('REPORT_OUT');
    if (out.isNotEmpty) {
      File('$out/report.pdf').writeAsBytesSync(pdf);
      File('$out/report.docx').writeAsBytesSync(letter.toDocx());
    }
  });
}
