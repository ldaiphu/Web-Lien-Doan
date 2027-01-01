
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_content.dart';
import 'package:presentation/screen/admin/site_status.dart';
import 'package:presentation/screen/admin/admin_events.dart';
import 'package:presentation/screen/admin/admin_todo.dart';
import 'package:presentation/screen/admin/appearance_admin.dart';
import 'package:presentation/screen/admin/audit_admin.dart';
import 'package:presentation/screen/admin/board_admin.dart';
import 'package:presentation/screen/admin/clubs_admin.dart';
import 'package:presentation/screen/admin/finance_admin.dart';
import 'package:presentation/screen/admin/web_fees_admin.dart';
import 'package:presentation/screen/admin/forms_admin.dart';
import 'package:presentation/screen/admin/head_clubs_admin.dart';
import 'package:presentation/screen/admin/tournament_admin.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Federation workspace in tabs; each tab needs its own right (master sees every tab).
class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final _tabBar = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.restoring) return const Center(child: CircularProgressIndicator());
    const header = AppPageHeader(eyebrow: 'Liên đoàn Karate tỉnh Lâm Đồng', title: 'Quản trị viên');
    if (state.isClub) {
      return PageBody(children: [
        header,
        const SizedBox(height: 24),
        AppPanel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const AppIconBadge(Icons.lock_outline_rounded, red: true, size: 44),
            const SizedBox(height: 12),
            Text('Trang dành cho cán bộ liên đoàn', style: AppTextStyle.h3),
            const SizedBox(height: 6),
            Text(
              'Bạn đang đăng nhập với ${state.sessionLabel}. Đăng xuất để đăng nhập bằng tài khoản liên đoàn.',
              style: AppTextStyle.muted,
            ),
            const SizedBox(height: 14),
            AppOutlineButton(
              label: 'Đăng xuất',
              icon: Icons.logout_rounded,
              onPressed: () => state.isCoach ? state.signOut() : state.releaseClub(),
            ),
          ]),
        ),
      ]);
    }
    if (!state.isStaff) {
      return const PageBody(children: [
        header,
        SizedBox(height: 24),
        AccessGate(
          staffOnly: true,
          message: 'Đăng nhập bằng tài khoản liên đoàn để quản lý câu lạc bộ, giải đấu, thi thăng đai, tin tức và xuất dữ liệu.',
        ),
      ]);
    }
    // The president (chủ tịch) sees every tab read-only.
    final president = state.isPresident;
    final tabs = <(IconData, String, Widget)>[
      if (state.canManageClubs || president || state.canViewClubPeople)
        // Trưởng CLB with their clubs, club accounts and tournament accounts, one at a time (kế toán and tổng thư ký:
        // the Trưởng CLB only).
        (Icons.groups_outlined, kAdminTabClubs, const ClubsAdmin()),
      if (state.canViewHeadClubs) (Icons.verified_user_outlined, kAdminTabHeads, const HeadClubsAdmin()),
      if (state.canManageBoard) (Icons.diversity_3_outlined, 'Ban chấp hành', const BoardAdmin()),
      if (state.isMaster) (Icons.palette_outlined, 'Giao diện & Zalo', const AppearanceAdmin()),
      // Masters and the thư ký giải, or staff granted at least one tournament (the president too).
      // The office sees every tournament for its fees; the entries only of those it was granted.
      if (state.hasTournamentAccess || state.canConfirmExamFees)
        (
          Icons.emoji_events_outlined,
          kAdminTabTournaments,
          Column(children: [
            const TournamentsAdmin(),
            if (state.hasTournamentAccess) ...const [SizedBox(height: 18), RegistrationsAdmin()],
          ]),
        ),
      if (state.canManageExams || president) (Icons.workspace_premium_outlined, kAdminTabExams, const ExamsAdmin()),
      if (state.canViewForms) (Icons.description_outlined, 'Biểu mẫu', const FormsAdmin()),
      if (state.canViewFinance) (Icons.account_balance_wallet_outlined, 'Thu chi', const FinanceAdmin()),
      if (state.isMaster) (Icons.qr_code_2_rounded, kAdminTabWebFees, const WebFeesAdmin()),
      if (state.canManageNews) (Icons.campaign_outlined, 'Tin tức', const NewsAdmin()),
      if (state.canExport) (Icons.file_download_outlined, kAdminTabExports, const ExportAdmin()),
      if (state.canViewAccounts) (Icons.manage_accounts_outlined, 'Tài khoản quản trị', const StaffAdmin()),
      if (state.isMaster) (Icons.history_rounded, 'Nhật ký', const AuditAdmin()),
    ];
    if (tabs.isEmpty) {
      return PageBody(children: [
        header,
        const SizedBox(height: 24),
        AppPanel(
          child: AppEmptyState(
            icon: Icons.lock_outline_rounded,
            title: 'Không có mục quản trị',
            message: '${state.sessionLabel}: ${state.staffRole?.description ?? ''}.',
          ),
        ),
      ]);
    }
    // the tab is part of the address: a reload stays on it, and a notification can open another
    final picked = tabs.indexWhere((t) => adminTabSlug(t.$2) == state.adminTab);
    final tab = picked < 0 ? 0 : picked;
    if (state.takeScrollTarget(AppState.adminTabsSection)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _tabBar.currentContext;
        if (mounted && target != null) {
          Scrollable.ensureVisible(target, alignment: 0.04, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
        }
      });
    }
    return PageBody(children: [
      AppPageHeader(
        eyebrow: 'Liên đoàn Karate tỉnh Lâm Đồng',
        title: 'Quản trị viên',
        subtitle: '${state.sessionLabel} — ${state.staffRole?.description ?? ''}',
        trailing: AppOutlineButton(label: 'Đăng xuất', icon: Icons.logout_rounded, onPressed: state.signOut),
      ),
      const SizedBox(height: 20),
      // what waits for this staff member, each opening its window, or its tab scrolled into view
      AdminTodoPanel(onOpen: (label) {
        if (tabs.any((t) => t.$2 == label)) state.openAdminTab(label);
      }),
      if (followsAdminTodos(state)) const SizedBox(height: 18),
      if (state.isMaster) ...[const SiteStatusPanel(), const SizedBox(height: 18)],
      // every tab in sight: they wrap onto more lines instead of scrolling sideways
      KeyedSubtree(key: _tabBar, child: Container(
        key: const ValueKey('admin-tabs'),
        width: double.infinity,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(12)),
        child: Wrap(spacing: 2, runSpacing: 2, children: [
          for (final (i, (icon, label, _)) in tabs.indexed)
            Material(
              key: ValueKey('admin-tab:$label'),
              color: i == tab ? UIColor.white : UIColor.transparent,
              elevation: i == tab ? 1 : 0,
              shadowColor: UIColor.shadow,
              borderRadius: BorderRadius.circular(9),
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () => state.pickAdminTab(label),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: isPhone(context) ? 11 : 14, vertical: isPhone(context) ? 9 : 10),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 17, color: i == tab ? UIColor.red : UIColor.iconMuted),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(label, style: AppTextStyle.label.copyWith(color: i == tab ? UIColor.ink : UIColor.textMuted)),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      )),
      const SizedBox(height: 18),
      KeyedSubtree(key: ValueKey(tabs[tab].$2), child: tabs[tab].$3),
    ]);
  }
}
