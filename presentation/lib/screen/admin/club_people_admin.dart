import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_list.dart';
import 'package:presentation/screen/admin/head_clubs_admin.dart';
import 'package:presentation/screen/contact/contact_dialogs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/club_people_export.dart';
import 'package:presentation/utils/contact.dart' show phoneNumbers;
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/camera_dialog.dart' show CameraGuide;
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:presentation/widgets/head_paper_copy.dart';
import 'package:presentation/widgets/person_profile.dart';
import 'package:ui_kit/ui_kit.dart';

// "Trưởng CLB & CLB" in "CLB & tài khoản" (request of 2026-12-12): the federation's Trưởng CLB
// records (personal codes until 2026-12-14), every Trưởng CLB with a quick search (a tap shows the
// portrait, the basic details and the clubs; a tap on a club shows its founding decision and its
// HLV and trợ giảng), the clubs without a Trưởng CLB account, and the overview / detailed exports.

class ClubPeopleSection extends StatelessWidget {
  const ClubPeopleSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (state.canViewHeadInvites) ...[const _InvitesPanel(), const SizedBox(height: 18)],
      const _HeadsPanel(),
      const SizedBox(height: 18),
      const _HeadlessClubsPanel(),
    ]);
  }
}

// ------------------------------------------------------------------ Trưởng CLB records

/// The federation's list of Trưởng CLB (request of 2026-12-14): name, phone and papers, typed in
/// before the person signs up with the same name and phone. A record linked to an account is that
/// account's "Bản liên đoàn lưu".
class _InvitesPanel extends StatefulWidget {
  const _InvitesPanel();

  @override
  State<_InvitesPanel> createState() => _InvitesPanelState();
}

class _InvitesPanelState extends State<_InvitesPanel> {
  bool _showUsed = false;

  Future<void> _edit([HeadInvite? record]) =>
      showDialog<void>(context: context, builder: (_) => _HeadRecordDialog(record: record));

  Future<void> _delete(HeadInvite i) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa hồ sơ Trưởng CLB',
      message: 'Xóa hồ sơ của ${i.fullName}, cùng các giấy tờ đã tải lên? Người này sẽ không đăng ký được bằng họ tên và '
          'số điện thoại đó nữa.',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteHeadInvite(i.id), success: 'Đã xóa hồ sơ.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final manage = state.canManageHeadInvites;
    final open = [for (final i in state.headInvites) if (!i.used) i];
    final used = [for (final i in state.headInvites) if (i.used) i];
    final shown = [...open, if (_showUsed) ...used];
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Hồ sơ Trưởng CLB (${open.length} chưa đăng ký)',
          note: 'Liên đoàn lập hồ sơ Trưởng CLB: họ tên, số điện thoại, CCCD, đơn và quyết định thành lập CLB. Trưởng CLB tự '
              'đăng ký tài khoản bằng đúng họ tên và số điện thoại đó, không cần mã; hồ sơ tự gắn vào tài khoản để đối chiếu '
              'với giấy tờ người đó gửi.',
          trailing: manage
              ? Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: AppButton(
                    key: const ValueKey('head-invite-create'),
                    label: 'Thêm hồ sơ Trưởng CLB',
                    icon: Icons.person_add_alt_1_outlined,
                    onPressed: _edit,
                  ),
                )
              : null,
        ),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Chưa có hồ sơ nào đang chờ Trưởng CLB đăng ký.', style: AppTextStyle.muted),
          )
        else
          for (final i in shown) _RecordRow(record: i, manage: manage, onEdit: () => _edit(i), onDelete: () => _delete(i)),
        if (used.isNotEmpty) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('head-invite-show-used'),
              onPressed: () => setState(() => _showUsed = !_showUsed),
              child: Text(_showUsed ? 'Ẩn hồ sơ đã đăng ký' : 'Hiện hồ sơ đã đăng ký (${used.length})', style: AppTextStyle.label),
            ),
          ),
        ],
      ]),
    );
  }
}

/// One record: name, state, phone, the papers as small thumbnails, the note, and its buttons.
class _RecordRow extends StatelessWidget {
  final HeadInvite record;
  final bool manage;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _RecordRow({required this.record, required this.manage, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final i = record;
    // a linked record's papers are the account's copy, edited with the account
    final person = i.used ? state.personById(i.usedBy) : null;
    Widget paper(ProfileFile f) {
      final width = f.imageOnly ? 46.0 : 32.0, height = f.imageOnly ? 30.0 : 44.0;
      // a missing paper is an empty box: "Chưa có" does not fit in so small a thumbnail
      if (i.files[f] == null) {
        return Tooltip(
          message: '${f.label}: chưa có',
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: UIColor.iconBg,
              border: Border.all(color: UIColor.line),
              borderRadius: BorderRadius.circular(5),
            ),
            child: const Icon(Icons.remove_rounded, size: 14, color: UIColor.iconMuted),
          ),
        );
      }
      return Tooltip(
        message: f.label,
        child: ProfileFileThumb(path: i.files[f], title: '${f.label} · ${i.fullName}', width: width, height: height),
      );
    }
    return AdminListRow(
      key: ValueKey('head-invite:${i.id}'),
      info: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(i.fullName, style: AppTextStyle.bodyStrong),
          if (i.used)
            const AppPill('Đã đăng ký')
          else if (i.missingPhone)
            const AppPill('Thiếu số điện thoại', red: true)
          else
            const AppPill('Chờ đăng ký'),
        ]),
        const SizedBox(height: 2),
        Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(i.phone ?? 'Chưa có số điện thoại: thêm số thì Trưởng CLB mới đăng ký được', style: AppTextStyle.small),
          if (i.used) Text('tài khoản: ${loginName(i.usedEmail ?? '')} · ${formatDateTime(i.usedAt)}', style: AppTextStyle.small),
        ]),
        const SizedBox(height: 6),
        if (i.used)
          Text('Giấy tờ ở "Bản liên đoàn lưu" của tài khoản này.', style: AppTextStyle.small)
        else
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.end, children: [
            for (final f in ProfileFile.values) paper(f),
            Text('${i.files.length}/${ProfileFile.values.length} giấy tờ', style: AppTextStyle.small),
          ]),
        if (i.note != null) ...[const SizedBox(height: 4), Text('Ghi chú: ${i.note}', style: AppTextStyle.small)],
      ]),
      actions: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (manage && !i.used)
          AppOutlineButton(
            key: ValueKey('head-invite-edit:${i.id}'),
            label: 'Sửa',
            icon: Icons.edit_outlined,
            compact: true,
            onPressed: onEdit,
          ),
        if (person != null && state.canEditHeadPaperCopies) HeadPaperCopyButton(person),
        if (manage && !i.used)
          AppOutlineButton(key: ValueKey('head-invite-delete:${i.id}'), label: 'Xóa', compact: true, danger: true, onPressed: onDelete),
      ]),
    );
  }
}

/// Adds or changes a free Trưởng CLB record: name and phone (both required: the person signs up
/// with them), the four papers and a note.
class _HeadRecordDialog extends StatefulWidget {
  final HeadInvite? record;

  const _HeadRecordDialog({this.record});

  @override
  State<_HeadRecordDialog> createState() => _HeadRecordDialogState();
}

class _HeadRecordDialogState extends State<_HeadRecordDialog> {
  late final _name = TextEditingController(text: widget.record?.fullName ?? '');
  late final _phone = TextEditingController(text: widget.record?.phone ?? '');
  late final _note = TextEditingController(text: widget.record?.note ?? '');
  late final Map<ProfileFile, String> _keep = {...?widget.record?.files};
  final Map<ProfileFile, PickedFile> _add = {};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    String? problem;
    if (name.length < 2) problem = 'Vui lòng nhập họ và tên Trưởng CLB.';
    if (phoneNumbers(_phone.text).isEmpty) problem ??= 'Vui lòng nhập số điện thoại (8–12 chữ số): Trưởng CLB đăng ký bằng số này.';
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final linked = await state.saveHeadInvite(
        existing: widget.record,
        fullName: name,
        phone: _phone.text.trim(),
        keep: _keep,
        add: _add,
        note: _note.text.trim(),
      );
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(linked != null
            ? 'Đã lưu hồ sơ của $name và gắn vào tài khoản Trưởng CLB "$linked" đã có cùng họ tên và số điện thoại.'
            : 'Đã lưu hồ sơ của $name. Trưởng CLB đăng ký tài khoản bằng đúng họ tên và số điện thoại này.'),
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        key: const ValueKey('head-record-dialog'),
        title: widget.record == null ? 'Thêm hồ sơ Trưởng CLB' : 'Sửa hồ sơ Trưởng CLB',
        subtitle: 'Trưởng CLB đăng ký tài khoản bằng đúng họ tên và số điện thoại này.',
        maxWidth: 620,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormRow(children: [
            AppTextField(key: const ValueKey('head-record-name'), label: 'Họ và tên Trưởng CLB *', controller: _name, maxLength: 120),
            AppTextField(
              key: const ValueKey('head-record-phone'),
              label: 'Số điện thoại *',
              controller: _phone,
              maxLength: 30,
              keyboardType: TextInputType.phone,
            ),
          ]),
          const SizedBox(height: 14),
          Text('Giấy tờ (không bắt buộc, bổ sung sau được)', style: AppTextStyle.label),
          const SizedBox(height: 2),
          Text(
            'Khi Trưởng CLB đăng ký, các giấy tờ này thành "Bản liên đoàn lưu" của tài khoản, đặt cạnh bản người đó gửi để đối '
            'chiếu. Câu lạc bộ không xem được.',
            style: AppTextStyle.small,
          ),
          const SizedBox(height: 10),
          for (final f in ProfileFile.values) ...[
            PaperPickField(
              key: ValueKey('head-record-file:${f.name}'),
              label: f.label,
              previewTitle: '${f.label} · hồ sơ liên đoàn lập',
              existingPath: _keep[f],
              picked: _add[f],
              // the federation's copy may be a scan, so a PDF is taken for the CCCD too
              camera: f.imageOnly ? CameraGuide.idCard : CameraGuide.documentPortrait,
              onPicked: (file) => setState(() => _add[f] = file),
              onClear: () => setState(() => _add.remove(f)),
              onRemove: () => setState(() => _keep.remove(f)),
            ),
            const SizedBox(height: 10),
          ],
          AppTextField(key: const ValueKey('head-record-note'), label: 'Ghi chú (không bắt buộc)', controller: _note, maxLength: 500, maxLines: 3),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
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

// ------------------------------------------------------------------ Trưởng CLB and their clubs

enum _HeadFilter { all, open, missing, approved }

class _HeadsPanel extends StatefulWidget {
  const _HeadsPanel();

  @override
  State<_HeadsPanel> createState() => _HeadsPanelState();
}

class _HeadsPanelState extends State<_HeadsPanel> {
  final _search = TextEditingController();
  _HeadFilter _filter = _HeadFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Something waits for the federation: the profile, a club or a founding decision.
  static bool _waits(HeadWithClubs r) =>
      r.head.profileState == ProfileState.pending ||
      r.clubs.any((h) => h.pending || (h.approved && h.decisionPath != null && !h.decisionConfirmed));

  static bool _fits(HeadWithClubs r, _HeadFilter f) => switch (f) {
        _HeadFilter.all => true,
        _HeadFilter.open => _waits(r),
        _HeadFilter.missing => r.head.profileState == ProfileState.missing || r.head.profileState == ProfileState.rejected,
        _HeadFilter.approved => r.head.profileState == ProfileState.approved,
      };

  static String _label(_HeadFilter f) => switch (f) {
        _HeadFilter.all => 'Tất cả',
        _HeadFilter.open => 'Chờ liên đoàn',
        _HeadFilter.missing => 'Chưa có hồ sơ hợp lệ',
        _HeadFilter.approved => 'Hồ sơ đã xác thực',
      };

  bool _matches(HeadWithClubs r) {
    final q = foldVietnamese(_search.text.trim());
    if (q.isEmpty) return true;
    return [r.head.name, loginName(r.head.account.email), ?r.head.phone, for (final h in r.clubs) h.clubName]
        .any((s) => foldVietnamese(s).contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = headsWithClubs(state);
    final shown = [for (final r in all) if (_fits(r, _filter) && _matches(r)) r];
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Trưởng CLB & câu lạc bộ (${all.length})',
          note: 'Bấm tên Trưởng CLB để xem chân dung, thông tin và các câu lạc bộ; bấm tên câu lạc bộ để xem quyết định thành '
              'lập, HLV và trợ giảng.',
          trailing: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: AppOutlineButton(
              key: const ValueKey('heads-export'),
              label: 'Xuất danh sách',
              icon: Icons.download_outlined,
              onPressed: () => showDialog(context: context, builder: (_) => const _HeadsExportDialog()),
            ),
          ),
        ),
        const SizedBox(height: 12),
        AdminListTools<_HeadFilter>(
          search: _search,
          hint: 'Tìm tên Trưởng CLB, câu lạc bộ, số điện thoại',
          filters: [for (final f in _HeadFilter.values) (f, _label(f), all.where((r) => _fits(r, f)).length)],
          selected: _filter,
          onFilter: (f) => setState(() => _filter = f),
          onSearch: () => setState(() {}),
        ),
        const SizedBox(height: 4),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(all.isEmpty ? 'Chưa có tài khoản Trưởng CLB nào.' : 'Không có Trưởng CLB phù hợp.', style: AppTextStyle.muted),
          )
        else
          for (final r in shown) _HeadTile(key: ValueKey('head-tile:${r.head.userId}'), row: r),
      ]),
    );
  }
}

/// A bordered row that opens in place.
class _Expandable extends StatelessWidget {
  final bool open;
  final VoidCallback onToggle;
  final Widget header;
  final Widget body;
  final Color? color;

  const _Expandable({required this.open, required this.onToggle, required this.header, required this.body, this.color});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 9),
        decoration: BoxDecoration(
          color: color ?? UIColor.white,
          border: Border.all(color: open ? UIColor.fieldLine : UIColor.line),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                Expanded(child: header),
                Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: UIColor.iconMuted),
              ]),
            ),
          ),
          if (open) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: body),
        ]),
      );
}

class _HeadTile extends StatefulWidget {
  final HeadWithClubs row;

  const _HeadTile({super.key, required this.row});

  @override
  State<_HeadTile> createState() => _HeadTileState();
}

class _HeadTileState extends State<_HeadTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final head = widget.row.head;
    final clubs = widget.row.clubs;
    final p = head.profile;
    final s = head.profileState;
    final approvedClubs = clubs.where((h) => h.approved).length;
    final header = Row(children: [
      SmallPortrait(path: p?.portraitPath),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(head.name, style: AppTextStyle.bodyStrong),
            AppPill(s.label, red: s != ProfileState.approved),
            if (!head.account.active) const AppPill('Đã khóa', red: true),
          ]),
          Text(
            [
              approvedClubs == 0 ? 'chưa có câu lạc bộ' : '$approvedClubs câu lạc bộ',
              if (clubs.any((h) => h.pending)) '${clubs.where((h) => h.pending).length} chờ xác thực',
              ?head.phone,
            ].join(' · '),
            style: AppTextStyle.small,
          ),
        ]),
      ),
    ]);
    final review = state.canReviewHeadClubs && p != null && s != ProfileState.approved;
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (label, value) in [
        ('Năm sinh', p?.birthYear?.toString()),
        ('Số điện thoại', head.phone),
        ('Thường trú / tạm trú', p?.residence),
        ('Tên đăng nhập', loginName(head.account.email)),
        ('Đang làm việc với', head.account.clubId == null ? 'chưa có câu lạc bộ' : state.clubName(head.account.clubId)),
      ])
        Text.rich(TextSpan(children: [
          TextSpan(text: '$label: ', style: AppTextStyle.label),
          TextSpan(text: value ?? '—', style: AppTextStyle.body),
        ])),
      if (p?.reviewNote != null) Text('Ghi chú của liên đoàn: ${p!.reviewNote}', style: AppTextStyle.small),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        AppOutlineButton(
          key: ValueKey('head-detail:${head.userId}'),
          label: 'Chi tiết',
          icon: Icons.badge_outlined,
          compact: true,
          onPressed: () => showPersonProfileDialog(context, head),
        ),
        if (review) ...[
          AppOutlineButton(
            label: 'Xác thực hồ sơ',
            icon: Icons.verified_outlined,
            compact: true,
            onPressed: () => showProfileReviewDialog(context, head, approve: true),
          ),
          if (s != ProfileState.rejected)
            AppOutlineButton(
              label: 'Không xác thực',
              compact: true,
              danger: true,
              onPressed: () => showProfileReviewDialog(context, head, approve: false),
            ),
        ],
      ]),
    ]);
    final portrait = StorageImage(path: p?.portraitPath, width: 96, height: 128, placeholder: '3×4');
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (isPhone(context)) ...[Align(alignment: Alignment.centerLeft, child: portrait), const SizedBox(height: 10), info]
      else
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [portrait, const SizedBox(width: 16), Expanded(child: info)]),
      const SizedBox(height: 12),
      HeadPaperCompare(head),
      const SizedBox(height: 12),
      Text('Câu lạc bộ (${clubs.length})', style: AppTextStyle.label),
      if (clubs.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            s == ProfileState.approved ? 'Trưởng CLB chưa thêm câu lạc bộ nào.' : 'Trưởng CLB thêm câu lạc bộ sau khi hồ sơ được xác thực.',
            style: AppTextStyle.small,
          ),
        )
      else
        for (final h in clubs) _ClubTile(key: ValueKey('club-tile:${h.id}'), link: h, club: state.clubById(h.clubId)),
    ]);
    return _Expandable(open: _open, onToggle: () => setState(() => _open = !_open), header: header, body: body);
  }
}

/// One club: of a Trưởng CLB ([link]) or without one. Opens on its founding decision, its HLV
/// and trợ giảng and, for masters, the club's actions.
class _ClubTile extends StatefulWidget {
  final HeadClub? link;
  final Club? club;

  const _ClubTile({super.key, this.link, this.club});

  @override
  State<_ClubTile> createState() => _ClubTileState();
}

class _ClubTileState extends State<_ClubTile> {
  bool _open = false;

  Widget _staffLine(MemberPosition position, List<ClubPerson> staff) {
    final label = position == MemberPosition.coach ? 'HLV' : 'Trợ giảng';
    final p = staff.where((x) => x.position == position).firstOrNull;
    if (p == null) return Text('$label: chưa có tài khoản', style: AppTextStyle.small);
    return InkWell(
      key: ValueKey('club-staff:${p.userId}'),
      onTap: () => showPersonProfileDialog(context, p),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SmallPortrait(path: p.profile?.portraitPath, width: 24, height: 32),
          const SizedBox(width: 8),
          Flexible(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '$label: ', style: AppTextStyle.label),
              TextSpan(text: p.name, style: AppTextStyle.bodyStrong.copyWith(decoration: TextDecoration.underline)),
              TextSpan(text: p.profileState == ProfileState.missing ? ' · chưa điền hồ sơ' : '', style: AppTextStyle.small),
            ])),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final link = widget.link;
    final club = widget.club;
    final name = club?.name ?? link?.clubName ?? '';
    final staff = club == null ? const <ClubPerson>[] : state.staffOfClub(club.id);
    final review = state.canReviewHeadClubs;
    final header = Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text(name, style: AppTextStyle.bodyStrong),
      if (link != null) HeadClubStatusPill(link),
      // the founding decision at a glance while the club is folded
      if (link != null && link.approved)
        Tooltip(
          message: link.decisionLabel,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(
              link.decisionConfirmed ? Icons.verified_outlined : Icons.pending_outlined,
              size: 15,
              color: link.decisionConfirmed ? UIColor.success : UIColor.warning,
            ),
            const SizedBox(width: 3),
            Text('QĐ', style: AppTextStyle.small.copyWith(color: link.decisionConfirmed ? UIColor.success : UIColor.warning)),
          ]),
        ),
    ]);
    final contact = club == null ? null : state.contactFor(club.id);
    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (link != null) ...[
        HeadDecisionLine(link),
        if (link.reviewNote != null) Text('Ghi chú: ${link.reviewNote}', style: AppTextStyle.small),
        if (review && link.pending) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            AppOutlineButton(
              label: 'Xác thực câu lạc bộ',
              icon: Icons.verified_outlined,
              compact: true,
              onPressed: () => showApproveHeadClubDialog(context, link),
            ),
            AppOutlineButton(label: 'Từ chối', compact: true, danger: true, onPressed: () => showRejectHeadClubDialog(context, link)),
          ]),
        ],
        if (review && link.approved && link.decisionPath != null && !link.decisionConfirmed) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            AppOutlineButton(
              key: ValueKey('decision-confirm:${link.id}'),
              label: 'Xác nhận QĐ',
              icon: Icons.verified_outlined,
              compact: true,
              onPressed: () => showDecisionReviewDialog(context, link, confirm: true),
            ),
            AppOutlineButton(
              label: 'QĐ không đúng',
              compact: true,
              danger: true,
              onPressed: () => showDecisionReviewDialog(context, link, confirm: false),
            ),
          ]),
        ],
        const SizedBox(height: 6),
      ],
      if (club != null) ...[
        _staffLine(MemberPosition.coach, staff),
        _staffLine(MemberPosition.assistant, staff),
        if (contact != null && contact.hasContact)
          Text([?contact.phone, ?contact.address].join(' · '), style: AppTextStyle.small),
        if (state.canManageClubs) ...[
          const SizedBox(height: 4),
          Text(
            club.tournamentCode == null
                ? 'Mã giải: chưa cấp'
                : 'Mã giải: ${club.tournamentCode} · ${club.hasActiveTournamentCode ? 'còn hạn đến ${formatDate(club.tournamentCodeExpiresAt?.toLocal())}' : 'đã hết hạn'}',
            style: AppTextStyle.small,
          ),
          const SizedBox(height: 6),
          ClubActions(club: club),
        ],
      ],
    ]);
    return _Expandable(
      open: _open,
      onToggle: () => setState(() => _open = !_open),
      header: header,
      body: body,
      color: UIColor.surfaceSoft,
    );
  }
}

class _HeadlessClubsPanel extends StatelessWidget {
  const _HeadlessClubsPanel();

  Future<void> _addClub(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NameDialog(title: 'Thêm câu lạc bộ', action: 'Thêm', icon: Icons.add_rounded),
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).createClub(name), success: 'Đã thêm câu lạc bộ $name.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubs = clubsWithoutHead(state);
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Câu lạc bộ chưa có Trưởng CLB (${clubs.length})',
          note: 'Câu lạc bộ chưa gắn tài khoản Trưởng CLB nào đã xác thực. Khi Trưởng CLB thêm câu lạc bộ cùng tên, người '
              'xác thực gắn vào câu lạc bộ có sẵn.',
          trailing: state.canManageClubs
              ? Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: AppOutlineButton(label: 'Thêm câu lạc bộ', icon: Icons.add_rounded, onPressed: () => _addClub(context)),
                )
              : null,
        ),
        if (clubs.isEmpty)
          Padding(padding: const EdgeInsets.only(top: 10), child: Text('Mọi câu lạc bộ đều có Trưởng CLB.', style: AppTextStyle.muted))
        else
          for (final c in clubs) _ClubTile(key: ValueKey('club-tile:${c.id}'), club: c),
      ]),
    );
  }
}

// ------------------------------------------------------------------ club actions (masters)

/// Masters: contact, rename, tournament code, delete.
class ClubActions extends StatelessWidget {
  final Club club;

  const ClubActions({super.key, required this.club});

  Future<void> _rename(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title: 'Sửa tên câu lạc bộ', action: 'Lưu tên', initial: club.name),
    );
    if (name == null || name.isEmpty || name == club.name || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).renameClub(club.id, name), success: 'Đã sửa tên câu lạc bộ.');
  }

  Future<void> _revoke(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Thu hồi mã giải đấu',
      message: 'Thu hồi mã giải đấu của ${club.name}? Không tạo thêm tài khoản giải đấu bằng mã này được nữa; tài khoản đã tạo '
          'vẫn giữ nguyên.',
      confirmLabel: 'Thu hồi',
    );
    if (!ok || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).revokeTournamentCode(club.id), success: 'Đã thu hồi mã.');
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa câu lạc bộ',
      message: 'Xóa ${club.name}? Chỉ xóa được khi câu lạc bộ chưa có hồ sơ hoặc đăng ký nào.',
    );
    if (!ok || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteClub(club.id), success: 'Đã xóa câu lạc bộ.');
  }

  @override
  Widget build(BuildContext context) {
    final contact = AppScope.of(context).contactFor(club.id);
    return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      AppOutlineButton(
        label: 'Mã giải',
        icon: Icons.emoji_events_outlined,
        compact: true,
        onPressed: () => showDialog(context: context, builder: (_) => _CodeDialog(club: club)),
      ),
      AdminMoreMenu(
        key: ValueKey('club-menu:${club.id}'),
        items: [
          if (contact != null) ('Liên hệ', Icons.contact_phone_outlined, () => showClubContactDialog(context, contact), false),
          ('Đổi tên', Icons.edit_outlined, () => _rename(context), false),
          if (club.tournamentCode != null) ('Thu hồi mã giải', Icons.key_off_outlined, () => _revoke(context), false),
          ('Xóa câu lạc bộ', Icons.delete_outline_rounded, () => _delete(context), true),
        ],
      ),
    ]);
  }
}

/// Asks for a club name (a new club, or a new name); pops the trimmed text. The dialog owns its
/// controller, so it lives until the closing animation ends.
class _NameDialog extends StatefulWidget {
  final String title;
  final String action;
  final IconData? icon;
  final String initial;

  const _NameDialog({required this.title, required this.action, this.icon, this.initial = ''});

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_name.text.trim());

  @override
  Widget build(BuildContext context) => AppDialog(
        title: widget.title,
        maxWidth: 460,
        body: AppTextField(label: 'Tên câu lạc bộ', controller: _name, maxLength: 120, onSubmitted: (_) => _done()),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(label: widget.action, icon: widget.icon, onPressed: _done),
        ],
      );
}

/// Sets a club's tournament code (tournament sign-ups only) and the last day it works.
class _CodeDialog extends StatefulWidget {
  final Club club;

  const _CodeDialog({required this.club});

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  late final _code = TextEditingController(text: widget.club.tournamentCode ?? _randomCode());

  /// The stored end date, or 30 days from now when there is none or it has passed (a renewal).
  late final _expiry = TextEditingController(text: () {
    final stored = widget.club.tournamentCodeExpiresAt;
    final now = DateTime.now();
    return formatDate(stored != null && stored.isAfter(now) ? stored.toLocal() : now.add(const Duration(days: 30)));
  }());
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _expiry.dispose();
    super.dispose();
  }

  static String _randomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
      initialDate: parseDate(_expiry.text) ?? now.add(const Duration(days: 30)),
    );
    if (d != null) setState(() => _expiry.text = formatDate(d));
  }

  Future<void> _save() async {
    final code = _code.text.trim();
    final date = parseDate(_expiry.text);
    // Valid until the end of the chosen day.
    final expires = date == null ? null : DateTime(date.year, date.month, date.day, 23, 59, 59);
    final error = code.length < 6
        ? 'Mã xác nhận cần ít nhất 6 ký tự.'
        : expires == null
            ? 'Ngày hết hạn không hợp lệ (dd/mm/yyyy).'
            : !expires.isAfter(DateTime.now())
                ? 'Ngày hết hạn phải ở tương lai.'
                : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final state = AppScope.read(context);
    final c = widget.club;
    try {
      await state.setTournamentCode(c.id, code, expires!);
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(SnackBar(content: Text('Đã cập nhật mã giải đấu cho ${c.name}.')));
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Mã giải đấu',
        subtitle: widget.club.name,
        maxWidth: 560,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Mã giải đấu chỉ tạo tài khoản đăng ký thi đấu ở trang Giải đấu.', style: AppTextStyle.muted),
          const SizedBox(height: 16),
          FormRow(children: [
            AppField(
              label: 'Mã xác nhận',
              child: Row(children: [
                Expanded(child: AppTextField(controller: _code, maxLength: 64, hint: 'Ít nhất 6 ký tự')),
                const SizedBox(width: 8),
                Tooltip(
                  message: 'Tạo mã ngẫu nhiên',
                  child: AppOutlineButton(label: '', icon: Icons.casino_outlined, onPressed: () => setState(() => _code.text = _randomCode())),
                ),
              ]),
            ),
            AppField(
              label: 'Hết hạn (hết ngày)',
              child: TextFormField(
                controller: _expiry,
                style: AppTextStyle.input,
                decoration: appInputDecoration(hint: 'dd/mm/yyyy').copyWith(
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.calendar_month_outlined, size: 18, color: UIColor.iconMuted),
                    onPressed: _pickExpiry,
                  ),
                ),
              ),
            ),
          ]),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          AppButton(label: 'Lưu mã', icon: Icons.key_outlined, loading: _saving, onPressed: _save),
        ],
      );
}

// ------------------------------------------------------------------ export

class _HeadsExportDialog extends StatefulWidget {
  const _HeadsExportDialog();

  @override
  State<_HeadsExportDialog> createState() => _HeadsExportDialogState();
}

class _HeadsExportDialogState extends State<_HeadsExportDialog> {
  bool _detail = false;
  final _fields = PeopleExportField.defaults;

  Widget _chip(String key, String label, bool on, ValueChanged<bool> onSelected) => FilterChip(
        key: ValueKey(key),
        label: Text(label),
        labelStyle: on ? AppTextStyle.label.copyWith(color: UIColor.white) : AppTextStyle.label,
        selected: on,
        showCheckmark: false,
        selectedColor: UIColor.red,
        backgroundColor: UIColor.white,
        side: BorderSide(color: on ? UIColor.red : UIColor.fieldLine),
        visualDensity: VisualDensity.compact,
        onSelected: (v) => setState(() => onSelected(v)),
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = PeopleExportField.values.every(_fields.contains);
    return AppDialog(
      title: 'Xuất danh sách Trưởng CLB',
      subtitle: 'Danh sách tổng quát: mỗi Trưởng CLB một dòng, kèm các câu lạc bộ. Danh sách chi tiết: từng câu lạc bộ với '
          'Trưởng CLB, HLV và trợ giảng.',
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppField(
          label: 'Loại danh sách',
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            _chip('heads-export:overview', 'Tổng quát', !_detail, (_) => _detail = false),
            _chip('heads-export:detail', 'Chi tiết', _detail, (_) => _detail = true),
          ]),
        ),
        const SizedBox(height: 14),
        AppField(
          label: 'Cột trong file (STT và họ tên luôn có)',
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in PeopleExportField.values)
              _chip('heads-field:${f.name}', f.label, _fields.contains(f), (on) => on ? _fields.add(f) : _fields.remove(f)),
          ]),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: AppOutlineButton(
            label: all ? 'Chỉ các cột cơ bản' : 'Chọn tất cả các cột',
            icon: all ? Icons.filter_list_rounded : Icons.select_all_rounded,
            compact: true,
            onPressed: () => setState(() {
              _fields.clear();
              _fields.addAll(all ? PeopleExportField.defaults : PeopleExportField.values);
            }),
          ),
        ),
        const SizedBox(height: 12),
        ExportButtons(
          key: const ValueKey('heads-export-buttons'),
          table: () => _detail ? headsDetailExport(state, fields: _fields) : headsOverviewExport(state, fields: _fields),
          fileName: headsExportFileName(detail: _detail),
        ),
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}
