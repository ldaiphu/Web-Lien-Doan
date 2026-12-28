import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_content.dart' show showResetPasswordDialog;
import 'package:presentation/screen/admin/admin_list.dart';
import 'package:presentation/screen/admin/club_people_admin.dart';
import 'package:presentation/screen/admin/club_progress_admin.dart';
import 'package:presentation/screen/admin/notice_dialog.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:presentation/widgets/officials_export_dialog.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// "CLB & tài khoản": the Trưởng CLB with their clubs, how far each club has come, the club accounts
/// and the tournament accounts, one at a time behind a switch at the top. Kế toán and tổng thư ký
/// see only the first two.
class ClubsAdmin extends StatefulWidget {
  const ClubsAdmin({super.key});

  @override
  State<ClubsAdmin> createState() => _ClubsAdminState();
}

enum _ClubsView { heads, progress, accounts, tournament }

class _ClubsAdminState extends State<ClubsAdmin> {
  _ClubsView _view = _ClubsView.heads;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // The president (chủ tịch) sees the accounts read-only.
    final accounts = state.canManageClubs || state.isPresident;
    final heads = state.clubPeople.where((p) => p.isHead).length;
    final views = [
      if (state.canViewClubPeople) (_ClubsView.heads, Icons.verified_user_outlined, 'Trưởng CLB & CLB ($heads)'),
      if (state.canViewClubPeople) (_ClubsView.progress, Icons.checklist_rounded, 'Tiến độ CLB'),
      if (accounts) (_ClubsView.accounts, Icons.badge_outlined, 'Tài khoản CLB (${state.coaches.where((c) => c.fullAccess).length})'),
      if (accounts)
        (_ClubsView.tournament, Icons.emoji_events_outlined, 'Tài khoản thi đấu (${state.coaches.where((c) => !c.fullAccess).length})'),
    ];
    if (views.isEmpty) return const SizedBox();
    final view = views.any((v) => v.$1 == _view) ? _view : views.first.$1;
    // club officials with chosen columns (brief "điều chỉnh lần 5"), for whoever reads the profiles
    final export = state.canViewProfiles
        ? AppOutlineButton(
            key: const ValueKey('clubs-officials-export'),
            label: 'Xuất danh sách cán bộ CLB',
            icon: Icons.badge_outlined,
            onPressed: () => showOfficialsExportDialog(context),
          )
        : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        // a white box, readable on any page colour; on phones the choices wrap instead of hiding the last
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: UIColor.white,
            border: Border.all(color: UIColor.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Wrap(spacing: 2, runSpacing: 2, children: [
            for (final (v, icon, label) in views)
              Material(
                key: ValueKey('clubs-view:${v.name}'),
                color: v == view ? UIColor.ink : UIColor.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => setState(() => _view = v),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 16, color: v == view ? UIColor.white : UIColor.iconMuted),
                      const SizedBox(width: 7),
                      Text(label, style: AppTextStyle.label.copyWith(color: v == view ? UIColor.white : UIColor.textLabel)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        if (state.isMaster)
          AppOutlineButton(
            key: const ValueKey('clubs-notice'),
            label: 'Gửi thông báo',
            icon: Icons.campaign_outlined,
            onPressed: () => showNoticeDialog(context),
          ),
        ?export,
      ]),
      const SizedBox(height: 14),
      switch (view) {
        _ClubsView.heads => const ClubPeopleSection(),
        _ClubsView.progress => const ClubProgressSection(),
        _ClubsView.accounts => const _CoachesSection(),
        _ClubsView.tournament => const _TournamentAccountsSection(),
      },
    ]);
  }
}

// ------------------------------------------------------------------ club accounts

enum _AccountFilter { all, heads, noClub, noProfile, locked, vip }

class _CoachesSection extends StatefulWidget {
  const _CoachesSection();

  @override
  State<_CoachesSection> createState() => _CoachesSectionState();
}

class _CoachesSectionState extends State<_CoachesSection> {
  final _search = TextEditingController();
  final _listKey = GlobalKey();
  _AccountFilter _filter = _AccountFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static bool _fits(AppState state, Coach c, _AccountFilter f) => switch (f) {
        _AccountFilter.all => true,
        _AccountFilter.heads => c.position == MemberPosition.clubHead,
        _AccountFilter.noClub => c.clubId == null,
        _AccountFilter.noProfile => state.personById(c.userId)?.profileState.open ?? false,
        _AccountFilter.locked => !c.active,
        _AccountFilter.vip => state.vipOf(c.userId) != null,
      };

  static String _label(_AccountFilter f) => switch (f) {
        _AccountFilter.all => 'Tất cả',
        _AccountFilter.heads => 'Trưởng CLB',
        _AccountFilter.noClub => 'Chưa có câu lạc bộ',
        _AccountFilter.noProfile => 'Hồ sơ chưa xong',
        _AccountFilter.locked => 'Đã khóa',
        _AccountFilter.vip => 'VIP',
      };

  bool _matches(AppState state, Coach c) {
    final q = foldVietnamese(_search.text.trim());
    if (q.isEmpty) return true;
    return [c.fullName, loginName(c.email), _clubOf(state, c), ?c.phone].any((s) => foldVietnamese(s).contains(q));
  }

  Future<void> _remove(Coach c) async {
    final ok = await confirmDialog(
      context,
      title: 'Gỡ tài khoản',
      message: 'Gỡ ${c.fullName} (${loginName(c.email)}) (${_clubOf(AppScope.read(context), c)})? '
          'Tài khoản không còn truy cập dữ liệu câu lạc bộ. Hồ sơ thành viên vẫn được giữ.',
      confirmLabel: 'Gỡ',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).removeCoach(c.userId), success: 'Đã gỡ tài khoản.');
  }

  /// VIP of a Trưởng CLB ("Quản lý": attendance and tuition of their clubs), a month at a time.
  Future<void> _addVipMonth(Coach c, bool renew) => runWithFeedback(
        context,
        () => AppScope.read(context).setClubVip(c.userId, 1),
        success: renew ? 'Đã gia hạn VIP thêm 1 tháng cho ${c.fullName}.' : 'Đã kích hoạt VIP 1 tháng cho ${c.fullName}.',
      );

  Future<void> _endVip(Coach c) async {
    final ok = await confirmDialog(
      context,
      title: 'Hủy VIP',
      message: 'Hủy VIP của ${c.fullName}? Câu lạc bộ không mở được trang Quản lý nữa; dữ liệu điểm danh và học phí vẫn được giữ.',
      confirmLabel: 'Hủy VIP',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).setClubVip(c.userId, 0), success: 'Đã hủy VIP.');
  }

  Future<void> _toggleLock(Coach c) => runWithFeedback(
        context,
        () => AppScope.read(context).updateCoach(c.userId, active: !c.active),
        success: c.active ? 'Đã khóa tài khoản.' : 'Đã mở khóa tài khoản.',
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    int rank(Coach c) => c.fullAccess ? MemberPosition.values.indexOf(c.position ?? MemberPosition.coach) : 9;
    final coaches = [for (final c in state.coaches) if (c.fullAccess) c]..sort((a, b) {
        final c = compareVi(state.clubName(a.clubId), state.clubName(b.clubId));
        if (c != 0) return c;
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : compareVi(a.fullName, b.fullName);
      });
    final shown = coaches.where((c) => _fits(state, c, _filter) && _matches(state, c)).toList();
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Tài khoản câu lạc bộ',
          note: state.isMaster
              ? '${coaches.length} tài khoản Trưởng CLB, HLV và trợ giảng. HLV và trợ giảng do Trưởng CLB tạo trong "Câu lạc bộ của tôi". '
                  '"Sửa": họ tên, số điện thoại, chức vụ, câu lạc bộ. Nút ba chấm: hồ sơ, đặt lại mật khẩu khi người dùng quên '
                  '(mật khẩu không được lưu, chỉ hiển thị một lần), VIP của Trưởng CLB, khóa hoặc gỡ tài khoản.'
              : '${coaches.length} tài khoản · chế độ chỉ xem.',
        ),
        const SizedBox(height: 14),
        if (coaches.isEmpty)
          const AppEmptyState(
            icon: Icons.sports_martial_arts_rounded,
            title: 'Chưa có tài khoản nào',
            message: 'Thêm hồ sơ Trưởng CLB ở tab "Trưởng CLB & CLB" để họ tự đăng ký; Trưởng CLB tạo tài khoản HLV và trợ giảng.',
          )
        else ...[
          AdminListTools<_AccountFilter>(
            key: _listKey,
            search: _search,
            hint: 'Tìm tên, tên đăng nhập, câu lạc bộ',
            filters: [for (final f in _AccountFilter.values) (f, _label(f), coaches.where((c) => _fits(state, c, f)).length)],
            selected: _filter,
            onFilter: (f) => setState(() => _filter = f),
            onSearch: () => setState(() {}),
          ),
          const SizedBox(height: 4),
          if (shown.isEmpty)
            Padding(padding: const EdgeInsets.only(top: 12), child: Text('Không có tài khoản phù hợp.', style: AppTextStyle.muted))
          else
            PagedItems<Coach>(
              // another filter or search starts on the first page
              key: ValueKey('club-accounts|${_filter.name}|${_search.text.trim()}'),
              id: 'club-accounts',
              unit: 'tài khoản',
              items: shown,
              perPage: 10,
              // the next page starts at its top, not where the page numbers were
              onPage: (_) {
                if (_listKey.currentContext case final top?) Scrollable.ensureVisible(top);
              },
              builder: (rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final c in rows) _accountRow(state, c),
              ]),
            ),
        ],
      ]),
    );
  }

  Widget _accountRow(AppState state, Coach c) {
    final until = state.vipOf(c.userId);
    final head = c.position == MemberPosition.clubHead;
    final person = state.personById(c.userId);
    return AdminListRow(
      key: ValueKey('account-row:${c.userId}'),
      info: Row(children: [
        AppIconBadge(Icons.sports_martial_arts_rounded, red: !c.active, size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(c.fullName, style: AppTextStyle.bodyStrong),
              AppPill(c.accountLabel),
              if (person != null && person.profileState.open) AppPill(person.profileState.label, red: true),
            ]),
            Text(['Đăng nhập: ${loginName(c.email)}', ?c.phone, ?c.contactEmail].join(' · '), style: AppTextStyle.small),
            Text('${_clubOf(state, c)} · đăng nhập gần nhất ${formatDateTime(c.lastSignInAt)}', style: AppTextStyle.small),
          ]),
        ),
      ]),
      actions: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        c.active ? const AppPill('Đang hoạt động') : const AppPill('Đã khóa', red: true),
        if (until != null) AppPill('VIP đến ${formatDate(until.toLocal())}'),
        if (state.isMaster) ...[
          AppOutlineButton(
            label: 'Sửa',
            icon: Icons.edit_outlined,
            compact: true,
            onPressed: () => showDialog(context: context, builder: (_) => _AccountDialog(account: c)),
          ),
          AdminMoreMenu(
            key: ValueKey('account-menu:${c.userId}'),
            items: [
              if (person?.profile != null) ('Hồ sơ', Icons.badge_outlined, () => showPersonProfileDialog(context, person!), false),
              (
                'Đặt lại mật khẩu',
                Icons.key_outlined,
                () => showResetPasswordDialog(context, userId: c.userId, login: loginName(c.email), name: c.fullName, phone: c.phone),
                false,
              ),
              if (head)
                (
                  until == null ? 'Kích hoạt VIP 1 tháng' : 'Gia hạn VIP 1 tháng',
                  Icons.workspace_premium_outlined,
                  () => _addVipMonth(c, until != null),
                  false,
                ),
              if (head && until != null) ('Hủy VIP', Icons.remove_circle_outline_rounded, () => _endVip(c), true),
              (
                c.active ? 'Khóa tài khoản' : 'Mở khóa tài khoản',
                c.active ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
                () => _toggleLock(c),
                false,
              ),
              ('Gỡ khỏi câu lạc bộ', Icons.person_remove_outlined, () => _remove(c), true),
            ],
          ),
        ],
      ]),
    );
  }
}

/// Edits a club account: name, phone, position (club code accounts) and club.
class _AccountDialog extends StatefulWidget {
  final Coach account;

  const _AccountDialog({required this.account});

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.account.fullName);
  late final _phone = TextEditingController(text: widget.account.phone);
  late MemberPosition? _position = widget.account.position ?? (widget.account.fullAccess ? MemberPosition.coach : null);
  late String? _clubId = widget.account.clubId;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final a = widget.account;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AppScope.read(context).updateCoach(
        a.userId,
        fullName: _name.text.trim() == a.fullName ? null : _name.text.trim(),
        phone: _phone.text.trim() == (a.phone ?? '') ? null : _phone.text.trim(),
        position: _position == a.position ? null : _position,
        clubId: _clubId == a.clubId ? null : _clubId,
      );
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã cập nhật tài khoản.')));
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final a = widget.account;
    return AppDialog(
      title: 'Sửa tài khoản',
      subtitle: 'Đăng nhập: ${loginName(a.email)} · ${a.accountLabel}',
      maxWidth: 560,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormRow(children: [
            AppTextField(
              label: 'Họ và tên *',
              controller: _name,
              maxLength: 120,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null,
            ),
            AppTextField(label: 'Số điện thoại', controller: _phone, maxLength: 20, keyboardType: TextInputType.phone),
          ]),
          const SizedBox(height: 16),
          FormRow(children: [
            if (a.fullAccess)
              AppDropdown<MemberPosition>(
                label: 'Chức vụ',
                value: _position,
                items: [for (final p in MemberPosition.accountPositions) (p, p.label)],
                onChanged: (v) => setState(() => _position = v),
              ),
            AppDropdown<String?>(
              label: 'Câu lạc bộ',
              value: _clubId,
              items: [if (a.clubId == null) (null, 'Chưa có câu lạc bộ'), for (final c in state.clubs) if (!c.guest) (c.id, c.label)],
              onChanged: (v) => setState(() => _clubId = v ?? _clubId),
            ),
          ]),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(label: 'Lưu', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}

String _clubOf(AppState state, Coach c) => c.clubId == null ? 'Chưa có câu lạc bộ' : state.clubName(c.clubId);

// ------------------------------------------------------------------ tournament accounts

/// Accounts that only register for tournaments (a club's tournament code, or a unit outside the
/// federation without a code), listed by tournament on their own.
class _TournamentAccountsSection extends StatefulWidget {
  const _TournamentAccountsSection();

  @override
  State<_TournamentAccountsSection> createState() => _TournamentAccountsSectionState();
}

class _TournamentAccountsSectionState extends State<_TournamentAccountsSection> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(AppState state, Coach c) {
    final q = foldVietnamese(_search.text.trim());
    if (q.isEmpty) return true;
    return [c.fullName, loginName(c.email), state.clubName(c.clubId), ?c.phone].any((s) => foldVietnamese(s).contains(q));
  }

  Future<void> _remove(Coach c) async {
    final ok = await confirmDialog(
      context,
      title: 'Gỡ tài khoản',
      message: 'Gỡ tài khoản giải đấu ${c.fullName} (${loginName(c.email)})? Đăng ký đã gửi vẫn được giữ.',
      confirmLabel: 'Gỡ',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).removeCoach(c.userId), success: 'Đã gỡ tài khoản.');
  }

  Future<void> _toggleLock(Coach c) => runWithFeedback(
        context,
        () => AppScope.read(context).updateCoach(c.userId, active: !c.active),
        success: c.active ? 'Đã khóa tài khoản.' : 'Đã mở khóa tài khoản.',
      );

  Widget _row(AppState state, Coach c) {
    final club = state.clubById(c.clubId);
    return AdminListRow(
      key: ValueKey('tournament-account:${c.userId}'),
      info: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(c.fullName, style: AppTextStyle.bodyStrong),
          if (club?.guest ?? false) const AppPill('Đơn vị ngoài LĐ', red: true),
          if (!c.active) const AppPill('Đã khóa', red: true),
        ]),
        Text(
          [state.unitName(c.tournamentId, c.clubId), 'đăng nhập: ${loginName(c.email)}', ?c.phone].join(' · '),
          style: AppTextStyle.small,
        ),
        Text('Tạo ${formatDate(c.createdAt?.toLocal())} · đăng nhập gần nhất ${formatDateTime(c.lastSignInAt)}', style: AppTextStyle.small),
      ]),
      actions: !state.isMaster
          ? const SizedBox()
          : AdminMoreMenu(
              key: ValueKey('tournament-account-menu:${c.userId}'),
              items: [
                (
                  'Đặt lại mật khẩu',
                  Icons.key_outlined,
                  () => showResetPasswordDialog(context, userId: c.userId, login: loginName(c.email), name: c.fullName, phone: c.phone),
                  false,
                ),
                (
                  c.active ? 'Khóa tài khoản' : 'Mở khóa tài khoản',
                  c.active ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
                  () => _toggleLock(c),
                  false,
                ),
                ('Gỡ tài khoản', Icons.person_remove_outlined, () => _remove(c), true),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = [for (final c in state.coaches) if (!c.fullAccess) c];
    final groups = <String?, List<Coach>>{};
    for (final c in all) {
      if (_matches(state, c)) groups.putIfAbsent(c.tournamentId, () => []).add(c);
    }
    // newest tournaments first (the order of the "Giải đấu" page), older accounts without one last
    final order = {for (final (i, t) in state.tournaments.indexed) t.id: i};
    final keys = groups.keys.toList()..sort((a, b) => (order[a] ?? 1 << 20).compareTo(order[b] ?? 1 << 20));
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Tài khoản thi đấu',
          note: '${all.length} tài khoản chỉ dùng trang Giải đấu, xếp theo giải. Tài khoản của đơn vị ngoài liên đoàn (và '
              'tài khoản tạo bằng mã giải trước đây) tự xóa 7 ngày sau khi giải kết thúc.',
        ),
        const SizedBox(height: 12),
        if (all.isEmpty)
          Text('Chưa có tài khoản thi đấu nào.', style: AppTextStyle.muted)
        else ...[
          SizedBox(
            width: isPhone(context) ? double.infinity : 300,
            child: AppTextField(
              controller: _search,
              hint: 'Tìm tên, tên đăng nhập, đơn vị',
              prefixIcon: Icons.search_rounded,
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (keys.isEmpty)
            Padding(padding: const EdgeInsets.only(top: 12), child: Text('Không có tài khoản phù hợp.', style: AppTextStyle.muted)),
          for (final k in keys) ...[
            const SizedBox(height: 16),
            Row(children: [
              const Icon(Icons.emoji_events_outlined, size: 17, color: UIColor.iconMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${k == null ? 'Không gắn giải (tài khoản tạo trước tháng 12/2026)' : (state.tournamentById(k)?.name ?? 'Giải đã xóa')} '
                  '(${groups[k]!.length})',
                  style: AppTextStyle.h3,
                ),
              ),
            ]),
            for (final c in groups[k]!..sort((a, b) => compareVi(state.unitName(k, a.clubId), state.unitName(k, b.clubId))))
              _row(state, c),
          ],
        ],
      ]),
    );
  }
}
