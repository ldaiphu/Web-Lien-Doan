import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/camera_dialog.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/person_profile.dart';
import 'package:presentation/widgets/search_pick_field.dart';
import 'package:ui_kit/ui_kit.dart';

/// Papers sent to the federation: PDF or a picture, at most 10 MB (documents bucket).
const kPaperAccept = '.pdf,.jpg,.jpeg,.png,.webp';
const kPictureAccept = '.jpg,.jpeg,.png,.webp';
const kPaperMaxBytes = 10 * 1024 * 1024;

/// One paper of a profile or of a club (CCCD, application, founding decision): a stored file,
/// or a new one picked from the device or taken with the camera.
class PaperPickField extends StatelessWidget {
  final String label;
  final String? existingPath;
  final PickedFile? picked;

  /// Only a picture (the CCCD); otherwise a PDF is taken too.
  final bool imageOnly;
  final CameraGuide camera;
  final ValueChanged<PickedFile> onPicked;

  /// Drops the file just picked (the stored one stays).
  final VoidCallback onClear;

  /// Drops the stored file (shown while no new file is picked); null: the stored file stays.
  final VoidCallback? onRemove;

  /// Title of the file when opened whole (default [label]).
  final String? previewTitle;

  const PaperPickField({
    super.key,
    required this.label,
    required this.existingPath,
    required this.picked,
    required this.onPicked,
    required this.onClear,
    this.imageOnly = false,
    this.camera = CameraGuide.documentPortrait,
    this.onRemove,
    this.previewTitle,
  });

  static String _ext(String mimeType) => switch (mimeType) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => 'jpg',
      };

  Future<void> _photo(BuildContext context) async {
    final img = await takePhoto(context, camera);
    if (img == null || !context.mounted) return;
    onPicked(PickedFile(img.bytes, 'anh-chup.${_ext(img.mimeType)}', img.mimeType));
  }

  Future<void> _file(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final f = await pickFile(accept: imageOnly ? kPictureAccept : kPaperAccept, maxBytes: kPaperMaxBytes);
      if (f == null) return;
      final ext = f.name.split('.').last.toLowerCase();
      final ok = imageOnly ? kPictureAccept.contains('.$ext') : kPaperAccept.contains('.$ext');
      if (!ok || !f.name.contains('.')) {
        messenger.showSnackBar(SnackBar(
          content: Text(imageOnly ? 'Chọn ảnh JPG, PNG hoặc WebP.' : 'Chọn tệp PDF hoặc ảnh JPG, PNG, WebP.'),
          backgroundColor: UIColor.redText,
        ));
        return;
      }
      onPicked(f);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(AppException.from(e).message), backgroundColor: UIColor.redText));
    }
  }

  @override
  Widget build(BuildContext context) {
    const w = 64.0, h = 88.0;
    final p = picked;
    final Widget preview;
    if (p != null && p.mimeType.startsWith('image/')) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: ColoredBox(color: UIColor.iconBg, child: Image.memory(p.bytes, width: w, height: h, fit: BoxFit.contain)),
      );
    } else if (p != null) {
      preview = Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: UIColor.redSoft,
          border: Border.all(color: UIColor.redLine),
          borderRadius: BorderRadius.circular(5),
        ),
        child: const Icon(Icons.picture_as_pdf_outlined, color: UIColor.red),
      );
    } else {
      preview = ProfileFileThumb(path: existingPath, title: previewTitle ?? label, width: w, height: h);
    }
    final has = p != null || existingPath != null;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        // a required paper stands out until it is there
        border: label.contains('*') && !has ? Border.all(color: UIColor.deadlineText, width: 1.5) : Border.all(color: UIColor.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: AppFieldLabel(label)),
          if (label.contains('*') && has) const Icon(Icons.check_circle_rounded, size: 18, color: UIColor.success),
        ]),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          preview,
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              AppOutlineButton(
                label: has ? 'Chụp lại' : 'Chụp ảnh',
                icon: Icons.photo_camera_outlined,
                compact: true,
                onPressed: () => _photo(context),
              ),
              AppOutlineButton(
                label: imageOnly ? 'Chọn ảnh' : 'Chọn tệp',
                icon: Icons.upload_outlined,
                compact: true,
                onPressed: () => _file(context),
              ),
              if (p != null) AppOutlineButton(label: 'Bỏ tệp mới', danger: true, compact: true, onPressed: onClear),
              if (p == null && existingPath != null && onRemove != null)
                AppOutlineButton(label: 'Gỡ', danger: true, compact: true, onPressed: onRemove),
            ]),
          ),
        ]),
        if (p != null) ...[
          const SizedBox(height: 6),
          Text('Tệp mới: ${p.name}', style: AppTextStyle.small, overflow: TextOverflow.ellipsis),
        ],
      ]),
    );
  }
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

/// A paper the Trưởng CLB reported lost, in place of its [PaperPickField].
class LostPaperField extends StatelessWidget {
  final String label;
  final VoidCallback onFound;

  const LostPaperField({super.key, required this.label, required this.onFound});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: UIColor.deadlineBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: UIColor.deadlineLine),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppFieldLabel(label),
          const SizedBox(height: 6),
          Row(children: [
            const Icon(Icons.report_outlined, size: 18, color: UIColor.deadlineText),
            const SizedBox(width: 6),
            Expanded(child: Text('Đã báo thất lạc', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.deadlineText))),
          ]),
          const SizedBox(height: 4),
          Text('Vẫn gửi hồ sơ được. Liên đoàn đối chiếu với bản đang lưu, và có thể liên hệ hỏi thêm.', style: AppTextStyle.small),
          const SizedBox(height: 8),
          AppOutlineButton(label: 'Tôi có giấy này', icon: Icons.undo_rounded, compact: true, onPressed: onFound),
        ]),
      );
}

/// Founding-decision line of a club: confirmed or not, a tap opens the paper.
class HeadDecisionLine extends StatelessWidget {
  final HeadClub link;

  const HeadDecisionLine(this.link, {super.key});

  @override
  Widget build(BuildContext context) {
    final path = link.decisionPath;
    final label = AppScope.of(context).decisionLost(link) ? 'Quyết định thành lập: báo thất lạc' : link.decisionLabel;
    final color = link.decisionConfirmed ? UIColor.success : (path == null ? UIColor.redText : UIColor.warning);
    final text = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(link.decisionConfirmed ? Icons.verified_outlined : Icons.description_outlined, size: 16, color: color),
      const SizedBox(width: 6),
      Flexible(child: Text(label, style: AppTextStyle.small.copyWith(color: color))),
    ]);
    if (path == null) return text;
    return InkWell(
      onTap: () => openProfileFile(context, path, 'Quyết định thành lập ${link.clubName}'),
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: text),
    );
  }
}

/// Small founding-decision thumbnail that opens the whole paper.
class HeadDecisionThumb extends StatelessWidget {
  final HeadClub link;
  final double width;

  const HeadDecisionThumb(this.link, {super.key, this.width = 48});

  @override
  Widget build(BuildContext context) => ProfileFileThumb(
        path: link.decisionPath,
        title: 'Quyết định thành lập ${link.clubName}',
        width: width,
        height: width * 297 / 210,
      );
}

/// "Câu lạc bộ của tôi" for a Trưởng CLB: switch club, founding decisions, HLV and trợ giảng
/// accounts of each club, add a club.
Future<void> showMyClubsDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _MyClubsDialog());

/// "Thêm CLB mới" of the club bar: only the form for one more club (sent for review).
Future<void> showAddHeadClubDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _MyClubsDialog(addOnly: true));

/// Form for one more club of a Trưởng CLB: its name and founding decision (a new file, or the
/// decision sent with the profile while no club uses it yet).
class AddHeadClubForm extends StatefulWidget {
  /// Called once the club was sent.
  final VoidCallback? onSent;

  const AddHeadClubForm({super.key, this.onSent});

  @override
  State<AddHeadClubForm> createState() => _AddHeadClubFormState();
}

class _AddHeadClubFormState extends State<AddHeadClubForm> {
  final _name = TextEditingController();
  PickedFile? _decision;
  String? _commune;
  bool _useProfile = true;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// The decision of the profile, while no club of the account uses it.
  String? _profileDecision(AppState state) {
    final path = state.myProfile?.files[ProfileFile.decision];
    if (path == null || state.headClubs.any((h) => h.decisionPath == path)) return null;
    return path;
  }

  Future<void> _send() async {
    final state = AppScope.read(context);
    final name = _name.text.trim();
    final fromProfile = _useProfile ? _profileDecision(state) : null;
    String? problem;
    if (name.length < 2 || name.length > 120) problem = 'Nhập tên câu lạc bộ (2–120 ký tự).';
    if (problem == null && _commune == null) problem = 'Chọn phường, xã, đặc khu nơi câu lạc bộ tập.';
    final lost = state.myProfile?.isLost(ProfileFile.decision) ?? false;
    if (problem == null && fromProfile == null && _decision == null && !lost) problem = 'Tải quyết định thành lập của câu lạc bộ.';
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
      await state.addHeadClub(name, file: fromProfile == null ? _decision : null, existingPath: fromProfile, commune: _commune);
      messenger.showSnackBar(const SnackBar(content: Text('Đã gửi. Câu lạc bộ dùng được sau khi admin Liên đoàn hoặc Văn phòng Liên đoàn xác thực.')));
      if (!mounted) return;
      setState(() {
        _name.clear();
        _decision = null;
        _commune = null;
      });
      widget.onSent?.call();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final fromProfile = _profileDecision(state);
    final lost = state.myProfile?.isLost(ProfileFile.decision) ?? false;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Nhập đúng tên câu lạc bộ theo quyết định thành lập của Liên đoàn Karate tỉnh Lâm Đồng.', style: AppTextStyle.small),
      const SizedBox(height: 10),
      AppTextField(label: 'Tên câu lạc bộ *', controller: _name, maxLength: 120),
      const SizedBox(height: 10),
      SearchPickField(
        key: const ValueKey('head-club-commune'),
        label: 'Phường, xã, đặc khu nơi CLB tập *',
        title: 'Phường, xã, đặc khu nơi câu lạc bộ tập (tỉnh Lâm Đồng)',
        hint: 'Chọn phường, xã, đặc khu',
        value: _commune,
        options: kLamDongCommunes,
        onChanged: (v) => setState(() => _commune = v),
      ),
      const SizedBox(height: 10),
      if (fromProfile != null) ...[
        // a plain row: a ListTile would paint under the panel's decoration
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _useProfile = !_useProfile),
          child: Row(children: [
            Checkbox(value: _useProfile, onChanged: (v) => setState(() => _useProfile = v ?? false)),
            Flexible(child: Text('Dùng quyết định thành lập đã gửi trong hồ sơ', style: AppTextStyle.body)),
          ]),
        ),
        const SizedBox(height: 6),
      ],
      if (fromProfile == null || !_useProfile)
        PaperPickField(
          label: lost ? 'Quyết định thành lập CLB (đã báo thất lạc, không bắt buộc)' : 'Quyết định thành lập CLB * (PDF hoặc ảnh)',
          existingPath: null,
          picked: _decision,
          onPicked: (f) => setState(() => _decision = f),
          onClear: () => setState(() => _decision = null),
        ),
      if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: AppButton(label: 'Gửi xác thực', icon: Icons.send_rounded, loading: _sending, onPressed: _sending ? null : _send),
      ),
    ]);
  }
}

class _MyClubsDialog extends StatefulWidget {
  /// Only the "add a club" form, closed once sent.
  final bool addOnly;

  const _MyClubsDialog({this.addOnly = false});

  @override
  State<_MyClubsDialog> createState() => _MyClubsDialogState();
}

class _MyClubsDialogState extends State<_MyClubsDialog> {
  String? _busyId;
  String? _error;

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
    final messenger = ScaffoldMessenger.of(context);
    PickedFile? f;
    try {
      f = await pickFile(accept: kPaperAccept, maxBytes: kPaperMaxBytes);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(AppException.from(e).message), backgroundColor: UIColor.redText));
    }
    if (f == null || !mounted) return;
    final file = f;
    await _act(h.id, () => AppScope.read(context).setHeadClubDecision(h, file), 'Đã gửi quyết định thành lập mới, chờ liên đoàn xác nhận.');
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

  Widget _staffLine(HeadClub h, MemberPosition position, List<ClubPerson> staff) {
    final person = staff.where((p) => p.position == position).firstOrNull;
    final label = position == MemberPosition.coach ? 'HLV' : 'Trợ giảng';
    if (person == null) {
      return Row(children: [
        Expanded(child: Text('$label: chưa có tài khoản', style: AppTextStyle.small)),
        AppOutlineButton(
          label: 'Tạo tài khoản $label',
          icon: Icons.person_add_alt_1_outlined,
          compact: true,
          onPressed: _busyId == null ? () => showClubStaffDialog(context, clubId: h.clubId!, clubName: h.clubName, position: position) : null,
        ),
      ]);
    }
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$label: ${person.name}', style: AppTextStyle.bodyStrong),
          Text(
            [loginName(person.account.email), if (person.profileState == ProfileState.missing) 'chưa điền hồ sơ', if (!person.account.active) 'đã khóa']
                .join(' · '),
            style: AppTextStyle.small,
          ),
        ]),
      ),
      AppIconButton(
        icon: Icons.badge_outlined,
        tooltip: 'Xem hồ sơ',
        onPressed: person.profile == null ? null : () => showPersonProfileDialog(context, person),
      ),
      AppIconButton(
        icon: Icons.key_rounded,
        tooltip: 'Đặt lại mật khẩu',
        onPressed: _busyId == null ? () => showClubStaffPasswordDialog(context, person) : null,
      ),
      AppIconButton(
        icon: Icons.person_remove_outlined,
        tooltip: 'Gỡ tài khoản',
        onPressed: _busyId == null ? () => _removeStaff(person) : null,
      ),
    ]);
  }

  Future<void> _removeStaff(ClubPerson p) async {
    final ok = await confirmDialog(
      context,
      title: 'Gỡ tài khoản',
      message: 'Gỡ tài khoản ${p.position.label} ${p.name}? Tài khoản và hồ sơ của người này bị xóa, không khôi phục được.',
      confirmLabel: 'Gỡ',
    );
    if (!ok || !mounted) return;
    await _act(p.userId, () => AppScope.read(context).removeClubStaff(p.userId), 'Đã gỡ tài khoản ${p.name}.');
  }

  Widget _row(AppState state, HeadClub h) {
    final busy = _busyId == h.id;
    final staff = h.clubId == null ? const <ClubPerson>[] : state.staffOfClub(h.clubId!, forHead: true);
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
            HeadDecisionLine(h),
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
              if (!h.decisionConfirmed)
                AppOutlineButton(
                  label: h.decisionPath == null ? 'Tải QĐ thành lập' : 'Gửi QĐ khác',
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
            if (h.approved && h.clubId != null) ...[
              const SizedBox(height: 10),
              const Divider(height: 1, color: UIColor.line),
              const SizedBox(height: 8),
              _staffLine(h, MemberPosition.coach, staff),
              const SizedBox(height: 6),
              _staffLine(h, MemberPosition.assistant, staff),
            ],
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
          ? 'Câu lạc bộ thêm dùng được sau khi admin Liên đoàn hoặc Văn phòng Liên đoàn xác thực; '
              'sau đó chọn câu lạc bộ ở tên câu lạc bộ trên đầu trang.'
          : 'Tài khoản Trưởng CLB làm việc với một câu lạc bộ tại một thời điểm. Mỗi câu lạc bộ có 1 tài khoản HLV '
              'và 1 tài khoản trợ giảng do Trưởng CLB tạo. Câu lạc bộ thêm dùng được sau khi liên đoàn xác thực.',
      maxWidth: 680,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!addOnly) ...[
          if (state.headClubs.isEmpty)
            Text('Chưa tải được danh sách câu lạc bộ. Vui lòng thử lại.', style: AppTextStyle.muted)
          else
            for (final h in state.headClubs) _row(state, h),
          if (_error != null) ...[AppNotice(_error!, error: true), const SizedBox(height: 10)],
          const SizedBox(height: 10),
          Text('Thêm câu lạc bộ', style: AppTextStyle.h3),
          const SizedBox(height: 4),
        ],
        AddHeadClubForm(onSent: addOnly ? () => Navigator.of(context).pop() : null),
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}

/// A Trưởng CLB creates the HLV or trợ giảng account of one club (username + password it gives
/// to the person, who fills the profile at the first sign-in).
Future<void> showClubStaffDialog(
  BuildContext context, {
  required String clubId,
  required String clubName,
  required MemberPosition position,
}) =>
    showDialog(
      context: context,
      builder: (_) => _ClubStaffDialog(clubId: clubId, clubName: clubName, position: position),
    );

class _ClubStaffDialog extends StatefulWidget {
  final String clubId;
  final String clubName;
  final MemberPosition position;

  const _ClubStaffDialog({required this.clubId, required this.clubName, required this.position});

  @override
  State<_ClubStaffDialog> createState() => _ClubStaffDialogState();
}

class _ClubStaffDialogState extends State<_ClubStaffDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _username, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final state = AppScope.read(context);
    final label = widget.position.label;
    final ok = await runWithFeedback(
      context,
      () => state.createClubStaff(
        clubId: widget.clubId,
        position: widget.position,
        username: _username.text.trim().toLowerCase(),
        password: _password.text,
        fullName: _name.text.trim(),
        phone: _phone.text.trim(),
      ),
      success: 'Đã tạo tài khoản $label. Gửi tên đăng nhập và mật khẩu cho ${_name.text.trim()}.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Tạo tài khoản ${widget.position.label}',
        subtitle: '${widget.clubName}. Người dùng đăng nhập bằng tên đăng nhập và mật khẩu dưới đây, '
            'rồi điền hồ sơ cá nhân ở lần đăng nhập đầu.',
        maxWidth: 520,
        body: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppTextField(
              label: 'Họ và tên *',
              controller: _name,
              maxLength: 120,
              validator: (v) => (v?.trim().length ?? 0) < 2 ? 'Vui lòng nhập họ tên.' : null,
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: 'Số điện thoại *',
              controller: _phone,
              keyboardType: TextInputType.phone,
              maxLength: 20,
              validator: (v) => phoneNumbers(v ?? '').isEmpty ? 'Số điện thoại chưa đúng (8–12 chữ số).' : null,
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: 'Tên đăng nhập *',
              controller: _username,
              maxLength: 32,
              hint: 'VD: hlv.nguyenvana',
              validator: (v) => isValidUsername(v ?? '')
                  ? null
                  : 'Tên đăng nhập gồm 3–32 ký tự: chữ không dấu, số, dấu chấm, gạch ngang.',
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: 'Mật khẩu *',
              controller: _password,
              maxLength: 72,
              validator: (v) => (v?.length ?? 0) < 8 ? 'Mật khẩu ít nhất 8 ký tự.' : null,
            ),
          ]),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(label: 'Tạo tài khoản', icon: Icons.check_rounded, loading: _saving, onPressed: _saving ? null : _save),
        ],
      );
}

/// A Trưởng CLB gives an HLV / trợ giảng of its clubs a new password.
Future<void> showClubStaffPasswordDialog(BuildContext context, ClubPerson person) =>
    showDialog(context: context, builder: (_) => _StaffPasswordDialog(person: person));

class _StaffPasswordDialog extends StatefulWidget {
  final ClubPerson person;

  const _StaffPasswordDialog({required this.person});

  @override
  State<_StaffPasswordDialog> createState() => _StaffPasswordDialogState();
}

class _StaffPasswordDialogState extends State<_StaffPasswordDialog> {
  final _password = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_password.text.length < 8) {
      setState(() => _error = 'Mật khẩu ít nhất 8 ký tự.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).resetClubStaffPassword(widget.person.userId, _password.text),
      success: 'Đã đặt mật khẩu mới cho ${widget.person.name}.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Đặt lại mật khẩu',
        subtitle: '${widget.person.position.label} ${widget.person.name} · ${loginName(widget.person.account.email)}',
        maxWidth: 460,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(label: 'Mật khẩu mới *', controller: _password, maxLength: 72),
          if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
        ]),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(label: 'Lưu', icon: Icons.check_rounded, loading: _saving, onPressed: _saving ? null : _save),
        ],
      );
}

/// Read-only profile of a club account in a dialog.
Future<void> showPersonProfileDialog(BuildContext context, ClubPerson person, {List<Widget> actions = const []}) => showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        title: person.name,
        subtitle: '${person.position.label} · ${person.profileState.label}',
        maxWidth: 680,
        body: person.profile == null
            ? Text('Tài khoản này chưa điền hồ sơ.', style: AppTextStyle.muted)
            : PersonProfileView(person.profile!, role: person.position.label, showPapers: person.isHead),
        actions: [...actions, AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(ctx).pop())],
      ),
    );
