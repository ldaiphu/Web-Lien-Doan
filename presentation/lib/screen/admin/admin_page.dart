import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/athlete_dialogs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Admin workspace: club access codes, tournaments and all registrations.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.restoring) return const Center(child: CircularProgressIndicator());
    if (!state.isAdmin) {
      return const PageBody(children: [
        AppPageHeader(eyebrow: 'Liên đoàn Karate Lâm Đồng', title: 'Quản trị viên'),
        SizedBox(height: 24),
        _AdminLogin(),
      ]);
    }
    return PageBody(children: [
      AppPageHeader(
        eyebrow: 'Liên đoàn Karate Lâm Đồng',
        title: 'Không gian quản trị viên',
        subtitle: 'Đăng nhập: ${state.session.email ?? ''}',
        trailing: Wrap(spacing: 10, runSpacing: 10, children: [
          AppOutlineButton(label: 'Hồ sơ các câu lạc bộ', icon: Icons.people_outline_rounded, onPressed: () => state.go(AppPage.athletes)),
          AppOutlineButton(label: 'Đăng xuất', icon: Icons.logout_rounded, onPressed: state.signOut),
        ]),
      ),
      const SizedBox(height: 24),
      const _ClubsSection(),
      const SizedBox(height: 18),
      const _TournamentsSection(),
      const SizedBox(height: 18),
      const _RegistrationsSection(),
    ]);
  }
}

// ------------------------------------------------------------------ login

class _AdminLogin extends StatefulWidget {
  const _AdminLogin();

  @override
  State<_AdminLogin> createState() => _AdminLoginState();
}

class _AdminLoginState extends State<_AdminLogin> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Vui lòng nhập email và mật khẩu.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.read(context).adminSignIn(_email.text, _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return GatePanel(
      child: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Xác nhận quản trị viên', style: AppTextStyle.h3.copyWith(fontSize: 17)),
          const SizedBox(height: 8),
          Text('Đăng nhập bằng tài khoản quản trị để quản lý câu lạc bộ, giải đấu và hồ sơ.',
              style: AppTextStyle.body.copyWith(color: UIColor.textMuted)),
          if (state.isClub) ...[
            const SizedBox(height: 10),
            AppNotice('Đăng nhập quản trị sẽ thoát phiên câu lạc bộ "${state.session.club!.clubName}".'),
          ],
          const SizedBox(height: 14),
          AppTextField(
            label: 'Email',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'Mật khẩu',
            controller: _password,
            obscure: true,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: AppTextStyle.muted.copyWith(color: UIColor.redText)),
          ],
          const SizedBox(height: 14),
          AppButton(label: 'Đăng nhập', loading: _busy, onPressed: _submit),
        ]),
      ),
    );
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
          title: 'Mã xác nhận câu lạc bộ',
          note: 'Thêm câu lạc bộ, cấp mã và thời hạn. Đổi mã hoặc thu hồi sẽ đăng xuất các phiên đang dùng mã cũ.',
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
    final c = club;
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
            AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: () => onDelete(c)),
          ]),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ tournaments

class _TournamentsSection extends StatefulWidget {
  const _TournamentsSection();

  @override
  State<_TournamentsSection> createState() => _TournamentsSectionState();
}

class _TournamentsSectionState extends State<_TournamentsSection> {
  final _name = TextEditingController();
  final _date = TextEditingController();
  final _days = TextEditingController(text: '1');
  final _category = TextEditingController();
  final _search = TextEditingController();
  List<String> _categories = [];
  String? _editingId;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _date, _days, _category, _search]) {
      c.dispose();
    }
    super.dispose();
  }

  void _reset() {
    _name.clear();
    _date.clear();
    _days.text = '1';
    _category.clear();
    setState(() {
      _categories = [];
      _editingId = null;
    });
  }

  void _addCategory() {
    final c = _category.text.trim();
    if (c.isEmpty || _categories.contains(c)) return;
    setState(() => _categories = [..._categories, c]);
    _category.clear();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
      initialDate: parseDate(_date.text) ?? now,
    );
    if (d != null) setState(() => _date.text = formatDate(d));
  }

  Future<void> _save() async {
    final date = parseDate(_date.text);
    final days = int.tryParse(_days.text.trim());
    if (_name.text.trim().isEmpty || date == null || days == null || days < 1 || days > 365 || _categories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Nhập tên, ngày bắt đầu, số ngày (1–365) và thêm ít nhất một nội dung thi đấu.'),
        backgroundColor: UIColor.redText,
      ));
      return;
    }
    setState(() => _saving = true);
    final editing = _editingId != null;
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveTournament(
        Tournament(id: _editingId, name: _name.text, startDate: date, days: days, categories: _categories),
      ),
      success: editing ? 'Đã cập nhật giải đấu.' : 'Đã thêm giải đấu.',
    );
    if (ok) _reset();
    if (mounted) setState(() => _saving = false);
  }

  void _edit(Tournament t) {
    _name.text = t.name;
    _date.text = formatDate(t.startDate);
    _days.text = '${t.days}';
    setState(() {
      _editingId = t.id;
      _categories = [...t.categories];
    });
  }

  Future<void> _delete(Tournament t) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa giải đấu',
      message: 'Xóa ${t.name}? Các đăng ký đã lưu vẫn còn và hiển thị với nhãn "Giải đấu đã xóa".',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteTournament(t.id!), success: 'Đã xóa giải đấu.');
    if (_editingId == t.id) _reset();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = state.tournaments.where((t) => searchMatches(t.name, _search.text)).toList();
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: _editingId == null ? 'Quản lý thông tin giải đấu' : 'Chỉnh sửa giải đấu',
          note: 'Tên giải, ngày thi đấu và các nội dung để câu lạc bộ đăng ký.',
        ),
        const SizedBox(height: 18),
        FormRow(children: [
          AppTextField(label: 'Tên giải đấu', controller: _name, maxLength: 200),
          AppField(
            label: 'Ngày bắt đầu thi đấu',
            child: TextFormField(
              controller: _date,
              style: AppTextStyle.input,
              decoration: appInputDecoration(hint: 'dd/mm/yyyy').copyWith(
                suffixIcon: IconButton(
                  icon: const Icon(Icons.calendar_month_outlined, size: 18, color: UIColor.iconMuted),
                  onPressed: _pickDate,
                ),
              ),
            ),
          ),
          AppTextField(label: 'Số ngày thi đấu', controller: _days, keyboardType: TextInputType.number, maxLength: 3),
        ]),
        const SizedBox(height: 16),
        AppField(
          label: 'Nội dung thi đấu',
          child: Row(children: [
            Expanded(
              child: AppTextField(
                controller: _category,
                hint: 'VD: Kata cá nhân nam lứa tuổi trên 18',
                maxLength: 200,
                onSubmitted: (_) => _addCategory(),
              ),
            ),
            const SizedBox(width: 8),
            AppOutlineButton(label: 'Thêm', icon: Icons.add_rounded, onPressed: _addCategory),
          ]),
        ),
        const SizedBox(height: 10),
        if (_categories.isEmpty)
          Text('Chưa có nội dung nào.', style: AppTextStyle.small)
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in _categories)
              InputChip(
                label: Text(c, style: AppTextStyle.small.copyWith(color: UIColor.ink)),
                backgroundColor: UIColor.iconBg,
                side: const BorderSide(color: UIColor.line),
                deleteIcon: const Icon(Icons.close_rounded, size: 15),
                onDeleted: () => setState(() => _categories = _categories.where((x) => x != c).toList()),
              ),
          ]),
        const SizedBox(height: 16),
        Wrap(spacing: 10, runSpacing: 10, children: [
          AppButton(label: _editingId == null ? 'Thêm giải đấu' : 'Lưu thay đổi', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
          if (_editingId != null) AppOutlineButton(label: 'Hủy chỉnh sửa', onPressed: _reset),
        ]),
        const SizedBox(height: 20),
        const Divider(height: 1, color: UIColor.line),
        const SizedBox(height: 16),
        SizedBox(
          width: 320,
          child: AppTextField(
            controller: _search,
            hint: 'Tìm giải đấu',
            prefixIcon: Icons.search_rounded,
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (list.isEmpty)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text('Không có giải đấu phù hợp.', style: AppTextStyle.muted))
        else
          for (final t in list)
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
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.name, style: AppTextStyle.bodyStrong),
                    const SizedBox(height: 4),
                    Text('${formatDateRange(t.startDate, t.days)} · ${t.categories.length} nội dung', style: AppTextStyle.small),
                  ]),
                  Wrap(spacing: 6, children: [
                    AppOutlineButton(label: 'Chỉnh sửa', compact: true, onPressed: () => _edit(t)),
                    AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: () => _delete(t)),
                  ]),
                ],
              ),
            ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ registrations

class _RegistrationsSection extends StatefulWidget {
  const _RegistrationsSection();

  @override
  State<_RegistrationsSection> createState() => _RegistrationsSectionState();
}

class _RegistrationsSectionState extends State<_RegistrationsSection> {
  String? _tournamentId;
  String? _clubId;

  Future<void> _delete(Registration r) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa đăng ký',
      message: 'Xóa lượt đăng ký "${r.category}" của ${r.fullName}?',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteRegistration(r), success: 'Đã xóa đăng ký.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.registrations;
    final rows = all
        .where((r) => (_tournamentId == null || r.tournamentId == _tournamentId) && (_clubId == null || r.clubId == _clubId))
        .toList();
    final phone = isPhone(context);
    return AppPanel(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppSectionHeader(title: 'Danh sách tổng vận động viên đăng ký', note: '${rows.length} / ${all.length} đăng ký'),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              SizedBox(
                width: phone ? double.infinity : 260,
                child: AppDropdown<String?>(
                  value: _tournamentId,
                  hint: 'Tất cả giải đấu',
                  items: [(null, 'Tất cả giải đấu'), for (final t in state.tournaments) (t.id, t.name)],
                  onChanged: (v) => setState(() => _tournamentId = v),
                ),
              ),
              SizedBox(
                width: phone ? double.infinity : 240,
                child: AppDropdown<String?>(
                  value: _clubId,
                  hint: 'Tất cả câu lạc bộ',
                  items: [(null, 'Tất cả câu lạc bộ'), for (final c in state.clubs) (c.id, c.name)],
                  onChanged: (v) => setState(() => _clubId = v),
                ),
              ),
            ]),
          ]),
        ),
        const Divider(height: 1, color: UIColor.line),
        if (rows.isEmpty)
          const AppEmptyState(icon: Icons.assignment_outlined, title: 'Chưa có đăng ký phù hợp', message: 'Thử đổi bộ lọc.')
        else
          AppTable(
            minWidth: 860,
            columnWidths: const {5: FixedColumnWidth(110)},
            columns: const ['Vận động viên', 'Câu lạc bộ', 'Giải đấu', 'Nội dung', 'Ngày đăng ký', 'Thao tác'],
            rows: [
              for (final r in rows)
                [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.fullName, style: AppTextStyle.bodyStrong),
                    Text('${r.birthYear} · ${r.gender}', style: AppTextStyle.small),
                  ]),
                  Text(state.clubName(r.clubId)),
                  Text(state.tournamentById(r.tournamentId)?.name ?? 'Giải đấu đã xóa'),
                  Text(r.category),
                  Text(formatDate(r.createdAt?.toLocal())),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    AppIconButton(
                      icon: Icons.visibility_outlined,
                      tooltip: 'Xem hồ sơ',
                      onPressed: state.athleteById(r.athleteId) == null ? null : () => showAthleteDetail(context, state.athleteById(r.athleteId)!),
                    ),
                    AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa đăng ký', onPressed: () => _delete(r)),
                  ]),
                ],
            ],
          ),
      ]),
    );
  }
}
