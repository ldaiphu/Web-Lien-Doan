import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Danh sách Trưởng CLB" on "CLB & tài khoản": every club with its head and the federation's
/// copy of the head's papers (CCCD front and back, application to join, founding decision), to
/// compare with the decision photo the head sent. Masters, tổng thư ký and kế toán keep them;
/// the president views them.
class HeadRosterSection extends StatefulWidget {
  const HeadRosterSection({super.key});

  @override
  State<HeadRosterSection> createState() => _HeadRosterSectionState();
}

class _HeadRosterSectionState extends State<HeadRosterSection> {
  final _search = TextEditingController();
  bool _missingOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(HeadRosterEntry e) {
    if (_missingOnly && e.complete) return false;
    final q = foldVietnamese(_search.text.trim());
    if (q.isEmpty) return true;
    final names = [e.clubName, ?e.headName, ?e.recordHeadName, ?e.contactPerson, for (final p in e.profileHeads) p.fullName];
    return names.any((n) => foldVietnamese(n).contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.headRoster;
    final shown = all.where(_matches).toList();
    final missing = all.where((e) => !e.complete).length;
    Widget chip(bool value, String label) => ChoiceChip(
          label: Text(label, style: AppTextStyle.label.copyWith(color: _missingOnly == value ? UIColor.white : UIColor.textLabel)),
          selected: _missingOnly == value,
          showCheckmark: false,
          selectedColor: UIColor.ink,
          backgroundColor: UIColor.white,
          side: const BorderSide(color: UIColor.line),
          onSelected: (_) => setState(() => _missingOnly = value),
        );
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Danh sách Trưởng CLB (${all.length})',
          note: 'Lấy từ danh sách câu lạc bộ: Trưởng CLB theo tài khoản đã xác thực và hồ sơ thành viên. '
              'Liên đoàn lưu ảnh CCCD mặt trước, mặt sau, đơn tham gia liên đoàn và quyết định thành lập CLB để đối chiếu '
              'với ảnh quyết định Trưởng CLB gửi. Câu lạc bộ không xem được mục này.'
              '${state.canEditHeadRecords ? '' : ' Chế độ chỉ xem.'}',
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: isPhone(context) ? double.infinity : 300,
            child: AppTextField(
              key: const ValueKey('head-roster-search'),
              controller: _search,
              hint: 'Tìm câu lạc bộ, Trưởng CLB',
              prefixIcon: Icons.search_rounded,
              onChanged: (_) => setState(() {}),
            ),
          ),
          chip(false, 'Tất cả'),
          chip(true, 'Thiếu giấy tờ ($missing)'),
        ]),
        const SizedBox(height: 4),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(all.isEmpty ? 'Chưa có câu lạc bộ nào.' : 'Không có câu lạc bộ phù hợp.', style: AppTextStyle.muted),
          )
        else
          for (final e in shown) _RosterRow(entry: e),
      ]),
    );
  }
}

/// Who heads the club, from the account and the member profiles.
List<String> _headLines(HeadRosterEntry e) => [
      if (e.headName != null) ['Tài khoản Trưởng CLB: ${e.headName}', ?e.headPhone].join(' · '),
      for (final p in e.profileHeads)
        ['Hồ sơ thành viên: ${p.fullName}', if (p.birthYear != null) 'sinh ${p.birthYear}', ?p.phone].join(' · '),
    ];

class _RosterRow extends StatelessWidget {
  final HeadRosterEntry entry;

  const _RosterRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = entry;
    final name = e.displayName;
    final lacking = [for (final f in HeadRecordFile.values) if (!e.files.containsKey(f)) f.label];
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(e.clubName, style: AppTextStyle.bodyStrong),
        if (e.area != null) Text(e.area!, style: AppTextStyle.small),
      ]),
      const SizedBox(height: 2),
      if (name == null)
        Text('Chưa có Trưởng CLB', style: AppTextStyle.small.copyWith(color: UIColor.warning))
      else
        Text('Trưởng CLB: $name', style: AppTextStyle.label),
      for (final line in _headLines(e)) Text(line, style: AppTextStyle.small),
      if (e.recordHeadName != null && e.recordHeadName != name)
        Text('Theo giấy tờ: ${e.recordHeadName}', style: AppTextStyle.small),
      const SizedBox(height: 5),
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        e.complete
            ? const AppPill('Đủ 4/4 giấy tờ')
            : AppPill('Giấy tờ ${e.files.length}/${HeadRecordFile.values.length}', red: true),
        if (lacking.isNotEmpty && lacking.length < HeadRecordFile.values.length)
          Text('Thiếu: ${lacking.join(', ')}', style: AppTextStyle.small),
        if (e.updatedAt != null) Text('Cập nhật ${formatDate(e.updatedAt!.toLocal())}', style: AppTextStyle.small),
      ]),
    ]);
    final button = AppOutlineButton(
      key: ValueKey('head-record:${e.clubId}'),
      label: state.canEditHeadRecords ? 'Hồ sơ & đối chiếu' : 'Xem hồ sơ',
      icon: Icons.badge_outlined,
      compact: true,
      onPressed: () => showDialog(context: context, builder: (_) => _HeadRecordDialog(entry: e)),
    );
    return Container(
      margin: const EdgeInsets.only(top: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      child: isPhone(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [info, const SizedBox(height: 10), button])
          : Row(children: [Expanded(child: info), const SizedBox(width: 12), button]),
    );
  }
}

/// The papers of one club's head next to the decision photos the club sent.
class _HeadRecordDialog extends StatefulWidget {
  final HeadRosterEntry entry;

  const _HeadRecordDialog({required this.entry});

  @override
  State<_HeadRecordDialog> createState() => _HeadRecordDialogState();
}

class _HeadRecordDialogState extends State<_HeadRecordDialog> {
  late final _name = TextEditingController(text: widget.entry.recordHeadName ?? widget.entry.displayName ?? '');
  late final _note = TextEditingController(text: widget.entry.note ?? '');
  late final Map<HeadRecordFile, String> _keep = {...widget.entry.files};
  final Map<HeadRecordFile, PickedFile> _add = {};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(HeadRecordFile kind) async {
    final f = await pickFile(accept: kDocumentAccept);
    if (f == null || !mounted) return;
    if (f.bytes.length > kDocumentMaxBytes) {
      setState(() => _error = 'Tệp quá lớn (tối đa 10 MB).');
      return;
    }
    setState(() {
      _error = null;
      _add[kind] = f;
    });
  }

  void _remove(HeadRecordFile kind) => setState(() {
        _add.remove(kind);
        _keep.remove(kind);
      });

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await state.saveHeadRecord(widget.entry, headName: _name.text, keep: _keep, add: _add, note: _note.text);
      messenger.showSnackBar(SnackBar(content: Text('Đã lưu hồ sơ Trưởng CLB của ${widget.entry.clubName}.')));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = widget.entry;
    final edit = state.canEditHeadRecords;
    final lines = _headLines(e);
    final shared = state.idCardClubsOf(e);
    final sent = [
      if (e.headDecisionPath != null) (e.headDecisionPath!, 'Tài khoản ${e.headName ?? ''}'),
      for (final p in e.profileHeads)
        if (p.decisionPath != null) (p.decisionPath!, 'Hồ sơ ${p.fullName}'),
    ];
    return AppDialog(
      title: 'Hồ sơ Trưởng CLB',
      subtitle: e.clubName,
      maxWidth: 680,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (lines.isEmpty)
          Text(
            'Câu lạc bộ chưa có tài khoản Trưởng CLB đã xác thực hoặc hồ sơ thành viên giữ chức Trưởng CLB.',
            style: AppTextStyle.small.copyWith(color: UIColor.warning),
          )
        else
          for (final line in lines) Text(line, style: AppTextStyle.small),
        const SizedBox(height: 14),
        if (edit)
          AppTextField(
            key: const ValueKey('head-record-name'),
            label: 'Họ tên Trưởng CLB (theo giấy tờ)',
            controller: _name,
            maxLength: 120,
          )
        else if (e.recordHeadName != null)
          Text('Họ tên theo giấy tờ: ${e.recordHeadName}', style: AppTextStyle.label),
        const SizedBox(height: 14),
        Text('Giấy tờ liên đoàn lưu', style: AppTextStyle.label),
        const SizedBox(height: 4),
        Text(
          !e.sharesIdCard
              ? 'Câu lạc bộ chưa có tài khoản Trưởng CLB nên CCCD lưu riêng cho câu lạc bộ này. Đơn tham gia và quyết định '
                  'thành lập luôn lưu theo từng câu lạc bộ.'
              : shared.length > 1
                  ? 'CCCD gắn với tài khoản Trưởng CLB ${e.headName ?? ''}, dùng chung cho ${shared.length} câu lạc bộ: '
                      '${shared.map((s) => s.clubName).join(', ')}. Chỉ cần tải lên một lần; thay đổi ở đây áp dụng cho cả '
                      '${shared.length} câu lạc bộ. Đơn tham gia và quyết định thành lập lưu theo từng câu lạc bộ.'
                  : 'CCCD gắn với tài khoản Trưởng CLB ${e.headName ?? ''}: người này làm Trưởng thêm câu lạc bộ khác thì '
                      'dùng chung, không cần tải lại. Đơn tham gia và quyết định thành lập lưu theo từng câu lạc bộ.',
          key: const ValueKey('head-record-id-note'),
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 8),
        // two slots a row, one on narrow screens
        LayoutBuilder(builder: (context, box) {
          final slotWidth = box.maxWidth >= 480 ? (box.maxWidth - 10) / 2 : box.maxWidth;
          return Wrap(spacing: 10, runSpacing: 10, children: [
            for (final kind in HeadRecordFile.values)
              SizedBox(
                width: slotWidth,
                child: _FileSlot(
                  kind: kind,
                  club: e.clubName,
                  sharedBy: kind.idCard ? shared.length : 1,
                  stored: _keep[kind],
                  added: _add[kind],
                  onPick: edit ? () => _pick(kind) : null,
                  onRemove: edit && (_keep.containsKey(kind) || _add.containsKey(kind)) ? () => _remove(kind) : null,
                ),
              ),
          ]);
        }),
        const SizedBox(height: 16),
        Text('Ảnh quyết định thành lập Trưởng CLB gửi', style: AppTextStyle.label),
        const SizedBox(height: 8),
        if (sent.isEmpty)
          Text('Trưởng CLB chưa gửi ảnh quyết định thành lập.', style: AppTextStyle.small)
        else
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (final (path, caption) in sent)
              SizedBox(
                width: 120,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Tooltip(
                    message: 'Xem ảnh lớn',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(5),
                      onTap: () => showImageViewer(context, path, 'Quyết định thành lập ${e.clubName}'),
                      child: StorageImage(path: path, width: 120, height: 170, fit: BoxFit.contain, placeholder: 'QĐ'),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(caption, style: AppTextStyle.small, maxLines: 2, overflow: TextOverflow.ellipsis),
                ]),
              ),
          ]),
        const SizedBox(height: 16),
        if (edit)
          AppTextField(label: 'Ghi chú đối chiếu (không bắt buộc)', controller: _note, maxLength: 500, maxLines: 3)
        else if (e.note != null)
          Text('Ghi chú: ${e.note}', style: AppTextStyle.small),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: edit ? 'Hủy' : 'Đóng', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        if (edit)
          AppButton(
            key: const ValueKey('head-record-save'),
            label: 'Lưu hồ sơ',
            icon: Icons.save_outlined,
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
      ],
    );
  }
}

/// One paper: what is stored (or newly picked) and its buttons.
class _FileSlot extends StatelessWidget {
  final HeadRecordFile kind;
  final String club;
  final String? stored;
  final PickedFile? added;
  final VoidCallback? onPick;
  final VoidCallback? onRemove;

  /// Clubs that use this file (a CCCD is shared by every club of the head's account).
  final int sharedBy;

  const _FileSlot({
    required this.kind,
    required this.club,
    this.stored,
    this.added,
    this.onPick,
    this.onRemove,
    this.sharedBy = 1,
  });

  @override
  Widget build(BuildContext context) {
    final has = stored != null || added != null;
    final path = stored;
    final status = added != null
        ? 'Tệp mới: ${added!.name} (lưu để tải lên)'
        : path != null
            ? 'Đã lưu · ${path.split('.').last.toUpperCase()}${sharedBy > 1 ? ' · dùng chung $sharedBy CLB' : ''}'
            : 'Chưa có';
    return Container(
      key: ValueKey('head-record-slot:${kind.name}'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: has ? UIColor.surfaceSoft : UIColor.white,
        border: Border.all(color: has ? UIColor.line : UIColor.redLine),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(
            kind.idCard ? Icons.badge_outlined : Icons.description_outlined,
            size: 18,
            color: has ? UIColor.ink : UIColor.iconMuted,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(kind.label, style: AppTextStyle.label)),
        ]),
        const SizedBox(height: 4),
        Text(
          status,
          style: AppTextStyle.small.copyWith(color: has ? null : UIColor.redText),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (path != null && added == null || onPick != null || onRemove != null) const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (path != null && added == null)
            AppOutlineButton(
              label: 'Xem',
              icon: Icons.visibility_outlined,
              compact: true,
              onPressed: () => showFilePreview(
                context,
                title: '${kind.label} · $club',
                fileName: path.split('/').last,
                signedUrl: () => AppScope.read(context).headRecordUrl(path),
              ),
            ),
          if (onPick != null)
            AppOutlineButton(
              label: has ? 'Thay tệp' : 'Tải lên',
              icon: Icons.upload_file_outlined,
              compact: true,
              onPressed: onPick,
            ),
          if (onRemove != null) AppOutlineButton(label: 'Gỡ', compact: true, danger: true, onPressed: onRemove),
        ]),
      ]),
    );
  }
}
