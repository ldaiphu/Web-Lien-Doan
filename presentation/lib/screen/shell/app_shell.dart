import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_page.dart';
import 'package:presentation/screen/athletes/athletes_page.dart';
import 'package:presentation/screen/home/home_page.dart';
import 'package:presentation/screen/overview/overview_page.dart';
import 'package:presentation/screen/tournaments/tournaments_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

const _navItems = [
  (AppPage.home, Icons.home_outlined, 'Trang chủ'),
  (AppPage.overview, Icons.grid_view_outlined, 'Tổng quan'),
  (AppPage.athletes, Icons.people_outline_rounded, 'Hồ sơ'),
  (AppPage.tournaments, Icons.emoji_events_outlined, 'Giải đấu'),
  (AppPage.admin, Icons.settings_outlined, 'Quản trị viên'),
];

/// Sidebar (wide) or app bar + drawer (narrow) around the current page.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  Widget _page(AppPage page) => switch (page) {
        AppPage.home => const HomePage(),
        AppPage.overview => const OverviewPage(),
        AppPage.athletes => const AthletesPage(),
        AppPage.tournaments => const TournamentsPage(),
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
    return Container(
      color: UIColor.sidebar,
      padding: const EdgeInsets.fromLTRB(18, 28, 18, 24),
      child: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 30),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 30, 12, 12),
            child: Text('HỒ SƠ', style: AppTextStyle.navLabel),
          ),
          for (final (page, icon, label) in _navItems)
            _NavLink(
              icon: icon,
              label: label,
              active: state.page == page,
              onTap: () {
                state.go(page);
                if (inDrawer) Navigator.of(context).pop();
              },
            ),
          const Spacer(),
          if (state.hasDataAccess) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
              child: Row(children: [
                Icon(state.isAdmin ? Icons.admin_panel_settings_outlined : Icons.verified_user_outlined,
                    size: 15, color: UIColor.sidebarMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    state.isAdmin ? 'Quản trị: ${state.session.email ?? ''}' : state.session.club!.clubName,
                    style: AppTextStyle.brandSub,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ]),
            ),
          ],
          const Divider(height: 1, color: UIColor.sidebarLine),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 18, 12, 0),
            child: Text('Hồ sơ võ sinh và vận động viên\nLiên đoàn Karate Lâm Đồng', style: AppTextStyle.sideFooter),
          ),
        ]),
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
