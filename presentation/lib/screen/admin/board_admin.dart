import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// Executive board profiles (Ban chấp hành), kept apart from club member profiles.
/// Masters add, edit, reorder and remove them; the overview page shows them.
class BoardAdmin extends StatelessWidget {
  const BoardAdmin({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = state.board;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSectionHeader(
        title: 'Ban chấp hành liên đoàn',
        note: 'Hiển thị ở trang Tổng quan: ảnh, họ tên, chức vụ, nơi công tác; số điện thoại và trình độ chuyên môn '
            'chỉ tài khoản Trưởng CLB trở lên thấy.',
        trailing: AppButton(
          label: 'Thêm thành viên BCH',
          icon: Icons.person_add_alt_1_outlined,
          onPressed: () => showBoardMemberDialog(context, null),
        ),
      ),
      const SizedBox(height: 14),
      if (list.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.groups_2_outlined,
            title: 'Chưa có thành viên BCH',
            message: 'Bấm "Thêm thành viên BCH" để tạo hồ sơ đầu tiên.',
          ),
        )
      else
        AppPanel(
          padding: EdgeInsets.zero,
          child: AppTable(
            minWidth: 760,
            columnWidths: const {0: FixedColumnWidth(70), 4: FixedColumnWidth(110)},
            columns: const ['Ảnh', 'Họ tên · chức vụ', 'Nơi công tác · trình độ', 'Điện thoại', ''],
            rows: [
              for (final m in list)
                [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: m.photoPath == null
                        ? const AppImagePlaceholder(width: 42, height: 56, text: '3×4')
                        : Image.network(state.publicImageUrl(m.photoPath!), width: 42, height: 56, fit: BoxFit.cover),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m.fullName, style: AppTextStyle.bodyStrong),
                    if (m.title != null) Text(m.title!, style: AppTextStyle.small),
                  ]),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m.workplace ?? '—'),
                    if (m.qualification != null) Text(m.qualification!, style: AppTextStyle.small),
                    if (m.qualificationPaths.isNotEmpty)
                      Text('${m.qualificationPaths.length} tệp trình độ chuyên môn', style: AppTextStyle.small),
                  ]),
                  Text(m.phone ?? '—'),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    AppIconButton(icon: Icons.edit_outlined, tooltip: 'Sửa', onPressed: () => showBoardMemberDialog(context, m)),
                    AppIconButton(
                      icon: Icons.delete_outline_rounded,
                      tooltip: 'Xóa',
                      onPressed: () async {
                        final ok = await confirmDialog(context,
                            title: 'Xóa thành viên BCH?', message: 'Xóa hồ sơ của ${m.fullName} khỏi Ban chấp hành.');
                        if (ok && context.mounted) {
                          await runWithFeedback(context, () => AppScope.read(context).deleteBoardMember(m.id!), success: 'Đã xóa.');
                        }
                      },
                    ),
                  ]),
                ],
            ],
          ),
        ),
    ]);
  }
}

/// The board list in a dialog (from the overview page).
Future<void> showBoardAdminDialog(BuildContext context) => showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        title: 'Quản lý Ban chấp hành',
        maxWidth: 960,
        body: const BoardAdmin(),
        actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(ctx).pop())],
      ),
    );

Future<void> showBoardMemberDialog(BuildContext context, BoardMember? member) =>
    showDialog(context: context, builder: (_) => _BoardMemberDialog(member: member));

class _BoardMemberDialog extends StatefulWidget {
  final BoardMember? member;

  const _BoardMemberDialog({required this.member});

  @override
  State<_BoardMemberDialog> createState() => _BoardMemberDialogState();
}

class _BoardMemberDialogState extends State<_BoardMemberDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.member?.fullName);
  late final _title = TextEditingController(text: widget.member?.title);
  late final _workplace = TextEditingController(text: widget.member?.workplace);
  late final _phone = TextEditingController(text: widget.member?.phone);
  late final _qualification = TextEditingController(text: widget.member?.qualification);
  late final List<String> _files = [...?widget.member?.qualificationPaths];
  final List<PickedFile> _newFiles = [];
  static const _maxFiles = 5;
  late final _order = TextEditingController(text: '${widget.member?.sortOrder ?? (AppScope.read(context).board.length + 1)}');
  PickedImage? _photo;
  bool _removePhoto = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _title, _workplace, _phone, _order, _qualification]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final state = AppScope.read(context);
    final m = BoardMember(
      id: widget.member?.id,
      fullName: _name.text,
      title: _title.text,
      workplace: _workplace.text,
      phone: _phone.text,
      photoPath: widget.member?.photoPath,
      sortOrder: int.tryParse(_order.text.trim()) ?? 0,
      qualification: _qualification.text,
      qualificationPaths: _files,
    );
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => state.saveBoardMember(m, photo: _photo, removePhoto: _removePhoto, addFiles: _newFiles),
      success: 'Đã lưu hồ sơ ${m.fullName.trim()}.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final existing = _removePhoto ? null : widget.member?.photoPath;
    final state = AppScope.of(context);
    return AppDialog(
      title: widget.member == null ? 'Thêm thành viên Ban chấp hành' : 'Sửa thành viên Ban chấp hành',
      subtitle: 'Thông tin riêng của BCH, không ảnh hưởng hồ sơ thành viên câu lạc bộ.',
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            label: 'Họ và tên *',
            controller: _name,
            maxLength: 120,
            validator: (v) => (v?.trim().isEmpty ?? true) ? 'Vui lòng nhập họ tên.' : null,
          ),
          const SizedBox(height: 14),
          FormRow(children: [
            AppDropdown<String>(
              label: 'Chức vụ trong BCH (xếp tầng kim tự tháp)',
              value: _title.text.trim().isEmpty ? null : _title.text.trim(),
              hint: 'Chọn chức vụ',
              items: [
                for (final t in kBoardTitles) (t, t),
                if (_title.text.trim().isNotEmpty && !kBoardTitles.contains(_title.text.trim())) (_title.text.trim(), _title.text.trim()),
              ],
              onChanged: (v) => setState(() => _title.text = v ?? ''),
            ),
            AppTextField(label: 'Thứ tự hiển thị', controller: _order, keyboardType: TextInputType.number, maxLength: 4),
          ]),
          const SizedBox(height: 14),
          AppTextField(label: 'Nơi công tác', controller: _workplace, maxLength: 200),
          const SizedBox(height: 14),
          AppTextField(label: 'Số điện thoại', controller: _phone, keyboardType: TextInputType.phone, maxLength: 60),
          const SizedBox(height: 14),
          AppTextField(
            label: 'Trình độ chuyên môn',
            controller: _qualification,
            maxLength: 500,
            maxLines: 3,
            hint: 'Ví dụ: Cử nhân Giáo dục thể chất; HLV Karate quốc gia; Đai đen 4 Dan',
          ),
          const SizedBox(height: 8),
          _QualificationFiles(
            existing: _files,
            added: _newFiles,
            max: _maxFiles,
            onAdd: (f) => setState(() => _newFiles.add(f)),
            onRemoveExisting: (p) => setState(() => _files.remove(p)),
            onRemoveAdded: (f) => setState(() => _newFiles.remove(f)),
          ),
          const SizedBox(height: 14),
          _PublicPhotoField(
            picked: _photo,
            existingUrl: existing == null ? null : state.publicImageUrl(existing),
            onPicked: (p) => setState(() {
              _photo = p;
              _removePhoto = false;
            }),
            onRemove: () => setState(() {
              _photo = null;
              _removePhoto = true;
            }),
          ),
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(label: 'Lưu', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}

/// Portrait picker for a public image (shown with its public URL).
class _PublicPhotoField extends StatelessWidget {
  final PickedImage? picked;
  final String? existingUrl;
  final ValueChanged<PickedImage> onPicked;
  final VoidCallback onRemove;

  const _PublicPhotoField({required this.picked, required this.existingUrl, required this.onPicked, required this.onRemove});

  @override
  Widget build(BuildContext context) => ImagePickField(
        label: 'Ảnh chân dung (3×4)',
        frameText: '3×4',
        width: 96,
        height: 128,
        picked: picked,
        existingPath: null,
        existingImage: existingUrl == null
            ? null
            : Image.network(existingUrl!, width: 96, height: 128, fit: BoxFit.cover),
        onPicked: onPicked,
        onRemove: onRemove,
        note: 'Ảnh BCH là ảnh công khai, hiển thị trên trang Tổng quan.',
      );
}

/// Scanned qualification files of a board member (private; Trưởng CLB and above open them).
class _QualificationFiles extends StatelessWidget {
  final List<String> existing;
  final List<PickedFile> added;
  final int max;
  final ValueChanged<PickedFile> onAdd;
  final ValueChanged<String> onRemoveExisting;
  final ValueChanged<PickedFile> onRemoveAdded;

  const _QualificationFiles({
    required this.existing,
    required this.added,
    required this.max,
    required this.onAdd,
    required this.onRemoveExisting,
    required this.onRemoveAdded,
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
            signedUrl: () => AppScope.read(context).boardFileUrl(p),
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
