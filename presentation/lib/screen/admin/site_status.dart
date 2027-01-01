import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

/// Set by the deploy workflow: when this build was made and from which commit.
const kBuildTime = String.fromEnvironment('APP_BUILT');
const kBuildCommit = String.fromEnvironment('APP_COMMIT');

/// File storage included in the Supabase Pro plan (the project is on Pro since 2027-01-01).
const kStorageQuotaBytes = 100 * 1024 * 1024 * 1024;

/// "Tình trạng web", for masters: which build runs and how much file storage is used, so a phone
/// shows both without a computer.
class SiteStatusPanel extends StatefulWidget {
  const SiteStatusPanel({super.key});

  @override
  State<SiteStatusPanel> createState() => _SiteStatusPanelState();
}

class _SiteStatusPanelState extends State<SiteStatusPanel> {
  Future<int?>? _used;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _used ??= AppScope.of(context).repo.storageUsedBytes();
  }

  @override
  Widget build(BuildContext context) {
    final built = DateTime.tryParse(kBuildTime)?.toLocal();
    return AppPanel(
      key: const ValueKey('site-status'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const AppIconBadge(Icons.monitor_heart_outlined),
          const SizedBox(width: 12),
          Expanded(child: Text('Tình trạng web', style: AppTextStyle.h3)),
        ]),
        const SizedBox(height: 12),
        Text.rich(
          key: const ValueKey('site-status-build'),
          TextSpan(children: [
            TextSpan(text: 'Phiên bản web: ', style: AppTextStyle.body),
            TextSpan(
              text: built == null ? 'bản chạy thử trên máy' : 'cập nhật ${formatDateTime(built)}',
              style: AppTextStyle.bodyStrong,
            ),
            if (kBuildCommit.isNotEmpty) TextSpan(text: ' · mã ${kBuildCommit.substring(0, kBuildCommit.length.clamp(0, 7))}', style: AppTextStyle.small),
          ]),
        ),
        FutureBuilder<int?>(
          future: _used,
          builder: (context, snap) {
            final used = snap.data;
            if (used == null) return const SizedBox.shrink();
            final share = used / kStorageQuotaBytes;
            final high = share >= 0.8;
            return Padding(
              key: const ValueKey('site-status-storage'),
              padding: const EdgeInsets.only(top: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: 'Ảnh và file đã lưu: ', style: AppTextStyle.body),
                  TextSpan(
                    text: '${formatBytes(used)} / 100 GB (${(share * 100).round()} %)',
                    style: AppTextStyle.bodyStrong.copyWith(color: high ? UIColor.redText : null),
                  ),
                ])),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: share.clamp(0.0, 1.0),
                    minHeight: 8,
                    color: high ? UIColor.red : UIColor.success,
                    backgroundColor: UIColor.iconBg,
                  ),
                ),
                if (high) ...[
                  const SizedBox(height: 6),
                  Text('Sắp hết dung lượng của gói Supabase: dọn bớt ảnh cũ hoặc mua thêm dung lượng.', style: AppTextStyle.small),
                ],
              ]),
            );
          },
        ),
      ]),
    );
  }
}
