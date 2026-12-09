import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:presentation/screen/shell/app_shell.dart';
import 'package:presentation/screen/tournaments/results_widgets.dart';
import 'package:presentation/screen/verify/certificate_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/idle_guard.dart';
import 'package:ui_kit/ui_kit.dart';

/// Stand-alone pages opened by link instead of the app shell:
/// `/xac-nhan/<code>` (certificate QR code), `/the/<code>` (tournament card QR code) and
/// `/trao-huy/<tournament>?nd=<category>` (podium on a second screen).
/// `?xac-nhan=` / `?the=` / `?trao-huy=` work too on hosts without SPA fallback.
Widget homeFor(Uri uri) {
  final parts = uri.pathSegments.where((p) => p.isNotEmpty).toList();
  String? param(String name) {
    final i = parts.indexOf(name);
    if (i >= 0 && i + 1 < parts.length) return parts[i + 1];
    final q = uri.queryParameters[name];
    return (q == null || q.isEmpty) ? null : q;
  }

  final code = param('xac-nhan');
  if (code != null) return CertificatePage(code: code);
  final card = param('the');
  if (card != null) return CardCheckPage(code: card);
  final tournament = param('trao-huy');
  if (tournament != null) return PodiumScreen(tournamentId: tournament, category: uri.queryParameters['nd']);
  return const AppShell();
}

class LienDoanApp extends StatelessWidget {
  final AppState state;

  /// Address the app was opened with (defaults to the shell).
  final Uri? location;

  const LienDoanApp({super.key, required this.state, this.location});

  @override
  Widget build(BuildContext context) => AppScope(
        state: state,
        child: MaterialApp(
          title: 'Liên đoàn Karate tỉnh Lâm Đồng',
          debugShowCheckedModeBanner: false,
          locale: const Locale('vi'),
          supportedLocales: const [Locale('vi'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: ThemeData(
            fontFamily: kThemeFontFamily,
            scaffoldBackgroundColor: UIColor.page,
            colorScheme: ColorScheme.fromSeed(seedColor: UIColor.red, primary: UIColor.red, surface: UIColor.white),
            dividerColor: UIColor.line,
            inputDecorationTheme: appInputTheme(),
            tooltipTheme: TooltipThemeData(textStyle: AppTextStyle.small.copyWith(color: UIColor.white)),
          ),
          home: location == null ? const AppShell() : homeFor(location!),
          builder: (context, child) => IdleGuard(state: state, child: child ?? const SizedBox()),
        ),
      );
}
