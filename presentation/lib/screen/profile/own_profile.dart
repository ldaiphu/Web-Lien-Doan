import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/widgets/camera_dialog.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:presentation/widgets/person_profile.dart';
import 'package:presentation/widgets/qualification_files.dart';
import 'package:presentation/widgets/search_pick_field.dart';
import 'package:ui_kit/ui_kit.dart';

/// Shown instead of every page while [AppState.profileGate]: a club account without its own
/// profile fills it in, and a Trưởng CLB without a verified club waits here, then adds clubs.
class OwnProfilePage extends StatelessWidget {
  const OwnProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final head = state.isHeadAccount;
    return PageBody(children: [
      AppPageHeader(
        eyebrow: head ? 'TRƯỞNG CÂU LẠC BỘ' : 'TÀI KHOẢN CÂU LẠC BỘ',
        title: 'Hồ sơ của tôi',
        subtitle: head
            ? 'Hồ sơ Trưởng CLB gửi liên đoàn, riêng với danh sách thành viên câu lạc bộ.'
            : 'Hồ sơ cá nhân của ${state.session.club?.position?.label ?? 'tài khoản'}, riêng với danh sách thành viên câu lạc bộ.',
      ),
      const SizedBox(height: 18),
      const OwnProfileView(),
      if (state.isClubless) ...[const SizedBox(height: 18), const _FirstClubsPanel()],
    ]);
  }
}

/// "Hồ sơ của tôi" from the account menu, once the profile was filled in.
Future<void> showOwnProfileDialog(BuildContext context) => showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        title: 'Hồ sơ của tôi',
        maxWidth: 760,
        body: const OwnProfileView(inDialog: true),
        actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(ctx).pop())],
      ),
    );

/// The account's own profile: where it stands, then the profile or its form.
class OwnProfileView extends StatefulWidget {
  final bool inDialog;

  const OwnProfileView({super.key, this.inDialog = false});

  @override
  State<OwnProfileView> createState() => _OwnProfileViewState();
}

class _OwnProfileViewState extends State<OwnProfileView> {
  bool _editing = false;

  String _notice(AppState state, ProfileState s) {
    final head = state.isHeadAccount;
    final note = state.myProfile?.reviewNote;
    return switch (s) {
      ProfileState.missing when head => 'Liên đoàn cần hồ sơ Trưởng CLB của bạn: thông tin như hồ sơ Ban chấp hành, kèm ảnh CCCD hai '
          'mặt, đơn thành lập CLB và quyết định thành lập CLB. Master hoặc Kế toán liên đoàn xác thực hồ sơ${state.isClubless ? ', '
              'sau đó bạn thêm câu lạc bộ của mình.' : '; trong lúc chờ, câu lạc bộ của bạn vẫn làm việc bình thường.'}',
      ProfileState.missing => 'Vui lòng điền hồ sơ cá nhân trước khi làm việc. Hồ sơ dùng được ngay, không cần chờ xác thực.',
      ProfileState.pending => 'Hồ sơ đang chờ Master hoặc Kế toán liên đoàn xác thực. Sửa họ tên, năm sinh hay giấy tờ thì hồ sơ '
          'được xác thực lại.',
      ProfileState.rejected => 'Hồ sơ chưa được xác thực${note == null ? '' : ': $note'}. Vui lòng sửa và gửi lại.',
      ProfileState.approved => 'Hồ sơ đã được liên đoàn xác thực.',
      ProfileState.filled => 'Hồ sơ cá nhân đã lưu. Trưởng CLB và liên đoàn xem được hồ sơ này.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final profile = state.myProfile;
    final s = ProfileState.of(profile, head: state.isHeadAccount);
    final editing = _editing || profile == null;
    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppNotice(_notice(state, s), error: s == ProfileState.rejected || s == ProfileState.missing),
      const SizedBox(height: 14),
      if (editing)
        OwnProfileForm(
          key: ValueKey(profile?.updatedAt),
          onSaved: () => setState(() => _editing = false),
          onCancel: profile == null ? null : () => setState(() => _editing = false),
        )
      else ...[
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ProfileStatePill(s),
          AppOutlineButton(
            label: 'Sửa hồ sơ',
            icon: Icons.edit_outlined,
            compact: true,
            onPressed: () => setState(() => _editing = true),
          ),
        ]),
        const SizedBox(height: 14),
        PersonProfileView(
          profile,
          role: state.isHeadAccount ? 'Trưởng CLB' : state.session.club?.position?.label,
          showPapers: state.isHeadAccount,
        ),
      ],
    ]);
    return widget.inDialog ? content : AppPanel(child: content);
  }
}

String? _yearError(String? v) {
  final y = int.tryParse(v?.trim() ?? '');
  return y == null || y < 1900 || y > DateTime.now().year ? 'Vui lòng nhập năm sinh (VD: 1985).' : null;
}

/// Form of the own profile: the board's fields, portrait, qualification files and, for a
/// Trưởng CLB, the four papers.
class OwnProfileForm extends StatefulWidget {
  final VoidCallback onSaved;
  final VoidCallback? onCancel;

  const OwnProfileForm({super.key, required this.onSaved, this.onCancel});

  @override
  State<OwnProfileForm> createState() => _OwnProfileFormState();
}

class _OwnProfileFormState extends State<OwnProfileForm> {
  final _form = GlobalKey<FormState>();
  late final AppState _state = AppScope.read(context);
  late final AccountProfile? _p = _state.myProfile;
  late final _name = TextEditingController(text: _p?.fullName ?? _state.session.memberName ?? _state.session.club?.coachName);
  late final _birthYear = TextEditingController(text: _p?.birthYear?.toString());
  late final _phone = TextEditingController(text: _p?.phone ?? _state.session.memberPhone); // the sign-up phone
  late final _ethnicity = TextEditingController(text: _p?.ethnicity);
  late final _religion = TextEditingController(text: _p?.religion);
  late final _education = TextEditingController(text: _p?.education);
  late final _occupation = TextEditingController(text: _p?.occupation);
  late final _workplace = TextEditingController(text: _p?.workplace);
  late final _qualification = TextEditingController(text: _p?.qualification);
  late String? _hometown = _p?.hometown;
  late String? _residence = _p?.residence;
  late final List<String> _files = [...?_p?.qualificationPaths];
  final List<PickedFile> _newFiles = [];
  late String? _portraitPath = _p?.portraitPath;
  PickedImage? _portrait;
  final Map<ProfileFile, PickedFile> _papers = {};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _birthYear, _phone, _ethnicity, _religion, _education, _occupation, _workplace, _qualification]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final head = _state.isHeadAccount;
    final formOk = _form.currentState!.validate();
    String? problem;
    if (head && _portrait == null && _portraitPath == null) problem = 'Vui lòng thêm ảnh chân dung.';
    if (head) {
      final missing = [for (final f in ProfileFile.values) if (_papers[f] == null && _p?.files[f] == null) f.label];
      if (missing.isNotEmpty) problem ??= 'Vui lòng tải: ${missing.join(', ')}.';
    }
    setState(() => _error = problem);
    if (!formOk || problem != null) return;
    final draft = AccountProfile(
      userId: _p?.userId ?? '',
      fullName: _name.text.trim(),
      birthYear: int.tryParse(_birthYear.text.trim()),
      phone: _phone.text.trim(),
      portraitPath: _portraitPath,
      residence: _residence,
      hometown: _hometown,
      ethnicity: _ethnicity.text,
      religion: _religion.text,
      education: _education.text,
      occupation: _occupation.text,
      workplace: _workplace.text,
      qualification: _qualification.text,
      qualificationPaths: _files,
      files: head ? {...?_p?.files} : const {},
      status: _p?.status,
    );
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => _state.saveMyProfile(draft, portrait: _portrait, papers: head ? _papers : const {}, addFiles: _newFiles),
      success: head ? 'Đã gửi hồ sơ Trưởng CLB.' : 'Đã lưu hồ sơ.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final head = state.isHeadAccount;
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FormRow(children: [
          AppTextField(
            label: 'Họ và tên *',
            controller: _name,
            maxLength: 120,
            validator: (v) => (v?.trim().length ?? 0) < 2 ? 'Vui lòng nhập họ tên.' : null,
          ),
          AppTextField(
            label: 'Năm sinh *',
            controller: _birthYear,
            keyboardType: TextInputType.number,
            maxLength: 4,
            hint: 'VD: 1985',
            validator: _yearError,
          ),
        ]),
        const SizedBox(height: 14),
        FormRow(children: [
          AppTextField(
            label: 'Số điện thoại *',
            controller: _phone,
            keyboardType: TextInputType.phone,
            maxLength: 30,
            validator: (v) => phoneNumbers(v ?? '').isEmpty ? 'Số điện thoại chưa đúng (8–12 chữ số).' : null,
          ),
          AppTextField(label: 'Dân tộc', controller: _ethnicity, maxLength: 60, hint: 'VD: Kinh'),
        ]),
        const SizedBox(height: 14),
        FormRow(children: [
          AppTextField(label: 'Tôn giáo', controller: _religion, maxLength: 60, hint: 'VD: Không'),
          AppTextField(label: 'Trình độ văn hóa', controller: _education, maxLength: 120, hint: 'VD: 12/12'),
        ]),
        const SizedBox(height: 14),
        FormRow(children: [
          SearchPickField(
            label: 'Quê quán',
            title: 'Quê quán (tỉnh, thành phố)',
            hint: 'Chọn tỉnh, thành phố',
            value: _hometown,
            options: kVietnamProvinces,
            onChanged: (v) => setState(() => _hometown = v),
          ),
          SearchPickField(
            label: 'Thường trú / tạm trú',
            title: 'Thường trú / tạm trú (xã, phường, đặc khu tỉnh Lâm Đồng)',
            hint: 'Chọn xã, phường, đặc khu',
            value: _residence,
            options: kLamDongCommunes,
            onChanged: (v) => setState(() => _residence = v),
          ),
        ]),
        const SizedBox(height: 14),
        FormRow(children: [
          AppTextField(label: 'Nghề nghiệp', controller: _occupation, maxLength: 160),
          AppTextField(label: 'Nơi công tác', controller: _workplace, maxLength: 200),
        ]),
        const SizedBox(height: 14),
        AppTextField(
          label: 'Trình độ chuyên môn',
          controller: _qualification,
          maxLength: 500,
          maxLines: 3,
          hint: 'Ví dụ: HLV Karate quốc gia; Đai đen 3 Dan; Cử nhân Giáo dục thể chất',
        ),
        const SizedBox(height: 8),
        QualificationFiles(
          existing: _files,
          added: _newFiles,
          max: AccountProfile.maxQualificationFiles,
          onAdd: (f) => setState(() => _newFiles.add(f)),
          onRemoveExisting: (p) => setState(() => _files.remove(p)),
          onRemoveAdded: (f) => setState(() => _newFiles.remove(f)),
          signedUrl: state.profileFileUrl,
        ),
        const SizedBox(height: 14),
        ImagePickField(
          label: head ? 'Ảnh chân dung (3×4) *' : 'Ảnh chân dung (3×4)',
          frameText: '3×4',
          width: 96,
          height: 128,
          picked: _portrait,
          existingPath: _portraitPath,
          onPicked: (img) => setState(() => _portrait = img),
          onRemove: () => setState(() {
            _portrait = null;
            _portraitPath = null;
          }),
        ),
        if (head) ...[
          const SizedBox(height: 18),
          Text('Giấy tờ gửi liên đoàn', style: AppTextStyle.h3),
          const SizedBox(height: 4),
          Text(
            'Chụp rõ, đủ 4 góc. Đơn và quyết định thành lập có thể là tệp PDF. Liên đoàn đối chiếu quyết định thành lập với '
            'từng câu lạc bộ bạn thêm.',
            style: AppTextStyle.small,
          ),
          const SizedBox(height: 10),
          for (final pair in [
            [ProfileFile.idFront, ProfileFile.idBack],
            [ProfileFile.application, ProfileFile.decision],
          ]) ...[
            FormRow(children: [
              for (final f in pair)
                PaperPickField(
                  label: '${f.label} *',
                  existingPath: _p?.files[f],
                  picked: _papers[f],
                  imageOnly: f.imageOnly,
                  camera: f.imageOnly ? CameraGuide.idCard : CameraGuide.documentPortrait,
                  onPicked: (file) => setState(() => _papers[f] = file),
                  onClear: () => setState(() => _papers.remove(f)),
                ),
            ]),
            const SizedBox(height: 12),
          ],
        ],
        if (_error != null) ...[const SizedBox(height: 4), AppNotice(_error!, error: true)],
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppButton(
            label: head ? 'Gửi hồ sơ' : 'Lưu hồ sơ',
            icon: head ? Icons.send_rounded : Icons.check_rounded,
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
          if (widget.onCancel != null) AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : widget.onCancel),
        ]),
      ]),
    );
  }
}

/// A Trưởng CLB without a verified club: its clubs sent so far, and the form for the next one
/// once the profile is verified.
class _FirstClubsPanel extends StatelessWidget {
  const _FirstClubsPanel();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final approved = state.myProfile?.approved ?? false;
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Câu lạc bộ của tôi', style: AppTextStyle.h3)),
          AppOutlineButton(
            label: 'Kiểm tra lại',
            icon: Icons.refresh_rounded,
            compact: true,
            loading: state.loading,
            onPressed: state.refresh,
          ),
        ]),
        const SizedBox(height: 6),
        Text(
          approved
              ? 'Thêm từng câu lạc bộ bạn làm Trưởng CLB, bắt đầu từ câu lạc bộ thứ nhất. Liên đoàn đối chiếu quyết định thành lập '
                  'và xác nhận; câu lạc bộ đầu tiên được xác nhận mở các trang của câu lạc bộ cho tài khoản.'
              : 'Sau khi hồ sơ được xác thực, bạn thêm câu lạc bộ của mình tại đây.',
          style: AppTextStyle.small,
        ),
        for (final h in state.headClubs) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              HeadDecisionThumb(h, width: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(h.clubName, style: AppTextStyle.bodyStrong),
                    HeadClubStatusPill(h),
                  ]),
                  HeadDecisionLine(h),
                  if (h.reviewNote != null) Text('Ghi chú của liên đoàn: ${h.reviewNote}', style: AppTextStyle.small),
                ]),
              ),
            ]),
          ),
        ],
        if (approved) ...[
          const SizedBox(height: 16),
          Text(state.headClubs.isEmpty ? 'Thêm câu lạc bộ thứ nhất' : 'Thêm câu lạc bộ', style: AppTextStyle.label),
          const SizedBox(height: 6),
          const AddHeadClubForm(),
        ],
      ]),
    );
  }
}
