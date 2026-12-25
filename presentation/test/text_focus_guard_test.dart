import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/widgets/text_focus_guard.dart';

void main() {
  late FocusNode a;
  late TextEditingController text;

  Future<void> pump(WidgetTester tester) async {
    a = FocusNode();
    text = TextEditingController(text: 'Nguyễn Văn A');
    addTearDown(a.dispose);
    addTearDown(text.dispose);
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => TextFocusGuard(child: child!),
      home: Scaffold(body: Column(children: [TextField(focusNode: a, controller: text), const TextField(key: ValueKey('b'))])),
    ));
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    text.selection = const TextSelection.collapsed(offset: 6);
    await tester.pump();
  }

  /// What the web engine does when the window loses the focus.
  Future<void> leave(WidgetTester tester) async {
    tester.testTextInput.closeConnection();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
  }

  Future<void> comeBack(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  testWidgets('back from another tab, the field has its cursor where it was', (tester) async {
    await pump(tester);
    await leave(tester);
    expect(a.hasFocus, isFalse);
    await comeBack(tester);
    expect(a.hasFocus, isTrue);
    expect(text.selection, const TextSelection.collapsed(offset: 6));
    // and again
    await leave(tester);
    await comeBack(tester);
    expect(a.hasFocus, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a field the user left before going away stays left', (tester) async {
    await pump(tester);
    a.unfocus();
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    await comeBack(tester);
    expect(a.hasFocus, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a phone does not open its keyboard by itself', (tester) async {
    await pump(tester);
    await leave(tester);
    await comeBack(tester);
    expect(a.hasFocus, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
