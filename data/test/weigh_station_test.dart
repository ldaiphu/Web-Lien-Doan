import 'package:data/data.dart';
import 'package:image/image.dart' as img;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads a card QR from a camera-like picture: small, off centre, tilted', () {
    const link = 'https://karatelamdong.com/the/AB12CD34';
    final gray = img.decodePng(qrPng(link, scale: 6))!;
    final qr = img.Image(width: gray.width, height: gray.height); // the one-channel PNG, as the eye sees it
    for (final p in qr) {
      final v = gray.getPixel(p.x, p.y).r > 0 ? 235 : 30;
      p.setRgb(v, v, v);
    }
    final white = img.Image(width: 640, height: 640)..clear(img.ColorRgb8(190, 190, 185));
    img.compositeImage(white, img.copyResize(qr, width: 260, interpolation: img.Interpolation.linear), dstX: 150, dstY: 210);
    for (final angle in [0, 12, 90]) {
      final turned = img.gaussianBlur(img.copyResize(img.copyRotate(white, angle: angle), width: 640), radius: 1).convert(numChannels: 4);
      expect(readQr(turned.getBytes(order: img.ChannelOrder.rgba), turned.width, turned.height), link, reason: '$angle°');
    }
    final blank = img.Image(width: 64, height: 64, numChannels: 4);
    expect(readQr(blank.getBytes(), 64, 64), isNull);
  });

  test('card code from the link, the query form or typed alone', () {
    expect(cardCodeOf('https://karatelamdong.com/the/ab12'), 'AB12');
    expect(cardCodeOf('https://karatelamdong.com/?the=AB12'), 'AB12');
    expect(cardCodeOf(' ab12 '), 'AB12');
  });

  test('WeighStation.fromJson and the check of the signer', () {
    final s = WeighStation.fromJson({
      'expires_at': '2027-01-03T17:00:00Z',
      'tournament': {'id': 't', 'name': 'Giải mẫu', 'start_date': '2027-01-03', 'days': 1, 'categories': ['Kumite nam 40kg']},
      'entries': [
        {'id': 'r1', 'tournament_id': 't', 'club_id': 'c1', 'full_name': 'An', 'birth_year': 2014, 'gender': 'Nam', 'category': 'Kumite nam 40kg', 'card_codes': ['V1', 'V2']},
      ],
      'units': {'c1': 'CLB Một', 'c2': 'CLB Hai'},
      'officials': [
        {'club_id': 'c1', 'full_name': 'Hai Vai', 'role': 'Huấn luyện viên', 'card_codes': ['H1', 'H2'], 'portrait_path': null},
        {'club_id': 'c1', 'full_name': 'Hai Vai', 'role': 'Săn sóc viên', 'card_codes': ['H1', 'H2'], 'portrait_path': null},
        {'club_id': 'c2', 'full_name': 'Khác', 'role': 'Trưởng đoàn', 'card_codes': ['K1'], 'portrait_path': null},
      ],
      'weigh_ins': [],
      'confirmations': [
        {'club_id': 'c2', 'signer_name': 'Khác', 'signer_role': 'Trưởng đoàn', 'confirmed_at': '2027-01-03T01:00:00Z'},
      ],
    });
    // one person who is both HLV and săn sóc viên may sign with either card
    expect(s.checkSigner('H2', 'c1').official?.role, 'Huấn luyện viên');
    expect(s.checkSigner('K1', 'c1').problem, contains('CLB Hai'));
    expect(s.checkSigner('V2', 'c1').problem, contains('thẻ vận động viên'));
    expect(s.signerOf('c1'), 'Hai Vai');
    expect(s.confirmed['c2'], ('Khác', 'Trưởng đoàn'));
  });
}
