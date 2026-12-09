import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_content.dart';
import 'package:presentation/screen/admin/admin_events.dart';
import 'package:presentation/screen/admin/appearance_admin.dart';
import 'package:presentation/screen/admin/board_admin.dart';
import 'package:presentation/screen/admin/head_clubs_admin.dart';
import 'package:presentation/screen/admin/head_records_admin.dart';
import 'package:presentation/screen/admin/tournament_admin.dart';
import 'package:presentation/screen/contact/contact_dialogs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Federation workspace in tabs; each tab needs its own right (master sees every tab).
class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  int _tab = 0;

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
      if (state.canManageClubs || president || state.canViewHeadRecords)
        (
          Icons.groups_outlined,
          'CLB & tài khoản',
          Column(children: [
            // Kế toán and tổng thư ký see only the roster of club heads.
            if (state.canManageClubs || president) ...const [_ClubsSection(), SizedBox(height: 18)],
            if (state.canViewHeadRecords) ...const [HeadRosterSection(), SizedBox(height: 18)],
            if (state.canManageClubs || president) const _CoachesSection(),
          ]),
        ),
      if (state.canViewHeadClubs) (Icons.verified_user_outlined, 'Xác thực Trưởng CLB', const HeadClubsAdmin()),
      if (state.canManageBoard) (Icons.diversity_3_outlined, 'Ban chấp hành', const BoardAdmin()),
      if (state.isMaster) (Icons.palette_outlined, 'Giao diện & Zalo', const AppearanceAdmin()),
      // Masters and the thư ký giải, or staff granted at least one tournament (the president too).
      if (state.hasTournamentAccess)
        (Icons.emoji_events_outlined, 'Giải đấu', const Column(children: [TournamentsAdmin(), SizedBox(height: 18), RegistrationsAdmin()])),
      if (state.canManageExams || president) (Icons.workspace_premium_outlined, 'Thi thăng đai', const ExamsAdmin()),
      if (state.canManageNews) (Icons.campaign_outlined, 'Tin tức', const NewsAdmin()),
      if (state.canExport) (Icons.file_download_outlined, 'Xuất dữ liệu', const ExportAdmin()),
      if (state.canViewAccounts) (Icons.manage_accounts_outlined, 'Tài khoản quản trị', const StaffAdmin()),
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
    final tab = _tab.clamp(0, tabs.length - 1);
    return PageBody(children: [
      AppPageHeader(
        eyebrow: 'Liên đoàn Karate tỉnh Lâm Đồng',
        title: 'Quản trị viên',
        subtitle: '${state.sessionLabel} — ${state.staffRole?.description ?? ''}',
        trailing: AppOutlineButton(label: 'Đăng xuất', icon: Icons.logout_rounded, onPressed: state.signOut),
      ),
      const SizedBox(height: 20),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            for (final (i, (icon, label, _)) in tabs.indexed)
              Material(
                color: i == tab ? UIColor.white : UIColor.transparent,
                elevation: i == tab ? 1 : 0,
                shadowColor: UIColor.shadow,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => setState(() => _tab = i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(children: [
                      Icon(icon, size: 17, color: i == tab ? UIColor.red : UIColor.iconMuted),
                      const SizedBox(width: 7),
                      Text(label, style: AppTextStyle.label.copyWith(color: i == tab ? UIColor.ink : UIColor.textMuted)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 18),
      KeyedSubtree(key: ValueKey(tabs[tab].$2), child: tabs[tab].$3),
    ]);
  }
}

// ------------------------------------------------------------------ clubs & codes

class _ClubsSection extends StatefulWidget {
  const _ClubsSection();

  @override
  State<_ClubsSection> createState() => _ClubsSectionState();
}

class _ClubsSectionState extends State<_ClubsSection> {
  final _newClub = TextEditingController();
  final _code = TextEditingController();
  final _expiry = TextEditingController();
  String? _clubId;

  /// false: club code (up to 3 accounts: trưởng CLB, HLV, trợ giảng); true: tournament-only code.
  bool _tournamentCode = false;
  bool _adding = false;
  bool _savingCode = false;

  @override
  void dispose() {
    _newClub.dispose();
    _code.dispose();
    _expiry.dispose();
    super.dispose();
  }

  static String _randomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
  }

  Future<void> _addClub() async {
    final name = _newClub.text.trim();
    if (name.isEmpty) return;
    setState(() => _adding = true);
    final ok = await runWithFeedback(context, () => AppScope.read(context).createClub(name), success: 'Đã thêm câu lạc bộ $name.');
    if (ok) _newClub.clear();
    if (mounted) setState(() => _adding = false);
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
      initialDate: parseDate(_expiry.text) ?? now.add(const Duration(days: 30)),
    );
    if (d != null) setState(() => _expiry.text = formatDate(d));
  }

  Future<void> _saveCode() async {
    final messenger = ScaffoldMessenger.of(context);
    final code = _code.text.trim();
    final date = parseDate(_expiry.text);
    String? error;
    if (_clubId == null) {
      error = 'Chọn câu lạc bộ.';
    } else if (code.length < 6) {
      error = 'Mã xác nhận cần ít nhất 6 ký tự.';
    } else if (date == null) {
      error = 'Ngày hết hạn không hợp lệ (dd/mm/yyyy).';
    }
    // Valid until the end of the chosen day.
    final expires = date == null ? null : DateTime(date.year, date.month, date.day, 23, 59, 59);
    if (error == null && !expires!.isAfter(DateTime.now())) error = 'Ngày hết hạn phải ở tương lai.';
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error), backgroundColor: UIColor.redText));
      return;
    }
    setState(() => _savingCode = true);
    final state = AppScope.read(context);
    final name = state.clubName(_clubId);
    final ok = await runWithFeedback(
      context,
      () => _tournamentCode ? state.setTournamentCode(_clubId!, code, expires!) : state.setClubCode(_clubId!, code, expires!),
      success: _tournamentCode ? 'Đã cập nhật mã giải đấu cho $name.' : 'Đã cập nhật mã câu lạc bộ cho $name.',
    );
    if (ok) _code.clear();
    if (mounted) setState(() => _savingCode = false);
  }

  void _editCode(Club c, bool tournament) {
    final code = tournament ? c.tournamentCode : c.accessCode;
    final expires = tournament ? c.tournamentCodeExpiresAt : c.codeExpiresAt;
    setState(() {
      _clubId = c.id;
      _tournamentCode = tournament;
      _code.text = code ?? _randomCode();
      _expiry.text = formatDate((expires ?? DateTime.now().add(const Duration(days: 30))).toLocal());
    });
  }

  Future<void> _rename(Club c) async {
    final controller = TextEditingController(text: c.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AppDialog(
        title: 'Sửa tên câu lạc bộ',
        maxWidth: 460,
        body: AppTextField(label: 'Tên câu lạc bộ', controller: controller, maxLength: 120),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(ctx).pop()),
          AppButton(label: 'Lưu tên', onPressed: () => Navigator.of(ctx).pop(controller.text.trim())),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || name == c.name || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).renameClub(c.id, name), success: 'Đã sửa tên câu lạc bộ.');
  }

  Future<void> _revoke(Club c, bool tournament) async {
    final ok = await confirmDialog(
      context,
      title: tournament ? 'Thu hồi mã giải đấu' : 'Thu hồi mã câu lạc bộ',
      message: 'Thu hồi ${tournament ? 'mã giải đấu' : 'mã câu lạc bộ'} của ${c.name}? '
          'Không tạo thêm tài khoản bằng mã này được nữa; tài khoản đã tạo vẫn giữ nguyên.',
      confirmLabel: 'Thu hồi',
    );
    if (!ok || !mounted) return;
    final state = AppScope.read(context);
    await runWithFeedback(
      context,
      () => tournament ? state.revokeTournamentCode(c.id) : state.revokeClubCode(c.id),
      success: 'Đã thu hồi mã.',
    );
  }

  Future<void> _delete(Club c) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa câu lạc bộ',
      message: 'Xóa ${c.name}? Chỉ xóa được khi câu lạc bộ chưa có hồ sơ hoặc đăng ký nào.',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteClub(c.id), success: 'Đã xóa câu lạc bộ.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final phone = isPhone(context);
    if (!state.canManageClubs) {
      return AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(title: 'Câu lạc bộ', note: '${state.clubs.length} câu lạc bộ · chế độ chỉ xem'),
          const SizedBox(height: 6),
          for (final c in state.clubs) _ClubRow(club: c),
        ]),
      );
    }
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const AppSectionHeader(
          title: 'Câu lạc bộ & mã đăng ký',
          note: 'Mã câu lạc bộ: tạo được 3 tài khoản (Trưởng CLB, HLV, Trợ giảng) dùng mọi trang của câu lạc bộ. '
              'Mã giải đấu: chỉ tạo tài khoản đăng ký thi đấu ở trang Giải đấu. Đổi mã hoặc thu hồi không ảnh hưởng tài khoản đã tạo.',
        ),
        const SizedBox(height: 18),
        FormRow(children: [
          AppTextField(label: 'Tên câu lạc bộ mới', controller: _newClub, maxLength: 120, onSubmitted: (_) => _addClub()),
          Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: EdgeInsets.only(top: phone ? 0 : 19),
              child: AppOutlineButton(label: 'Thêm câu lạc bộ', icon: Icons.add_rounded, loading: _adding, onPressed: _addClub),
            ),
          ),
        ]),
        const SizedBox(height: 18),
        const Divider(height: 1, color: UIColor.line),
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.groups_outlined, size: 18), label: Text('Mã câu lạc bộ (3 tài khoản)')),
              ButtonSegment(value: true, icon: Icon(Icons.emoji_events_outlined, size: 18), label: Text('Mã giải đấu')),
            ],
            selected: {_tournamentCode},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _tournamentCode = v.first),
          ),
        ),
        const SizedBox(height: 14),
        FormRow(children: [
          AppDropdown<String>(
            label: 'Câu lạc bộ',
            value: _clubId,
            hint: 'Chọn câu lạc bộ',
            // Guest units sign up without codes.
            items: [for (final c in state.clubs) if (!c.guest) (c.id, c.name)],
            onChanged: (v) => setState(() => _clubId = v),
          ),
          AppField(
            label: 'Mã xác nhận',
            child: Row(children: [
              Expanded(child: AppTextField(controller: _code, maxLength: 64, hint: 'Ít nhất 6 ký tự')),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Tạo mã ngẫu nhiên',
                child: AppOutlineButton(label: '', icon: Icons.casino_outlined, onPressed: () => setState(() => _code.text = _randomCode())),
              ),
            ]),
          ),
          AppField(
            label: 'Hết hạn (hết ngày)',
            child: TextFormField(
              controller: _expiry,
              style: AppTextStyle.input,
              decoration: appInputDecoration(hint: 'dd/mm/yyyy').copyWith(
                suffixIcon: IconButton(
                  icon: const Icon(Icons.calendar_month_outlined, size: 18, color: UIColor.iconMuted),
                  onPressed: _pickExpiry,
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            label: _tournamentCode ? 'Lưu mã giải đấu' : 'Lưu mã câu lạc bộ',
            icon: Icons.key_outlined,
            loading: _savingCode,
            onPressed: _saveCode,
          ),
        ),
        const SizedBox(height: 18),
        if (state.clubs.isEmpty)
          Text('Chưa có câu lạc bộ nào.', style: AppTextStyle.muted)
        else
          for (final c in state.clubs) _ClubRow(club: c, onCode: _editCode, onRename: _rename, onRevoke: _revoke, onDelete: _delete),
      ]),
    );
  }
}

class _ClubRow extends StatelessWidget {
  final Club club;

  /// Null (read-only list): no code lines and no actions.
  final void Function(Club club, bool tournament)? onCode;
  final ValueChanged<Club>? onRename;
  final void Function(Club club, bool tournament)? onRevoke;
  final ValueChanged<Club>? onDelete;

  const _ClubRow({required this.club, this.onCode, this.onRename, this.onRevoke, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = club;
    final contact = state.contactFor(c.id);
    Widget status(String? code, bool active, DateTime? expires) => code == null
        ? const AppPill('Chưa cấp', red: true)
        : active
            ? AppPill('Còn hạn đến ${formatDate(expires?.toLocal())}')
            : const AppPill('Đã hết hạn', red: true);
    Widget codeLine(String label, String? code, bool active, DateTime? expires) => Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('$label:', style: AppTextStyle.small),
            if (code != null) SelectableText(code, style: AppTextStyle.small.copyWith(fontWeight: FontWeight.w700)),
            status(code, active, expires),
          ],
        );
    final accounts = state.coaches.where((x) => x.clubId == c.id).toList();
    final full = accounts.where((x) => x.fullAccess).length;
    final guestOf = c.guest ? state.tournamentById(c.guestTournamentId) : null;
    final codes = onCode != null && !c.guest;
    return Container(
      margin: const EdgeInsets.only(top: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(c.name, style: AppTextStyle.bodyStrong),
              if (c.guest) const AppPill('Đơn vị ngoài LĐ', red: true),
            ]),
            Text(
              c.guest
                  ? '${state.athletes.where((a) => a.clubId == c.id).length} hồ sơ · ${accounts.length} tài khoản giải đấu'
                      ' · ${guestOf?.name ?? 'giải đã xóa'}'
                  : '${state.athletes.where((a) => a.clubId == c.id).length} hồ sơ · $full/3 tài khoản CLB'
                      '${accounts.length > full ? ' · ${accounts.length - full} tài khoản giải đấu' : ''}',
              style: AppTextStyle.small,
            ),
            if (contact != null && contact.hasContact)
              Text([?contact.phone, ?contact.address].join(' · '), style: AppTextStyle.small)
            else
              Text('Chưa có địa chỉ, số điện thoại trong danh bạ', style: AppTextStyle.small.copyWith(color: UIColor.warning)),
            if (codes) ...[
              const SizedBox(height: 5),
              codeLine('Mã CLB', c.accessCode, c.hasActiveCode, c.codeExpiresAt),
              const SizedBox(height: 4),
              codeLine('Mã giải đấu', c.tournamentCode, c.hasActiveTournamentCode, c.tournamentCodeExpiresAt),
            ],
          ]),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (codes) ...[
              AppOutlineButton(label: 'Mã CLB', icon: Icons.key_outlined, compact: true, onPressed: () => onCode!(c, false)),
              AppOutlineButton(label: 'Mã giải', icon: Icons.emoji_events_outlined, compact: true, onPressed: () => onCode!(c, true)),
            ],
            if (onRevoke != null && c.accessCode != null)
              AppOutlineButton(label: 'Thu hồi mã CLB', compact: true, onPressed: () => onRevoke!(c, false)),
            if (onRevoke != null && c.tournamentCode != null)
              AppOutlineButton(label: 'Thu hồi mã giải', compact: true, onPressed: () => onRevoke!(c, true)),
            if (onRename != null) AppOutlineButton(label: 'Đổi tên', compact: true, onPressed: () => onRename!(c)),
            if (contact != null)
              AppOutlineButton(
                label: 'Liên hệ',
                icon: Icons.contact_phone_outlined,
                compact: true,
                onPressed: () => showClubContactDialog(context, contact),
              ),
            if (onDelete != null) AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: () => onDelete!(c)),
          ]),
        ],
      ),
    );
  }
}


// ------------------------------------------------------------------ club accounts

class _CoachesSection extends StatelessWidget {
  const _CoachesSection();

  Future<void> _remove(BuildContext context, Coach c) async {
    final ok = await confirmDialog(
      context,
      title: 'Gỡ tài khoản',
      message: 'Gỡ ${c.fullName} (${loginName(c.email)}) khỏi ${AppScope.read(context).clubName(c.clubId)}? '
          'Tài khoản không còn truy cập dữ liệu câu lạc bộ. Hồ sơ thành viên vẫn được giữ.',
      confirmLabel: 'Gỡ',
    );
    if (!ok || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).removeCoach(c.userId), success: 'Đã gỡ tài khoản.');
  }

  /// VIP of a Trưởng CLB ("Quản lý": attendance and tuition of their clubs), a month at a time.
  List<Widget> _vipControls(BuildContext context, Coach c) {
    final state = AppScope.read(context);
    final until = AppScope.of(context).vipOf(c.userId);
    return [
      if (until != null) AppPill('VIP đến ${formatDate(until.toLocal())}'),
      AppOutlineButton(
        label: until == null ? 'Kích hoạt VIP 1 tháng' : 'Gia hạn VIP 1 tháng',
        icon: Icons.workspace_premium_outlined,
        compact: true,
        onPressed: () => runWithFeedback(
          context,
          () => state.setClubVip(c.userId, 1),
          success: until == null ? 'Đã kích hoạt VIP 1 tháng cho ${c.fullName}.' : 'Đã gia hạn VIP thêm 1 tháng cho ${c.fullName}.',
        ),
      ),
      if (until != null)
        AppOutlineButton(
          label: 'Hủy VIP',
          compact: true,
          danger: true,
          onPressed: () async {
            final ok = await confirmDialog(
              context,
              title: 'Hủy VIP',
              message: 'Hủy VIP của ${c.fullName}? Câu lạc bộ không mở được trang Quản lý nữa; dữ liệu điểm danh và học phí vẫn được giữ.',
              confirmLabel: 'Hủy VIP',
            );
            if (!ok || !context.mounted) return;
            await runWithFeedback(context, () => state.setClubVip(c.userId, 0), success: 'Đã hủy VIP.');
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    int rank(Coach c) => c.fullAccess ? MemberPosition.values.indexOf(c.position ?? MemberPosition.coach) : 9;
    final coaches = [...state.coaches]..sort((a, b) {
        final c = compareVi(state.clubName(a.clubId), state.clubName(b.clubId));
        if (c != 0) return c;
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : compareVi(a.fullName, b.fullName);
      });
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Tài khoản câu lạc bộ',
          note: state.isMaster
              ? '${coaches.length} tài khoản. Sửa họ tên, số điện thoại, chức vụ, câu lạc bộ; đặt lại mật khẩu khi người dùng quên '
                  '(mật khẩu không được lưu, chỉ hiển thị một lần).'
              : '${coaches.length} tài khoản · chế độ chỉ xem.',
        ),
        const SizedBox(height: 8),
        if (coaches.isEmpty)
          const AppEmptyState(
            icon: Icons.sports_martial_arts_rounded,
            title: 'Chưa có tài khoản nào',
            message: 'Gửi mã câu lạc bộ cho Trưởng CLB / HLV / Trợ giảng để họ tự tạo tài khoản ở trang chủ.',
          )
        else
          for (final c in coaches)
            Container(
              margin: const EdgeInsets.only(top: 9),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    AppIconBadge(Icons.sports_martial_arts_rounded, red: !c.active, size: 36),
                    const SizedBox(width: 10),
                    // Flexible: on phones the lines wrap instead of overflowing the card.
                    Flexible(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text(c.fullName, style: AppTextStyle.bodyStrong),
                          AppPill(c.accountLabel, red: !c.fullAccess),
                        ]),
                        Text(['Đăng nhập: ${loginName(c.email)}', ?c.phone, ?c.contactEmail].join(' · '), style: AppTextStyle.small),
                        Text(
                          '${state.clubName(c.clubId)} · đăng nhập gần nhất ${formatDateTime(c.lastSignInAt)}',
                          style: AppTextStyle.small,
                        ),
                      ]),
                    ),
                  ]),
                  Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    c.active ? const AppPill('Đang hoạt động') : const AppPill('Đã khóa', red: true),
                    if (state.isMaster && c.fullAccess && c.position == MemberPosition.clubHead) ..._vipControls(context, c),
                    if (state.isMaster) ...[
                      AppOutlineButton(
                        label: 'Sửa',
                        icon: Icons.edit_outlined,
                        compact: true,
                        onPressed: () => showDialog(context: context, builder: (_) => _AccountDialog(account: c)),
                      ),
                      AppOutlineButton(
                        label: 'Đặt lại mật khẩu',
                        icon: Icons.key_outlined,
                        compact: true,
                        onPressed: () => showResetPasswordDialog(context, userId: c.userId, login: loginName(c.email)),
                      ),
                      AppOutlineButton(
                        label: c.active ? 'Khóa' : 'Mở khóa',
                        compact: true,
                        onPressed: () => runWithFeedback(
                          context,
                          () => state.updateCoach(c.userId, active: !c.active),
                          success: c.active ? 'Đã khóa tài khoản.' : 'Đã mở khóa tài khoản.',
                        ),
                      ),
                      AppOutlineButton(label: 'Gỡ', compact: true, danger: true, onPressed: () => _remove(context, c)),
                    ],
                  ]),
                ],
              ),
            ),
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
  late String _clubId = widget.account.clubId;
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
            AppDropdown<String>(
              label: 'Câu lạc bộ',
              value: _clubId,
              items: [for (final c in state.clubs) (c.id, c.label)],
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
