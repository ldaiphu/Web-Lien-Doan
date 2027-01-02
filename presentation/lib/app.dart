import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:presentation/screen/shell/app_shell.dart';
import 'package:presentation/screen/scoreboard/scoreboard_control.dart';
import 'package:presentation/screen/tournaments/draw_screen.dart';
import 'package:presentation/screen/scoreboard/scoreboard_display.dart';
import 'package:presentation/screen/tournaments/results_widgets.dart';
import 'package:presentation/screen/exams/exam_judging.dart';
import 'package:presentation/screen/exams/exam_result_screen.dart';
import 'package:presentation/screen/tournaments/weigh_station.dart';
import 'package:presentation/screen/verify/certificate_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/widgets/idle_guard.dart';
import 'package:presentation/widgets/phone_download.dart';
import 'package:presentation/widgets/text_focus_guard.dart';
import 'package:ui_kit/ui_kit.dart';

/// Stand-alone pages opened by link instead of the app shell:
/// `/xac-nhan/<code>` (certificate QR code), `/the/<code>` (tournament card QR code),
/// `/trao-huy/<tournament>?nd=<category>` (podium on a second screen),
/// `/can-ky/<token>` (the weigh-in team's tablets), `/cham-thi/<token>` (a belt exam judge's phone),
/// `/ket-qua-thi` (a belt exam's results on a second screen),
/// `/boc-tham/man-hinh` (the draw on a second screen),
/// `/bang-diem?giai=<tournament>` (a mat's scoreboard control) and `/bang-diem/man-hinh[?doi-ben=1]` (its big screens).
/// `?xac-nhan=` / `?the=` / `?trao-huy=` work too on hosts without SPA fallback.
/// Any other address opens the shell, on the page it names (`/giai-dau`, see [AppState.pageAt]).
Widget homeFor(Uri uri) {
  final parts = uri.pathSegments.where((p) => p.isNotEmpty).toList();
  String? param(String name) {
    final i = parts.indexOf(name);
    if (i >= 0 && i + 1 < parts.length) return parts[i + 1];
    final q = uri.queryParameters[name];
    return (q == null || q.isEmpty) ? null : q;
  }

  if (parts.firstOrNull == 'boc-tham' && parts.length > 1 && parts[1] == 'man-hinh') return const DrawScreen();
  if (parts.firstOrNull == 'bang-diem') {
    if (parts.length > 1 && parts[1] == 'man-hinh') return ScoreboardDisplay(swap: uri.queryParameters['doi-ben'] == '1');
    return ScoreboardControl(
      tournamentId: uri.queryParameters['giai'],
      bracketId: uri.queryParameters['so-do'],
      boutKey: uri.queryParameters['tran'],
    );
  }
  if (parts.firstOrNull == 'ket-qua-thi') return const ExamResultScreen();
  final code = param('xac-nhan');
  if (code != null) return CertificatePage(code: code);
  final card = param('the');
  if (card != null) return CardCheckPage(code: card);
  final scales = param('can-ky');
  if (scales != null) return WeighStationPage(token: scales);
  final judge = param('cham-thi');
  if (judge != null) return ExamJudgePage(token: judge);
  final tournament = param('trao-huy');
  if (tournament != null) return PodiumScreen(tournamentId: tournament, category: uri.queryParameters['nd']);
  return AppShell(path: uri.path);
}

class LienDoanApp extends StatelessWidget {
  final AppState state;

  /// Address the app was opened with (defaults to the shell).
  final Uri? location;

  const LienDoanApp({super.key, required this.state, this.location});

  @override
  Widget build(BuildContext context) {
    final home = location == null ? const AppShell() : homeFor(location!);
    // every download on a phone, from any page, says where the file went
    onPhoneDownload = (bytes, filename, mimeType) {
      final nav = state.history.navigatorKey.currentContext;
      if (nav != null) showPhoneDownloadDialog(nav, bytes, filename, mimeType);
    };
    return AppScope(
      state: state,
      child: _BrowserMoves(
        state: state,
        child: _Home(
          home: home,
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
            // The app's own navigator instead of MaterialApp's, which would switch the browser to a one-entry
            // history (folding back every page entry on a reload) and name the address '/' ('/xac-nhan/<code>'
            // would turn into '/'). This one says nothing to the browser: the shell writes the address itself.
            builder: (context, _) => IdleGuard(
              state: state,
              child: TextFocusGuard(
                child: Navigator(
                  key: state.history.navigatorKey,
                  reportsRouteUpdateToEngine: false,
                  onGenerateInitialRoutes: (_, _) => [MaterialPageRoute<void>(builder: _Home.of)],
                  onGenerateRoute: (_) => null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The page the address opens. The route reads it from here, so a new address (tests) shows its page.
class _Home extends InheritedWidget {
  final Widget home;

  const _Home({required this.home, required super.child});

  static Widget of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Home>()!.home;

  @override
  bool updateShouldNotify(_Home old) => old.home != home;
}

/// Hears the browser's back and forward buttons (and a phone's back gesture) once the shell keeps
/// its pages in the browser history. It sits above [MaterialApp] so it hears them first: the app's
/// own handler would push the address as a named route, which this app does not have.
class _BrowserMoves extends StatefulWidget {
  final AppState state;
  final Widget child;

  const _BrowserMoves({required this.state, required this.child});

  @override
  State<_BrowserMoves> createState() => _BrowserMovesState();
}

class _BrowserMovesState extends State<_BrowserMoves> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    if (!widget.state.history.started) return false;
    await widget.state.browserMoved(routeInformation.uri.toString(), routeInformation.state);
    return true;
  }

  /// Back to this browser tab: what came in meanwhile shows without waiting for the next check.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.state.checkNews();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
