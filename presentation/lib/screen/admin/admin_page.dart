import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_content.dart';
import 'package:presentation/screen/admin/admin_events.dart';
import 'package:presentation/screen/contact/contact_dialogs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Federation workspace in tabs; what each role sees depends on master / admin / viewer.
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
    const header = AppPageHeader(eyebrow: 'Liên đoàn Karate Lâm Đồng', title: 'Quản trị viên');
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
    final tabs = <(IconData, String, Widget)>[
      if (state.canManage) ...[
        (Icons.groups_outlined, 'Câu lạc bộ & HLV', const Column(children: [_ClubsSection(), SizedBox(height: 18), _CoachesSection()])),
        (Icons.emoji_events_outlined, 'Giải đấu', const Column(children: [TournamentsAdmin(), SizedBox(height: 18), RegistrationsAdmin()])),
        (Icons.workspace_premium_outlined, 'Thi thăng đai', const ExamsAdmin()),
        (Icons.campaign_outlined, 'Tin tức', const NewsAdmin()),
      ] else
        (Icons.assignment_outlined, 'Đăng ký thi đấu', const RegistrationsAdmin()),
      (Icons.file_download_outlined, 'Xuất dữ liệu', const ExportAdmin()),
      if (state.isMaster) (Icons.manage_accounts_outlined, 'Tài khoản quản trị', const StaffAdmin()),
    ];
    final tab = _tab.clamp(0, tabs.length - 1);
    return PageBody(children: [
      AppPageHeader(
        eyebrow: 'Liên đoàn Karate Lâm Đồng',
        title: 'Không gian quản trị',
        subtitle: '${state.staffRole?.label ?? ''} · ${state.session.email ?? ''} — ${state.staffRole?.description ?? ''}',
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
    final name = AppScope.read(context).clubName(_clubId);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).setClubCode(_clubId!, code, expires!),
      success: 'Đã cập nhật mã xác nhận cho $name.',
    );
    if (ok) _code.clear();
    if (mounted) setState(() => _savingCode = false);
  }

  void _editCode(Club c) {
    setState(() {
      _clubId = c.id;
      _code.text = c.accessCode ?? _randomCode();
      _expiry.text = c.codeExpiresAt == null ? formatDate(DateTime.now().add(const Duration(days: 30))) : formatDate(c.codeExpiresAt!.toLocal());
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

  Future<void> _revoke(Club c) async {
    final ok = await confirmDialog(
      context,
      title: 'Thu hồi mã',
      message: 'Thu hồi mã của ${c.name}? Các phiên đang mở của câu lạc bộ này sẽ mất quyền truy cập ngay.',
      confirmLabel: 'Thu hồi',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).revokeClubCode(c.id), success: 'Đã thu hồi mã.');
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
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const AppSectionHeader(
          title: 'Câu lạc bộ & mã đăng ký',
          note: 'Thêm câu lạc bộ, cấp mã và thời hạn. HLV dùng mã này để tự tạo tài khoản; đổi mã hoặc thu hồi không ảnh hưởng tài khoản đã tạo.',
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
        FormRow(children: [
          AppDropdown<String>(
            label: 'Câu lạc bộ',
            value: _clubId,
            hint: 'Chọn câu lạc bộ',
            items: [for (final c in state.clubs) (c.id, c.name)],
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
          child: AppButton(label: 'Lưu mã xác nhận', icon: Icons.key_outlined, loading: _savingCode, onPressed: _saveCode),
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
  final ValueChanged<Club> onCode;
  final ValueChanged<Club> onRename;
  final ValueChanged<Club> onRevoke;
  final ValueChanged<Club> onDelete;

  const _ClubRow({required this.club, required this.onCode, required this.onRename, required this.onRevoke, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = club;
    final contact = state.contactFor(c.id);
    final status = c.accessCode == null
        ? const AppPill('Chưa cấp mã', red: true)
        : c.hasActiveCode
            ? AppPill('Còn hạn đến ${formatDateTime(c.codeExpiresAt)}')
            : const AppPill('Đã hết hạn', red: true);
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
            Text(c.name, style: AppTextStyle.bodyStrong),
            Text(
              '${state.athletes.where((a) => a.clubId == c.id).length} hồ sơ · '
              '${state.coaches.where((x) => x.clubId == c.id).length} tài khoản HLV',
              style: AppTextStyle.small,
            ),
            if (contact != null && contact.hasContact)
              Text([?contact.phone, ?contact.address].join(' · '), style: AppTextStyle.small)
            else
              Text('Chưa có địa chỉ, số điện thoại trong danh bạ', style: AppTextStyle.small.copyWith(color: UIColor.warning)),
            const SizedBox(height: 5),
            Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (c.accessCode != null) SelectableText('Mã: ${c.accessCode}', style: AppTextStyle.small.copyWith(fontWeight: FontWeight.w700)),
              status,
            ]),
          ]),
          Wrap(spacing: 6, runSpacing: 6, children: [
            AppOutlineButton(label: 'Đặt mã', compact: true, onPressed: () => onCode(c)),
            if (c.accessCode != null) AppOutlineButton(label: 'Thu hồi', compact: true, onPressed: () => onRevoke(c)),
            AppOutlineButton(label: 'Đổi tên', compact: true, onPressed: () => onRename(c)),
            if (contact != null)
              AppOutlineButton(
                label: 'Liên hệ',
                icon: Icons.contact_phone_outlined,
                compact: true,
                onPressed: () => showClubContactDialog(context, contact),
              ),
            AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: () => onDelete(c)),
          ]),
        ],
      ),
    );
  }
}


// ------------------------------------------------------------------ coach accounts

class _CoachesSection extends StatelessWidget {
  const _CoachesSection();

  Future<void> _move(BuildContext context, Coach c) async {
    final state = AppScope.read(context);
    String? clubId = c.clubId;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppDialog(
          title: 'Chuyển câu lạc bộ',
          subtitle: 'HLV ${c.fullName}',
          maxWidth: 460,
          body: AppDropdown<String>(
            label: 'Câu lạc bộ mới',
            value: clubId,
            items: [for (final x in state.clubs) (x.id, x.name)],
            onChanged: (v) => setLocal(() => clubId = v),
          ),
          actions: [
            AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(ctx).pop()),
            AppButton(label: 'Chuyển', onPressed: () => Navigator.of(ctx).pop(clubId)),
          ],
        ),
      ),
    );
    if (picked == null || picked == c.clubId || !context.mounted) return;
    await runWithFeedback(context, () => state.updateCoach(c.userId, clubId: picked), success: 'Đã chuyển HLV sang ${state.clubName(picked)}.');
  }

  Future<void> _remove(BuildContext context, Coach c) async {
    final ok = await confirmDialog(
      context,
      title: 'Gỡ tài khoản HLV',
      message: 'Gỡ ${c.fullName} (${c.email}) khỏi ${AppScope.read(context).clubName(c.clubId)}? '
          'Tài khoản không còn truy cập dữ liệu câu lạc bộ. Hồ sơ võ sinh vẫn được giữ.',
      confirmLabel: 'Gỡ',
    );
    if (!ok || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).removeCoach(c.userId), success: 'Đã gỡ tài khoản HLV.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final coaches = [...state.coaches]..sort((a, b) {
        final c = compareVi(state.clubName(a.clubId), state.clubName(b.clubId));
        return c != 0 ? c : compareVi(a.fullName, b.fullName);
      });
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Tài khoản huấn luyện viên',
          note: '${coaches.length} tài khoản. HLV tự đăng ký bằng mã câu lạc bộ; khóa tài khoản để tạm ngừng quyền truy cập.',
        ),
        const SizedBox(height: 8),
        if (coaches.isEmpty)
          const AppEmptyState(
            icon: Icons.sports_martial_arts_rounded,
            title: 'Chưa có HLV nào đăng ký',
            message: 'Gửi mã câu lạc bộ cho HLV để họ tự tạo tài khoản ở trang chủ.',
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
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.fullName, style: AppTextStyle.bodyStrong),
                      Text([c.email, ?c.phone].join(' · '), style: AppTextStyle.small),
                      Text(
                        '${state.clubName(c.clubId)} · đăng nhập gần nhất ${formatDateTime(c.lastSignInAt)}',
                        style: AppTextStyle.small,
                      ),
                    ]),
                  ]),
                  Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    c.active ? const AppPill('Đang hoạt động') : const AppPill('Đã khóa', red: true),
                    AppOutlineButton(
                      label: c.active ? 'Khóa' : 'Mở khóa',
                      compact: true,
                      onPressed: () => runWithFeedback(
                        context,
                        () => state.updateCoach(c.userId, active: !c.active),
                        success: c.active ? 'Đã khóa tài khoản.' : 'Đã mở khóa tài khoản.',
                      ),
                    ),
                    AppOutlineButton(label: 'Chuyển CLB', compact: true, onPressed: () => _move(context, c)),
                    AppOutlineButton(label: 'Gỡ', compact: true, danger: true, onPressed: () => _remove(context, c)),
                  ]),
                ],
              ),
            ),
      ]),
    );
  }
}
