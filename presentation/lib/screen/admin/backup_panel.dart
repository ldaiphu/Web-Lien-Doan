import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Sao lưu toàn bộ dữ liệu" at the top of "Xuất dữ liệu", for masters: one ZIP with every table
/// they can read, one JSON file each. Pictures and attached files stay on the server.
class BackupPanel extends StatefulWidget {
  const BackupPanel({super.key});

  @override
  State<BackupPanel> createState() => _BackupPanelState();
}

class _BackupPanelState extends State<BackupPanel> {
  (int, int)? _progress;
  List<BackupTable>? _done;
  String? _error;

  Future<void> _run(AppState state) async {
    setState(() {
      _progress = (0, kBackupTables.length);
      _done = null;
      _error = null;
    });
    try {
      final tables = await state.readBackup(onProgress: (done, total) {
        if (mounted) setState(() => _progress = (done, total));
      });
      final at = state.clock();
      if (tables.every((t) => !t.ok)) throw const AppException('Không đọc được bảng nào. Kiểm tra mạng rồi thử lại.');
      downloadBytes(backupZip(tables, at), backupFileName(at), 'application/zip');
      state.markBackedUp(at);
      if (mounted) setState(() => _done = tables);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final last = state.lastBackup;
    String two(int n) => n.toString().padLeft(2, '0');
    String when(DateTime d) => '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
    final days = last == null ? null : state.clock().difference(last).inDays;
    final progress = _progress;
    final done = _done;
    final failed = done?.where((t) => !t.ok).toList() ?? const <BackupTable>[];
    return AppPanel(
      key: const ValueKey('backup-panel'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const AppIconBadge(Icons.backup_outlined, red: true, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text('Sao lưu toàn bộ dữ liệu', style: AppTextStyle.h3)),
        ]),
        const SizedBox(height: 8),
        Text(
          'Tải một file ZIP chứa mọi bảng dữ liệu: câu lạc bộ, tài khoản, hồ sơ thành viên, giải đấu, kết quả, '
          'thi thăng đai, giấy chứng nhận, lệ phí, thu chi, điểm danh, học phí. Mỗi bảng là một file JSON. '
          'Ảnh và tệp đính kèm vẫn nằm trên máy chủ, file chỉ ghi đường dẫn tới chúng. Nên sao lưu mỗi tuần, '
          'và trước mỗi giải hoặc kỳ thi.',
          style: AppTextStyle.muted,
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: UIColor.redSoft, borderRadius: BorderRadius.circular(10)),
          child: Text(
            'File có dữ liệu cá nhân của thành viên, có cả trẻ em: cất ở nơi an toàn (ổ cứng riêng, USB), '
            'không gửi qua Zalo, email hay mạng xã hội.',
            style: AppTextStyle.small,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          key: const ValueKey('backup-last'),
          last == null
              ? 'Máy này chưa sao lưu lần nào.'
              : 'Lần sao lưu gần nhất trên máy này: ${when(last)}${days! >= 1 ? ' ($days ngày trước)' : ''}.',
          style: (days == null || days >= 7) ? AppTextStyle.bodyStrong.copyWith(color: UIColor.redText) : AppTextStyle.body,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppButton(
            key: const ValueKey('backup-download'),
            label: progress == null ? 'Tải bản sao lưu (ZIP)' : 'Đang đọc ${progress.$1}/${progress.$2} bảng…',
            icon: Icons.download_rounded,
            onPressed: progress == null ? () => _run(state) : null,
          ),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, key: const ValueKey('backup-error'), style: AppTextStyle.small.copyWith(color: UIColor.redText)),
        ],
        if (done != null) ...[
          const SizedBox(height: 10),
          Text(
            key: const ValueKey('backup-summary'),
            'Đã tải bản sao lưu: ${done.where((t) => t.ok).length} bảng, '
            '${done.fold(0, (n, t) => n + t.rows.length)} dòng.',
            style: AppTextStyle.bodyStrong.copyWith(color: UIColor.success),
          ),
          if (failed.isNotEmpty)
            Text(
              key: const ValueKey('backup-failed'),
              'Không đọc được ${failed.length} bảng: ${failed.map((t) => t.name).join(', ')}. '
              'Danh sách và lý do có trong file DOC-TRUOC.txt.',
              style: AppTextStyle.small.copyWith(color: UIColor.redText),
            ),
        ],
      ]),
    );
  }
}
