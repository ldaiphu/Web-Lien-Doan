import 'dart:math' show max, min;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:presentation/screen/admin/admin_events.dart' show RegistrationsAdmin;
import 'package:presentation/screen/admin/tournament_admin.dart';
import 'package:presentation/screen/athletes/athletes_page.dart';
import 'package:presentation/screen/athletes/management_page.dart';
import 'package:presentation/screen/athletes/tuition_sheet.dart' show TuitionDebt, showTuitionQr, tuitionDebts;
import 'package:presentation/screen/tournaments/tournaments_page.dart';
import 'package:presentation/screen/verify/certificate_page.dart' show VerifyingUnit, VerifyingUnitScope;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/state/page_history.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:ui_kit/ui_kit.dart';

import '../fake_repository.dart';
import 'account.dart';
import 'exams.dart';
import 'prices.dart';
import 'store.dart';
import 'verify.dart';

enum Section {
  overview('Tổng quan', Icons.grid_view_outlined, 'tong-quan'),
  members('Hồ sơ thành viên', Icons.people_outline_rounded, 'ho-so'),
  management('Điểm danh & học phí', Icons.fact_check_outlined, 'diem-danh'),
  exams('Thi lên đai', Icons.military_tech_outlined, 'thi-len-dai'),
  tournaments('Giải đấu', Icons.emoji_events_outlined, 'giai-dau'),
  verify('Xác thực', Icons.verified_outlined, 'xac-thuc'),
  plan('Gói dịch vụ', Icons.workspace_premium_outlined, 'goi-dich-vu');

  final String label;
  final IconData icon;

  /// Its address.
  final String path;

  const Section(this.label, this.icon, this.path);
}

class RentalApp extends StatelessWidget {
  final RentalState state;
  final RentalStore store;

  const RentalApp({super.key, required this.state, required this.store});

  @override
  Widget build(BuildContext context) => AppScope(
        state: state,
        child: ListenableBuilder(listenable: store, builder: (_, app) => VerifyingUnitScope(unit: store.unit, child: app!), child: MaterialApp(
          title: '$kProductName (bản chạy thử)',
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
          // not `home`: MaterialApp's navigator keeps a single browser entry, and Back would leave the site
          builder: (_, _) => Navigator(
            key: state.history.navigatorKey,
            reportsRouteUpdateToEngine: false,
            onGenerateInitialRoutes: (_, _) => [
              MaterialPageRoute<void>(builder: (_) => ListenableBuilder(listenable: store, builder: (_, _) => RentalHome(store: store))),
            ],
            onGenerateRoute: (_) => null,
          ),
        )),
      );
}

/// The first sections as the phone's bar names them; the others are under "Thêm".
const _kBarSections = ['Tổng quan', 'Hồ sơ', 'Điểm danh', 'Thi đai'];

enum _View { landing, club, admin }

/// What is on screen. Each has its address, and its entry in the browser's history.
typedef _Place = ({_View view, Section section, _Desk desk, String? exam});

const _Place _kStart = (view: _View.landing, section: Section.overview, desk: _Desk.register, exam: null);

String _addressOf(_Place p) => switch (p.view) {
      _View.landing => '/',
      _View.admin => '/quan-tri',
      _View.club => ['', p.section.path, if (p.section == Section.tournaments) ?p.desk.path, if (p.section == Section.exams) ?p.exam].join('/'),
    };

_Place _placeAt(String location) {
  final parts = Uri.parse(location).pathSegments;
  final rest = parts.length > 1 ? parts[1] : null;
  if (parts.firstOrNull == 'quan-tri') return (view: _View.admin, section: Section.overview, desk: _Desk.register, exam: null);
  final section = Section.values.where((s) => s.path == parts.firstOrNull).firstOrNull;
  if (section == null) return _kStart;
  return (
    view: _View.club,
    section: section,
    desk: _Desk.values.firstWhere((d) => section == Section.tournaments && d.path == rest, orElse: () => _Desk.register),
    exam: section == Section.exams ? rest : null,
  );
}

/// The landing page, the club's pages and the operator's page, with a bar on top to change between them.
class RentalHome extends StatefulWidget {
  final RentalStore store;

  const RentalHome({super.key, required this.store});

  @override
  State<RentalHome> createState() => _RentalHomeState();
}

class _RentalHomeState extends State<RentalHome> with WidgetsBindingObserver {
  /// The page a link or a reload names; the organisers' ones open from the club's.
  _Place _place = switch (_placeAt(Uri.base.path)) { final p => (view: p.view, section: p.section, desk: _Desk.register, exam: p.exam) };
  bool _signing = false;

  late final PageHistory _history = AppScope.read(context).history;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.onOver = _remindOver;
    _start();
  }

  /// The first page lies on an entry of its own, so Back closes a dialog there too before leaving the site.
  Future<void> _start() async {
    await _history.start(() => _addressOf(_place), _moved);
    if (_history.hasPrevious) return;
    _history.push(_addressOf(_place));
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    await _moved(routeInformation.uri.toString(), routeInformation.state);
    return true;
  }

  /// The browser's back and forward buttons, and a phone's back gesture.
  Future<void> _moved(String location, Object? entry) async {
    if (await _history.stayed(entry) || !mounted) return;
    _history.moved(entry);
    if (!_history.hasPrevious) return _history.back();
    setState(() => _place = _placeAt(location));
    _useAccount();
  }

  /// Students just added, by hand or from Excel, went over the plan: they are kept.
  void _remindOver() {
    final mine = widget.store.mine;
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text('Đã có ${mine.students}/${mine.plan.maxStudents} võ sinh, vượt mức ${mine.plan.label}. Dữ liệu vẫn lưu đủ.'),
        action: SnackBarAction(label: 'Xem gói', textColor: UIColor.boardGold, onPressed: () => _open(Section.plan)),
      ));
  }

  void _go(_Place to) {
    if (to == _place) return;
    _history.push(_addressOf(to));
    setState(() => _place = to);
    _useAccount();
  }

  void _show(_View v) => _go((view: v, section: _place.section, desk: _place.desk, exam: _place.exam));

  void _open(Section s, {_Desk desk = _Desk.register, String? exam}) => _go((view: _View.club, section: s, desk: desk, exam: exam));

  /// The sections that have no room on the phone's bar.
  Future<void> _more(BuildContext context) async {
    final s = await showModalBottomSheet<Section>(
      context: context,
      backgroundColor: UIColor.white,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          for (final s in Section.values.skip(_kBarSections.length))
            ListTile(
              key: ValueKey('more:${s.name}'),
              leading: Icon(s.icon, color: UIColor.red),
              title: Text(s.label, style: AppTextStyle.bodyStrong),
              onTap: () => Navigator.pop(context, s),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (s != null && mounted) _open(s);
  }

  /// Signs in whoever the page on screen is for. One at a time: a tap meanwhile is caught up after.
  Future<void> _useAccount() async {
    if (_signing) return;
    _signing = true;
    final state = AppScope.read(context);
    try {
      while (mounted && state.isMaster != _place.desk.organiser) {
        await (_place.desk.organiser ? state.signIn(FakeRepository.masterEmail, FakeRepository.password) : state.signIn(kOwnerLogin, 'secret123'));
      }
    } finally {
      _signing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store, view = _place.view;
    final body = switch (view) {
      _View.landing => LandingPage(prices: store.prices, onTry: () => _open(Section.overview), onPlan: () => _open(Section.plan)),
      _View.admin => AdminView(store: store),
      _View.club => _club(context),
    };
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          _DemoBar(view: view, waiting: store.waiting, onView: _show),
          Expanded(child: body),
        ]),
      ),
      bottomNavigationBar: view == _View.club && !isWide(context)
          ? NavigationBar(
              backgroundColor: UIColor.white,
              indicatorColor: UIColor.redSoft,
              selectedIndex: min(_place.section.index, _kBarSections.length),
              onDestinationSelected: (i) => i < _kBarSections.length ? _open(Section.values[i]) : _more(context),
              labelTextStyle: WidgetStatePropertyAll(AppTextStyle.small.copyWith(fontSize: 11)),
              destinations: [
                for (final (i, label) in _kBarSections.indexed)
                  NavigationDestination(icon: Icon(Section.values[i].icon, size: 21), label: label),
                const NavigationDestination(icon: Icon(Icons.more_horiz_rounded, size: 21), label: 'Thêm'),
              ],
            )
          : null,
    );
  }

  Widget _club(BuildContext context) {
    final state = AppScope.of(context);
    final waiting = !state.clubFullAccess || state.loading && state.athletes.isEmpty;
    final section = _place.section;
    if (waiting && section != Section.tournaments) return const Center(child: CircularProgressIndicator());
    final store = widget.store;
    final expired = store.mine.expired;
    final wide = isWide(context);
    final page = Column(children: [
      if (!wide)
        Container(
          width: double.infinity,
          color: UIColor.white,
          padding: EdgeInsets.symmetric(horizontal: contentPadding(context), vertical: 2),
          child: Align(alignment: Alignment.centerLeft, child: ClubPicker(color: UIColor.ink, onChanged: () => _open(section))),
        ),
      if (expired) _ExpiredBar(onRenew: () => _open(Section.plan)),
      Expanded(
        child: KeyedSubtree(
          // fresh widgets each time it is opened; those of a page come back to take what they kept
          key: ValueKey((section, _history.visit, state.activeClubId)),
          child: switch (section) {
            Section.overview => ClubOverview(store: store, onOpen: _open),
            Section.members => const AthletesPage(),
            Section.management => expired
                ? _LockedPage(
                    title: 'Điểm danh & học phí',
                    message: 'Dữ liệu điểm danh và học phí vẫn được giữ nguyên, mở lại ngay khi gia hạn.',
                    onRenew: () => _open(Section.plan),
                  )
                : ClubManagementView(onBack: () {}),
            Section.exams => ExamsView(open: _place.exam, onOpen: (id) => _open(Section.exams, exam: id)),
            Section.tournaments => _TournamentDesk(desk: _place.desk, expired: expired, onDesk: (d) => _open(Section.tournaments, desk: d), onRenew: () => _open(Section.plan)),
            Section.verify => VerifyPage(store: store),
            Section.plan => PlanPage(store: store, onAdmin: () => _show(_View.admin)),
          },
        ),
      ),
    ]);
    if (!wide) return page;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Sidebar(store: store, section: section, onOpen: _open),
      Expanded(child: page),
    ]);
  }
}

/// Always on screen: this is a try-out, and who the visitor is looking as.
class _DemoBar extends StatelessWidget {
  final _View view;
  final int waiting;
  final ValueChanged<_View> onView;

  const _DemoBar({required this.view, required this.waiting, required this.onView});

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    Widget tab(_View v, String label) => Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Material(
            color: v == view ? UIColor.white : UIColor.transparent,
            borderRadius: BorderRadius.circular(7),
            child: InkWell(
              key: ValueKey('view:${v.name}'),
              borderRadius: BorderRadius.circular(7),
              onTap: () => onView(v),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Text(label, style: AppTextStyle.label.copyWith(color: v == view ? UIColor.ink : UIColor.white)),
              ),
            ),
          ),
        );
    return Container(
      width: double.infinity,
      color: UIColor.boardBlack,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 4, children: [
        Text(
          phone ? 'BẢN CHẠY THỬ · dữ liệu mẫu, không lưu' : 'BẢN CHẠY THỬ · dữ liệu mẫu, tải lại trang là về ban đầu',
          style: AppTextStyle.small.copyWith(color: UIColor.boardGold),
        ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          tab(_View.landing, 'Giới thiệu'),
          tab(_View.club, 'Chủ CLB'),
          tab(_View.admin, waiting == 0 ? 'Quản trị' : 'Quản trị ($waiting)'),
        ]),
      ]),
    );
  }
}

class _Brand extends StatelessWidget {
  final Color color;

  const _Brand({required this.color});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: UIColor.red, borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.sports_martial_arts_rounded, color: UIColor.white, size: 23),
        ),
        const SizedBox(width: 11),
        Text(kProductName, style: AppTextStyle.h2.copyWith(color: color)),
      ]);
}

class _Sidebar extends StatelessWidget {
  final RentalStore store;
  final Section section;
  final ValueChanged<Section> onOpen;

  const _Sidebar({required this.store, required this.section, required this.onOpen});

  @override
  Widget build(BuildContext context) => Container(
        width: 236,
        color: UIColor.sidebar,
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _Brand(color: UIColor.white),
          const SizedBox(height: 26),
          for (final s in Section.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Material(
                color: s == section ? UIColor.sidebarActive : UIColor.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  key: ValueKey('nav:${s.name}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onOpen(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    child: Row(children: [
                      Icon(s.icon, size: 18, color: s == section ? UIColor.white : UIColor.sidebarText),
                      const SizedBox(width: 12),
                      Expanded(child: Text(s.label, style: AppTextStyle.nav.copyWith(color: s == section ? UIColor.white : null))),
                    ]),
                  ),
                ),
              ),
            ),
          const Spacer(),
          const Divider(color: UIColor.sidebarLine),
          const SizedBox(height: 8),
          ClubPicker(color: UIColor.white, onChanged: () => onOpen(section)),
          Text(_status(store.mine), style: AppTextStyle.brandSub),
        ]),
      );
}

String _status(RentalClub c) => c.expired
    ? 'Đã hết hạn ${formatDate(c.expires)}'
    : '${c.trial ? 'Dùng thử' : c.plan.label} · còn ${c.daysLeft} ngày';

class _ExpiredBar extends StatelessWidget {
  final VoidCallback onRenew;

  const _ExpiredBar({required this.onRenew});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: UIColor.redSoft,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        child: Wrap(spacing: 14, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Gói dịch vụ đã hết hạn: vẫn xem và tải được hồ sơ, chưa sửa được.', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.redText)),
          AppOutlineButton(label: 'Gia hạn', compact: true, onPressed: onRenew),
        ]),
      );
}

class _LockedPage extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback onRenew;

  const _LockedPage({required this.title, required this.message, required this.onRenew});

  @override
  Widget build(BuildContext context) => PageBody(children: [
        AppPageHeader(eyebrow: kProductName, title: title),
        const SizedBox(height: 20),
        AppPanel(
          child: Column(children: [
            AppEmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'Tạm khóa vì gói đã hết hạn',
              message: message,
            ),
            AppButton(label: 'Gia hạn', icon: Icons.workspace_premium_outlined, onPressed: onRenew),
            const SizedBox(height: 20),
          ]),
        ),
      ]);
}

/// Who the visitor is on the "Giải đấu" pages: their club entering people, or the organisers.
enum _Desk {
  register('Đăng ký thi đấu'),
  manage('Quản lý giải', 'quan-ly'),
  live('Bảng điểm & kết quả', 'ket-qua');

  final String label;

  /// Its address after the section's.
  final String? path;

  const _Desk(this.label, [this.path]);

  bool get organiser => this != register;
}

/// The tournament pages. The organisers' ones work with the organisers' account of the demo, signed in
/// on the same made-up data; leaving them signs the club back in (see [_RentalHomeState]).
class _TournamentDesk extends StatelessWidget {
  final _Desk desk;
  final bool expired;
  final ValueChanged<_Desk> onDesk;
  final VoidCallback onRenew;

  const _TournamentDesk({required this.desk, required this.expired, required this.onDesk, required this.onRenew});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Column(children: [
      Container(
        width: double.infinity,
        color: UIColor.white,
        padding: EdgeInsets.symmetric(horizontal: contentPadding(context), vertical: 10),
        child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final d in _Desk.values)
            ChoiceChip(
              key: ValueKey('desk:${d.name}'),
              label: Text(d.label),
              selected: d == desk,
              showCheckmark: false,
              selectedColor: UIColor.redSoft,
              backgroundColor: UIColor.white,
              side: BorderSide(color: d == desk ? UIColor.red : UIColor.line),
              labelStyle: AppTextStyle.label.copyWith(color: d == desk ? UIColor.redText : UIColor.ink),
              onSelected: (_) => onDesk(d),
            ),
          Text(desk.organiser ? 'Đang xem với vai trò ban tổ chức' : 'Đang xem với vai trò câu lạc bộ', style: AppTextStyle.small),
        ]),
      ),
      const Divider(height: 1, color: UIColor.line),
      Expanded(
        child: desk.organiser && expired
            ? _LockedPage(
                title: 'Tổ chức giải đấu',
                message: 'Giải, đăng ký và kết quả vẫn được giữ nguyên, mở lại ngay khi gia hạn.',
                onRenew: onRenew,
              )
            : desk.organiser != state.isMaster
                ? const Center(child: CircularProgressIndicator())
                : KeyedSubtree(
                    key: ValueKey(desk),
                    child: desk == _Desk.manage
                        ? const PageBody(children: [
                            AppPageHeader(
                              eyebrow: kProductName,
                              title: 'Quản lý giải đấu',
                              subtitle: 'Tạo giải, thu lệ phí, in thẻ, bốc thăm, xếp lịch, cân ký và nhập kết quả.',
                            ),
                            SizedBox(height: 20),
                            TournamentsAdmin(),
                            SizedBox(height: 18),
                            RegistrationsAdmin(),
                          ])
                        : const TournamentsPage(),
                  ),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ landing

class LandingPage extends StatelessWidget {
  final RentalPrices prices;
  final VoidCallback onTry;
  final VoidCallback onPlan;

  const LandingPage({super.key, required this.prices, required this.onTry, required this.onPlan});

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    final wide = isWide(context);
    final pad = contentPadding(context);
    Widget band({required Color color, required Widget child}) => Container(
          width: double.infinity,
          color: color,
          padding: EdgeInsets.symmetric(horizontal: pad, vertical: phone ? 34 : 54),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1080), child: SizedBox(width: double.infinity, child: child))),
        );
    return SingleChildScrollView(
      child: Column(children: [
        band(
          color: UIColor.sidebar,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Brand(color: UIColor.white),
            SizedBox(height: phone ? 28 : 44),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Text(
                'Hồ sơ võ sinh, điểm danh, học phí, thi lên đai và giải đấu ở cùng một chỗ',
                style: AppTextStyle.display(phone ? 29 : 48, UIColor.white, height: 1.3),
              ),
            ),
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Text(
                'Dành cho câu lạc bộ, võ đường Karate ở mọi tỉnh thành. Dùng ngay trên điện thoại hoặc máy tính, không cần cài đặt.',
                style: AppTextStyle.body.copyWith(color: UIColor.sidebarText, fontSize: 15),
              ),
            ),
            const SizedBox(height: 26),
            AppButton(key: const ValueKey('try'), label: 'Vào dùng thử', icon: Icons.arrow_forward_rounded, onPressed: onTry),
          ]),
        ),
        band(
          color: UIColor.page,
          child: ResponsiveGrid(columns: wide ? 3 : isPhone(context) ? 1 : 2, children: const [
            _Feature(Icons.people_outline_rounded, 'Hồ sơ thành viên', 'Ảnh, cấp đai, giấy chứng nhận, thành tích. Nhập cả danh sách từ Excel, tải về Excel, Word, PDF.'),
            _Feature(Icons.fact_check_outlined, 'Điểm danh theo lịch tập', 'Bấm một lần cho cả lớp. Xem từng em theo tháng và gửi ảnh bảng điểm danh cho phụ huynh.'),
            _Feature(Icons.qr_code_rounded, 'Học phí có mã QR', 'Biết ngay ai còn nợ tháng nào. Mã QR điền sẵn số tiền, tiền về thẳng tài khoản của CLB.'),
            _Feature(Icons.military_tech_outlined, 'Thi lên đai', 'Lập danh sách thi, thu lệ phí, mỗi giám khảo chấm trên điện thoại của mình. Chốt kết quả là lên đai và có giấy chứng nhận mã QR.'),
            _Feature(Icons.photo_library_outlined, 'Kho ảnh riêng', 'Lưu ảnh tập luyện, thi đấu của câu lạc bộ, tải về khi cần.'),
            _Feature(Icons.how_to_reg_outlined, 'Đăng ký thi đấu', 'Chọn võ sinh từ hồ sơ, đăng ký theo bảng, in thẻ và theo dõi lệ phí, kết quả.'),
            _Feature(Icons.emoji_events_outlined, 'Tổ chức giải', 'Bốc thăm, xếp lịch, cân ký, bảng điểm điện tử, kết quả và bảng huy chương.'),
          ]),
        ),
        band(
          color: UIColor.white,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Xác thực giấy chứng nhận, thẻ', style: AppTextStyle.h1),
            const SizedBox(height: 6),
            Text('Không cần tài khoản: nhập mã hoặc quét mã QR để biết giấy có thật không và đơn vị nào xác thực.', style: AppTextStyle.body),
            const SizedBox(height: 18),
            const VerifyLookup(),
            const SizedBox(height: 44),
            Text('Bảng giá', style: AppTextStyle.h1),
            const SizedBox(height: 6),
            Text('Giá minh họa, chưa phải giá chính thức. Trả 6 tháng giảm ${prices.discountOf(6)}%, 12 tháng giảm ${prices.discountOf(12)}%.', style: AppTextStyle.body),
            const SizedBox(height: 22),
            ResponsiveGrid(columns: wide ? 3 : 1, children: [
              for (final p in Plan.values)
                AppPanel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.label, style: AppTextStyle.h2),
                    const SizedBox(height: 4),
                    Text(p.limit, style: AppTextStyle.body),
                    const SizedBox(height: 14),
                    Text('${formatVnd(prices.monthly[p]!)} / tháng', style: AppTextStyle.statText),
                    const SizedBox(height: 16),
                    AppOutlineButton(label: 'Xem cách đăng ký', onPressed: onPlan),
                  ]),
                ),
            ]),
            if (prices.tournamentsOpen) ...[
              const SizedBox(height: 18),
              Text('Tổ chức giải, mỗi giải: ${feeTiers(prices)}.', style: AppTextStyle.body),
            ],
          ]),
        ),
        band(
          color: UIColor.page,
          child: Text(
            '$kProductName là tên tạm. Đây là bản chạy thử: người, câu lạc bộ, giá và tài khoản ngân hàng đều là mẫu.',
            style: AppTextStyle.small,
          ),
        ),
      ]),
    );
  }
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _Feature(this.icon, this.title, this.text);

  @override
  Widget build(BuildContext context) => AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppIconBadge(icon),
          const SizedBox(height: 14),
          Text(title, style: AppTextStyle.h2),
          const SizedBox(height: 6),
          Text(text, style: AppTextStyle.body),
        ]),
      );
}

// ------------------------------------------------------------------ the club

/// First page of a club: today's attendance, unpaid tuition, days left.
class ClubOverview extends StatefulWidget {
  final RentalStore store;
  final ValueChanged<Section> onOpen;

  const ClubOverview({super.key, required this.store, required this.onOpen});

  @override
  State<ClubOverview> createState() => _ClubOverviewState();
}

class _ClubOverviewState extends State<ClubOverview> {
  ClubBook? _book;

  /// Every student who owes, not only the first ones.
  bool _all = false;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    state.loadClubBook(state.activeClubId!).then((b) {
      if (mounted) setState(() => _book = b);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final mine = widget.store.mine;
    final students = [for (final a in state.visibleAthletes) if (a.position == MemberPosition.student) a];
    final book = _book;
    final debts = book == null ? const <TuitionDebt>[] : tuitionDebts(book, students);
    DateTime? last;
    var present = 0;
    if (book != null) {
      for (var d = book.today, i = 0; i < 40 && last == null; i++, d = DateTime(d.year, d.month, d.day - 1)) {
        if (students.any((a) => book.markOf(a.id!, d) != null)) last = d;
      }
      if (last case final day?) present = students.where((a) => book.markOf(a.id!, day) == AttendanceMark.present).length;
    }
    final owed = debts.fold(0, (sum, d) => sum + d.amount);
    return PageBody(children: [
      AppPageHeader(eyebrow: kProductName, title: state.clubName(state.activeClubId), subtitle: _status(mine)),
      const SizedBox(height: 20),
      PlanNotice(onPlans: () => widget.onOpen(Section.plan)),
      AppStatRow(stats: [
        AppStatCard(label: 'Võ sinh', value: '${students.length}', icon: Icons.people_outline_rounded),
        AppStatCard(
          label: last == null ? 'Có mặt buổi gần nhất' : 'Có mặt ${last.day}/${last.month}',
          value: book == null ? '…' : '$present/${students.length}',
          icon: Icons.fact_check_outlined,
        ),
        AppStatCard(label: 'Còn nợ học phí', value: book == null ? '…' : '${debts.length} em', icon: Icons.payments_outlined, red: true),
      ]),
      const SizedBox(height: 24),
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Học phí chưa đóng: ${formatVnd(owed)}', style: AppTextStyle.h2),
          if (debts.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text('Bấm vào tên để lấy mã QR và tin nhắn gửi phụ huynh.', style: AppTextStyle.small),
          ],
          const SizedBox(height: 10),
          if (book == null)
            const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
          else if (debts.isEmpty)
            Text('Tất cả võ sinh đã đóng đủ.', style: AppTextStyle.body)
          else ...[
            for (final d in _all ? debts : debts.take(6))
              InkWell(
                key: ValueKey('owes:${d.student.id}'),
                onTap: () => showTuitionQr(context, book: book, student: d.student, months: d.months, amount: d.amount),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(children: [
                    Expanded(child: Text(d.student.fullName, style: AppTextStyle.bodyStrong)),
                    Text('${d.months.length} tháng', style: AppTextStyle.small),
                    const SizedBox(width: 16),
                    Text(formatVnd(d.amount), style: AppTextStyle.bodyStrong.copyWith(color: UIColor.redText)),
                    const SizedBox(width: 8),
                    const Icon(Icons.qr_code_2_rounded, size: 18, color: UIColor.iconMuted),
                  ]),
                ),
              ),
            if (debts.length > 6)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const ValueKey('owes-all'),
                  onPressed: () => setState(() => _all = !_all),
                  child: Text(_all ? 'Thu gọn' : 'Xem tất cả ${debts.length} em', style: AppTextStyle.label.copyWith(color: UIColor.redText)),
                ),
              ),
          ],
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            AppButton(label: 'Điểm danh & học phí', icon: Icons.fact_check_outlined, onPressed: () => widget.onOpen(Section.management)),
            AppOutlineButton(label: 'Hồ sơ thành viên', icon: Icons.people_outline_rounded, onPressed: () => widget.onOpen(Section.members)),
          ]),
        ]),
      ),
    ]);
  }
}

/// The club's plan: what it has now, and the order for the next period with its QR code.
class PlanPage extends StatefulWidget {
  final RentalStore store;
  final VoidCallback onAdmin;

  const PlanPage({super.key, required this.store, required this.onAdmin});

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  /// The plan in use, or the one with room for everyone.
  late Plan _plan = Plan.values[max(widget.store.mine.plan.index, Plan.fitting(widget.store.mine.students).index)];
  int _months = 6;

  Widget _choice({required Key key, required bool selected, required VoidCallback onTap, required String title, required String line}) => Material(
        key: key,
        color: selected ? UIColor.redSoft : UIColor.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(color: selected ? UIColor.red : UIColor.fieldLine, width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppTextStyle.h3),
              const SizedBox(height: 3),
              Text(line, style: AppTextStyle.small),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final store = widget.store, mine = store.mine, prices = store.prices;
    final students = mine.students;
    final pending = mine.pending;
    final tooSmall = !_plan.holds(students);
    final columns = isPhone(context) ? 1 : 3;
    return PageBody(children: [
      const AppPageHeader(eyebrow: kProductName, title: 'Gói dịch vụ'),
      const SizedBox(height: 20),
      AppStatRow(stats: [
        AppStatCard(label: 'Đang dùng', value: mine.trial ? 'Dùng thử' : mine.plan.label, textValue: true, icon: Icons.workspace_premium_outlined),
        AppStatCard(label: mine.expired ? 'Đã hết hạn' : 'Hết hạn', value: formatDate(mine.expires), textValue: true, icon: Icons.event_outlined, red: mine.expired),
        AppStatCard(
          label: 'Võ sinh, tất cả CLB',
          value: mine.plan.maxStudents == null ? '$students' : '$students/${mine.plan.maxStudents}',
          textValue: true,
          icon: Icons.people_outline_rounded,
          red: mine.over,
        ),
      ]),
      const SizedBox(height: 20),
      const PlanNotice(),
      Text('Một gói dùng chung cho mọi câu lạc bộ của tài khoản.${mine.over && !mine.expired ? '' : ' ${planAdvice(state as RentalState)}'}', key: const ValueKey('plan-advice'), style: AppTextStyle.body),
      const SizedBox(height: 16),
      if (pending != null)
        AppPanel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Đang chờ xác nhận thanh toán', style: AppTextStyle.h2),
            const SizedBox(height: 8),
            Text(
              '${pending.label} · ${formatVnd(pending.amount)}. Bên cung cấp kiểm tra tài khoản rồi xác nhận'
              '${pending.plan == null ? '.' : pending.upgrade ? ', gói đổi ngay lúc đó, ngày hết hạn giữ nguyên.' : ', gói được cộng thêm ngay lúc đó.'}',
              style: AppTextStyle.body,
            ),
            const SizedBox(height: 16),
            Wrap(spacing: 10, runSpacing: 10, children: [
              AppButton(key: const ValueKey('go-admin'), label: 'Sang trang Quản trị để xác nhận', onPressed: widget.onAdmin),
              AppOutlineButton(label: 'Hủy yêu cầu', onPressed: () => store.cancelOrder(mine)),
            ]),
          ]),
        )
      else if (!prices.plansOpen)
        const AppPanel(child: AppNotice('Đang tạm ngừng nhận đăng ký gói trên web. Hãy liên hệ bên cung cấp để gia hạn.'))
      else
        AppPanel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Gia hạn hoặc đổi gói', style: AppTextStyle.h2),
            const SizedBox(height: 4),
            Text('Giá minh họa, chưa phải giá chính thức.', style: AppTextStyle.small),
            if (mine.canUpgrade) ...[
              const SizedBox(height: 8),
              Text(
                'Gói mua ở đây bắt đầu khi gói đang dùng hết hạn (${formatDate(mine.expires)}). Cần gói lớn hơn ngay thì nâng gói, chỉ trả phần chênh lệch.',
                style: AppTextStyle.body,
              ),
              // over the plan, the notice above has the button
              if (!mine.over) const SizedBox(height: 10),
              if (!mine.over) Align(
                alignment: Alignment.centerLeft,
                child: AppOutlineButton(
                  key: const ValueKey('upgrade-open'),
                  label: 'Nâng gói ngay',
                  icon: Icons.trending_up_rounded,
                  compact: true,
                  onPressed: () => showUpgradeDialog(context, store),
                ),
              ),
            ],
            const SizedBox(height: 16),
            ResponsiveGrid(columns: columns, spacing: 10, children: [
              for (final p in Plan.values)
                _choice(
                  key: ValueKey('plan:${p.name}'),
                  selected: p == _plan,
                  onTap: () => setState(() => _plan = p),
                  title: '${p.label} · ${formatVnd(prices.monthly[p]!)}/tháng',
                  line: p.limit,
                ),
            ]),
            const SizedBox(height: 12),
            ResponsiveGrid(columns: columns, spacing: 10, children: [
              for (final m in kTerms)
                _choice(
                  key: ValueKey('months:$m'),
                  selected: m == _months,
                  onTap: () => setState(() => _months = m),
                  title: '$m tháng · ${formatVnd(prices.price(_plan, m))}',
                  line: prices.discountOf(m) == 0 ? 'Giá gốc' : 'Giảm ${prices.discountOf(m)}%',
                ),
            ]),
            const SizedBox(height: 22),
            if (tooSmall)
              AppNotice('Tài khoản có $students võ sinh, vượt mức của ${_plan.label}. Hãy chọn gói lớn hơn.', error: true)
            else ...[
              TransferQrView(
                account: kDemoAccount,
                amount: prices.price(_plan, _months),
                content: 'VDS ${_plan.code} ${_months}T VO DUONG MAU',
                fileName: 'qr goi dich vu',
              ),
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  key: const ValueKey('paid'),
                  label: 'Tôi đã chuyển khoản',
                  icon: Icons.check_rounded,
                  onPressed: () => store.order(Order.plan(_plan, _months, DateTime.now(), prices: prices)),
                ),
              ),
            ],
          ]),
        ),
      if (pending == null && prices.tournamentsOpen) ...[const SizedBox(height: 24), TournamentFeePanel(store: store)],
      const SizedBox(height: 24),
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Dữ liệu của ${state.clubName(state.activeClubId)}', style: AppTextStyle.h2),
          const SizedBox(height: 4),
          Text('Tải về bất cứ lúc nào, kể cả khi gói đã hết hạn.', style: AppTextStyle.body),
          const SizedBox(height: 12),
          ExportButtons(table: () => athletesExport(state, clubId: state.activeClubId), fileName: 'ho_so_thanh_vien'),
        ]),
      ),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: AppOutlineButton(
          key: const ValueKey('toggle-expired'),
          label: mine.expired ? 'Bản thử: trở lại lúc còn hạn' : 'Bản thử: xem khi gói hết hạn',
          icon: Icons.science_outlined,
          compact: true,
          onPressed: () => store.setMineExpired(!mine.expired),
        ),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ the operator

/// Whoever rents the service out: payments to confirm, the clubs and when they end.
class AdminView extends StatelessWidget {
  final RentalStore store;

  const AdminView({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // what the account is called by: all its clubs
    String nameOf(RentalClub c) => c == store.mine ? [for (final o in (state as RentalState).ownClubs) o.name].join(', ') : c.name;
    final month = monthOf(DateTime.now());
    final waiting = [for (final c in store.clubs) if (c.pending != null) c];
    final income = store.receipts.where((r) => monthOf(r.confirmed) == month).fold(0, (sum, r) => sum + r.order.amount);
    return PageBody(children: [
      const AppPageHeader(eyebrow: kProductName, title: 'Quản trị dịch vụ', subtitle: 'Trang của bên cho thuê. Các câu lạc bộ không thấy trang này.'),
      const SizedBox(height: 20),
      AppStatRow(stats: [
        AppStatCard(label: 'CLB còn hạn', value: '${store.clubs.where((c) => !c.expired).length}/${store.clubs.length}', icon: Icons.apartment_outlined),
        AppStatCard(label: 'Sắp hết hạn (15 ngày)', value: '${store.clubs.where((c) => !c.expired && c.daysLeft <= 15).length}', icon: Icons.event_outlined, red: true),
        AppStatCard(label: 'Thu tháng này', value: formatVnd(income), textValue: true, icon: Icons.payments_outlined),
      ]),
      const SizedBox(height: 24),
      PricesPanel(store: store),
      const SizedBox(height: 24),
      if (!store.unit.checked) ...[
        AppPanel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppSectionHeader(
              title: 'Đơn vị xác thực chờ kiểm tra (1)',
              note: '${store.unit.name} · ${store.unit.title}: ${store.unit.representative} · ${store.unit.phone}',
              trailing: AppButton(
                key: const ValueKey('unit-check'),
                label: 'Đã kiểm tra',
                icon: Icons.verified_outlined,
                onPressed: () => store.saveUnit(VerifyingUnit.fromJson({...store.unit.toJson(), 'checked': true})),
              ),
            ),
            const SizedBox(height: 6),
            Text('Gọi hoặc xem giấy tờ thành lập của đơn vị trước khi bấm, để không ai mượn tên đơn vị khác.', style: AppTextStyle.small),
          ]),
        ),
        const SizedBox(height: 18),
      ],
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Thanh toán chờ xác nhận (${waiting.length})', style: AppTextStyle.h2),
          const SizedBox(height: 6),
          if (waiting.isEmpty) Text('Không có khoản nào đang chờ.', style: AppTextStyle.body),
          for (final c in waiting)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Wrap(spacing: 14, runSpacing: 8, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name, style: AppTextStyle.h3),
                  Text('${c.pending!.label} · ${formatVnd(c.pending!.amount)}', style: AppTextStyle.body),
                  Text('Báo đã chuyển lúc ${formatDateTime(c.pending!.at)}', style: AppTextStyle.small),
                ]),
                AppButton(
                  key: ValueKey('confirm:${c.id}'),
                  label: 'Đã nhận tiền',
                  icon: Icons.check_rounded,
                  onPressed: () {
                    final order = c.pending!;
                    store.confirm(c);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(order.plan == null
                        ? '${c.name}: đã thu phí giải đấu.'
                        : order.upgrade
                            ? '${c.name}: đã đổi sang ${c.plan.label}, vẫn hết hạn ${formatDate(c.expires)}.'
                            : '${c.name}: gia hạn đến ${formatDate(c.expires)}.')));
                  },
                ),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 24),
      AppPanel(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.all(18), child: Text('Câu lạc bộ', style: AppTextStyle.h2)),
          AppTable(
            minWidth: 860,
            columns: const ['Câu lạc bộ', 'Chủ CLB', 'Gói', 'Võ sinh', 'Hết hạn', 'Tình trạng'],
            rows: [
              for (final c in store.clubs)
                [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(nameOf(c), style: AppTextStyle.bodyStrong),
                    Text(c.place, style: AppTextStyle.small),
                  ]),
                  Text(c.owner),
                  Text(c.trial ? 'Dùng thử' : c.plan.label),
                  Text('${c.students}${c.plan.maxStudents == null ? '' : ' / ${c.plan.maxStudents}'}', style: c.over ? AppTextStyle.bodyStrong.copyWith(color: UIColor.redText) : null),
                  Text(formatDate(c.expires)),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppPill(c.expired ? 'Hết hạn' : 'Còn ${c.daysLeft} ngày', red: c.expired || c.daysLeft <= 15),
                  ),
                ],
            ],
          ),
        ]),
      ),
      const SizedBox(height: 24),
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Đã thu', style: AppTextStyle.h2),
          const SizedBox(height: 6),
          for (final r in store.receipts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(children: [
                Expanded(child: Text('${r.club} · ${r.order.label}', style: AppTextStyle.body)),
                Text(formatDate(r.confirmed), style: AppTextStyle.small),
                const SizedBox(width: 14),
                Text(formatVnd(r.order.amount), style: AppTextStyle.bodyStrong),
              ]),
            ),
        ]),
      ),
    ]);
  }
}
