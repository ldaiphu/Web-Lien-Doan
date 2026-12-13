import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/shell/app_shell.dart' show Sidebar;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/state/page_history.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

Future<(AppState, MemoryHistoryBackend)> _pump(WidgetTester tester, {Uri? location, Size size = const Size(1440, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final browser = MemoryHistoryBackend();
  final state = AppState(FakeRepository(), history: browser);
  await tester.pumpWidget(LienDoanApp(state: state, location: location));
  await state.init();
  await tester.pumpAndSettle();
  return (state, browser);
}

final _back = find.byKey(const ValueKey('page-back'));

Future<void> _tapBack(WidgetTester tester) async {
  await tester.ensureVisible(_back);
  await tester.tap(_back);
  await tester.pumpAndSettle();
}

/// The browser's own back (-1) or forward (+1) button.
Future<void> _browser(WidgetTester tester, MemoryHistoryBackend browser, int delta) async {
  browser.go(delta);
  await tester.pumpAndSettle();
}

double _scrolled(WidgetTester tester) =>
    tester.state<ScrollableState>(find.descendant(of: find.byType(PageScrollView), matching: find.byType(Scrollable)).first).position.pixels;

void main() {
  test('each page has an address; other addresses open Trang chủ', () {
    expect(AppState.pagePath(AppPage.tournaments), '/giai-dau');
    expect(AppState.pageAt('/giai-dau'), AppPage.tournaments);
    expect(AppState.pageAt('/giai-dau/'), AppPage.tournaments);
    expect(AppState.pageAt('/'), AppPage.home);
    expect(AppState.pageAt('/khong-co'), isNull);
    expect(AppPage.values.map(AppState.pagePath).toSet(), hasLength(AppPage.values.length));
  });

  testWidgets('"Quay lại" returns to the page before, with its search and scroll position', (tester) async {
    final (state, browser) = await _pump(tester, size: const Size(1440, 700));
    expect(browser.location, '/');
    // opened on Trang chủ: nowhere to go back to
    expect(_back, findsNothing);

    // the home page, scrolled down, then "Liên hệ" with a search typed in
    await tester.drag(find.byType(PageScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    final homeOffset = _scrolled(tester);
    expect(homeOffset, greaterThan(100));
    state.go(AppPage.contact);
    await tester.pumpAndSettle();
    expect(browser.location, '/lien-he');
    expect(_scrolled(tester), 0, reason: 'a page opened afresh starts at the top');
    await tester.enterText(find.widgetWithText(AppTextField, 'Tìm tên CLB, địa chỉ, HLV…'), 'Quang Trung');
    await tester.pumpAndSettle();

    // then "Giải đấu" from the sidebar
    await tester.tap(find.descendant(of: find.byType(Sidebar), matching: find.text('Giải đấu')));
    await tester.pumpAndSettle();
    expect(browser.location, '/giai-dau');
    expect(browser.entries, hasLength(3));

    // back to "Liên hệ" as it was left
    await _tapBack(tester);
    expect(state.page, AppPage.contact);
    expect(browser.location, '/lien-he');
    expect(find.widgetWithText(AppTextField, 'Quang Trung'), findsOneWidget);

    // and once more to Trang chủ, scrolled where it was; no button there any more
    await _tapBack(tester);
    expect(state.page, AppPage.home);
    expect(_scrolled(tester), closeTo(homeOffset, 1));
    expect(_back, findsNothing);

    // the browser's forward button goes the other way, the search still there
    await _browser(tester, browser, 1);
    expect(state.page, AppPage.contact);
    expect(find.widgetWithText(AppTextField, 'Quang Trung'), findsOneWidget);
  });

  testWidgets('a page opened by link goes back to Trang chủ instead of leaving the site', (tester) async {
    final (state, browser) = await _pump(tester, location: Uri.parse('https://karatelamdong.com/giai-dau'));
    expect(state.page, AppPage.tournaments);
    expect(browser.location, '/giai-dau');
    expect(find.byTooltip('Về Trang chủ'), findsOneWidget);
    await _tapBack(tester);
    expect(state.page, AppPage.home);
    // Trang chủ took the page's place: the browser's own back leaves the site from there
    expect(browser.entries, hasLength(1));
    expect(browser.location, '/');
    expect(_back, findsNothing);
  });

  testWidgets('an unknown address opens Trang chủ and gets its address', (tester) async {
    final (state, browser) = await _pump(tester, location: Uri.parse('https://karatelamdong.com/khong-co'));
    expect(state.page, AppPage.home);
    expect(browser.location, '/');
  });

  testWidgets('resizing the window across the 900 px breakpoint keeps the page as it was', (tester) async {
    final (state, browser) = await _pump(tester, size: const Size(1440, 900));
    state.go(AppPage.contact);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(AppTextField, 'Tìm tên CLB, địa chỉ, HLV…'), 'Quang Trung');
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsOneWidget);

    // narrow: the sidebar goes into the drawer and the page moves into the Scaffold body
    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsNothing);
    expect(find.widgetWithText(AppTextField, 'Quang Trung'), findsOneWidget);

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.widgetWithText(AppTextField, 'Quang Trung'), findsOneWidget);
    expect(browser.entries, hasLength(2), reason: 'resizing adds no history entry');

    // a page opened again still starts afresh
    state.go(AppPage.tournaments);
    await tester.pumpAndSettle();
    state.go(AppPage.contact);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppTextField, 'Quang Trung'), findsNothing);
  });

  testWidgets("the browser's back button closes an open dialog first, then changes page", (tester) async {
    final (state, browser) = await _pump(tester);
    state.go(AppPage.contact);
    await tester.pumpAndSettle();
    showAccessDialog(tester.element(find.byType(AppPageHeader).first));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);

    // a phone's back gesture: the dialog closes, the page and its entry stay
    await _browser(tester, browser, -1);
    expect(find.byType(Dialog), findsNothing);
    expect(state.page, AppPage.contact);
    expect(browser.location, '/lien-he');

    // the next one goes back to Trang chủ
    await _browser(tester, browser, -1);
    expect(state.page, AppPage.home);
    expect(browser.location, '/');
  });
}
