import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/screen/home/slogan_view.dart';

/// The slogan on a page whose browser asks for less motion or not ([lessMotion]).
Widget _page(HomeSlogan slogan, {required bool lessMotion}) => MediaQuery(
      data: MediaQueryData(size: const Size(1200, 800), disableAnimations: lessMotion),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: SizedBox(width: 900, child: SloganView(slogan: slogan, size: 48, onDark: true))),
      ),
    );

/// How far the slide-in still has to go (0 once the slogan rests in place).
double _slideLeft(WidgetTester tester) =>
    tester.widgetList<FractionalTranslation>(find.byType(FractionalTranslation)).first.translation.dx;

void main() {
  // Windows with "Animation effects" off makes Chrome report reduced motion: the entrance still plays.
  testWidgets('the slogan slides in even when the system asks for less motion', (tester) async {
    const slogan = HomeSlogan(line1: 'Đoàn kết - Hội nhập', line2: '', effect: SloganEffect.slideRight);
    await tester.pumpWidget(_page(slogan, lessMotion: true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_slideLeft(tester), greaterThan(0.1));
    await tester.pump(const Duration(seconds: 2));
    expect(_slideLeft(tester), 0);
  });

  testWidgets('the endless marquee stands still for less motion and runs otherwise', (tester) async {
    const slogan = HomeSlogan(line1: 'Đoàn kết', line2: 'Phát triển', effect: SloganEffect.marquee);
    await tester.pumpWidget(_page(slogan, lessMotion: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(Positioned), findsNothing);
    expect(find.text('ĐOÀN KẾT'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_page(slogan, lessMotion: false));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(Positioned), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
