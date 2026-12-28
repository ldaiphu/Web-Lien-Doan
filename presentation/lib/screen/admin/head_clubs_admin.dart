import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:presentation/widgets/head_message.dart';
import 'package:presentation/widgets/head_paper_copy.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Xác thực Trưởng CLB": Trưởng CLB profiles, typed-in clubs and founding decisions waiting for
/// a master or the accountant (kế toán). The president and the tổng thư ký only view.
class HeadClubsAdmin extends StatelessWidget {
  const HeadClubsAdmin({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.headClubRequests;
    // clubs sent with a profile are checked on the profile's card
    final pending = state.clubsToReview;
    final decisions = [for (final h in all) if (h.approved && h.decisionPath != null && !h.decisionConfirmed) h];
    final profiles = [for (final p in state.clubPeople) if (p.isHead && p.profileState == ProfileState.pending) p];
    final byUser = <String, List<HeadClub>>{};
    for (final h in all) {
      byUser.putIfAbsent(h.userId ?? '', () => []).add(h);
    }
    final review = state.canReviewHeadClubs;
    String linkText(HeadClub h) {
      final p = state.personById(h.userId);
      return [h.clubName, ?p?.name, ?p?.phone, if (p != null) loginName(p.account.email)].join(' ');
    }

    // five cards a page; the search box comes with the second page
    Widget section<T>(String id, String title, String note, List<T> items, Widget Function(T) card, String Function(T) text, String empty) =>
        AppPanel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppSectionHeader(title: title, note: note),
            const SizedBox(height: 8),
            if (items.isEmpty)
              Text(empty, style: AppTextStyle.muted)
            else
              Builder(
                builder: (list) => PagedItems<T>(
                  id: id,
                  unit: 'mục',
                  searchHint: 'Tìm câu lạc bộ, Trưởng CLB, số điện thoại',
                  items: items,
                  searchOf: items.length > 5 ? text : null,
                  perPage: 5,
                  // the next page starts at its top, not where the page numbers were
                  onPage: (_) => Scrollable.ensureVisible(list),
                  builder: (rows) =>
                      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final r in rows) card(r)]),
                ),
              ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      section<ClubPerson>(
        'review-profiles',
        'Hồ sơ Trưởng CLB chờ xác thực (${profiles.length})',
        review
            ? 'Đối chiếu CCCD, đơn và quyết định thành lập với thông tin khai báo và với bản liên đoàn lưu. Trưởng CLB khai câu '
                'lạc bộ kèm hồ sơ thì xác thực cả hai cùng lúc.'
            : 'Chế độ chỉ xem: admin Liên đoàn hoặc Văn phòng Liên đoàn xác thực.',
        profiles,
        (p) => _ProfileCard(key: ValueKey(p.userId), person: p),
        (p) => [p.name, ?p.phone, loginName(p.account.email), for (final h in state.clubsWithProfile(p.userId)) h.clubName].join(' '),
        'Không có hồ sơ nào chờ xác thực.',
      ),
      const SizedBox(height: 18),
      section<HeadClub>(
        'review-clubs',
        'Câu lạc bộ chờ xác thực (${pending.length})',
        'Trưởng CLB khai báo câu lạc bộ kèm quyết định thành lập. Xem quyết định rồi gắn vào câu lạc bộ có sẵn hoặc tạo câu '
            'lạc bộ mới; xác thực cũng là xác nhận quyết định thành lập.',
        pending,
        (h) => _PendingCard(key: ValueKey(h.id), link: h, others: byUser[h.userId ?? ''] ?? const []),
        linkText,
        'Không có câu lạc bộ nào chờ xác thực.',
      ),
      const SizedBox(height: 18),
      section<HeadClub>(
        'review-decisions',
        'Quyết định thành lập chờ xác nhận (${decisions.length})',
        'Câu lạc bộ đã xác thực nhưng quyết định thành lập chưa được đối chiếu, hoặc Trưởng CLB vừa gửi quyết định mới.',
        decisions,
        (h) => _DecisionCard(key: ValueKey(h.id), link: h),
        linkText,
        'Không có quyết định nào chờ xác nhận.',
      ),
    ]);
  }
}

/// Card of a Trưởng CLB profile waiting for review: portrait, name, papers, buttons.
class _ProfileCard extends StatelessWidget {
  final ClubPerson person;

  const _ProfileCard({super.key, required this.person});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = person.profile!;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          StorageImage(path: p.portraitPath, width: 54, height: 72, placeholder: '3×4'),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(person.name, style: AppTextStyle.bodyStrong),
              Text(
                [if (p.birthYear != null) 'sinh ${p.birthYear}', ?p.phone, 'đăng nhập: ${loginName(person.account.email)}'].join(' · '),
                style: AppTextStyle.small,
              ),
              if (p.updatedAt != null) Text('Gửi lúc ${formatDateTime(p.updatedAt)}', style: AppTextStyle.small),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        HeadPaperCompare(person, button: false),
        const SizedBox(height: 10),
        for (final h in state.clubsWithProfile(person.userId))
          Padding(
            key: ValueKey('profile-club:${h.id}'),
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              const Icon(Icons.apartment_outlined, size: 18, color: UIColor.textMuted),
              const SizedBox(width: 8),
              Expanded(child: Text('Câu lạc bộ khai báo: ${h.clubName}', style: AppTextStyle.bodyStrong)),
            ]),
          ),
        Wrap(spacing: 6, runSpacing: 6, children: [
          AppOutlineButton(
            label: 'Chi tiết',
            icon: Icons.badge_outlined,
            compact: true,
            onPressed: () => showPersonProfileDialog(context, person),
          ),
          if (state.canEditHeadPaperCopies) HeadPaperCopyButton(person),
          if (state.canReviewHeadClubs) ...[
            AppOutlineButton(
              key: ValueKey('profile-approve:${person.userId}'),
              label: state.clubsWithProfile(person.userId).isEmpty ? 'Xác thực hồ sơ' : 'Xác thực hồ sơ & CLB',
              icon: Icons.verified_outlined,
              compact: true,
              onPressed: () => showProfileApproval(context, person),
            ),
            AppOutlineButton(
              label: 'Không xác thực',
              compact: true,
              danger: true,
              onPressed: () => showProfileReviewDialog(context, person, approve: false),
            ),
          ],
        ]),
      ]),
    );
  }
}

/// An approved club whose founding decision waits for a check.
class _DecisionCard extends StatelessWidget {
  final HeadClub link;

  const _DecisionCard({super.key, required this.link});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        HeadDecisionThumb(link, width: 60),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(link.clubName, style: AppTextStyle.bodyStrong),
            _accountLines(state, link),
            HeadDecisionLine(link),
            if (state.canReviewHeadClubs) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                AppOutlineButton(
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
          ]),
        ),
      ]),
    );
  }
}

/// Master / kế toán: approve a typed-in club (link it to a club or create it).
Future<void> showApproveHeadClubDialog(BuildContext context, HeadClub link) =>
    _reviewThenTell(context, link.userId, (_) => _ApproveDialog(link: link));

/// Master / kế toán: reject a typed-in club with a reason.
Future<void> showRejectHeadClubDialog(BuildContext context, HeadClub link) =>
    _reviewThenTell(context, link.userId, (_) => _RejectDialog(link: link));

/// Master / kế toán: verify a Trưởng CLB profile, with the club sent along with it when there is one.
Future<void> showProfileApproval(BuildContext context, ClubPerson person) {
  final club = AppScope.read(context).clubsWithProfile(person.userId).firstOrNull;
  return club == null
      ? showProfileReviewDialog(context, person, approve: true)
      : _reviewThenTell(context, person.userId, (ctx) => _ApproveDialog(link: club, person: person));
}

/// Opens a review dialog; once the review is saved, offers the message to the Trưởng CLB.
Future<void> _reviewThenTell(BuildContext context, String? userId, WidgetBuilder dialog) async {
  final state = AppScope.read(context);
  final done = await showDialog<bool>(context: context, builder: dialog);
  if (done != true || !context.mounted) return;
  final head = state.clubPeople.where((p) => p.userId == userId && p.isHead).firstOrNull;
  if (head == null) return;
  await showHeadMessageDialog(context, head, [for (final h in state.headClubRequests) if (h.userId == userId) h]);
}

/// Master / kế toán: verify a Trưởng CLB profile, or turn it down with a reason the person sees.
Future<void> showProfileReviewDialog(BuildContext context, ClubPerson person, {required bool approve}) => _reviewThenTell(
      context,
      person.userId,
      (_) => _NoteActionDialog(
        title: approve ? 'Xác thực hồ sơ Trưởng CLB' : 'Không xác thực hồ sơ',
        subtitle: approve
            ? '${person.name}: đã đối chiếu CCCD, đơn và quyết định thành lập. Sau khi xác thực, Trưởng CLB thêm được câu lạc bộ.'
            : '${person.name} thấy lý do, sửa hồ sơ và gửi lại.',
        action: approve ? 'Xác thực' : 'Không xác thực',
        noteRequired: !approve,
        hint: approve ? null : 'VD: ảnh CCCD bị mờ, quyết định không đúng tên',
        run: (note) => AppScope.read(context).reviewProfile(person.userId, approve: approve, note: note),
        success: approve ? 'Đã xác thực hồ sơ ${person.name}.' : 'Đã gửi lý do cho ${person.name}.',
      ),
    );

/// Master / kế toán: the founding decision of an approved club is right, or not.
Future<void> showDecisionReviewDialog(BuildContext context, HeadClub link, {required bool confirm}) => showDialog(
      context: context,
      builder: (_) => _NoteActionDialog(
        title: confirm ? 'Xác nhận quyết định thành lập' : 'Quyết định thành lập không đúng',
        subtitle: confirm
            ? '${link.clubName}: quyết định thành lập khớp với câu lạc bộ.'
            : '${link.clubName}: Trưởng CLB ${link.fullName ?? ''} thấy lý do và gửi lại quyết định.',
        action: confirm ? 'Xác nhận' : 'Gửi lý do',
        noteRequired: !confirm,
        hint: confirm ? null : 'VD: quyết định của câu lạc bộ khác, ảnh bị mờ',
        run: (note) => AppScope.read(context).confirmHeadDecision(link, confirm: confirm, note: note),
        success: confirm ? 'Đã xác nhận quyết định thành lập ${link.clubName}.' : 'Đã gửi lý do cho Trưởng CLB.',
      ),
    );

/// Confirms an action with an optional (or required) note.
class _NoteActionDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  final String action;
  final bool noteRequired;
  final String? hint;
  final Future<void> Function(String? note) run;
  final String success;

  const _NoteActionDialog({
    required this.title,
    required this.subtitle,
    required this.action,
    required this.noteRequired,
    required this.run,
    required this.success,
    this.hint,
  });

  @override
  State<_NoteActionDialog> createState() => _NoteActionDialogState();
}

class _NoteActionDialogState extends State<_NoteActionDialog> {
  final _note = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final note = _note.text.trim();
    if (widget.noteRequired && note.isEmpty) {
      setState(() => _error = 'Vui lòng ghi lý do.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.run(note.isEmpty ? null : note);
      messenger.showSnackBar(SnackBar(content: Text(widget.success)));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: widget.title,
        subtitle: widget.subtitle,
        maxWidth: 520,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            label: widget.noteRequired ? 'Lý do *' : 'Ghi chú (không bắt buộc)',
            controller: _note,
            maxLength: 500,
            hint: widget.hint,
          ),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          AppButton(label: widget.action, loading: _saving, onPressed: _saving ? null : _save),
        ],
      );
}

/// Who asked: name, login, phone and the club the account works on.
Widget _accountLines(AppState state, HeadClub h) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        ['Trưởng CLB ${h.fullName ?? ''}', 'đăng nhập: ${h.login}', ?h.phone].join(' · '),
        style: AppTextStyle.small,
      ),
      if (h.currentClubId != null) Text('Đang làm việc với: ${state.clubName(h.currentClubId)}', style: AppTextStyle.small),
    ]);

class _PendingCard extends StatelessWidget {
  final HeadClub link;

  /// Every club of the same account (this one included).
  final List<HeadClub> others;

  const _PendingCard({super.key, required this.link, required this.others});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final approved = [for (final h in others) if (h.approved) h.clubName];
    final phone = isPhone(context);
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(link.clubName, style: AppTextStyle.bodyStrong),
        const AppPill('Chờ xác thực', red: true),
      ]),
      const SizedBox(height: 2),
      _accountLines(state, link),
      if (approved.isNotEmpty) Text('Đã xác thực: ${approved.join(', ')}', style: AppTextStyle.small),
      if (link.createdAt != null) Text('Gửi lúc ${formatDateTime(link.createdAt)}', style: AppTextStyle.small),
    ]);
    final actions = !state.canReviewHeadClubs
        ? null
        : Wrap(spacing: 6, runSpacing: 6, children: [
            AppOutlineButton(
              label: 'Xác thực',
              icon: Icons.verified_outlined,
              compact: true,
              onPressed: () => showApproveHeadClubDialog(context, link),
            ),
            AppOutlineButton(
              label: 'Từ chối',
              compact: true,
              danger: true,
              onPressed: () => showRejectHeadClubDialog(context, link),
            ),
          ]);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      // Phones put the buttons under the details; wider screens keep them on the right.
      child: Row(crossAxisAlignment: phone ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
        HeadDecisionThumb(link, width: 60),
        const SizedBox(width: 12),
        Expanded(
          child: phone && actions != null
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [info, const SizedBox(height: 10), actions])
              : info,
        ),
        if (!phone && actions != null) ...[const SizedBox(width: 12), actions],
      ]),
    );
  }
}

/// Approve: link the typed-in club to an existing club (same name preselected) or create it.
class _ApproveDialog extends StatefulWidget {
  final HeadClub link;

  /// Set: the profile the club came with is verified first, in the same step.
  final ClubPerson? person;

  const _ApproveDialog({required this.link, this.person});

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  late final _name = TextEditingController(text: widget.link.clubName);
  final _note = TextEditingController();
  String? _clubId;
  bool _matched = false;

  /// The profile went through: another try only sends the club.
  bool _profileDone = false;
  bool _saving = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_matched) return;
    _matched = true;
    final key = foldVietnamese(widget.link.clubName.trim());
    _clubId = AppScope.read(context).clubs.where((c) => !c.guest && foldVietnamese(c.name.trim()) == key).firstOrNull?.id;
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (_clubId == null && (name.length < 2 || name.length > 120)) {
      setState(() => _error = 'Tên câu lạc bộ mới cần 2–120 ký tự.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (widget.person case final person? when !_profileDone) {
        await state.reviewProfile(person.userId, approve: true);
        _profileDone = true;
      }
      await state.reviewHeadClub(widget.link, approve: true, clubId: _clubId, name: _clubId == null ? name : null, note: _note.text);
      messenger.showSnackBar(SnackBar(
        content: Text(_clubId == null
            ? 'Đã tạo câu lạc bộ $name và xác thực cho Trưởng CLB ${widget.link.fullName ?? ''}.'
            : 'Đã xác thực ${state.clubName(_clubId)} cho Trưởng CLB ${widget.link.fullName ?? ''}.'),
      ));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      final message = AppException.from(e).message;
      if (mounted) setState(() => _error = _profileDone ? 'Hồ sơ đã xác thực, câu lạc bộ thì chưa: $message' : message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final link = widget.link;
    final phone = isPhone(context);
    final decision = HeadDecisionThumb(link, width: phone ? 120 : 170);
    final form = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('Trưởng CLB ${link.fullName ?? ''} khai báo: "${link.clubName}"', style: AppTextStyle.bodyStrong),
      const SizedBox(height: 4),
      _accountLines(state, link),
      const SizedBox(height: 14),
      AppDropdown<String?>(
        label: 'Gắn vào câu lạc bộ',
        value: _clubId,
        items: [
          (null, 'Tạo câu lạc bộ mới'),
          for (final c in state.clubs)
            if (!c.guest) (c.id, c.label),
        ],
        onChanged: (v) => setState(() => _clubId = v),
      ),
      if (_clubId == null) ...[
        const SizedBox(height: 12),
        AppTextField(label: 'Tên câu lạc bộ mới *', controller: _name, maxLength: 120),
      ],
      const SizedBox(height: 12),
      AppTextField(label: 'Ghi chú (không bắt buộc)', controller: _note, maxLength: 500),
    ]);
    return AppDialog(
      title: widget.person == null ? 'Xác thực câu lạc bộ' : 'Xác thực hồ sơ và câu lạc bộ',
      subtitle: '${widget.person == null ? '' : 'Đã đối chiếu CCCD, đơn và thông tin của ${widget.person!.name}. '}${state.decisionLost(link) ? 'Trưởng CLB báo thất lạc quyết định thành lập: hãy đối chiếu với bản liên đoàn lưu.' : 'Đối chiếu ảnh quyết định thành lập trước khi xác thực.'} Mỗi câu lạc bộ chỉ có một Trưởng CLB.',
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (phone) ...[Center(child: decision), const SizedBox(height: 14), form]
        else
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [decision, const SizedBox(width: 18), Expanded(child: form)]),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(label: 'Xác thực', icon: Icons.verified_outlined, loading: _saving, onPressed: _saving ? null : _save),
      ],
    );
  }
}

class _RejectDialog extends StatefulWidget {
  final HeadClub link;

  const _RejectDialog({required this.link});

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _note = TextEditingController();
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
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.read(context).reviewHeadClub(widget.link, approve: false, note: _note.text);
      messenger.showSnackBar(SnackBar(content: Text('Đã từ chối "${widget.link.clubName}".')));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Từ chối câu lạc bộ',
        subtitle: '"${widget.link.clubName}" của Trưởng CLB ${widget.link.fullName ?? ''}. Trưởng CLB thấy lý do và có thể gửi lại.',
        maxWidth: 520,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(label: 'Lý do', controller: _note, maxLength: 500, hint: 'VD: ảnh quyết định bị mờ, sai tên câu lạc bộ'),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          AppButton(label: 'Từ chối', loading: _saving, onPressed: _saving ? null : _save),
        ],
      );
}
