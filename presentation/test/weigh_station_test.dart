import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/tournaments/weigh_station.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/qr_scan_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';
import 'weigh_station_demo.dart';

// Made-up units and people only.
const _k35 = 'Kumite cá nhân nam 11-15 tuổi 35kg';
const _k40 = 'Kumite cá nhân nam 11-15 tuổi 40kg';
const _kata = 'Kata cá nhân nam';

Finder _key(String k) => find.byKey(ValueKey(k));

FakeRepository _repo() {
  final repo = FakeRepository();
  repo.tournamentList.add(Tournament(
    id: 'tw',
    name: 'Giải cân ký mẫu',
    startDate: DateTime(2099, 5, 1),
    days: 1,
    categories: const [_k35, _k40, _kata],
    categoryGenders: const {_k35: 'Nam', _k40: 'Nam', _kata: 'Nam'},
  ));
  Registration r(String id, String club, String name, String category) =>
      Registration(id: id, tournamentId: 'tw', clubId: club, fullName: name, birthYear: 2086, gender: 'Nam', category: category);
  repo.registrationList.addAll([
    r('a', 'c1', 'Nguyễn Văn An', _k40),
    r('a2', 'c1', 'Nguyễn Văn An', _kata),
    r('b', 'c2', 'Trần Văn Bình', _k40),
    r('c', 'c1', 'Lê Văn Cường', _k35),
  ]);
  seedWeighStationDemo(repo, id: 'tw');
  return repo;
}

/// The next scan reads this card.
String? _card;

Future<void> _open(WidgetTester tester, FakeRepository repo, {Size size = const Size(800, 1280), String token = weighDemoToken}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final scan = QrScanDialog.scan;
  QrScanDialog.scan = (_, _, _) async => _card;
  addTearDown(() => QrScanDialog.scan = scan);
  final state = AppState(repo);
  await state.init();
  await tester.pumpWidget(LienDoanApp(state: state, location: Uri.parse('https://x.test/can-ky/$token')));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String kg) async {
  for (final k in kg.split('')) {
    await _tap(tester, 'weigh-key:$k');
  }
}

Future<void> _draw(WidgetTester tester) async {
  await tester.ensureVisible(_key('weigh-signature'));
  await tester.pumpAndSettle();
  final c = tester.getCenter(_key('weigh-signature'));
  final g = await tester.startGesture(c - const Offset(60, 10));
  for (var i = 0; i < 12; i++) {
    await g.moveBy(Offset(10, i.isEven ? 8 : -8));
  }
  await g.up();
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(_key('weigh-confirm-save'));
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    await tester.tap(_key('weigh-confirm-save'));
    await Future<void>.delayed(const Duration(milliseconds: 400));
  });
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => _card = null);

  for (final size in const [Size(390, 844), Size(800, 1280), Size(1280, 800)]) {
    testWidgets('weigh with the keypad, verdict, next athlete ($size)', (tester) async {
      final repo = _repo();
      await _open(tester, repo, size: size);
      expect(find.textContaining('CÂN KÝ · Giải cân ký mẫu'), findsOneWidget);
      expect(find.text('0/3'), findsOneWidget); // the kata entry is not weighed
      await _tap(tester, 'weigh-station-entry:a');
      await _type(tester, '41,2');
      expect(find.text('41,2 kg'), findsOneWidget);
      expect(tester.widget<Text>(_key('weigh-station-verdict')).data, WeighResult.over.label);
      await _tap(tester, 'weigh-key:<');
      await _tap(tester, 'weigh-key:<');
      await _tap(tester, 'weigh-key:<');
      await _tap(tester, 'weigh-key:<');
      await _type(tester, '39,5');
      expect(tester.widget<Text>(_key('weigh-station-verdict')).data, WeighResult.ok.label);
      await _tap(tester, 'weigh-station-save');
      expect(repo.weighInList.single.weightKg, 39.5);
      expect(repo.weighInList.single.result, WeighResult.ok);
      expect(find.text('1/3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('scanning an athlete\'s card opens their weight class', (tester) async {
    final repo = _repo();
    await _open(tester, repo, size: const Size(1280, 800));
    // the card holds the athlete's code whatever entry it was printed for
    _card = 'https://karatelamdong.com/the/${repo.registrationList.firstWhere((r) => r.id == 'a2').cardCode}';
    await _tap(tester, 'weigh-station-scan');
    expect(_key('weigh-station-save'), findsOneWidget);
    expect(find.descendant(of: _key('weigh-station-scale'), matching: find.text('Nguyễn Văn An')), findsOneWidget);
    _card = 'KHONGCO';
    await _tap(tester, 'weigh-station-scan');
    expect(find.textContaining('không thuộc vận động viên cần cân'), findsOneWidget);
  });

  testWidgets('only the unit\'s trưởng đoàn or HLV passes the card check, then signs', (tester) async {
    final repo = _repo();
    for (final r in repo.registrationList.where((r) => r.id == 'a' || r.id == 'c')) {
      repo.weighInList.add(WeighIn(registrationId: r.id!, tournamentId: 'tw', category: r.category, result: WeighResult.ok, weightKg: 34));
    }
    await _open(tester, repo);
    await _tap(tester, 'weigh-station-sign:c1');
    Future<void> scan(String card) async {
      _card = 'https://karatelamdong.com/the/$card';
      await _tap(tester, 'weigh-signer-scan');
    }

    await scan('HLV2001');
    expect(find.textContaining('Không đúng đơn vị: đây là thẻ huấn luyện viên Huấn Luyện Hai'), findsOneWidget);
    await _draw(tester);
    await _save(tester);
    expect(repo.weighConfirmationList, isEmpty); // the wrong card cannot sign

    await scan('SSV1003');
    expect(find.textContaining('Săn Sóc Mẫu là săn sóc viên'), findsOneWidget);
    await scan(repo.registrationList.firstWhere((r) => r.id == 'a').cardCode!);
    expect(find.textContaining('Đây là thẻ vận động viên'), findsOneWidget);
    await scan('ZZZ');
    expect(find.textContaining('không phải thẻ trưởng đoàn'), findsOneWidget);

    await scan('hlv1002');
    expect(_key('weigh-signer-ok'), findsOneWidget);
    expect(find.text('Đúng huấn luyện viên của đơn vị'), findsOneWidget);
    await _draw(tester);
    await _save(tester);
    final c = repo.weighConfirmationList.single;
    expect((c.signerName, c.signerRole), ('Huấn Luyện Mẫu', 'Huấn luyện viên'));
    await _tap(tester, 'weigh-station-show:all');
    expect(find.textContaining('Huấn Luyện Mẫu · huấn luyện viên, đã quét thẻ'), findsOneWidget);
    await _tap(tester, 'weigh-station-entry:a');
    expect(_key('weigh-station-save'), findsNothing); // locked once signed
  });

  testWidgets('without a card the name is typed, and the list says so', (tester) async {
    final repo = _repo();
    repo.weighInList.add(const WeighIn(registrationId: 'b', tournamentId: 'tw', category: _k40, result: WeighResult.ok, weightKg: 39));
    await _open(tester, repo);
    await _tap(tester, 'weigh-station-show:all');
    await _tap(tester, 'weigh-station-sign:c2');
    _card = 'SSV1003';
    await _tap(tester, 'weigh-signer-scan');
    await _tap(tester, 'weigh-signer-no-card');
    await tester.enterText(find.descendant(of: _key('weigh-signer'), matching: find.byType(EditableText)), 'Người Ký Mẫu');
    await _draw(tester);
    await _save(tester);
    expect(repo.weighConfirmationList.single.signerRole, isNull);
    expect(find.textContaining('Người Ký Mẫu · chưa quét thẻ'), findsOneWidget);
  });

  testWidgets('the other tablet\'s weights come in; offline nothing is lost from the screen', (tester) async {
    final repo = _repo();
    await _open(tester, repo, size: const Size(1280, 800));
    repo.weighInList.add(const WeighIn(registrationId: 'b', tournamentId: 'tw', category: _k40, result: WeighResult.ok, weightKg: 39));
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('1/3'), findsOneWidget);
    await _tap(tester, 'weigh-station-entry:a');
    await _type(tester, '38');
    repo.stationOffline = true;
    await _tap(tester, 'weigh-station-save');
    expect(_key('weigh-station-error'), findsOneWidget);
    expect(find.text('38 kg'), findsOneWidget);
    repo.stationOffline = false;
    await _tap(tester, 'weigh-station-save');
    expect(repo.weighInList, hasLength(2));
  });

  testWidgets('a photo of a card is read like the live camera; the dialog offers it', (tester) async {
    const link = 'https://karatelamdong.com/the/AB12';
    expect(await tester.runAsync(() => readQrPhoto(qrPng(link))), link);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: QrScanDialog(title: 'Quét', hint: ''))));
    await tester.pumpAndSettle();
    expect(_key('qr-scan-photo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a closed or unknown link shows nothing of the tournament', (tester) async {
    await _open(tester, _repo(), token: 'sai');
    expect(find.textContaining('Giải cân ký mẫu'), findsNothing);
    expect(_key('weigh-station-search'), findsNothing);
  });

  testWidgets('the thư ký giải opens and closes the link', (tester) async {
    final repo = _repo()..weighLinkList.clear();
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(repo);
    await state.init();
    await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
    final t = repo.tournamentList.firstWhere((t) => t.id == 'tw');
    await tester.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(
        home: Scaffold(body: Builder(builder: (c) => AppButton(label: 'open', onPressed: () => showWeighLinkDialog(c, t)))),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _tap(tester, 'weigh-link-days:2');
    await _tap(tester, 'weigh-link-open');
    final link = repo.weighLinkList.single;
    expect(_key('weigh-link-qr:${link.token}'), findsOneWidget);
    await _tap(tester, 'weigh-link-close');
    expect(repo.weighLinkList, isEmpty);
  });
}
