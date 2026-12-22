import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Red count bubble over the bell (hidden when everything is read).
class _Bubble extends StatelessWidget {
  final int count;
  final Widget child;

  const _Bubble({required this.count, required this.child});

  @override
  Widget build(BuildContext context) => Badge(
        isLabelVisible: count > 0,
        backgroundColor: UIColor.red,
        textColor: UIColor.white,
        label: Text(count > 99 ? '99+' : '$count'),
        child: child,
      );
}

/// Bell button for the phone app bar.
class NotificationBell extends StatelessWidget {
  final bool onDark;

  const NotificationBell({super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return IconButton(
      tooltip: 'Thông báo',
      onPressed: () => showNotificationsPanel(context),
      icon: _Bubble(
        count: state.unreadNotifications,
        child: Icon(Icons.notifications_none_rounded, color: onDark ? UIColor.white : UIColor.iconFg),
      ),
    );
  }
}

/// "Thông báo" row at the top of the sidebar, with the unread bubble.
class NotificationNavItem extends StatelessWidget {
  final VoidCallback? onOpened;

  const NotificationNavItem({super.key, this.onOpened});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final unread = state.unreadNotifications;
    return Material(
      color: UIColor.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        hoverColor: UIColor.sidebarActive,
        onTap: () {
          onOpened?.call();
          showNotificationsPanel(context);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(children: [
            Icon(Icons.notifications_none_rounded, size: 18, color: unread > 0 ? UIColor.white : UIColor.sidebarText),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Thông báo',
                  style: AppTextStyle.nav.copyWith(color: unread > 0 ? UIColor.white : null), overflow: TextOverflow.ellipsis),
            ),
            if (unread > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: UIColor.red, borderRadius: BorderRadius.circular(20)),
                child: Text(unread > 99 ? '99+' : '$unread', style: AppTextStyle.pill.copyWith(color: UIColor.white)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// List of recent notifications; tapping one opens its page.
Future<void> showNotificationsPanel(BuildContext context) async {
  final state = AppScope.read(context);
  await state.loadNotifications();
  if (!context.mounted) return;
  await showDialog<void>(context: context, builder: (_) => const _NotificationsDialog());
}

class _NotificationsDialog extends StatefulWidget {
  const _NotificationsDialog();

  @override
  State<_NotificationsDialog> createState() => _NotificationsDialogState();
}

class _NotificationsDialogState extends State<_NotificationsDialog> {
  /// True while the user ticks notifications to delete.
  bool _selecting = false;
  final _picked = <int>{};
  bool _busy = false;

  void _toggle(int id) => setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));

  Future<void> _delete(List<int> ids, {required bool all}) async {
    if (ids.isEmpty) return;
    final ok = await confirmDialog(
      context,
      title: all ? 'Xóa tất cả thông báo?' : 'Xóa ${ids.length} thông báo?',
      message: 'Thông báo chỉ bị xóa khỏi cửa sổ thông báo của tài khoản bạn; các tài khoản khác vẫn thấy. '
          'Không khôi phục lại được.',
      confirmLabel: all ? 'Xóa tất cả' : 'Xóa',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final state = AppScope.read(context);
    final done = await runWithFeedback(context, () => state.hideNotifications(ids),
        success: all ? 'Đã xóa tất cả thông báo.' : 'Đã xóa ${ids.length} thông báo.');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (done) {
        _picked.removeAll(ids);
        if (state.notifications.isEmpty) _selecting = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = state.notifications;
    _picked.removeWhere((id) => !list.any((n) => n.id == id));
    final readIds = [for (final n in list) if (n.read) n.id];
    final selecting = _selecting && list.isNotEmpty;
    return AppDialog(
      title: 'Thông báo',
      subtitle: selecting
          ? 'Chọn thông báo cần xóa · đã chọn ${_picked.length}/${list.length}'
          : state.unreadNotifications == 0
              ? 'Không có thông báo mới.'
              : '${state.unreadNotifications} thông báo chưa đọc',
      maxWidth: 520,
      body: list.isEmpty
          ? const AppEmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'Chưa có thông báo',
              message: 'Đề xuất thi đai, danh sách, văn bản và kết quả mới sẽ hiện ở đây.',
            )
          : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (selecting) ...[
                Wrap(spacing: 8, runSpacing: 8, children: [
                  AppOutlineButton(
                    key: const ValueKey('notifications-pick-all'),
                    compact: true,
                    icon: _picked.length == list.length ? Icons.check_box_outlined : Icons.check_box_outline_blank_rounded,
                    label: _picked.length == list.length ? 'Bỏ chọn tất cả' : 'Chọn tất cả (${list.length})',
                    onPressed: () => setState(() =>
                        _picked.length == list.length ? _picked.clear() : _picked.addAll([for (final n in list) n.id])),
                  ),
                  if (readIds.isNotEmpty)
                    AppOutlineButton(
                      key: const ValueKey('notifications-pick-read'),
                      compact: true,
                      icon: Icons.done_all_rounded,
                      label: 'Chọn thông báo đã đọc (${readIds.length})',
                      onPressed: () => setState(() => _picked
                        ..clear()
                        ..addAll(readIds)),
                    ),
                ]),
                const SizedBox(height: 10),
              ],
              for (final n in list)
                _NotificationTile(
                  n,
                  picked: selecting ? _picked.contains(n.id) : null,
                  onPick: () => _toggle(n.id),
                ),
            ]),
      actions: selecting
          ? [
              AppOutlineButton(
                key: const ValueKey('notifications-cancel'),
                label: 'Xong',
                onPressed: _busy ? null : () => setState(() {
                  _selecting = false;
                  _picked.clear();
                }),
              ),
              AppOutlineButton(
                key: const ValueKey('notifications-delete-all'),
                danger: true,
                icon: Icons.delete_sweep_outlined,
                label: 'Xóa tất cả',
                onPressed: _busy ? null : () => _delete([for (final n in list) n.id], all: true),
              ),
              AppButton(
                key: const ValueKey('notifications-delete'),
                icon: Icons.delete_outline_rounded,
                loading: _busy,
                label: _picked.isEmpty ? 'Xóa đã chọn' : 'Xóa ${_picked.length} thông báo',
                onPressed: _picked.isEmpty ? null : () => _delete(_picked.toList(), all: _picked.length == list.length),
              ),
            ]
          : [
              if (state.unreadNotifications > 0)
                AppOutlineButton(label: 'Đánh dấu đã đọc tất cả', icon: Icons.done_all_rounded, onPressed: state.markNotificationsRead),
              if (list.isNotEmpty)
                AppOutlineButton(
                  key: const ValueKey('notifications-select'),
                  label: 'Xóa thông báo',
                  icon: Icons.delete_outline_rounded,
                  onPressed: () => setState(() {
                    _selecting = true;
                    _picked.clear();
                  }),
                ),
              AppButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
            ],
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final AppNotification n;

  /// Null outside the delete mode; otherwise whether this one is ticked.
  final bool? picked;
  final VoidCallback onPick;

  const _NotificationTile(this.n, {this.picked, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final selecting = picked != null;
    return InkWell(
      key: ValueKey('notification:${n.id}'),
      borderRadius: BorderRadius.circular(10),
      onTap: selecting
          ? onPick
          : () {
              Navigator.of(context).pop();
              AppScope.read(context).openNotification(n);
            },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: n.read ? UIColor.white : UIColor.redSoft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: picked == true ? UIColor.red : (n.read ? UIColor.line : UIColor.redLine)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (selecting)
            SizedBox(
              width: 22,
              height: 22,
              child: Checkbox(
                key: ValueKey('notification-pick:${n.id}'),
                value: picked,
                onChanged: (_) => onPick(),
                activeColor: UIColor.red,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            )
          else
            Icon(n.read ? Icons.notifications_none_rounded : Icons.notifications_active_outlined,
                size: 18, color: n.read ? UIColor.iconMuted : UIColor.redText),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n.title, style: AppTextStyle.bodyStrong),
              if (n.body != null && n.body!.isNotEmpty) ...[const SizedBox(height: 3), Text(n.body!, style: AppTextStyle.small)],
              const SizedBox(height: 4),
              Text(formatDateTime(n.createdAt), style: AppTextStyle.meta),
            ]),
          ),
        ]),
      ),
    );
  }
}
