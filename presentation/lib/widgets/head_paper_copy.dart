import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/camera_dialog.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:presentation/widgets/person_profile.dart';
import 'package:ui_kit/ui_kit.dart';

// "Bản liên đoàn lưu" (request of 2026-12-13): the federation keeps its own copy of each Trưởng
// CLB's four papers (CCCD front and back, application, founding decision) to compare with the ones
// the person sent with the profile. Masters, the kế toán and the tổng thư ký keep it, the chủ tịch
// views it, club accounts never see it.

/// Each paper twice, side by side: "Gửi" (what the Trưởng CLB sent) and "Lưu" (the federation's
/// copy), with the copy's note and, for those who keep it, the button that edits it.
class HeadPaperCompare extends StatelessWidget {
  final ClubPerson head;

  /// Width of one thumbnail.
  final double width;

  /// Shows [HeadPaperCopyButton] below; false when the caller puts it with its own buttons.
  final bool button;

  const HeadPaperCompare(this.head, {super.key, this.width = 52, this.button = true});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final sent = head.profile?.files ?? const <ProfileFile, String>{};
    final copy = state.headPaperCopies[head.userId];
    final lost = {for (final f in ProfileFile.values) if (head.profile?.isLost(f) ?? false) f};
    // the CCCD is a card (landscape), the application and the decision are A4 pages
    (double, double) size(ProfileFile f) => f.imageOnly ? (width * 1.4, width * 0.9) : (width, width * 1.4);
    Widget thumb(ProfileFile f, String? path, String caption, String title) => Column(mainAxisSize: MainAxisSize.min, children: [
          ProfileFileThumb(path: path, title: title, width: size(f).$1, height: size(f).$2),
          const SizedBox(height: 2),
          SizedBox(width: size(f).$1, child: Text(caption, style: AppTextStyle.small)),
        ]);
    Widget pair(ProfileFile f) => SizedBox(
          key: ValueKey('head-copy-pair:${f.name}'),
          width: size(f).$1 * 2 + 8,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.label, style: AppTextStyle.small, maxLines: 2),
            const SizedBox(height: 4),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              thumb(f, sent[f], lost.contains(f) ? 'Thất lạc' : 'Gửi', '${f.label} · ${head.name} gửi'),
              const SizedBox(width: 8),
              thumb(f, copy?.files[f], 'Lưu', '${f.label} · bản liên đoàn lưu'),
            ]),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Đối chiếu giấy tờ', style: AppTextStyle.label),
      Text('Gửi: bản Trưởng CLB gửi · Lưu: bản liên đoàn lưu', style: AppTextStyle.small),
      const SizedBox(height: 8),
      // the two CCCD sides, then the two papers: each group wraps on its own on phones, and pairs
      // line up at the bottom whatever the length of their label
      Wrap(spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
        for (final group in [
          [for (final f in ProfileFile.values) if (f.imageOnly) f],
          [for (final f in ProfileFile.values) if (!f.imageOnly) f],
        ])
          Wrap(spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
            for (final f in group) pair(f),
          ]),
      ]),
      if (lost.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          'Trưởng CLB báo thất lạc: ${lost.map((f) => f.label).join(', ')}. Đối chiếu với bản liên đoàn lưu trước khi xác thực.',
          style: AppTextStyle.bodyStrong.copyWith(color: UIColor.warning),
        ),
      ],
      if (copy?.note != null) ...[
        const SizedBox(height: 6),
        Text('Ghi chú đối chiếu: ${copy!.note}', style: AppTextStyle.small),
      ],
      if (copy?.updatedAt != null) Text('Bản liên đoàn cập nhật lúc ${formatDateTime(copy!.updatedAt)}', style: AppTextStyle.small),
      if (button && state.canEditHeadPaperCopies) ...[const SizedBox(height: 8), HeadPaperCopyButton(head)],
    ]);
  }
}

/// Opens the federation's copy of [head]'s papers (masters, kế toán, tổng thư ký; nothing for
/// the others).
class HeadPaperCopyButton extends StatelessWidget {
  final ClubPerson head;

  const HeadPaperCopyButton(this.head, {super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.canEditHeadPaperCopies) return const SizedBox.shrink();
    return AppOutlineButton(
      key: ValueKey('head-copy:${head.userId}'),
      label: state.headPaperCopies.containsKey(head.userId) ? 'Sửa bản liên đoàn lưu' : 'Tải bản liên đoàn lưu',
      icon: Icons.upload_file_outlined,
      compact: true,
      onPressed: () => showHeadPaperCopyDialog(context, head),
    );
  }
}

/// Masters, kế toán, tổng thư ký: the federation's copy of [head]'s papers, each next to the one
/// the person sent.
Future<void> showHeadPaperCopyDialog(BuildContext context, ClubPerson head) =>
    showDialog(context: context, builder: (_) => _HeadPaperCopyDialog(head: head));

class _HeadPaperCopyDialog extends StatefulWidget {
  final ClubPerson head;

  const _HeadPaperCopyDialog({required this.head});

  @override
  State<_HeadPaperCopyDialog> createState() => _HeadPaperCopyDialogState();
}

class _HeadPaperCopyDialogState extends State<_HeadPaperCopyDialog> {
  late final HeadPaperCopy? _copy = AppScope.read(context).headPaperCopies[widget.head.userId];
  late final Map<ProfileFile, String> _keep = {...?_copy?.files};
  final Map<ProfileFile, PickedFile> _add = {};
  late final _note = TextEditingController(text: _copy?.note ?? '');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await state.saveHeadPaperCopy(widget.head.userId, keep: _keep, add: _add, note: _note.text);
      messenger.showSnackBar(SnackBar(content: Text('Đã lưu bản liên đoàn lưu của ${widget.head.name}.')));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _paper(ProfileFile f, bool wide) {
    final head = widget.head;
    final sent = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text('Trưởng CLB gửi', style: AppTextStyle.small),
      const SizedBox(height: 4),
      ProfileFileThumb(
        path: head.profile?.files[f],
        title: '${f.label} · ${head.name} gửi',
        // the CCCD is a card (landscape)
        width: f.imageOnly ? 100 : 64,
        height: f.imageOnly ? 64 : 88,
      ),
    ]);
    final kept = PaperPickField(
      key: ValueKey('head-copy-field:${f.name}'),
      label: 'Bản liên đoàn lưu',
      previewTitle: '${f.label} · bản liên đoàn lưu',
      existingPath: _keep[f],
      picked: _add[f],
      // the federation's copy may be a scan, so a PDF is taken for the CCCD too
      camera: f.imageOnly ? CameraGuide.idCard : CameraGuide.documentPortrait,
      onPicked: (file) => setState(() => _add[f] = file),
      onClear: () => setState(() => _add.remove(f)),
      onRemove: () => setState(() => _keep.remove(f)),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(f.label, style: AppTextStyle.label),
      const SizedBox(height: 6),
      if (wide)
        // one width for both shapes, so the federation's fields line up
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 100, child: sent),
          const SizedBox(width: 14),
          Expanded(child: kept),
        ])
      else ...[
        sent,
        const SizedBox(height: 8),
        kept,
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Bản liên đoàn lưu',
        subtitle: 'Trưởng CLB ${widget.head.name}',
        maxWidth: 640,
        body: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 460;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              'Liên đoàn lưu bản giấy tờ của Trưởng CLB để đối chiếu với bản người này gửi kèm hồ sơ. Câu lạc bộ không xem được '
              'mục này.',
              style: AppTextStyle.small,
            ),
            for (final f in ProfileFile.values) ...[const SizedBox(height: 14), _paper(f, wide)],
            const SizedBox(height: 14),
            AppTextField(
              key: const ValueKey('head-copy-note'),
              label: 'Ghi chú đối chiếu (không bắt buộc)',
              controller: _note,
              maxLength: 500,
              maxLines: 3,
            ),
            if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
          ]);
        }),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          AppButton(
            key: const ValueKey('head-copy-save'),
            label: 'Lưu',
            icon: Icons.save_outlined,
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ],
      );
}
