import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Xác thực Trưởng CLB": clubs that Trưởng CLB accounts typed in, waiting for a master or the
/// accountant (kế toán), and every account that heads several clubs. The president only views.
class HeadClubsAdmin extends StatelessWidget {
  const HeadClubsAdmin({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.headClubRequests;
    final pending = [for (final h in all) if (h.pending) h];
    final byUser = <String, List<HeadClub>>{};
    for (final h in all) {
      byUser.putIfAbsent(h.userId ?? '', () => []).add(h);
    }
    final multi = [for (final links in byUser.values) if (links.length > 1) links]
      ..sort((a, b) => compareVi(a.first.fullName ?? '', b.first.fullName ?? ''));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(
            title: 'Chờ xác thực (${pending.length})',
            note: state.canReviewHeadClubs
                ? 'Trưởng CLB khai báo thêm câu lạc bộ kèm ảnh quyết định thành lập. Xem ảnh rồi gắn vào câu lạc bộ có sẵn '
                    'hoặc tạo câu lạc bộ mới; câu lạc bộ chỉ dùng được sau khi xác thực.'
                : 'Chế độ chỉ xem: Master hoặc Kế toán xác thực.',
          ),
          if (pending.isEmpty)
            const AppEmptyState(
              icon: Icons.verified_user_outlined,
              title: 'Không có đề nghị nào',
              message: 'Đề nghị mới hiện ở đây và trong chuông thông báo của Master và Kế toán.',
            )
          else
            for (final h in pending) _PendingCard(link: h, others: byUser[h.userId ?? ''] ?? const []),
        ]),
      ),
      const SizedBox(height: 18),
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(
            title: 'Trưởng CLB nhiều câu lạc bộ',
            note: '${multi.length} tài khoản. Mỗi tài khoản làm việc với một câu lạc bộ tại một thời điểm và tự chuyển giữa '
                'các câu lạc bộ đã xác thực.',
          ),
          if (multi.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Chưa có tài khoản nào khai báo từ 2 câu lạc bộ.', style: AppTextStyle.muted),
            )
          else
            for (final links in multi) _AccountCard(links: links),
        ]),
      ),
    ]);
  }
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

  const _PendingCard({required this.link, required this.others});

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
              onPressed: () => showDialog(context: context, builder: (_) => _ApproveDialog(link: link)),
            ),
            AppOutlineButton(
              label: 'Từ chối',
              compact: true,
              danger: true,
              onPressed: () => showDialog(context: context, builder: (_) => _RejectDialog(link: link)),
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

class _AccountCard extends StatelessWidget {
  final List<HeadClub> links;

  const _AccountCard({required this.links});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(links.first.fullName ?? '', style: AppTextStyle.bodyStrong),
        _accountLines(state, links.first),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final h in links)
            Container(
              width: 230,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: UIColor.surfaceSoft, borderRadius: BorderRadius.circular(8)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                HeadDecisionThumb(h, width: 40),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(h.clubName, style: AppTextStyle.label),
                    const SizedBox(height: 4),
                    HeadClubStatusPill(h),
                    if (h.reviewNote != null) Text(h.reviewNote!, style: AppTextStyle.small),
                  ]),
                ),
              ]),
            ),
        ]),
      ]),
    );
  }
}

/// Approve: link the typed-in club to an existing club (same name preselected) or create it.
class _ApproveDialog extends StatefulWidget {
  final HeadClub link;

  const _ApproveDialog({required this.link});

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  late final _name = TextEditingController(text: widget.link.clubName);
  final _note = TextEditingController();
  String? _clubId;
  bool _matched = false;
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
      await state.reviewHeadClub(widget.link, approve: true, clubId: _clubId, name: _clubId == null ? name : null, note: _note.text);
      messenger.showSnackBar(SnackBar(
        content: Text(_clubId == null
            ? 'Đã tạo câu lạc bộ $name và xác thực cho Trưởng CLB ${widget.link.fullName ?? ''}.'
            : 'Đã xác thực ${state.clubName(_clubId)} cho Trưởng CLB ${widget.link.fullName ?? ''}.'),
      ));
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
      title: 'Xác thực câu lạc bộ',
      subtitle: 'Đối chiếu ảnh quyết định thành lập trước khi xác thực. Mỗi câu lạc bộ chỉ có một Trưởng CLB.',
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
      if (mounted) Navigator.of(context).pop();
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
