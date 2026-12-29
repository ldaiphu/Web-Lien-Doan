import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/camera_dialog.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:presentation/widgets/person_profile.dart';
import 'package:presentation/widgets/privacy_policy.dart';
import 'package:presentation/widgets/qualification_files.dart';
import 'package:presentation/widgets/required_fields.dart';
import 'package:presentation/widgets/residence_fields.dart';
import 'package:presentation/widgets/search_pick_field.dart';
import 'package:presentation/widgets/signature_section.dart';
import 'package:presentation/widgets/step_chip.dart';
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
      if (state.isClubless) ...[const _HeadProgress(), const SizedBox(height: 14)],
      // the profile is verified: what is left to do comes first
      if (state.isClubless && (state.myProfile?.approved ?? false)) ...[const _FirstClubsPanel(), const SizedBox(height: 18)],
      const OwnProfileView(),
      if (state.isClubless && state.myProfile != null && !state.myProfile!.approved) ...[
        const SizedBox(height: 18),
        const _FirstClubsPanel(),
      ],
    ]);
  }
}

/// Where a new Trưởng CLB stands: send the profile and the club, wait, then enter the members.
class _HeadProgress extends StatelessWidget {
  const _HeadProgress();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = ProfileState.of(state.myProfile, head: true);
    final sent = s == ProfileState.pending || s == ProfileState.approved;
    final clubSent = state.headClubs.any((h) => h.pending);
    final current = !sent || !clubSent ? 0 : 1;
    final steps = [
      s == ProfileState.approved ? 'Thêm câu lạc bộ' : (sent && !clubSent ? 'Khai câu lạc bộ' : 'Gửi hồ sơ'),
      'Liên đoàn xác thực',
      'Nhập võ sinh',
    ];
    return Wrap(key: const ValueKey('head-progress'), spacing: 6, runSpacing: 6, children: [
      for (final (i, label) in steps.indexed) StepChip(number: i + 1, label: label, current: i == current, done: i < current),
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

  /// Bumped when the "Lưu tạm" is dropped, so the form starts again from the profile sent.
  int _formRound = 0;

  String _notice(AppState state, ProfileState s) {
    final head = state.isHeadAccount;
    final note = state.myProfile?.reviewNote;
    return switch (s) {
      ProfileState.missing when head => 'Liên đoàn cần hồ sơ Trưởng CLB của bạn. Chuẩn bị sẵn: ảnh chân dung, ảnh CCCD hai mặt, đơn và '
          'quyết định thành lập CLB. Chưa đủ thì bấm "Lưu tạm", điền tiếp sau.'
          '${state.isClubless ? '' : ' Trong lúc chờ, câu lạc bộ của bạn vẫn làm việc bình thường.'}',
      ProfileState.missing => 'Vui lòng điền hồ sơ cá nhân trước khi làm việc. Hồ sơ dùng được ngay, không cần chờ xác thực.',
      ProfileState.pending => 'Hồ sơ đang chờ admin Liên đoàn hoặc Văn phòng Liên đoàn xác thực. Sửa họ tên, năm sinh hay giấy tờ thì hồ sơ '
          'được xác thực lại.',
      ProfileState.rejected => 'Hồ sơ chưa được xác thực${note == null ? '' : ': $note'}. Vui lòng sửa và gửi lại.',
      ProfileState.approved when state.isClubless && !state.headClubs.any((h) => h.pending) =>
        'Hồ sơ đã được liên đoàn xác thực. Việc tiếp theo: thêm câu lạc bộ của bạn ở khung phía trên.',
      ProfileState.approved => 'Hồ sơ đã được liên đoàn xác thực.',
      ProfileState.filled => 'Hồ sơ cá nhân đã lưu. Khách vào web không xem được hồ sơ này.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final profile = state.myProfile;
    final draft = state.myProfileDraft;
    final s = ProfileState.of(profile, head: state.isHeadAccount);
    final editing = _editing || profile == null;
    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (s == ProfileState.missing) NextStepNote(_notice(state, s)) else AppNotice(_notice(state, s), error: s == ProfileState.rejected),
      const SizedBox(height: 14),
      if (editing)
        OwnProfileForm(
          key: ValueKey((profile?.updatedAt, _formRound)),
          onSaved: () => setState(() => _editing = false),
          onCancel: profile == null ? null : () => setState(() => _editing = false),
          onDiscarded: () => setState(() => _formRound++),
        )
      else ...[
        if (draft != null) ...[
          _DraftLine(
            text: 'Bạn có bản sửa lưu tạm lúc ${formatDateTime(draft.updatedAt.toLocal())}, chưa gửi liên đoàn.',
            action: AppOutlineButton(
              key: const ValueKey('profile-draft-open'),
              label: 'Tiếp tục sửa',
              icon: Icons.edit_note_rounded,
              compact: true,
              onPressed: () => setState(() => _editing = true),
            ),
          ),
          const SizedBox(height: 12),
        ],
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
        // the head's own signature, for the club's exam request
        if (state.isHeadAccount) ...[
          const SizedBox(height: 18),
          const Divider(height: 1),
          const SizedBox(height: 14),
          const SignatureSection(),
        ],
      ],
    ]);
    return widget.inDialog ? content : AppPanel(child: content);
  }
}

/// A line about the "Lưu tạm", with what to do about it.
class _DraftLine extends StatelessWidget {
  final String text;
  final Widget action;
  const _DraftLine({required this.text, required this.action});

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('profile-draft'),
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: UIColor.deadlineBg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: UIColor.deadlineLine),
        ),
        child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.save_outlined, size: 17, color: UIColor.deadlineText),
            const SizedBox(width: 8),
            Flexible(child: Text(text, style: AppTextStyle.body.copyWith(color: UIColor.deadlineText))),
          ]),
          action,
        ]),
      );
}

/// A text button no taller than the line it sits on.
final _compactText = TextButton.styleFrom(
  minimumSize: const Size(0, 30),
  padding: const EdgeInsets.symmetric(horizontal: 8),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

String? _yearError(String? v) {
  final y = int.tryParse(v?.trim() ?? '');
  return y == null || y < 1900 || y > DateTime.now().year ? 'Vui lòng nhập năm sinh (VD: 1985).' : null;
}

/// The steps of the own profile form (user review, suggestion 14).
enum _Step {
  info('Thông tin cá nhân'),
  skills('Chuyên môn & ảnh'),
  papers('Giấy tờ'),
  review('Xem lại & gửi');

  final String label;
  const _Step(this.label);
}

/// Form of the own profile, in steps: the board's fields; qualification and portrait; for a
/// Trưởng CLB the four papers; then a check before sending. A Trưởng CLB may "Lưu tạm" at any
/// step, files included, and go on later; the form then starts from that draft.
class OwnProfileForm extends StatefulWidget {
  final VoidCallback onSaved;
  final VoidCallback? onCancel;

  /// After the "Lưu tạm" was dropped: the form starts again from the profile sent.
  final VoidCallback? onDiscarded;

  const OwnProfileForm({super.key, required this.onSaved, this.onCancel, this.onDiscarded});

  @override
  State<OwnProfileForm> createState() => _OwnProfileFormState();
}

class _OwnProfileFormState extends State<OwnProfileForm> {
  final _form = GlobalKey<FormState>();
  final _top = GlobalKey();
  late final AppState _state = AppScope.read(context);
  late final bool _head = _state.isHeadAccount;

  /// A new Trưởng CLB types in the club here, so the federation checks both at once.
  late final bool _withClub = _head && _state.isClubless && !_state.headClubs.any((h) => h.pending || h.approved);

  /// The "Lưu tạm" the form goes on from, if any; otherwise the profile sent.
  late ProfileDraft? _draft = _state.myProfileDraft;
  late final AccountProfile? _p = _draft?.profile ?? _state.myProfile;
  late final _name = TextEditingController(
      text: (_p?.fullName.isNotEmpty ?? false) ? _p!.fullName : _state.session.memberName ?? _state.session.club?.coachName);
  late final _birthYear = TextEditingController(text: _p?.birthYear?.toString());
  late final _phone = TextEditingController(text: _p?.phone ?? _state.session.memberPhone); // the sign-up phone
  late final _ethnicity = TextEditingController(text: _p?.ethnicity);
  late final _religion = TextEditingController(text: _p?.religion);
  late final _education = TextEditingController(text: _p?.education);
  late final _occupation = TextEditingController(text: _p?.occupation);
  late final _workplace = TextEditingController(text: _p?.workplace);
  late final _qualification = TextEditingController(text: _p?.qualification);
  late final _clubName = TextEditingController(text: _p?.clubName);
  late String? _clubCommune = _p?.clubCommune;
  late String? _hometown = _p?.hometown;
  late String? _residence = _p?.residence;
  late final List<String> _files = [...?_p?.qualificationPaths];
  final List<PickedFile> _newFiles = [];
  late String? _portraitPath = _p?.portraitPath;
  PickedImage? _portrait;
  late final Map<ProfileFile, String> _paperPaths = {...?_p?.files};
  final Map<ProfileFile, PickedFile> _papers = {};

  /// Papers reported lost: the profile goes without them.
  late final Set<ProfileFile> _lost = {...?_p?.lostPapers};
  _Step _step = _Step.info;

  /// Whether the optional fields of the first step are open: folded until one is filled in.
  late bool _more = [_p?.ethnicity, _p?.religion, _p?.education, _p?.hometown, _p?.residence, _p?.occupation, _p?.workplace]
      .any((v) => (v?.trim() ?? '').isNotEmpty);
  bool _saving = false;
  bool _keeping = false;
  String? _error;

  List<_Step> get _steps => [_Step.info, _Step.skills, if (_head) _Step.papers, _Step.review];
  bool get _busy => _saving || _keeping;

  @override
  void dispose() {
    for (final c in [_name, _birthYear, _phone, _ethnicity, _religion, _education, _occupation, _workplace, _qualification, _clubName]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _hasPaper(ProfileFile f) => _papers[f] != null || _paperPaths[f] != null;
  bool _isLost(ProfileFile f) => _lost.contains(f) && !_hasPaper(f);

  /// What sending needs, whether it is there, and the step where it is filled in.
  List<(String, bool, _Step)> get _checks => [
        ('Họ và tên', _name.text.trim().length >= 2, _Step.info),
        ('Năm sinh', _yearError(_birthYear.text) == null, _Step.info),
        ('Số điện thoại', phoneNumbers(_phone.text).isNotEmpty, _Step.info),
        if (_head) ('Ảnh chân dung (3×4)', _portrait != null || _portraitPath != null, _Step.skills),
        if (_withClub) ('Tên câu lạc bộ', _clubName.text.trim().length >= 2, _Step.papers),
        if (_withClub) ('Phường, xã nơi CLB tập', _clubCommune != null, _Step.papers),
        if (_head)
          for (final f in ProfileFile.values)
            if (_isLost(f)) ('${f.label} (báo thất lạc)', true, _Step.papers) else (f.label, _hasPaper(f), _Step.papers),
      ];

  List<(String, bool)> _requiredOf(_Step step) => [for (final (label, ok, s) in _checks) if (s == step) (label, ok)];

  String _stepLabel(_Step s) => s == _Step.papers && _withClub ? 'CLB & giấy tờ' : s.label;

  /// The optional fields filled in, out of all of them.
  (int, int) get _extras {
    final values = [
      _ethnicity.text, _religion.text, _education.text, _hometown, _residence, _occupation.text, _workplace.text,
      _qualification.text,
    ];
    return (values.where((v) => (v?.trim() ?? '').isNotEmpty).length, values.length);
  }

  AccountProfile _profile() => AccountProfile(
        userId: _state.myProfile?.userId ?? '',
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
        files: _head ? {..._paperPaths} : const {},
        lostPapers: _head ? {for (final f in _lost) if (_isLost(f)) f} : const {},
        status: _state.myProfile?.status,
        clubName: _withClub ? _clubName.text : null,
        clubCommune: _withClub ? _clubCommune : null,
      );

  void _go(_Step step) {
    setState(() {
      _step = step;
      _error = null;
    });
    // the new step starts at its top, also when the buttons were far down the page
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final top = _top.currentContext;
      if (top != null && top.mounted) Scrollable.ensureVisible(top, duration: const Duration(milliseconds: 200));
    });
  }

  void _next() {
    if (_step == _Step.info && !_form.currentState!.validate()) return;
    _go(_steps[_steps.indexOf(_step) + 1]);
  }

  Future<void> _send() async {
    final missing = [for (final c in _checks) if (!c.$2) c];
    if (missing.isNotEmpty) {
      _go(missing.first.$3);
      setState(() => _error = 'Còn thiếu: ${missing.map((m) => m.$1).join(', ')}.');
      // the fields of the first step say what is wrong with them
      if (missing.first.$3 == _Step.info) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _form.currentState?.validate());
      }
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await runWithFeedback(
      context,
      () => _state.saveMyProfile(_profile(), portrait: _portrait, papers: _head ? _papers : const {}, addFiles: _newFiles),
      success: _withClub ? 'Đã gửi hồ sơ và câu lạc bộ cho liên đoàn.' : (_head ? 'Đã gửi hồ sơ Trưởng CLB.' : 'Đã lưu hồ sơ.'),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  /// "Lưu tạm": keeps what is typed and picked so far, nothing required.
  Future<void> _keep() async {
    setState(() {
      _keeping = true;
      _error = null;
    });
    final ok = await runWithFeedback(
      context,
      () => _state.saveMyProfileDraft(_profile(), portrait: _portrait, papers: _head ? _papers : const {}, addFiles: _newFiles),
      success: 'Đã lưu tạm. Mở "Hồ sơ của tôi" để điền tiếp, trên máy này hay máy khác.',
    );
    if (!mounted) return;
    setState(() {
      _keeping = false;
      final kept = _state.myProfileDraft;
      if (!ok || kept == null) return;
      // what was picked is stored now: the form goes on from the draft's files
      _draft = kept;
      _portraitPath = kept.profile.portraitPath;
      _portrait = null;
      _paperPaths
        ..clear()
        ..addAll(kept.profile.files);
      _papers.clear();
      _files
        ..clear()
        ..addAll(kept.profile.qualificationPaths);
      _newFiles.clear();
    });
  }

  Future<void> _discard() async {
    final sure = await confirmDialog(
      context,
      title: 'Bỏ bản lưu tạm?',
      message: _state.myProfile == null
          ? 'Những gì đã lưu tạm (thông tin, ảnh và giấy tờ) sẽ bị xóa; bạn điền lại từ đầu.'
          : 'Những gì đã lưu tạm sẽ bị xóa; hồ sơ đã gửi giữ nguyên.',
      confirmLabel: 'Bỏ bản lưu tạm',
    );
    if (!sure || !mounted) return;
    final ok = await runWithFeedback(context, _state.discardMyProfileDraft, success: 'Đã bỏ bản lưu tạm.');
    if (ok && mounted) widget.onDiscarded?.call();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final index = _steps.indexOf(_step);
    final draft = _draft;
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (draft != null) ...[
          _DraftLine(
            text: 'Đang điền tiếp bản lưu tạm lúc ${formatDateTime(draft.updatedAt.toLocal())}.',
            action: TextButton(
              key: const ValueKey('profile-draft-discard'),
              style: _compactText,
              onPressed: _busy ? null : _discard,
              child: Text('Bỏ bản lưu tạm', style: AppTextStyle.label.copyWith(color: UIColor.redText)),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(key: _top, spacing: 6, runSpacing: 6, children: [
          for (final (i, s) in _steps.indexed)
            StepChip(
              key: ValueKey('profile-step:${s.name}'),
              number: i + 1,
              label: _stepLabel(s),
              current: s == _step,
              done: s != _Step.review && _checks.where((c) => c.$3 == s).every((c) => c.$2),
              onTap: _busy ? null : () => _go(s),
            ),
        ]),
        const SizedBox(height: 16),
        ...switch (_step) {
          _Step.info => _infoFields(),
          _Step.skills => _skillFields(state),
          _Step.papers => _paperFields(),
          _Step.review => _review(),
        },
        if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (index > 0)
            AppOutlineButton(
              label: 'Quay lại',
              icon: Icons.arrow_back_rounded,
              onPressed: _busy ? null : () => _go(_steps[index - 1]),
            ),
          if (_step != _Step.review)
            AppButton(label: 'Tiếp tục', icon: Icons.arrow_forward_rounded, onPressed: _busy ? null : _next)
          else
            AppButton(
              label: _head ? 'Gửi hồ sơ' : 'Lưu hồ sơ',
              icon: _head ? Icons.send_rounded : Icons.check_rounded,
              loading: _saving,
              onPressed: _busy ? null : _send,
            ),
          if (_head)
            AppOutlineButton(
              key: const ValueKey('profile-keep'),
              label: 'Lưu tạm',
              icon: Icons.save_outlined,
              loading: _keeping,
              onPressed: _busy ? null : _keep,
            ),
          if (widget.onCancel != null) AppOutlineButton(label: 'Hủy', onPressed: _busy ? null : widget.onCancel),
        ]),
      ]),
    );
  }

  List<Widget> _infoFields() => [
        RequiredBox(
          fields: _requiredOf(_Step.info),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FormRow(children: [
          AppTextField(
            label: 'Họ và tên *',
            onChanged: (_) => setState(() {}),
            controller: _name,
            maxLength: 120,
            validator: (v) => (v?.trim().length ?? 0) < 2 ? 'Vui lòng nhập họ tên.' : null,
          ),
          AppTextField(
            label: 'Năm sinh *',
            onChanged: (_) => setState(() {}),
            controller: _birthYear,
            keyboardType: TextInputType.number,
            maxLength: 4,
            hint: 'VD: 1985',
            validator: _yearError,
          ),
        ]),
        const SizedBox(height: 14),
        AppTextField(
            label: 'Số điện thoại *',
            onChanged: (_) => setState(() {}),
            controller: _phone,
            keyboardType: TextInputType.phone,
            maxLength: 30,
            validator: (v) => phoneNumbers(v ?? '').isEmpty ? 'Số điện thoại chưa đúng (8–12 chữ số).' : null,
          ),
          ]),
        ),
        const SizedBox(height: 14),
        OptionalSection(
          toggleKey: const ValueKey('profile-more'),
          title: 'Thông tin thêm (không bắt buộc)',
          note: 'Dân tộc, quê quán, nơi ở, nghề nghiệp… Bổ sung sau cũng được.',
          open: _more,
          onToggle: () => setState(() => _more = !_more),
          children: [
        FormRow(children: [
          AppTextField(label: 'Dân tộc', controller: _ethnicity, maxLength: 60, hint: 'VD: Kinh'),
          AppTextField(label: 'Tôn giáo', controller: _religion, maxLength: 60, hint: 'VD: Không'),
        ]),
        const SizedBox(height: 14),
        AppTextField(label: 'Trình độ văn hóa', controller: _education, maxLength: 120, hint: 'VD: 12/12'),
        const SizedBox(height: 14),
        SearchPickField(
          label: 'Quê quán',
          title: 'Quê quán (tỉnh, thành phố)',
          hint: 'Chọn tỉnh, thành phố',
          value: _hometown,
          options: kVietnamProvinces,
          onChanged: (v) => setState(() => _hometown = v),
        ),
        const SizedBox(height: 14),
        ResidenceFields(value: _residence, onChanged: (v) => setState(() => _residence = v)),
        const SizedBox(height: 14),
        FormRow(children: [
          AppTextField(label: 'Nghề nghiệp', controller: _occupation, maxLength: 160),
          AppTextField(label: 'Nơi công tác', controller: _workplace, maxLength: 200),
        ]),
          ],
        ),
      ];

  Widget _portraitField() => ImagePickField(
          label: _head ? 'Ảnh chân dung (3×4) *' : 'Ảnh chân dung (3×4)',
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
        );

  List<Widget> _skillFields(AppState state) => [
        // the portrait is what a Trưởng CLB must send: it comes first
        if (_head) RequiredBox(fields: _requiredOf(_Step.skills), child: _portraitField()) else _portraitField(),
        const SizedBox(height: 14),
        AppTextField(
          label: 'Trình độ chuyên môn (không bắt buộc)',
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
      ];

  List<Widget> _paperFields() => [
        RequiredBox(
          fields: _requiredOf(_Step.papers),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_withClub) ...[
          Text('Câu lạc bộ của bạn', style: AppTextStyle.h3),
          const SizedBox(height: 4),
          Text('Ghi đúng tên trong quyết định thành lập. Có nhiều câu lạc bộ thì thêm tiếp sau khi được xác thực.', style: AppTextStyle.small),
          const SizedBox(height: 10),
          AppTextField(
            label: 'Tên câu lạc bộ *',
            controller: _clubName,
            maxLength: 120,
            hint: 'VD: CLB Karate …',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          SearchPickField(
            key: const ValueKey('profile-club-commune'),
            label: 'Phường, xã, đặc khu nơi CLB tập *',
            title: 'Phường, xã, đặc khu nơi câu lạc bộ tập (tỉnh Lâm Đồng)',
            hint: 'Chọn phường, xã, đặc khu',
            value: _clubCommune,
            options: kLamDongCommunes,
            onChanged: (v) => setState(() => _clubCommune = v),
          ),
          const SizedBox(height: 18),
        ],
        Text('Giấy tờ gửi liên đoàn', style: AppTextStyle.h3),
        const SizedBox(height: 4),
        Text(
          'Chụp rõ, đủ 4 góc. Đơn và quyết định thành lập có thể là tệp PDF. Đơn hoặc quyết định không còn thì bấm "Báo thất lạc"; chưa tải kịp thì bấm "Lưu tạm".',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 10),
        for (final pair in [
          [ProfileFile.idFront, ProfileFile.idBack],
          [ProfileFile.application, ProfileFile.decision],
        ]) ...[
          FormRow(children: [
            for (final f in pair) _paper(f),
          ]),
          const SizedBox(height: 12),
        ],
          ]),
        ),
      ];

  /// One paper to send; the application and the decision may be reported lost instead.
  Widget _paper(ProfileFile f) {
    if (_isLost(f)) {
      return LostPaperField(
        key: ValueKey('paper-lost-note:${f.name}'),
        label: f.label,
        onFound: () => setState(() => _lost.remove(f)),
      );
    }
    final field = PaperPickField(
      label: '${f.label} *',
      existingPath: _paperPaths[f],
      picked: _papers[f],
      imageOnly: f.imageOnly,
      camera: f.imageOnly ? CameraGuide.idCard : CameraGuide.documentPortrait,
      onPicked: (file) => setState(() => _papers[f] = file),
      onClear: () => setState(() => _papers.remove(f)),
    );
    if (!f.canBeLost || _hasPaper(f)) return field;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: double.infinity, child: field),
      const SizedBox(height: 6),
      AppOutlineButton(
        key: ValueKey('paper-lost:${f.name}'),
        label: 'Báo thất lạc giấy này',
        icon: Icons.report_outlined,
        compact: true,
        onPressed: _busy ? null : () => setState(() => _lost.add(f)),
      ),
    ]);
  }

  List<Widget> _review() {
    final (filled, all) = _extras;
    final missing = _checks.where((c) => !c.$2).length;
    return [
      Text(missing == 0 ? 'Đã đủ để gửi' : 'Còn thiếu $missing mục', style: AppTextStyle.h3),
      const SizedBox(height: 8),
      for (final (label, ok, step) in _checks)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Icon(
              ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
              size: 18,
              color: ok ? UIColor.success : UIColor.redText,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: AppTextStyle.body)),
            if (!ok)
              TextButton(
                key: ValueKey('profile-fix:$label'),
                style: _compactText,
                onPressed: _busy ? null : () => _go(step),
                child: Text('Điền', style: AppTextStyle.label.copyWith(color: UIColor.redText)),
              ),
          ]),
        ),
      const SizedBox(height: 8),
      Text('Thông tin thêm (không bắt buộc): đã điền $filled/$all mục.', style: AppTextStyle.muted),
      const SizedBox(height: 8),
      Text(
        _head
            ? 'Sau khi gửi, admin Liên đoàn hoặc Văn phòng Liên đoàn xác thực${_withClub ? ' hồ sơ và câu lạc bộ cùng lúc' : ' hồ sơ'}. Sửa họ tên, năm sinh hay giấy tờ sau này thì hồ sơ '
                'được xác thực lại.'
            : 'Hồ sơ dùng được ngay sau khi lưu; khách vào web không xem được.',
        style: AppTextStyle.small,
      ),
      // HLV and trợ giảng did not make their account themselves: this is where they accept
      if (!_head) const PrivacyConsentLine('Khi lưu hồ sơ, bạn đồng ý với'),
    ];
  }
}

/// A Trưởng CLB without a verified club: its clubs sent so far, and the form for the next one
/// once the profile is verified.
class _FirstClubsPanel extends StatelessWidget {
  const _FirstClubsPanel();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = ProfileState.of(state.myProfile, head: true);
    final approved = s == ProfileState.approved;
    final waiting = state.headClubs.any((h) => h.pending);
    // sent earlier without a club: it can be typed in while the profile waits
    final canAdd = approved || (s == ProfileState.pending && !waiting);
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
              ? 'Câu lạc bộ được liên đoàn xác thực thì tài khoản mở đủ các trang: hồ sơ thành viên, giải đấu, thi thăng đai.'
              : waiting
                  ? 'Liên đoàn xác thực câu lạc bộ cùng với hồ sơ.'
                  : canAdd
                      ? 'Khai câu lạc bộ ngay bây giờ để liên đoàn xác thực cùng với hồ sơ.'
                      : 'Sửa và gửi lại hồ sơ, liên đoàn xác thực câu lạc bộ cùng lúc.',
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
        if (canAdd) ...[
          const SizedBox(height: 16),
          Text(state.headClubs.isEmpty ? 'Thêm câu lạc bộ thứ nhất' : 'Thêm câu lạc bộ', style: AppTextStyle.label),
          const SizedBox(height: 6),
          const AddHeadClubForm(),
        ],
      ]),
    );
  }
}
