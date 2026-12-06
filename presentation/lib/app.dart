import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:presentation/screen/shell/app_shell.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

class LienDoanApp extends StatelessWidget {
  final AppState state;

  const LienDoanApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) => AppScope(
        state: state,
        child: MaterialApp(
          title: 'Liên đoàn Karate Lâm Đồng',
          debugShowCheckedModeBanner: false,
          locale: const Locale('vi'),
          supportedLocales: const [Locale('vi'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: ThemeData(
            fontFamily: kThemeFontFamily,
            scaffoldBackgroundColor: UIColor.page,
            colorScheme: ColorScheme.fromSeed(seedColor: UIColor.red, primary: UIColor.red, surface: UIColor.white),
            dividerColor: UIColor.line,
            tooltipTheme: TooltipThemeData(textStyle: AppTextStyle.small.copyWith(color: UIColor.white)),
          ),
          home: const AppShell(),
        ),
      );
}
