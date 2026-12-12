import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_content.dart' show showResetPasswordDialog;
import 'package:presentation/screen/admin/head_records_admin.dart';
import 'package:presentation/screen/contact/contact_dialogs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/officials_export_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "CLB & tài khoản": the clubs with their codes, the club accounts and the roster of club heads,
/// one at a time behind a switch at the top. Kế toán and tổng thư ký see only the roster.
class ClubsAdmin extends StatefulWidget {
  const ClubsAdmin({super.key});

  @override
  State<ClubsAdmin> createState() => _ClubsAdminState();
}

enum _ClubsView { clubs, accounts, heads }

class _ClubsAdminState extends State<ClubsAdmin> {
  _ClubsView _view = _ClubsView.clubs;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // The president (chủ tịch) sees the clubs and the accounts read-only.
    final clubs = state.canManageClubs || state.isPresident;
    final views = [
      if (clubs) (_ClubsView.clubs, Icons.groups_outlined, 'Câu lạc bộ (${state.clubs.length})'),
      if (clubs) (_ClubsView.accounts, Icons.badge_outlined, 'Tài khoản CLB (${state.clubAccounts.length})'),
      if (state.canViewHeadRecords) (_ClubsView.heads, Icons.verified_user_outlined, 'Trưởng CLB (${state.headRoster.length})'),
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
      if (views.length < 2 && export != null) ...[
        Align(alignment: Alignment.centerLeft, child: export),
        const SizedBox(height: 14),
      ],
      if (views.length > 1) ...[
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // a white box, readable on any page colour
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: UIColor.white,
                border: Border.all(color: UIColor.line),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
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
                        child: Row(children: [
                          Icon(icon, size: 16, color: v == view ? UIColor.white : UIColor.iconMuted),
                          const SizedBox(width: 7),
                          Text(label, style: AppTextStyle.label.copyWith(color: v == view ? UIColor.white : UIColor.textLabel)),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
          ?export,
        ]),
        const SizedBox(height: 14),
      ],
      switch (view) {
        _ClubsView.clubs => const _ClubsSection(),
        _ClubsView.accounts => const _CoachesSection(),
        _ClubsView.heads => const HeadRosterSection(),
      },
    ]);
  }
}

// ------------------------------------------------------------------ shared pieces

/// Search box and filter chips above a list. A chip with nothing to show is left out, except
/// the first ("Tất cả") and the one chosen.
class _ListTools<T> extends StatelessWidget {
  final TextEditingController search;
  final String hint;
  final List<(T, String, int)> filters;
  final T selected;
  final ValueChanged<T> onFilter;
  final VoidCallback onSearch;

  const _ListTools({
    required this.search,
    required this.hint,
    required this.filters,
    required this.selected,
    required this.onFilter,
    required this.onSearch,
  });

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
          width: isPhone(context) ? double.infinity : 300,
          child: AppTextField(controller: search, hint: hint, prefixIcon: Icons.search_rounded, onChanged: (_) => onSearch()),
        ),
        for (final (i, (value, label, count)) in filters.indexed)
          if (i == 0 || count > 0 || value == selected)
            ChoiceChip(
              label: Text(
                '$label ($count)',
                style: AppTextStyle.label.copyWith(color: value == selected ? UIColor.white : UIColor.textLabel),
              ),
              selected: value == selected,
              showCheckmark: false,
              selectedColor: UIColor.ink,
              backgroundColor: UIColor.white,
              side: const BorderSide(color: UIColor.line),
              onSelected: (_) => onFilter(value),
            ),
      ]);
}

/// One bordered row: details on the left, buttons on the right (below them on narrow screens).
class _ListRow extends StatelessWidget {
  final Widget info;
  final Widget actions;

  const _ListRow({super.key, required this.info, required this.actions});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 9),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
        child: LayoutBuilder(
          builder: (context, c) => c.maxWidth < 560
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [info, const SizedBox(height: 10), actions])
              : Row(children: [Expanded(child: info), const SizedBox(width: 12), actions]),
        ),
      );
}

/// "⋯" button holding a row's less frequent actions: (label, icon, action, danger).
class _MoreMenu extends StatelessWidget {
  final List<(String, IconData, VoidCallback, bool)> items;

  const _MoreMenu({super.key, required this.items});

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
        tooltip: 'Thêm thao tác',
        color: UIColor.white,
        elevation: 4,
        shadowColor: UIColor.shadow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: UIColor.line)),
        style: IconButton.styleFrom(
          backgroundColor: UIColor.white,
          fixedSize: const Size(34, 34),
          padding: EdgeInsets.zero,
          side: const BorderSide(color: UIColor.line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        icon: const Icon(Icons.more_horiz_rounded, size: 18, color: UIColor.textLabel),
        onSelected: (i) => items[i].$3(),
        itemBuilder: (_) => [
          for (final (i, (label, icon, _, danger)) in items.indexed)
            PopupMenuItem(
              value: i,
              child: Row(children: [
                Icon(icon, size: 17, color: danger ? UIColor.redText : UIColor.iconMuted),
                const SizedBox(width: 10),
                // Flexible: a menu is at most 280 px wide, so a long label wraps.
                Flexible(child: Text(label, style: danger ? AppTextStyle.body.copyWith(color: UIColor.redText) : AppTextStyle.body)),
              ]),
            ),
        ],
      );
}

// ------------------------------------------------------------------ clubs & codes

enum _ClubFilter { all, noCode, expiring, noContact, guest }

class _ClubsSection extends StatefulWidget {
  const _ClubsSection();

  @override
  State<_ClubsSection> createState() => _ClubsSectionState();
}

class _ClubsSectionState extends State<_ClubsSection> {
  final _search = TextEditingController();
  _ClubFilter _filter = _ClubFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// [code] is set and runs out within 30 days.
  static bool _endsSoon(String? code, DateTime? expires) {
    if (code == null || expires == null) return false;
    final now = DateTime.now();
    return expires.isAfter(now) && expires.isBefore(now.add(const Duration(days: 30)));
  }

  static bool _fits(AppState state, Club c, _ClubFilter f) => switch (f) {
        _ClubFilter.all => true,
        _ClubFilter.noCode => !c.guest && !c.hasActiveCode,
        _ClubFilter.expiring => _endsSoon(c.accessCode, c.codeExpiresAt) || _endsSoon(c.tournamentCode, c.tournamentCodeExpiresAt),
        _ClubFilter.noContact => !(state.contactFor(c.id)?.hasContact ?? false),
        _ClubFilter.guest => c.guest,
      };

  static String _label(_ClubFilter f) => switch (f) {
        _ClubFilter.all => 'Tất cả',
        _ClubFilter.noCode => 'Chưa có mã CLB',
        _ClubFilter.expiring => 'Mã sắp hết hạn',
        _ClubFilter.noContact => 'Chưa có liên hệ',
        _ClubFilter.guest => 'Đơn vị ngoài LĐ',
      };

  /// Name, or for those who manage the codes, a club or tournament code.
  bool _matches(Club c, bool codes) {
    final q = foldVietnamese(_search.text.trim());
    if (q.isEmpty) return true;
    return [c.name, if (codes) ...[?c.accessCode, ?c.tournamentCode]].any((s) => foldVietnamese(s).contains(q));
  }

  Future<void> _addClub() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NameDialog(title: 'Thêm câu lạc bộ', action: 'Thêm', icon: Icons.add_rounded),
    );
    if (name == null || name.isEmpty || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).createClub(name), success: 'Đã thêm câu lạc bộ $name.');
  }

  void _code(Club c, bool tournament) => showDialog(context: context, builder: (_) => _CodeDialog(club: c, tournament: tournament));

  Future<void> _rename(Club c) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title: 'Sửa tên câu lạc bộ', action: 'Lưu tên', initial: c.name),
    );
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
    final manage = state.canManageClubs;
    // The code filters only for those who see the codes.
    final filters = [
      _ClubFilter.all,
      if (manage) ...[_ClubFilter.noCode, _ClubFilter.expiring],
      _ClubFilter.noContact,
      _ClubFilter.guest,
    ];
    final filter = filters.contains(_filter) ? _filter : _ClubFilter.all;
    final shown = state.clubs.where((c) => _fits(state, c, filter) && _matches(c, manage)).toList();
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: manage ? 'Câu lạc bộ & mã đăng ký' : 'Câu lạc bộ',
          note: manage
              ? 'Mã CLB tạo được 3 tài khoản (Trưởng CLB, HLV, Trợ giảng) dùng mọi trang của câu lạc bộ; mã giải chỉ tạo '
                  'tài khoản đăng ký thi đấu. Đổi hoặc thu hồi mã không ảnh hưởng tài khoản đã tạo.'
              : '${state.clubs.length} câu lạc bộ · chế độ chỉ xem',
          trailing: manage
              ? Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: AppButton(label: 'Thêm câu lạc bộ', icon: Icons.add_rounded, onPressed: _addClub),
                )
              : null,
        ),
        const SizedBox(height: 14),
        _ListTools<_ClubFilter>(
          search: _search,
          hint: manage ? 'Tìm tên câu lạc bộ hoặc mã' : 'Tìm câu lạc bộ',
          filters: [for (final f in filters) (f, _label(f), state.clubs.where((c) => _fits(state, c, f)).length)],
          selected: filter,
          onFilter: (f) => setState(() => _filter = f),
          onSearch: () => setState(() {}),
        ),
        const SizedBox(height: 4),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(state.clubs.isEmpty ? 'Chưa có câu lạc bộ nào.' : 'Không có câu lạc bộ phù hợp.', style: AppTextStyle.muted),
          )
        else
          for (final c in shown)
            _ClubRow(
              key: ValueKey('club-row:${c.id}'),
              club: c,
              onCode: manage ? _code : null,
              onRename: manage ? _rename : null,
              onRevoke: manage ? _revoke : null,
              onDelete: manage ? _delete : null,
            ),
      ]),
    );
  }
}

class _ClubRow extends StatelessWidget {
  final Club club;

  /// Null (read-only list): no code lines, only the contact button.
  final void Function(Club club, bool tournament)? onCode;
  final ValueChanged<Club>? onRename;
  final void Function(Club club, bool tournament)? onRevoke;
  final ValueChanged<Club>? onDelete;

  const _ClubRow({super.key, required this.club, this.onCode, this.onRename, this.onRevoke, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = club;
    final contact = state.contactFor(c.id);
    final hasContact = contact?.hasContact ?? false;
    Widget status(String? code, bool active, DateTime? expires) => code == null
        ? const AppPill('Chưa cấp', red: true)
        : active
            ? AppPill('Còn hạn đến ${formatDate(expires?.toLocal())}')
            : const AppPill('Đã hết hạn', red: true);
    Widget codeLine(String label, String? code, bool active, DateTime? expires) => Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('$label:', style: AppTextStyle.small),
            if (code != null) SelectableText(code, style: AppTextStyle.small.copyWith(fontWeight: FontWeight.w700)),
            status(code, active, expires),
          ],
        );
    final accounts = state.coaches.where((x) => x.clubId == c.id).toList();
    final full = accounts.where((x) => x.fullAccess).length;
    final profiles = state.athletes.where((a) => a.clubId == c.id).length;
    final guestOf = c.guest ? state.tournamentById(c.guestTournamentId) : null;
    final manage = onCode != null;
    final codes = manage && !c.guest;
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(c.name, style: AppTextStyle.bodyStrong),
        if (c.guest) const AppPill('Đơn vị ngoài LĐ', red: true),
        if (!hasContact)
          const Tooltip(
            message: 'Chưa có địa chỉ, số điện thoại trong danh bạ',
            child: Icon(Icons.contact_phone_outlined, size: 16, color: UIColor.warning, semanticLabel: 'Chưa có liên hệ'),
          ),
      ]),
      const SizedBox(height: 2),
      Text(
        [
          c.guest
              ? '$profiles hồ sơ · ${accounts.length} tài khoản giải đấu · ${guestOf?.name ?? 'giải đã xóa'}'
              : '$profiles hồ sơ · $full/3 tài khoản CLB'
                  '${accounts.length > full ? ' · ${accounts.length - full} tài khoản giải đấu' : ''}',
          if (contact != null && contact.hasContact) ...[?contact.phone, ?contact.address],
        ].join(' · '),
        style: AppTextStyle.small,
      ),
      if (codes) ...[
        const SizedBox(height: 6),
        Wrap(spacing: 18, runSpacing: 6, children: [
          codeLine('Mã CLB', c.accessCode, c.hasActiveCode, c.codeExpiresAt),
          codeLine('Mã giải', c.tournamentCode, c.hasActiveTournamentCode, c.tournamentCodeExpiresAt),
        ]),
      ],
    ]);
    final actions = Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      if (codes) ...[
        AppOutlineButton(label: 'Mã CLB', icon: Icons.key_outlined, compact: true, onPressed: () => onCode!(c, false)),
        AppOutlineButton(label: 'Mã giải', icon: Icons.emoji_events_outlined, compact: true, onPressed: () => onCode!(c, true)),
      ],
      if (manage)
        _MoreMenu(
          key: ValueKey('club-menu:${c.id}'),
          items: [
            if (contact != null) ('Liên hệ', Icons.contact_phone_outlined, () => showClubContactDialog(context, contact), false),
            if (onRename != null) ('Đổi tên', Icons.edit_outlined, () => onRename!(c), false),
            if (onRevoke != null && c.accessCode != null) ('Thu hồi mã CLB', Icons.key_off_outlined, () => onRevoke!(c, false), false),
            if (onRevoke != null && c.tournamentCode != null)
              ('Thu hồi mã giải', Icons.key_off_outlined, () => onRevoke!(c, true), false),
            if (onDelete != null) ('Xóa câu lạc bộ', Icons.delete_outline_rounded, () => onDelete!(c), true),
          ],
        )
      else if (contact != null)
        AppOutlineButton(
          label: 'Liên hệ',
          icon: Icons.contact_phone_outlined,
          compact: true,
          onPressed: () => showClubContactDialog(context, contact),
        ),
    ]);
    return _ListRow(info: info, actions: actions);
  }
}

/// Asks for a club name (a new club, or a new name); pops the trimmed text. The dialog owns its
/// controller, so it lives until the closing animation ends.
class _NameDialog extends StatefulWidget {
  final String title;
  final String action;
  final IconData? icon;
  final String initial;

  const _NameDialog({required this.title, required this.action, this.icon, this.initial = ''});

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_name.text.trim());

  @override
  Widget build(BuildContext context) => AppDialog(
        title: widget.title,
        maxWidth: 460,
        body: AppTextField(label: 'Tên câu lạc bộ', controller: _name, maxLength: 120, onSubmitted: (_) => _done()),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(label: widget.action, icon: widget.icon, onPressed: _done),
        ],
      );
}

/// Sets a club's code (club code: up to 3 accounts; tournament code: tournament sign-ups only)
/// and the last day it works.
class _CodeDialog extends StatefulWidget {
  final Club club;
  final bool tournament;

  const _CodeDialog({required this.club, required this.tournament});

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  late final _code = TextEditingController(text: (widget.tournament ? widget.club.tournamentCode : widget.club.accessCode) ?? _randomCode());

  /// The stored end date, or 30 days from now when there is none or it has passed (a renewal).
  late final _expiry = TextEditingController(text: () {
    final stored = widget.tournament ? widget.club.tournamentCodeExpiresAt : widget.club.codeExpiresAt;
    final now = DateTime.now();
    return formatDate(stored != null && stored.isAfter(now) ? stored.toLocal() : now.add(const Duration(days: 30)));
  }());
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _expiry.dispose();
    super.dispose();
  }

  static String _randomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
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

  Future<void> _save() async {
    final code = _code.text.trim();
    final date = parseDate(_expiry.text);
    // Valid until the end of the chosen day.
    final expires = date == null ? null : DateTime(date.year, date.month, date.day, 23, 59, 59);
    final error = code.length < 6
        ? 'Mã xác nhận cần ít nhất 6 ký tự.'
        : expires == null
            ? 'Ngày hết hạn không hợp lệ (dd/mm/yyyy).'
            : !expires.isAfter(DateTime.now())
                ? 'Ngày hết hạn phải ở tương lai.'
                : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final state = AppScope.read(context);
    final c = widget.club;
    try {
      await (widget.tournament ? state.setTournamentCode(c.id, code, expires!) : state.setClubCode(c.id, code, expires!));
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(
          SnackBar(content: Text(widget.tournament ? 'Đã cập nhật mã giải đấu cho ${c.name}.' : 'Đã cập nhật mã câu lạc bộ cho ${c.name}.')),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: widget.tournament ? 'Mã giải đấu' : 'Mã câu lạc bộ',
        subtitle: widget.club.name,
        maxWidth: 560,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            widget.tournament
                ? 'Mã giải đấu chỉ tạo tài khoản đăng ký thi đấu ở trang Giải đấu.'
                : 'Mã câu lạc bộ tạo được 3 tài khoản (Trưởng CLB, HLV, Trợ giảng) dùng mọi trang của câu lạc bộ.',
            style: AppTextStyle.muted,
          ),
          const SizedBox(height: 16),
          FormRow(children: [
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
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          AppButton(label: 'Lưu mã', icon: Icons.key_outlined, loading: _saving, onPressed: _save),
        ],
      );
}

// ------------------------------------------------------------------ club accounts

enum _AccountFilter { all, heads, tournament, locked, vip }

class _CoachesSection extends StatefulWidget {
  const _CoachesSection();

  @override
  State<_CoachesSection> createState() => _CoachesSectionState();
}

class _CoachesSectionState extends State<_CoachesSection> {
  final _search = TextEditingController();
  _AccountFilter _filter = _AccountFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static bool _fits(AppState state, Coach c, _AccountFilter f) => switch (f) {
        _AccountFilter.all => true,
        _AccountFilter.heads => c.fullAccess && c.position == MemberPosition.clubHead,
        _AccountFilter.tournament => !c.fullAccess,
        _AccountFilter.locked => !c.active,
        _AccountFilter.vip => state.vipOf(c.userId) != null,
      };

  static String _label(_AccountFilter f) => switch (f) {
        _AccountFilter.all => 'Tất cả',
        _AccountFilter.heads => 'Trưởng CLB',
        _AccountFilter.tournament => 'Tài khoản giải đấu',
        _AccountFilter.locked => 'Đã khóa',
        _AccountFilter.vip => 'VIP',
      };

  bool _matches(AppState state, Coach c) {
    final q = foldVietnamese(_search.text.trim());
    if (q.isEmpty) return true;
    return [c.fullName, loginName(c.email), state.clubName(c.clubId), ?c.phone].any((s) => foldVietnamese(s).contains(q));
  }

  Future<void> _remove(Coach c) async {
    final ok = await confirmDialog(
      context,
      title: 'Gỡ tài khoản',
      message: 'Gỡ ${c.fullName} (${loginName(c.email)}) khỏi ${AppScope.read(context).clubName(c.clubId)}? '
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
    final coaches = [...state.clubAccounts]..sort((a, b) {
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
              ? '${coaches.length} tài khoản. "Sửa": họ tên, số điện thoại, chức vụ, câu lạc bộ. Nút ba chấm: đặt lại mật khẩu khi người dùng '
                  'quên (mật khẩu không được lưu, chỉ hiển thị một lần), VIP của Trưởng CLB, khóa hoặc gỡ tài khoản. '
                  'Tài khoản đăng ký tham gia từng giải nằm ở tab Giải đấu, mục "Danh sách tổng đăng ký".'
              : '${coaches.length} tài khoản · chế độ chỉ xem.',
        ),
        const SizedBox(height: 14),
        if (coaches.isEmpty)
          const AppEmptyState(
            icon: Icons.sports_martial_arts_rounded,
            title: 'Chưa có tài khoản nào',
            message: 'Gửi mã câu lạc bộ cho Trưởng CLB / HLV / Trợ giảng để họ tự tạo tài khoản ở trang chủ.',
          )
        else ...[
          _ListTools<_AccountFilter>(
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
            for (final c in shown) _accountRow(state, c),
        ],
      ]),
    );
  }

  Widget _accountRow(AppState state, Coach c) {
    final until = state.vipOf(c.userId);
    final head = c.fullAccess && c.position == MemberPosition.clubHead;
    return _ListRow(
      key: ValueKey('account-row:${c.userId}'),
      info: Row(children: [
        AppIconBadge(Icons.sports_martial_arts_rounded, red: !c.active, size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(c.fullName, style: AppTextStyle.bodyStrong),
              AppPill(c.accountLabel, red: !c.fullAccess),
            ]),
            Text(['Đăng nhập: ${loginName(c.email)}', ?c.phone, ?c.contactEmail].join(' · '), style: AppTextStyle.small),
            Text('${state.clubName(c.clubId)} · đăng nhập gần nhất ${formatDateTime(c.lastSignInAt)}', style: AppTextStyle.small),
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
          _MoreMenu(
            key: ValueKey('account-menu:${c.userId}'),
            items: [
              (
                'Đặt lại mật khẩu',
                Icons.key_outlined,
                () => showResetPasswordDialog(context, userId: c.userId, login: loginName(c.email)),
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
