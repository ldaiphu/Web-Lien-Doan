import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/board_admin.dart';
import 'package:presentation/screen/overview/board_export.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Ban chấp hành liên đoàn" on a background chosen by the board keepers (masters, tổng thư ký,
/// kế toán; a calm default otherwise): one button per position; a click lists the members (name,
/// birth year, workplace) and a click on a name opens the profile in a dialog. Everyone sees the
/// photo, birth year and workplace; Trưởng CLB accounts and staff also the phone; the keepers all.
class BoardSection extends StatelessWidget {
  const BoardSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final bg = state.federation.boardBgPath;
    final phone = isPhone(context);
    final manage = state.canManageBoard;
    final export = state.canExportBoard && state.board.isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSectionHeader(
        title: 'Ban chấp hành liên đoàn',
        note: state.canManageBoard
            ? 'Bấm vào chức vụ để xem danh sách, bấm vào tên để xem hồ sơ đầy đủ.'
            : 'Bấm vào chức vụ để xem danh sách, bấm vào tên để xem ảnh, năm sinh, nơi công tác'
                '${state.canSeeBoardPhone ? ' và số điện thoại' : ''}.',
        trailing: manage || export
            ? Wrap(spacing: 8, runSpacing: 8, children: [
                if (manage) const BackgroundImageButton(which: FederationImage.boardBackground, label: 'Đổi ảnh nền'),
                if (export)
                  AppOutlineButton(
                    label: 'Xuất danh sách',
                    icon: Icons.file_download_outlined,
                    compact: true,
                    onPressed: () => showBoardExportDialog(context),
                  ),
                if (manage)
                  AppOutlineButton(
                    label: 'Quản lý BCH',
                    icon: Icons.edit_outlined,
                    compact: true,
                    onPressed: () => showBoardAdminDialog(context),
                  ),
              ])
            : null,
      ),
      const SizedBox(height: 16),
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(children: [
          Positioned.fill(
            child: bg == null
                ? const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [UIColor.boardBlack, UIColor.sidebar, UIColor.boardRedDeep],
                      ),
                    ),
                  )
                : Image.network(
                    state.publicImageUrl(bg),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const ColoredBox(color: UIColor.boardBlack),
                  ),
          ),
          // keeps the buttons and lists readable on any photo
          const Positioned.fill(child: ColoredBox(color: UIColor.boardShade)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: phone ? 12 : 24, vertical: phone ? 18 : 26),
            child: state.board.isEmpty
                ? const AppEmptyState(
                    icon: Icons.groups_2_outlined,
                    title: 'Đang cập nhật',
                    message: 'Danh sách Ban chấp hành liên đoàn sẽ hiển thị tại đây.',
                    light: true,
                  )
                : const BoardGroups(),
          ),
        ]),
      ),
    ]);
  }
}

/// Order inside one group: the federation's rank (e.g. head, deputy, member of the control
/// committee), then the admin's order, then by name.
int _order(BoardMember a, BoardMember b) {
  final ra = a.rank?.index ?? 99, rb = b.rank?.index ?? 99;
  if (ra != rb) return ra.compareTo(rb);
  if (a.sortOrder != b.sortOrder) return a.sortOrder.compareTo(b.sortOrder);
  return compareVi(a.fullName, b.fullName);
}

/// The position buttons, each opening its member list below it.
class BoardGroups extends StatefulWidget {
  const BoardGroups({super.key});

  @override
  State<BoardGroups> createState() => _BoardGroupsState();
}

class _BoardGroupsState extends State<BoardGroups> {
  final _open = <BoardGroup>{};

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final groups = [
      for (final g in BoardGroup.values)
        (g, state.board.where((m) => m.group == g).toList()..sort(_order)),
    ].where((e) => e.$1.standard || e.$2.isNotEmpty);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (group, members) in groups) ...[
            _GroupButton(
              group: group,
              count: members.length,
              open: _open.contains(group),
              onTap: () => setState(() => _open.contains(group) ? _open.remove(group) : _open.add(group)),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: !_open.contains(group)
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: _MemberList(group: group, members: members),
                    ),
            ),
            const SizedBox(height: 12),
          ],
        ]),
      ),
    );
  }
}

/// Stadium button in black and red with a gold trim (the chairman's is gold all round).
class _GroupButton extends StatelessWidget {
  final BoardGroup group;
  final int count;
  final bool open;
  final VoidCallback onTap;

  const _GroupButton({required this.group, required this.count, required this.open, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final chairman = group == BoardGroup.chairman;
    final shape = StadiumBorder(
      side: BorderSide(color: open || chairman ? UIColor.boardGold : UIColor.sidebarLine, width: open || chairman ? 2 : 1.2),
    );
    return Semantics(
      button: true,
      expanded: open,
      child: Material(
        shape: shape,
        clipBehavior: Clip.antiAlias,
        elevation: open ? 6 : 2,
        shadowColor: UIColor.boardBlack,
        child: Ink(
          decoration: ShapeDecoration(
            shape: shape,
            gradient: const LinearGradient(colors: [UIColor.boardBlack, UIColor.boardRedDeep, UIColor.boardRed]),
          ),
          child: InkWell(
            onTap: onTap,
            customBorder: shape,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 16, 9),
              child: Row(children: [
                // a small rising sun: the dojo emblem of karate
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: UIColor.white,
                    border: Border.all(color: UIColor.boardGold, width: 2),
                  ),
                  child: const Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(shape: BoxShape.circle, color: UIColor.boardRed),
                      child: SizedBox(width: 12, height: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    group.label.toUpperCase(),
                    style: isPhone(context) ? AppTextStyle.boardButton.copyWith(fontSize: 12.5, letterSpacing: 0.5) : AppTextStyle.boardButton,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                  decoration: BoxDecoration(color: UIColor.boardGoldSoft, borderRadius: BorderRadius.circular(20)),
                  child: Text('$count', style: AppTextStyle.label.copyWith(color: UIColor.boardRedDeep)),
                ),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.keyboard_arrow_down_rounded, color: UIColor.white),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Members of one group: name, birth year and residence; a click opens the full profile in a dialog.
class _MemberList extends StatelessWidget {
  final BoardGroup group;
  final List<BoardMember> members;

  const _MemberList({required this.group, required this.members});

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: UIColor.white, borderRadius: BorderRadius.circular(12)),
        child: Text('Đang cập nhật.', style: AppTextStyle.muted, textAlign: TextAlign.center),
      );
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(12),
        border: const Border(left: BorderSide(color: UIColor.boardRed, width: 4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, m) in members.indexed) ...[
          if (i > 0) const Divider(height: 1, color: UIColor.line),
          _MemberRow(member: m, group: group),
        ],
      ]),
    );
  }
}

/// The title when it says more than the group (control committee, board members).
String? _extraTitle(BoardMember m, BoardGroup group) =>
    m.title != null && m.title!.trim().toLowerCase() != group.label.toLowerCase() ? m.title : null;

class _MemberRow extends StatelessWidget {
  final BoardMember member;
  final BoardGroup group;

  const _MemberRow({required this.member, required this.group});

  @override
  Widget build(BuildContext context) {
    final m = member;
    final title = _extraTitle(m, group);
    final facts = [
      if (m.birthYear != null) 'Năm sinh ${m.birthYear}',
      ?m.workplace,
    ];
    return InkWell(
      key: ValueKey('board-member:${m.fullName}'),
      onTap: () => showDialog(context: context, builder: (_) => _MemberDialog(member: m, group: group)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.fullName, style: AppTextStyle.h3),
              if (title != null) Text(title, style: AppTextStyle.meta),
              if (facts.isNotEmpty) Text(facts.join(' · '), style: AppTextStyle.muted),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: UIColor.iconMuted),
        ]),
      ),
    );
  }
}

/// Full profile of one board member in a dialog.
class _MemberDialog extends StatelessWidget {
  final BoardMember member;
  final BoardGroup group;

  const _MemberDialog({required this.member, required this.group});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // the board may have been reloaded meanwhile
    final m = state.board.where((b) => b.id != null && b.id == member.id).firstOrNull ?? member;
    return AppDialog(
      title: m.fullName,
      subtitle: group.label,
      maxWidth: 600,
      body: _MemberProfile(m),
    );
  }
}

/// Full profile: photo and every field this account may see.
class _MemberProfile extends StatelessWidget {
  final BoardMember member;

  const _MemberProfile(this.member);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // the server already leaves out what this account may not see; the check also covers a
    // session that just ended
    final m = state.canManageBoard ? member : (state.canSeeBoardPhone ? member.phoneView : member.publicView);
    final phones = phoneNumbers(m.phone);
    final rows = <(String, String)>[
      if (m.title != null) ('Chức vụ', m.title!),
      if (m.birthYear != null) ('Năm sinh', '${m.birthYear}'),
      if (m.ethnicity != null) ('Dân tộc', m.ethnicity!),
      if (m.religion != null) ('Tôn giáo', m.religion!),
      if (m.hometown != null) ('Quê quán', m.hometown!),
      if (m.residence != null) ('Thường trú / tạm trú', m.residence!),
      if (m.education != null) ('Trình độ văn hóa', m.education!),
      if (m.occupation != null) ('Nghề nghiệp', m.occupation!),
      if (m.workplace != null) ('Nơi công tác', m.workplace!),
      if (m.qualification != null) ('Trình độ chuyên môn', m.qualification!),
    ];
    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: m.photoPath == null
          ? const AppImagePlaceholder(width: 120, height: 160, text: '3×4')
          : Image.network(
              state.publicImageUrl(m.photoPath!),
              width: 120,
              height: 160,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const AppImagePlaceholder(width: 120, height: 160, text: '3×4'),
            ),
    );
    final details = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (label, value) in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$label: ', style: AppTextStyle.label),
            TextSpan(text: value, style: AppTextStyle.body),
          ])),
        ),
      if (m.phone != null)
        Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            onTap: phones.isEmpty ? null : () => openUrl(telUrl(phones.first)),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: 'Điện thoại: ', style: AppTextStyle.label),
                TextSpan(text: m.phone, style: AppTextStyle.bodyStrong.copyWith(color: UIColor.redText)),
              ])),
            ),
          ),
        ),
      if (m.qualificationPaths.isNotEmpty)
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (i, p) in m.qualificationPaths.indexed)
            AppOutlineButton(
              label: m.qualificationPaths.length == 1 ? 'Xem văn bằng' : 'Văn bằng ${i + 1}',
              icon: Icons.description_outlined,
              compact: true,
              onPressed: () => showFilePreview(
                context,
                title: 'Trình độ chuyên môn · ${m.fullName}',
                fileName: p.split('/').last,
                signedUrl: () => AppScope.read(context).boardFileUrl(p),
              ),
            ),
        ]),
      if (!state.canManageBoard)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            state.canSeeBoardPhone
                ? 'Lý lịch đầy đủ chỉ hiển thị với Master, Tổng thư ký và Kế toán.'
                : 'Số điện thoại hiển thị với tài khoản Trưởng CLB trở lên; lý lịch đầy đủ chỉ với Master, Tổng thư ký và Kế toán.',
            style: AppTextStyle.small,
          ),
        ),
    ]);
    return KeyedSubtree(
      key: ValueKey('board-profile:${m.fullName}'),
      child: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < 380) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [photo, const SizedBox(height: 12), details]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [photo, const SizedBox(width: 16), Expanded(child: details)]);
      }),
    );
  }
}
