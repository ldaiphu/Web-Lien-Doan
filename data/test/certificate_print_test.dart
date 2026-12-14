import 'dart:io';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

ByteData _font(String path) => ByteData.sublistView(File('../ui_kit/assets/fonts/$path').readAsBytesSync());

void main() {
  test('an empty or missing layout is the standard one, measured on the form', () {
    expect(CertificatePrintLayout.fromJson(null).toJson(), CertificatePrintLayout.standard.toJson());
    expect(CertificatePrintLayout.fromJson(const {}).toJson(), CertificatePrintLayout.standard.toJson());
    final name = CertificatePrintLayout.standard.place(CertificateSlot.name);
    expect((name.x, name.y, name.size), (103.0, 106.3, 18.0));
    expect(CertificatePrintLayout.standard.landscape, isTrue);
  });

  test('a saved layout reads back, and odd values are kept in range', () {
    final layout = CertificatePrintLayout.standard
        .withPlace(CertificateSlot.unit, const CertificatePlace(x: 120.25, y: 118, size: 15, align: CertificateAlign.center))
        .withPlace(CertificateSlot.qr, const CertificatePlace(x: 40, y: 150, size: 25, shown: false))
        .copyWith(face: CertificateFace.serif, ink: CertificateInk.navy, nameUpper: false);
    final back = CertificatePrintLayout.fromJson(layout.toJson());
    expect(back.toJson(), layout.toJson());
    expect(back.place(CertificateSlot.unit).x, 120.3); // kept to 0.1 mm
    expect(back.place(CertificateSlot.unit).align, CertificateAlign.center);
    expect(back.place(CertificateSlot.qr).shown, isFalse);
    expect(back.face, CertificateFace.serif);

    final odd = CertificatePrintLayout.fromJson({
      'places': {
        'name': {'x': -5, 'y': 9999, 'size': 200},
        'qr': {'size': 1},
      },
      'ink': 'purple',
    });
    expect(odd.place(CertificateSlot.name).x, 0);
    expect(odd.place(CertificateSlot.name).y, 420);
    expect(odd.place(CertificateSlot.name).size, 48);
    expect(odd.place(CertificateSlot.qr).size, 12);
    expect(odd.ink, CertificateInk.black);
  });

  test('the name is printed in capitals unless the layout says otherwise', () {
    const row = CertificatePrintRow(name: 'Lê Thị Đào', unit: 'CLB A', achievement: 'Huy chương Bạc', category: 'Kata nữ');
    expect(row.text(CertificateSlot.name, nameUpper: true), 'LÊ THỊ ĐÀO');
    expect(row.text(CertificateSlot.name), 'Lê Thị Đào');
  });

  test('one page per certificate, plus a test page, with Vietnamese text', () async {
    final fonts = CertificatePrintFonts(sans: _font('be_vietnam_pro_bold.ttf'), serif: _font('decision/tinos_bold.ttf'));
    final rows = [
      CertificatePrintRow.sample,
      const CertificatePrintRow(
        name: 'Trần Thị Bé',
        unit: 'Đơn vị có một cái tên rất dài để xem chữ có được thu nhỏ cho vừa dòng hay không',
        achievement: 'Huy chương Đồng',
        category: 'Kata đồng đội nữ',
      ),
    ];
    for (final face in CertificateFace.values) {
      final layout = CertificatePrintLayout.standard.copyWith(face: face);
      final pdf = await layout.toPdf(rows, fonts, dx: 1.5, dy: -0.5);
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
      expect(RegExp('/Type\\s*/Page[^s]').allMatches(String.fromCharCodes(pdf)).length, 2);
      final test = await layout.toPdf(rows, fonts, test: true);
      expect(RegExp('/Type\\s*/Page[^s]').allMatches(String.fromCharCodes(test)).length, 1);
    }
  });
}
