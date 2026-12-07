import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// File types the documents bucket accepts.
const String kDocumentAccept = '.pdf,.jpg,.jpeg,.png,.webp,.doc,.docx,.xls,.xlsx';
const int kDocumentMaxBytes = 10 * 1024 * 1024;

/// Picks a file and sends it with [meta] (club, direction, kind, links, title).
class UploadDocumentButton extends StatefulWidget {
  final String label;
  final ClubDocument meta;
  final bool outlined;

  const UploadDocumentButton({super.key, required this.label, required this.meta, this.outlined = false});

  @override
  State<UploadDocumentButton> createState() => _UploadDocumentButtonState();
}

class _UploadDocumentButtonState extends State<UploadDocumentButton> {
  bool _busy = false;

  Future<void> _upload() async {
    final messenger = ScaffoldMessenger.of(context);
    final state = AppScope.read(context);
    final file = await pickFile(accept: kDocumentAccept);
    if (file == null || !mounted) return;
    if (file.bytes.length > kDocumentMaxBytes) {
      messenger.showSnackBar(const SnackBar(content: Text('Tệp quá lớn (tối đa 10 MB).'), backgroundColor: UIColor.redText));
      return;
    }
    setState(() => _busy = true);
    await runWithFeedback(context, () => state.sendDocument(widget.meta, file), success: 'Đã gửi "${file.name}".');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => widget.outlined
      ? AppOutlineButton(label: widget.label, icon: Icons.upload_file_rounded, loading: _busy, onPressed: _upload)
      : AppButton(label: widget.label, icon: Icons.upload_file_rounded, loading: _busy, onPressed: _upload);
}

IconData _fileIcon(String? mime) {
  final m = mime ?? '';
  if (m == 'application/pdf') return Icons.picture_as_pdf_outlined;
  if (m.startsWith('image/')) return Icons.image_outlined;
  if (m.contains('sheet') || m.contains('excel')) return Icons.table_chart_outlined;
  return Icons.description_outlined;
}

/// One exchanged file: title, kind, club, date, size, download and delete.
class DocumentTile extends StatelessWidget {
  final ClubDocument doc;

  const DocumentTile({super.key, required this.doc});

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final url = await AppScope.read(context).documentUrl(doc);
    if (url == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Không mở được tệp. Vui lòng thử lại.')));
      return;
    }
    openUrl(url);
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await confirmDialog(context, title: 'Xóa văn bản', message: 'Xóa "${doc.title}" (${doc.fileName})?');
    if (!ok || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteDocument(doc), success: 'Đã xóa văn bản.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final canDelete = state.isMaster ||
        (doc.toFederation && state.isClub) ||
        (!doc.toFederation &&
            ((doc.kind == DocumentKind.tournamentList && state.canManageTournaments) ||
                ((doc.kind == DocumentKind.examDecision || doc.kind == DocumentKind.examResult) && state.canManageExams)));
    final who = doc.clubId == null ? 'Tất cả câu lạc bộ' : state.clubName(doc.clubId);
    final meta = [doc.kind.label, if (state.isStaff || doc.clubId == null) who, formatDateTime(doc.createdAt), formatBytes(doc.sizeBytes)]
        .where((s) => s.isNotEmpty)
        .join(' · ');
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UIColor.line),
      ),
      child: Row(children: [
        AppIconBadge(_fileIcon(doc.mimeType), red: !doc.toFederation, size: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(doc.title, style: AppTextStyle.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
            Text(doc.fileName, style: AppTextStyle.small.copyWith(color: UIColor.textBody), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(meta, style: AppTextStyle.small),
          ]),
        ),
        AppIconButton(icon: Icons.visibility_outlined, tooltip: 'Xem trước', onPressed: () => showDocumentPreview(context, doc)),
        AppIconButton(icon: Icons.download_rounded, tooltip: 'Mở / tải về', onPressed: () => _open(context)),
        if (canDelete) AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa', onPressed: () => _delete(context)),
      ]),
    );
  }
}
