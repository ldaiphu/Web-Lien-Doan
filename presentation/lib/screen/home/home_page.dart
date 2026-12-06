import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

/// Full-bleed landscape photo with the federation's name.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final pad = contentPadding(context);
    final phone = isPhone(context);
    final state = AppScope.of(context);
    return Stack(fit: StackFit.expand, children: [
      Image.asset('assets/images/home_hero.jpg', fit: BoxFit.cover, alignment: Alignment.center),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [UIColor.heroFadeStrong, UIColor.heroFadeWeak],
            stops: [0, 0.75],
          ),
        ),
      ),
      SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(pad, phone ? 28 : 34, pad, 40),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            'LIÊN ĐOÀN KARATE LÂM ĐỒNG',
            style: AppTextStyle.banner.copyWith(fontSize: phone ? 26 : 38, letterSpacing: phone ? 2 : 4),
          ),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              'Hồ sơ võ sinh, vận động viên và đăng ký tham gia giải đấu của các câu lạc bộ trực thuộc.',
              style: AppTextStyle.body.copyWith(color: UIColor.ink, fontSize: 14),
            ),
          ),
          const SizedBox(height: 22),
          Wrap(spacing: 10, runSpacing: 10, children: [
            AppButton(label: 'Xem tổng quan', icon: Icons.grid_view_outlined, onPressed: () => state.go(AppPage.overview)),
            AppOutlineButton(label: 'Đăng ký giải đấu', icon: Icons.emoji_events_outlined, onPressed: () => state.go(AppPage.tournaments)),
          ]),
        ]),
      ),
    ]);
  }
}
