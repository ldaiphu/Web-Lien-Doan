import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_content.dart' show showResetPasswordDialog;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Tài khoản đăng ký giải" under the tournament overview (brief "điều chỉnh lần 5": "tài khoản
/// đăng ký tham gia giải sẽ ở trang này"): the tournament-only accounts bound to [tournament],
/// with the units outside the federation (and accounts member clubs made with a tournament code before). Its owners
/// (masters, its thư ký giải) reset passwords, lock and remove them; the chủ tịch only looks.
class TournamentAccountsSection extends StatefulWidget {
  final Tournament tournament;

  /// The club chosen in the list's filter.
  final String? clubId;

  const TournamentAccountsSection({super.key, required this.tournament, this.clubId});

  @override
  State<TournamentAccountsSection> createState() => _TournamentAccountsSectionState();
}

class _TournamentAccountsSectionState extends State<TournamentAccountsSection> {
  List<Coach>? _accounts;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TournamentAccountsSection old) {
    super.didUpdateWidget(old);
    if (old.tournament.id != widget.tournament.id) {
      _accounts = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.tournament.id!;
    try {
      final list = await AppScope.read(context).tournamentAccounts(id);
      if (!mounted || widget.tournament.id != id) return;
      setState(() {
        _accounts = list;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  Future<void> _toggleLock(Coach c) async {
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).setTournamentAccountActive(c.userId, !c.active),
      success: c.active ? 'Đã khóa tài khoản ${loginName(c.email)}.' : 'Đã mở khóa tài khoản ${loginName(c.email)}.',
    );
    if (ok) await _load();
  }

  Future<void> _remove(Coach c) async {
    final state = AppScope.read(context);
    final ok = await confirmDialog(
      context,
      title: 'Gỡ tài khoản giải',
      message: 'Gỡ ${c.fullName} (${loginName(c.email)}) khỏi ${state.unitName(widget.tournament.id, c.clubId)}? '
          'Tài khoản không đăng ký được nữa; các đăng ký đã có vẫn được giữ.',
      confirmLabel: 'Gỡ',
    );
    if (!ok || !mounted) return;
    if (await runWithFeedback(context, () => state.removeTournamentAccount(c.userId), success: 'Đã gỡ tài khoản.')) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = widget.tournament;
    final manage = state.canManageTournamentAccounts(t.id);
    final shown = [
      for (final c in _accounts ?? const <Coach>[])
        if (widget.clubId == null || c.clubId == widget.clubId) c,
    ]..sort((a, b) {
        final k = compareVi(state.unitName(t.id, a.clubId), state.unitName(t.id, b.clubId));
        return k != 0 ? k : compareVi(a.fullName, b.fullName);
      });
    return Column(key: const ValueKey('tournament-accounts'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Tài khoản đăng ký giải${_accounts == null ? '' : ' (${shown.length})'}', style: AppTextStyle.h3),
      const SizedBox(height: 4),
      Text(
        'Tài khoản của đơn vị ngoài liên đoàn (và tài khoản CLB tạo bằng mã giải trước đây), chỉ dùng cho giải này; tự xóa 7 ngày sau khi giải kết thúc. Đơn vị ngoài liên đoàn xóa cùng đăng ký và lệ phí; thành tích và giấy chứng nhận vẫn giữ.'
        '${manage ? ' Mật khẩu không được lưu: khi người dùng quên, bấm "Đặt lại mật khẩu".' : ''}',
        style: AppTextStyle.muted,
      ),
      const SizedBox(height: 8),
      if (_error != null)
        AppNotice(_error!, error: true)
      else if (_accounts == null)
        const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
      else if (shown.isEmpty)
        Text('Chưa có tài khoản nào đăng ký riêng cho giải này.', style: AppTextStyle.small)
      else
        PagedItems<Coach>(
          // another tournament or club starts on its first page, without the search
          key: ValueKey('accounts:${t.id}:${widget.clubId}'),
          id: 'accounts',
          searchHint: 'Tìm tên, đăng nhập, đơn vị, số điện thoại',
          unit: 'tài khoản',
          items: shown,
          searchOf: (c) => [c.fullName, loginName(c.email), state.unitName(t.id, c.clubId), ?c.phone, ?c.contactEmail].join(' '),
          builder: (page) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final c in page) _row(state, c, manage)],
          ),
        ),
    ]);
  }

  Widget _row(AppState state, Coach c, bool manage) {
    final guest = state.clubs.any((x) => x.id == c.clubId && x.guest);
    return Container(
      key: ValueKey('tournament-account:${c.userId}'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: UIColor.white,
        border: Border.all(color: UIColor.lineSoft),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            AppIconBadge(Icons.confirmation_number_outlined, red: !c.active, size: 34),
            const SizedBox(width: 10),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(c.fullName, style: AppTextStyle.bodyStrong),
                  AppPill(guest ? 'Đơn vị ngoài LĐ' : 'CLB liên đoàn', red: guest),
                  c.active ? const AppPill('Đang hoạt động') : const AppPill('Đã khóa', red: true),
                ]),
                Text(['Đăng nhập: ${loginName(c.email)}', ?c.phone, ?c.contactEmail].join(' · '), style: AppTextStyle.small),
                Text(
                  '${state.unitName(widget.tournament.id, c.clubId)} · tạo ${formatDate(c.createdAt?.toLocal())}'
                  ' · đăng nhập gần nhất ${formatDateTime(c.lastSignInAt)}',
                  style: AppTextStyle.small,
                ),
              ]),
            ),
          ]),
        ),
        if (manage)
          Wrap(spacing: 6, runSpacing: 6, children: [
            AppOutlineButton(
              label: 'Đặt lại mật khẩu',
              icon: Icons.key_outlined,
              compact: true,
              onPressed: () => showResetPasswordDialog(context, userId: c.userId, login: loginName(c.email)),
            ),
            AppOutlineButton(
              key: ValueKey('tournament-account-lock:${c.userId}'),
              label: c.active ? 'Khóa' : 'Mở khóa',
              icon: c.active ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
              compact: true,
              onPressed: () => _toggleLock(c),
            ),
            AppOutlineButton(
              key: ValueKey('tournament-account-remove:${c.userId}'),
              label: 'Gỡ',
              icon: Icons.person_remove_outlined,
              compact: true,
              onPressed: () => _remove(c),
            ),
          ]),
      ]),
    );
  }
}
