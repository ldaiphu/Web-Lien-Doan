import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:presentation/screen/tournaments/card_painter.dart';

void main() {
  const card = CardData(title: 'Giải mẫu', official: false, role: 'VẬN ĐỘNG VIÊN', fullName: 'Võ Sinh Mẫu', birthYear: 2012, club: 'CLB Mẫu');

  testWidgets('an exported card has the pixels of an A6 page at 600 dpi', (tester) async {
    await tester.runAsync(() async {
      final jpg = img.decodeJpg(await renderCardJpeg(card))!;
      expect((jpg.width, jpg.height), (2480, 3496));
    });
  });

  test('a large export is cut into numbered files', () {
    expect(cardBatchName('the', 99, 100), 'the');
    expect(cardBatchName('the', 99, 250), 'the_phan_1');
    expect(cardBatchName('the', 199, 250), 'the_phan_2');
    expect(cardBatchName('the', 249, 250), 'the_phan_3');
  });

  test('a stored portrait is sharp at 600 dpi in the 30 × 40 mm photo box', () {
    expect(PictureKind.portrait.maxWidth, greaterThanOrEqualTo((30 / 25.4 * kCardDpi).ceil()));
    expect(PictureKind.portrait.maxHeight, greaterThanOrEqualTo((40 / 25.4 * kCardDpi).ceil()));
  });
}
