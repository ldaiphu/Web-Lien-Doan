import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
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

class _NotificationsDialog extends StatelessWidget {
  const _NotificationsDialog();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = state.notifications;
    return AppDialog(
      title: 'Thông báo',
      subtitle: state.unreadNotifications == 0 ? 'Không có thông báo mới.' : '${state.unreadNotifications} thông báo chưa đọc',
      maxWidth: 520,
      body: list.isEmpty
          ? const AppEmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'Chưa có thông báo',
              message: 'Đề xuất thi đai, danh sách, văn bản và kết quả mới sẽ hiện ở đây.',
            )
          : Column(mainAxisSize: MainAxisSize.min, children: [
              for (final n in list) _NotificationTile(n),
            ]),
      actions: [
        if (state.unreadNotifications > 0)
          AppOutlineButton(label: 'Đánh dấu đã đọc tất cả', icon: Icons.done_all_rounded, onPressed: state.markNotificationsRead),
        AppButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final AppNotification n;

  const _NotificationTile(this.n);

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          Navigator.of(context).pop();
          AppScope.read(context).openNotification(n);
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: n.read ? UIColor.white : UIColor.redSoft,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: n.read ? UIColor.line : UIColor.redLine),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
