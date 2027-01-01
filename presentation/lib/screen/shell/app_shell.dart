import 'package:flutter/material.dart';
import 'package:presentation/screen/mat/mat_desk.dart';
import 'package:presentation/screen/admin/admin_page.dart';
import 'package:presentation/screen/athletes/athletes_page.dart';
import 'package:presentation/screen/contact/contact_page.dart';
import 'package:presentation/screen/documents/documents_page.dart';
import 'package:presentation/screen/exams/exams_page.dart';
import 'package:presentation/screen/home/home_page.dart';
import 'package:presentation/screen/overview/overview_page.dart';
import 'package:presentation/screen/profile/own_profile.dart';
import 'package:presentation/screen/tournaments/tournaments_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/screen/shell/notification_bell.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:presentation/widgets/privacy_policy.dart';
import 'package:ui_kit/ui_kit.dart';

/// Sidebar groups: public federation pages, club data, administration.
const _navGroups = [
  (
    'LIÊN ĐOÀN',
    [
      (AppPage.home, Icons.home_outlined, 'Trang chủ'),
      (AppPage.overview, Icons.grid_view_outlined, 'Tổng quan'),
      (AppPage.tournaments, Icons.emoji_events_outlined, 'Giải đấu'),
      (AppPage.exams, Icons.workspace_premium_outlined, 'Thi thăng đai'),
      (AppPage.contact, Icons.contact_phone_outlined, 'Liên hệ'),
    ]
  ),
  (
    'CÂU LẠC BỘ',
    [
      (AppPage.athletes, Icons.people_outline_rounded, 'Hồ sơ thành viên'),
      (AppPage.documents, Icons.folder_copy_outlined, 'Văn bản'),
    ]
  ),
  (
    'QUẢN TRỊ',
    [(AppPage.admin, Icons.settings_outlined, 'Quản trị viên')]
  ),
];

/// Sidebar (wide) or app bar + drawer (narrow) around the current page.
class AppShell extends StatefulWidget {
  /// The address the site was opened on: the page it names shows first ('/giai-dau').
  final String path;

  const AppShell({super.key, this.path = '/'});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  bool _askingPassword = false;

  // The page body sits in the sidebar Row on wide screens and in the Scaffold body on narrow ones.
  // A GlobalKey lets it move between the two with its State (tab, filters, scroll) when the window
  // crosses the breakpoint; a new key per page visit still opens each visit afresh.
  (AppPage, int)? _bodyVisit;
  GlobalKey _bodyKey = GlobalKey();
  final _profileKey = GlobalKey();

  GlobalKey _keyFor(AppPage page, int visit) {
    if (_bodyVisit != (page, visit)) {
      _bodyVisit = (page, visit);
      _bodyKey = GlobalKey(debugLabel: 'page ${page.name} #$visit');
    }
    return _bodyKey;
  }

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    state.openAt(widget.path);
    state.startHistory();
  }

  /// Opened from a password reset email: ask for the new password once.
  void _maybeAskPassword(AppState state) {
    if (!state.recoveringPassword || _askingPassword) return;
    _askingPassword = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showChangePasswordDialog(context, fromResetLink: true);
      _askingPassword = false;
      if (mounted) AppScope.read(context).cancelPasswordRecovery();
    });
  }

  Widget _page(AppPage page) => switch (page) {
        AppPage.home => const HomePage(),
        AppPage.overview => const OverviewPage(),
        AppPage.athletes => const AthletesPage(),
        AppPage.tournaments => const TournamentsPage(),
        AppPage.exams => const ExamsPage(),
        AppPage.documents => const DocumentsPage(),
        AppPage.contact => const ContactPage(),
        AppPage.admin => const AdminPage(),
      };

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    _maybeAskPassword(state);
    // a "Thư ký sàn" account sees its mat's brackets only
    if (state.isMat) return const MatDesk();
    // A club account fills its own profile in first; a Trưởng CLB without a verified club stays there.
    final body = state.profileGate
        ? OwnProfilePage(key: _profileKey)
        : KeyedSubtree(key: _keyFor(state.page, state.history.visit), child: _page(state.page));
    if (isWide(context)) {
      return Scaffold(
        body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(width: 252, child: Sidebar()),
          Expanded(child: body),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: UIColor.sidebar,
        foregroundColor: UIColor.white,
        surfaceTintColor: UIColor.transparent,
        titleSpacing: 0,
        title: Row(children: [
          const FederationLogo(size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Text('LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG', style: AppTextStyle.brand, overflow: TextOverflow.ellipsis),
          ),
        ]),
        actions: [
          if (state.hasDataAccess) const NotificationBell(onDark: true),
          if (state.hasDataAccess)
            PopupMenuButton<String>(
              tooltip: 'Tài khoản',
              icon: const Icon(Icons.account_circle_outlined),
              onSelected: (v) => switch (v) {
                'pw' => showChangePasswordDialog(context),
                'clubs' => showMyClubsDialog(context),
                'profile' => showOwnProfileDialog(context),
                _ => _signOut(state),
              },
              itemBuilder: (_) => [
                PopupMenuItem(enabled: false, child: Text(state.sessionLabel, style: AppTextStyle.small)),
                if (state.keepsOwnProfile && !state.profileGate)
                  const PopupMenuItem(value: 'profile', child: Text('Hồ sơ của tôi')),
                if (state.isClubHead && !state.profileGate) const PopupMenuItem(value: 'clubs', child: Text('Câu lạc bộ của tôi')),
                if (state.session.email != null) const PopupMenuItem(value: 'pw', child: Text('Đổi mật khẩu')),
                const PopupMenuItem(value: 'out', child: Text('Đăng xuất')),
              ],
            )
          else
            IconButton(
              tooltip: 'Đăng nhập',
              icon: const Icon(Icons.login_rounded),
              onPressed: () => showAccessDialog(context),
            ),
          const SizedBox(width: 4),
        ],
      ),
      drawer: const Drawer(
        width: 268,
        backgroundColor: UIColor.sidebar,
        shape: RoundedRectangleBorder(),
        child: Sidebar(inDrawer: true),
      ),
      body: body,
    );
  }
}

void _signOut(AppState state) => state.isClub && state.session.club?.coachName == null && state.session.email == null
    ? state.releaseClub()
    : state.signOut();

/// Dark navigation column with brand, links and footer.
class Sidebar extends StatelessWidget {
  final bool inDrawer;

  const Sidebar({super.key, this.inDrawer = false});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    void open(AppPage page) {
      state.go(page);
      if (inDrawer) Navigator.of(context).pop();
    }

    // Visitors don't see "Quản trị viên": staff sign in from "Đăng nhập" (or /quan-tri still opens).
    bool listed(AppPage page) => state.canOpen(page) && (page != AppPage.admin || state.hasDataAccess);
    // the profile page stands in for every page until it is filled in
    final groups = [
      if (!state.profileGate)
        for (final (group, items) in _navGroups)
          if (items.any((i) => listed(i.$1))) (group, items),
    ];
    final column = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 24),
        child: Row(children: [
          const FederationLogo(size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('LIÊN ĐOÀN KARATE\nTỈNH LÂM ĐỒNG', style: AppTextStyle.brand),
            ]),
          ),
        ]),
      ),
      const Divider(height: 1, color: UIColor.sidebarLine),
      if (state.hasDataAccess) ...[
        const SizedBox(height: 12),
        NotificationNavItem(onOpened: inDrawer ? () => Navigator.of(context).pop() : null),
      ],
      for (final (group, items) in groups) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
          child: Text(group, style: AppTextStyle.navLabel),
        ),
        for (final (page, icon, label) in items)
          if (listed(page)) _NavLink(icon: icon, label: label, active: state.page == page, onTap: () => open(page)),
      ],
      if (state.profileGate) ...[
        const SizedBox(height: 20),
        _NavLink(icon: Icons.badge_outlined, label: 'Hồ sơ của tôi', active: true, onTap: () {}),
      ],
      const Spacer(),
      const SizedBox(height: 20),
      if (state.keepsOwnProfile && !state.profileGate)
        _NavLink(
          icon: Icons.badge_outlined,
          label: 'Hồ sơ của tôi',
          active: false,
          onTap: () => showOwnProfileDialog(context),
        ),
      // A Trưởng CLB of several clubs switches club here (and from the club bar).
      if (state.isClubHead && !state.profileGate)
        _NavLink(
          icon: Icons.swap_horiz_rounded,
          label: state.approvedHeadClubs.length > 1 ? 'Đổi câu lạc bộ' : 'Câu lạc bộ của tôi',
          active: false,
          onTap: () => showMyClubsDialog(context),
        ),
      if (state.hasDataAccess)
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          decoration: BoxDecoration(color: UIColor.sidebarActive, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            Icon(state.isStaff ? Icons.admin_panel_settings_outlined : Icons.sports_martial_arts_rounded,
                size: 17, color: UIColor.brandRing),
            const SizedBox(width: 9),
            Expanded(
              child: Text(state.sessionLabel, style: AppTextStyle.brandSub, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            if (state.session.email != null)
              IconButton(
                tooltip: 'Đổi mật khẩu',
                onPressed: () => showChangePasswordDialog(context),
                icon: const Icon(Icons.key_rounded, size: 17, color: UIColor.sidebarText),
              ),
            IconButton(
              tooltip: 'Đăng xuất',
              onPressed: () => _signOut(state),
              icon: const Icon(Icons.logout_rounded, size: 17, color: UIColor.sidebarText),
            ),
          ]),
        )
      else
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: OutlinedButton.icon(
            onPressed: () => showAccessDialog(context),
            icon: const Icon(Icons.login_rounded, size: 17),
            label: Text('Đăng nhập · Đăng ký', style: AppTextStyle.nav.copyWith(color: UIColor.white)),
            style: OutlinedButton.styleFrom(
              foregroundColor: UIColor.white,
              side: const BorderSide(color: UIColor.sidebarLine),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
      const Divider(height: 1, color: UIColor.sidebarLine),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
        child: Text('Hồ sơ thành viên và vận động viên\nLiên đoàn Karate tỉnh Lâm Đồng', style: AppTextStyle.sideFooter),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: const ValueKey('privacy-policy-footer'),
          onPressed: () => showPrivacyPolicy(context),
          child: Text('Chính sách bảo mật', style: AppTextStyle.sideFooter.copyWith(decoration: TextDecoration.underline)),
        ),
      ),
    ]);

    return Container(
      color: UIColor.sidebar,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 24, 18, 22),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight - 46),
              child: IntrinsicHeight(child: column),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavLink extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavLink({required this.icon, required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: active ? UIColor.sidebarActive : UIColor.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            hoverColor: UIColor.sidebarActive,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(children: [
                Icon(icon, size: 18, color: active ? UIColor.white : UIColor.sidebarText),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label,
                      style: AppTextStyle.nav.copyWith(color: active ? UIColor.white : null), overflow: TextOverflow.ellipsis),
                ),
              ]),
            ),
          ),
        ),
      );
}
