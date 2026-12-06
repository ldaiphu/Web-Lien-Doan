import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_page.dart';
import 'package:presentation/screen/athletes/athletes_page.dart';
import 'package:presentation/screen/documents/documents_page.dart';
import 'package:presentation/screen/exams/exams_page.dart';
import 'package:presentation/screen/home/home_page.dart';
import 'package:presentation/screen/overview/overview_page.dart';
import 'package:presentation/screen/tournaments/tournaments_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart';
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
    ]
  ),
  (
    'CÂU LẠC BỘ',
    [
      (AppPage.athletes, Icons.people_outline_rounded, 'Hồ sơ võ sinh'),
      (AppPage.documents, Icons.folder_copy_outlined, 'Văn bản'),
    ]
  ),
  (
    'QUẢN TRỊ',
    [(AppPage.admin, Icons.settings_outlined, 'Quản trị viên')]
  ),
];

/// Sidebar (wide) or app bar + drawer (narrow) around the current page.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  Widget _page(AppPage page) => switch (page) {
        AppPage.home => const HomePage(),
        AppPage.overview => const OverviewPage(),
        AppPage.athletes => const AthletesPage(),
        AppPage.tournaments => const TournamentsPage(),
        AppPage.exams => const ExamsPage(),
        AppPage.documents => const DocumentsPage(),
        AppPage.admin => const AdminPage(),
      };

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final body = KeyedSubtree(key: ValueKey(state.page), child: _page(state.page));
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
          const _Logo(size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Text('LIÊN ĐOÀN KARATE LÂM ĐỒNG', style: AppTextStyle.brand, overflow: TextOverflow.ellipsis),
          ),
        ]),
        actions: [
          if (state.hasDataAccess)
            PopupMenuButton<String>(
              tooltip: 'Tài khoản',
              icon: const Icon(Icons.account_circle_outlined),
              onSelected: (_) => _signOut(state),
              itemBuilder: (_) => [
                PopupMenuItem(enabled: false, child: Text(state.sessionLabel, style: AppTextStyle.small)),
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

class _Logo extends StatelessWidget {
  final double size;

  const _Logo({required this.size});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: UIColor.white,
          borderRadius: BorderRadius.circular(size * 0.3),
          border: Border.all(color: UIColor.brandRing, width: 2),
        ),
        padding: const EdgeInsets.all(2),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.25),
          child: Image.asset('assets/images/logo.png', fit: BoxFit.contain),
        ),
      );
}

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

    final column = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 24),
        child: Row(children: [
          const _Logo(size: 43),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('LIÊN ĐOÀN KARATE\nLÂM ĐỒNG', style: AppTextStyle.brand),
              const SizedBox(height: 3),
              Text('Hồ sơ võ sinh & vận động viên', style: AppTextStyle.brandSub),
            ]),
          ),
        ]),
      ),
      const Divider(height: 1, color: UIColor.sidebarLine),
      for (final (group, items) in _navGroups) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
          child: Text(group, style: AppTextStyle.navLabel),
        ),
        for (final (page, icon, label) in items)
          _NavLink(icon: icon, label: label, active: state.page == page, onTap: () => open(page)),
      ],
      const Spacer(),
      const SizedBox(height: 20),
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
            label: Text('Đăng nhập · Đăng ký HLV', style: AppTextStyle.nav.copyWith(color: UIColor.white)),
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
        child: Text('Hồ sơ võ sinh và vận động viên\nLiên đoàn Karate Lâm Đồng', style: AppTextStyle.sideFooter),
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
