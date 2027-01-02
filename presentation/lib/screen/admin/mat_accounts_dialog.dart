import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Tài khoản thư ký sàn": one account per mat of [t]'s schedule (the user, 2027-01-01). Each signs
/// in to the brackets "Lịch thi đấu" puts on its mat and records their bouts, nothing else.
Future<void> showMatAccountsDialog(BuildContext context, Tournament t, {required int mats}) => showDialog(
      context: context,
      builder: (_) => MatAccountsDialog(tournament: t, mats: mats),
    );

/// A password easy to read out at the table: no 0/O or 1/l.
String newMatPassword([Random? random]) {
  const letters = 'abcdefghjkmnpqrstuvwxyz23456789';
  final r = random ?? Random.secure();
  return List.generate(8, (_) => letters[r.nextInt(letters.length)]).join();
}

class MatAccountsDialog extends StatefulWidget {
  final Tournament tournament;
  final int mats;

  const MatAccountsDialog({super.key, required this.tournament, required this.mats});

  @override
  State<MatAccountsDialog> createState() => _MatAccountsDialogState();
}

class _MatAccountsDialogState extends State<MatAccountsDialog> {
  List<MatAccount>? _accounts;
  String? _error;
  int? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await AppScope.read(context).matAccounts(widget.tournament.id!);
      if (mounted) setState(() => _accounts = list);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  /// Runs [action] for [mat]'s row; true when it worked.
  Future<bool> _run(int mat, Future<void> Function() action) async {
    setState(() => _busy = mat);
    try {
      await action();
      await _load();
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message), backgroundColor: UIColor.redText));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
    return false;
  }

  /// The login and the new password, once: the site keeps no password.
  Future<void> _show(int mat, String login, String password) => showDialog(
        context: context,
        builder: (ctx) => AppDialog(
          key: const ValueKey('mat-account-shown'),
          title: 'Tài khoản thư ký sàn · Thảm $mat',
          maxWidth: 420,
          body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text('Tên đăng nhập', style: AppTextStyle.label),
            SelectableText(login, key: const ValueKey('mat-account-login'), style: AppTextStyle.h2),
            const SizedBox(height: 10),
            Text('Mật khẩu', style: AppTextStyle.label),
            SelectableText(password, key: const ValueKey('mat-account-password'), style: AppTextStyle.h2),
            const SizedBox(height: 12),
            Text(
              'Ghi lại hoặc chụp màn hình để đưa cho thư ký thảm: web không lưu mật khẩu và không hiện lại. '
              'Quên thì bấm "Đặt lại mật khẩu".',
              style: AppTextStyle.small,
            ),
          ]),
          actions: [
            AppOutlineButton(
              label: 'Chép',
              icon: Icons.copy_rounded,
              onPressed: () => Clipboard.setData(ClipboardData(text: 'Tên đăng nhập: $login\nMật khẩu: $password')),
            ),
            AppButton(label: 'Xong', onPressed: () => Navigator.of(ctx).pop()),
          ],
        ),
      );

  Future<void> _create(int mat) async {
    final password = newMatPassword();
    var login = '';
    final state = AppScope.read(context);
    final ok = await _run(mat, () async => login = await state.createMatAccount(widget.tournament.id!, mat, password));
    if (ok && mounted) await _show(mat, login, password);
  }

  Future<void> _reset(MatAccount a) async {
    final password = newMatPassword();
    final state = AppScope.read(context);
    final ok = await _run(a.mat, () => state.resetMatAccountPassword(a.userId, password));
    if (ok && mounted) await _show(a.mat, a.login, password);
  }

  Future<void> _remove(MatAccount a) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa tài khoản thảm ${a.mat}?',
      message: 'Tài khoản ${a.login} không đăng nhập được nữa. Kết quả đã ghi vẫn giữ nguyên.',
    );
    if (ok && mounted) await _run(a.mat, () => AppScope.read(context).removeMatAccount(a.userId));
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _accounts;
    return AppDialog(
      key: const ValueKey('mat-accounts-dialog'),
      title: 'Tài khoản thư ký sàn',
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(
          'Mỗi thảm một tài khoản. Đăng nhập bằng tài khoản thảm chỉ thấy sơ đồ các nội dung mà lịch đã lưu xếp ở thảm đó, '
          'mở bảng điểm và ghi kết quả trận; không xem hồ sơ, lệ phí, đăng ký. Chuyển một nội dung sang thảm khác rồi lưu lịch thì '
          'quyền đi theo. Tài khoản dùng được đến hết ngày sau ngày thi đấu cuối, và không sửa được kết quả sau khi đã '
          '"Cập nhật thành tích vào hồ sơ".',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 12),
        if (_error != null)
          Text(_error!, style: AppTextStyle.small.copyWith(color: UIColor.redText))
        else if (accounts == null)
          const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
        else
          for (var mat = 1; mat <= widget.mats; mat++) _row(mat, accounts.where((a) => a.mat == mat).firstOrNull),
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }

  Widget _row(int mat, MatAccount? a) {
    final busy = _busy != null;
    return Padding(
      key: ValueKey('mat-account:$mat'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(width: 70, child: Text('Thảm $mat', style: AppTextStyle.h3)),
        if (a == null)
          AppButton(
            key: ValueKey('mat-account-create:$mat'),
            label: 'Tạo tài khoản',
            icon: Icons.person_add_alt_1_rounded,
            loading: _busy == mat,
            onPressed: busy ? null : () => _create(mat),
          )
        else ...[
          Text(a.login, style: AppTextStyle.body),
          AppOutlineButton(
            key: ValueKey('mat-account-reset:$mat'),
            label: 'Đặt lại mật khẩu',
            compact: true,
            onPressed: busy ? null : () => _reset(a),
          ),
          AppOutlineButton(
            key: ValueKey('mat-account-remove:$mat'),
            label: 'Xóa',
            danger: true,
            compact: true,
            onPressed: busy ? null : () => _remove(a),
          ),
        ],
      ]),
    );
  }
}
