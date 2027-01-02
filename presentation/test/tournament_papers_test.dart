import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/admin_tabs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/files.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// A Word file whose paragraphs are [lines].
PickedFile _docx(String name, List<String> lines) => PickedFile(
      buildZip({
        'word/document.xml': utf8.encode('<w:document><w:body>'
            '${lines.map((l) => '<w:p><w:r><w:t>${const HtmlEscape(HtmlEscapeMode.element).convert(l)}</w:t></w:r></w:p>').join()}'
            '</w:body></w:document>'),
      }),
      name,
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    );

Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));

void main() {
  testWidgets('the regulation and the letter fill in a new tournament', (tester) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(FakeRepository());
    await tester.pumpWidget(LienDoanApp(state: state));
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    await tester.pumpAndSettle();
    state.go(AppPage.admin);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-tab:$kAdminTabTournaments')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tournament-create')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tournament-papers')), findsOneWidget);

    var file = _docx('dieu le.docx', [
      'ĐIỀU LỆ',
      'Giải Karate các CLB Mẫu năm 2099',
      'II. THỜI GIAN VÀ ĐỊA ĐIỂM',
      '2. Khai mạc và Thi đấu: Lúc 7h30 ngày 20/12/2099 tại Nhà thi đấu Mẫu.',
      'III. LỆ PHÍ',
      '- Lệ phí thi đấu cá nhân: 250.000 VNĐ',
      '- Lệ phí thi đấu đồng đội: 700.000 VNĐ',
      'Các đoàn gửi bản đăng ký chính thức trước ngày 15/12/2099.',
      'IV. NỘI DUNG THI ĐẤU',
      '1. Nhóm 1: 11-15 tuổi',
      '- Kata cá nhân nam, nữ.',
      'V. LUẬT THI ĐẤU',
      '- Mỗi nội dung thi đấu phải có từ 04 VĐV trở lên mới tổ chức thi đấu.',
      '- Mỗi hạng cân ban tổ chức sẽ cho thừa hoặc thiếu tối đa 0,2kg đối với vận động viên nam và 0,5kg đối với vận động viên nữ.',
    ]);
    debugPickFile = () async => file;
    addTearDown(() => debugPickFile = null);
    await tester.tap(find.byKey(const ValueKey('tournament-read-regulation')));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(_field('tournament-name')).controller.text, 'Giải Karate các CLB Mẫu năm 2099');
    expect(find.textContaining('thêm 2 nội dung thi đấu'), findsOneWidget);
    expect(find.textContaining('số quyết định (tải quyết định)'), findsOneWidget);
    expect(find.text('dieu le.docx'), findsWidgets, reason: 'the file becomes the regulation');

    file = _docx('cong van.docx', ['LIÊN ĐOÀN KARATE', 'Số: 9 /LĐKRT-VP', 'V/v tổ chức giải Karate các CLB Mẫu năm 2099']);
    await tester.tap(find.byKey(const ValueKey('tournament-read-decision')));
    await tester.pumpAndSettle();
    expect(find.textContaining('số quyết định'), findsWidgets);
    bool typed(String v) => tester.widgetList<EditableText>(find.byType(EditableText)).any((e) => e.controller.text == v);
    expect(typed('9/LĐKRT-VP'), isTrue);
    expect(typed('20/12/2099'), isTrue);
    expect(typed('14/12/2099'), isTrue, reason: '"trước ngày 15" is the 14th');
    expect(typed('Nhà thi đấu Mẫu'), isTrue);
    expect(find.textContaining('web đặt quy định này khi lưu giải'), findsOneWidget);

    // saved: the regulation's minimum and weigh-in tolerances are set too
    await tester.tap(find.byKey(const ValueKey('tournament-step:review')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Tạo giải đấu').last);
    await tester.pumpAndSettle();
    final made = state.tournaments.singleWhere((t) => t.name == 'Giải Karate các CLB Mẫu năm 2099');
    expect((made.minCategoryEntries, made.weighTolerance, made.weighToleranceFemale), (4, 0.2, 0.5));
    expect(tester.takeException(), isNull);
  });
}
