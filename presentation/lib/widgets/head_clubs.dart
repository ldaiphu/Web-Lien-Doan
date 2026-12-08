import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/camera_dialog.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Most clubs a Trưởng CLB may send for review at once (the server allows 10 pending).
const kMaxExtraHeadClubs = 10;

/// A club typed in by a Trưởng CLB, with the photo of its founding decision.
class HeadClubDraft {
  final name = TextEditingController();
  PickedImage? decision;

  void dispose() => name.dispose();
}

/// Checks the sign-up / "Thêm câu lạc bộ" drafts; returns the first problem.
String? headClubDraftsProblem(List<HeadClubDraft> drafts) {
  final seen = <String>{};
  for (final d in drafts) {
    final name = d.name.text.trim();
    if (name.length < 2 || name.length > 120) return 'Nhập tên cho từng câu lạc bộ thêm (2–120 ký tự).';
    if (!seen.add(name.toLowerCase())) return 'Câu lạc bộ "$name" bị nhập trùng.';
    if (d.decision == null) return 'Tải ảnh quyết định thành lập cho câu lạc bộ "$name".';
  }
  return null;
}

/// Founding decision of a club, A4 portrait, shown small.
class _DecisionField extends StatelessWidget {
  final String label;
  final PickedImage? picked;
  final ValueChanged<PickedImage> onPicked;
  final VoidCallback onRemove;

  const _DecisionField({required this.label, required this.picked, required this.onPicked, required this.onRemove});

  @override
  Widget build(BuildContext context) => ImagePickField(
        label: label,
        frameText: 'A4 dọc',
        width: 84,
        height: 119,
        fit: BoxFit.contain,
        picked: picked,
        existingPath: null,
        onPicked: onPicked,
        onRemove: onRemove,
        camera: CameraGuide.documentPortrait,
      );
}

/// Sign-up of a Trưởng CLB: the founding decision of the club whose code was entered, then
/// any other clubs the person heads (name + decision each). The club of the code works at
/// once; from the second club on, a master or the accountant checks each one first.
class HeadClubsSignUpFields extends StatelessWidget {
  final PickedImage? decision;
  final ValueChanged<PickedImage?> onDecision;
  final List<HeadClubDraft> others;
  final VoidCallback onAdd;
  final ValueChanged<HeadClubDraft> onRemove;

  /// Rebuilds the form after a photo was picked for one of [others].
  final VoidCallback onChanged;

  const HeadClubsSignUpFields({
    super.key,
    required this.decision,
    required this.onDecision,
    required this.others,
    required this.onAdd,
    required this.onRemove,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Câu lạc bộ do bạn làm Trưởng CLB', style: AppTextStyle.label),
        const SizedBox(height: 4),
        Text(
          'Câu lạc bộ theo mã ở trên dùng được ngay. Nếu bạn là Trưởng CLB của nhiều câu lạc bộ, thêm từng câu lạc bộ '
          'kèm ảnh quyết định thành lập: từ câu lạc bộ thứ 2, Master hoặc Kế toán liên đoàn xác thực trước khi dùng.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 10),
        _DecisionField(
          label: 'Quyết định thành lập CLB theo mã *',
          picked: decision,
          onPicked: onDecision,
          onRemove: () => onDecision(null),
        ),
        for (final (i, d) in others.indexed) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: AppTextField(label: 'Tên câu lạc bộ ${i + 2} *', controller: d.name, maxLength: 120)),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(top: 22),
                  child: AppIconButton(icon: Icons.close_rounded, tooltip: 'Bỏ câu lạc bộ này', onPressed: () => onRemove(d)),
                ),
              ]),
              const SizedBox(height: 10),
              _DecisionField(
                label: 'Quyết định thành lập CLB ${i + 2} *',
                picked: d.decision,
                onPicked: (img) {
                  d.decision = img;
                  onChanged();
                },
                onRemove: () {
                  d.decision = null;
                  onChanged();
                },
              ),
            ]),
          ),
        ],
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: AppOutlineButton(
            label: 'Thêm câu lạc bộ',
            icon: Icons.add_rounded,
            compact: true,
            onPressed: others.length >= kMaxExtraHeadClubs ? null : onAdd,
          ),
        ),
      ]);
}

/// Status of one club of a Trưởng CLB account.
class HeadClubStatusPill extends StatelessWidget {
  final HeadClub link;

  const HeadClubStatusPill(this.link, {super.key});

  @override
  Widget build(BuildContext context) {
    if (link.isCurrent) return const AppPill('Đang làm việc');
    return AppPill(link.status.label, red: link.status != HeadClubStatus.approved);
  }
}

/// Small founding-decision thumbnail that opens the full photo.
class HeadDecisionThumb extends StatelessWidget {
  final HeadClub link;
  final double width;

  const HeadDecisionThumb(this.link, {super.key, this.width = 48});

  @override
  Widget build(BuildContext context) {
    final height = width * 297 / 210;
    final path = link.decisionPath;
    final image = StorageImage(path: path, width: width, height: height, fit: BoxFit.contain, placeholder: 'QĐ');
    if (path == null) return image;
    return Tooltip(
      message: 'Xem quyết định thành lập',
      child: InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: () => showImageViewer(context, path, 'Quyết định thành lập ${link.clubName}'),
        child: image,
      ),
    );
  }
}

/// "Câu lạc bộ của tôi" for a Trưởng CLB: switch club, decision photos, add a club.
Future<void> showMyClubsDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _MyClubsDialog());

/// "Thêm CLB mới" of the club bar: only the form for one more club (sent for review).
Future<void> showAddHeadClubDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _MyClubsDialog(addOnly: true));

class _MyClubsDialog extends StatefulWidget {
  /// Only the "add a club" form, closed once sent.
  final bool addOnly;

  const _MyClubsDialog({this.addOnly = false});

  @override
  State<_MyClubsDialog> createState() => _MyClubsDialogState();
}

class _MyClubsDialogState extends State<_MyClubsDialog> {
  final _draft = HeadClubDraft();
  bool _sending = false;
  String? _busyId;
  String? _error;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _act(String id, Future<void> Function() action, String success) async {
    setState(() {
      _busyId = id;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(success)));
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _switch(HeadClub h) async {
    await _act(h.id, () => AppScope.read(context).switchHeadClub(h.clubId!), 'Đã chuyển sang ${h.clubName}.');
    if (mounted && _error == null) Navigator.of(context).pop();
  }

  Future<void> _changeDecision(HeadClub h) async {
    final img = await pickImageFile(context);
    if (img == null || !mounted) return;
    await _act(h.id, () => AppScope.read(context).setHeadClubDecision(h, img), 'Đã cập nhật ảnh quyết định thành lập.');
  }

  Future<void> _remove(HeadClub h) async {
    final ok = await confirmDialog(
      context,
      title: 'Bỏ câu lạc bộ',
      message: 'Bỏ ${h.clubName} khỏi tài khoản? Muốn làm Trưởng CLB của câu lạc bộ này lại thì phải gửi xác thực lại.',
      confirmLabel: 'Bỏ',
    );
    if (!ok || !mounted) return;
    await _act(h.id, () => AppScope.read(context).removeHeadClub(h), 'Đã bỏ ${h.clubName} khỏi tài khoản.');
  }

  Future<void> _send() async {
    final problem = headClubDraftsProblem([_draft]);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.read(context).addHeadClub(_draft.name.text.trim(), _draft.decision!);
      messenger.showSnackBar(const SnackBar(content: Text('Đã gửi. Câu lạc bộ dùng được sau khi Master hoặc Kế toán xác thực.')));
      if (mounted && widget.addOnly) {
        Navigator.of(context).pop();
      } else if (mounted) {
        setState(() {
          _draft.name.clear();
          _draft.decision = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _row(HeadClub h) {
    final busy = _busyId == h.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: h.isCurrent ? UIColor.successSoft : UIColor.white,
        border: Border.all(color: UIColor.line),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        HeadDecisionThumb(h),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(h.clubName, style: AppTextStyle.bodyStrong),
              HeadClubStatusPill(h),
            ]),
            if (h.decisionPath == null) Text('Chưa có ảnh quyết định thành lập.', style: AppTextStyle.small),
            if (h.reviewNote != null) Text('Ghi chú của liên đoàn: ${h.reviewNote}', style: AppTextStyle.small),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (h.approved && !h.isCurrent && h.clubId != null)
                AppOutlineButton(
                  label: 'Chuyển sang CLB này',
                  icon: Icons.swap_horiz_rounded,
                  compact: true,
                  loading: busy,
                  onPressed: _busyId == null ? () => _switch(h) : null,
                ),
              AppOutlineButton(
                label: h.decisionPath == null ? 'Tải ảnh QĐ' : 'Đổi ảnh QĐ',
                icon: Icons.upload_outlined,
                compact: true,
                onPressed: _busyId == null ? () => _changeDecision(h) : null,
              ),
              if (!h.isCurrent)
                AppOutlineButton(
                  label: 'Bỏ',
                  compact: true,
                  danger: true,
                  onPressed: _busyId == null ? () => _remove(h) : null,
                ),
            ]),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final addOnly = widget.addOnly;
    return AppDialog(
      title: addOnly ? 'Thêm câu lạc bộ mới' : 'Câu lạc bộ của tôi',
      subtitle: addOnly
          ? 'Câu lạc bộ thêm dùng được sau khi Master hoặc Kế toán liên đoàn xác thực; '
              'sau đó chọn câu lạc bộ ở tên câu lạc bộ trên đầu trang.'
          : 'Tài khoản Trưởng CLB làm việc với một câu lạc bộ tại một thời điểm. '
              'Câu lạc bộ thêm dùng được sau khi Master hoặc Kế toán liên đoàn xác thực.',
      maxWidth: 620,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!addOnly) ...[
          if (state.headClubs.isEmpty)
            Text('Chưa tải được danh sách câu lạc bộ. Vui lòng thử lại.', style: AppTextStyle.muted)
          else
            for (final h in state.headClubs) _row(h),
          const SizedBox(height: 10),
          Text('Thêm câu lạc bộ', style: AppTextStyle.h3),
        ],
        const SizedBox(height: 4),
        Text('Nhập đúng tên câu lạc bộ và chụp rõ quyết định thành lập của Liên đoàn Karate tỉnh Lâm Đồng.',
            style: AppTextStyle.small),
        const SizedBox(height: 10),
        AppTextField(label: 'Tên câu lạc bộ *', controller: _draft.name, maxLength: 120),
        const SizedBox(height: 12),
        _DecisionField(
          label: 'Quyết định thành lập CLB *',
          picked: _draft.decision,
          onPicked: (img) => setState(() => _draft.decision = img),
          onRemove: () => setState(() => _draft.decision = null),
        ),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppButton(label: 'Gửi xác thực', icon: Icons.send_rounded, loading: _sending, onPressed: _sending ? null : _send),
      ],
    );
  }
}
