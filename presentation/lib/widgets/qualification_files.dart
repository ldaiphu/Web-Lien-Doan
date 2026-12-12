import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// Scanned qualification files (bằng cấp, chứng chỉ) of a board member or a club official, in a
/// form: the saved ones open through [signedUrl], new ones are uploaded when the form is saved.
class QualificationFiles extends StatelessWidget {
  final List<String> existing;
  final List<PickedFile> added;
  final int max;
  final ValueChanged<PickedFile> onAdd;
  final ValueChanged<String> onRemoveExisting;
  final ValueChanged<PickedFile> onRemoveAdded;
  final Future<String?> Function(String path) signedUrl;

  const QualificationFiles({
    super.key,
    required this.existing,
    required this.added,
    required this.max,
    required this.onAdd,
    required this.onRemoveExisting,
    required this.onRemoveAdded,
    required this.signedUrl,
  });

  Future<void> _pick(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final f = await pickFile(accept: kDocumentAccept);
    if (f == null) return;
    if (f.bytes.length > kDocumentMaxBytes) {
      messenger.showSnackBar(const SnackBar(content: Text('Tệp quá lớn (tối đa 10 MB).'), backgroundColor: UIColor.redText));
      return;
    }
    onAdd(f);
  }

  @override
  Widget build(BuildContext context) {
    final count = existing.length + added.length;
    Widget tile(String name, {VoidCallback? onOpen, required VoidCallback onRemove}) => Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(border: Border.all(color: UIColor.fieldLine), borderRadius: BorderRadius.circular(8)),
          child: Row(children: [
            const Icon(Icons.description_outlined, size: 18, color: UIColor.iconMuted),
            const SizedBox(width: 8),
            Expanded(child: Text(name, style: AppTextStyle.body, overflow: TextOverflow.ellipsis)),
            if (onOpen != null) AppIconButton(icon: Icons.visibility_outlined, tooltip: 'Xem', onPressed: onOpen),
            AppIconButton(icon: Icons.close_rounded, tooltip: 'Bỏ tệp', onPressed: onRemove),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Tệp trình độ chuyên môn (bằng cấp, chứng chỉ; tối đa $max tệp)', style: AppTextStyle.label),
      const SizedBox(height: 6),
      for (final (i, p) in existing.indexed)
        tile(
          'Tệp ${i + 1}.${p.split('.').last}',
          onOpen: () => showFilePreview(
            context,
            title: 'Trình độ chuyên môn',
            fileName: p.split('/').last,
            signedUrl: () => signedUrl(p),
          ),
          onRemove: () => onRemoveExisting(p),
        ),
      for (final f in added) tile('${f.name} (mới)', onRemove: () => onRemoveAdded(f)),
      if (count < max)
        Align(
          alignment: Alignment.centerLeft,
          child: AppOutlineButton(
            label: 'Thêm tệp',
            icon: Icons.attach_file_rounded,
            compact: true,
            onPressed: () => _pick(context),
          ),
        ),
    ]);
  }
}
