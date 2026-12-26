import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Dọn ảnh đơn vị ngoài": deletes the pictures units outside the federation sent for [t], once it is
/// over. Pictures of medal winners and certificate holders stay.
Future<void> showGuestFilesDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, builder: (_) => _GuestFilesDialog(tournament: t));

String _mb(Iterable<GuestFile> files) => '${(files.fold(0, (s, f) => s + f.size) / 1048576).toStringAsFixed(1).replaceAll('.', ',')} MB';

class _GuestFilesDialog extends StatefulWidget {
  final Tournament tournament;

  const _GuestFilesDialog({required this.tournament});

  @override
  State<_GuestFilesDialog> createState() => _GuestFilesDialogState();
}

class _GuestFilesDialogState extends State<_GuestFilesDialog> {
  List<GuestFile>? _files;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final files = await AppScope.read(context).guestUnitFiles(widget.tournament.id!);
      if (mounted) setState(() => _files = files);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  Future<void> _delete(List<GuestFile> files) async {
    final state = AppScope.read(context);
    final ok = await confirmDialog(context,
        title: 'Xóa ${files.length} ảnh?',
        message: 'Ảnh xóa rồi không lấy lại được. Thẻ VĐV của những người này khi mở lại sẽ không còn ảnh.',
        confirmLabel: 'Xóa ảnh');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    var gone = 0;
    final done = await runWithFeedback(context, () async => gone = await state.deleteGuestUnitFiles([for (final f in files) f.path]));
    if (!mounted) return;
    if (done) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã xóa $gone ảnh.')));
    setState(() {
      _busy = false;
      _files = null;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final files = _files;
    final kept = [for (final f in files ?? const <GuestFile>[]) if (f.kept) f];
    final free = [for (final f in files ?? const <GuestFile>[]) if (!f.kept) f];
    return AppDialog(
      key: const ValueKey('guest-files-dialog'),
      title: 'Dọn ảnh đơn vị ngoài liên đoàn',
      subtitle: widget.tournament.name,
      maxWidth: 520,
      body: _error != null
          ? AppNotice(_error!, error: true)
          : files == null
              ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(
                    free.isEmpty ? 'Không còn ảnh nào cần dọn.' : 'Có thể xóa ${free.length} ảnh (${_mb(free)}).',
                    key: const ValueKey('guest-files-free'),
                    style: AppTextStyle.bodyStrong,
                  ),
                  if (kept.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Giữ lại ${kept.length} ảnh (${_mb(kept)}) đang dùng cho kết quả, giấy chứng nhận hoặc hồ sơ.',
                      key: const ValueKey('guest-files-kept'),
                      style: AppTextStyle.body,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text('Số đoàn, số VĐV, lệ phí, kết quả và mã QR của giải không thay đổi.', style: AppTextStyle.muted),
                ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: _busy ? null : () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('guest-files-delete'),
          label: free.isEmpty ? 'Xóa ảnh' : 'Xóa ${free.length} ảnh',
          icon: Icons.delete_sweep_outlined,
          loading: _busy,
          onPressed: _busy || free.isEmpty ? null : () => _delete(free),
        ),
      ],
    );
  }
}
