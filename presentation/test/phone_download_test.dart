import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/widgets/phone_download.dart';

void main() {
  Future<void> open(WidgetTester tester, PhoneBrowser phone, {bool inApp = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PhoneDownloadDialog(bytes: Uint8List(3), filename: 'danh-sach.xlsx', mimeType: mimeOfFile('danh-sach.xlsx'), phone: phone, inApp: inApp),
      ),
    ));
  }

  testWidgets('a phone download says where the file went and offers other apps', (tester) async {
    await open(tester, PhoneBrowser.iphone);
    expect(find.textContaining('Tệp › Tải về'), findsOneWidget);
    expect(find.textContaining('Zalo / Facebook'), findsNothing);
    // outside a browser the share sheet is not there: the dialog says so
    await tester.tap(find.byKey(const ValueKey('phone-download-share')));
    await tester.pumpAndSettle();
    expect(find.textContaining('không mở được bằng ứng dụng khác'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await open(tester, PhoneBrowser.android, inApp: true);
    expect(find.textContaining('Tải xuống (Downloads)'), findsOneWidget);
    expect(find.textContaining('Zalo / Facebook'), findsOneWidget);
  });

  test('file types come from the extension', () {
    expect(mimeOfFile('Dieu le.PDF'), 'application/pdf');
    expect(mimeOfFile('a.docx'), contains('wordprocessingml'));
    expect(mimeOfFile('a.xlsx'), contains('spreadsheetml'));
    expect(mimeOfFile('a'), 'application/octet-stream');
  });
}
