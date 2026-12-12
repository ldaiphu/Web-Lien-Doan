import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/belt.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/camera_dialog.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:presentation/widgets/qualification_files.dart';
import 'package:presentation/widgets/search_pick_field.dart';
import 'package:ui_kit/ui_kit.dart';

/// Add / edit an athlete profile.
Future<void> showAthleteForm(BuildContext context, {Athlete? athlete}) => showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AthleteFormDialog(athlete: athlete),
    );

class AthleteFormDialog extends StatefulWidget {
  final Athlete? athlete;

  const AthleteFormDialog({super.key, this.athlete});

  @override
  State<AthleteFormDialog> createState() => _AthleteFormDialogState();
}

class _AthleteFormDialogState extends State<AthleteFormDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.athlete?.fullName);
  late final _year = TextEditingController(text: widget.athlete?.birthYear.toString());
  late final _phone = TextEditingController(text: widget.athlete?.phone);
  late final _positionOther = TextEditingController(text: widget.athlete?.positionOther);
  late String? _belt = normalizeBelt(widget.athlete?.beltRank);
  late MemberPosition _position = widget.athlete?.position ?? MemberPosition.student;
  late final _certNo = TextEditingController(text: widget.athlete?.beltCertificateNo);
  late final _certDate = TextEditingController(
    text: widget.athlete?.beltCertificateDate == null ? '' : formatDate(widget.athlete!.beltCertificateDate),
  );
  late String? _gender = widget.athlete?.gender;

  // "Giấy chứng nhận Liên đoàn": number, date of issue and a photo of the paper.
  late final _fedNo = TextEditingController(text: widget.athlete?.federationCertNo);
  late final _fedDate = TextEditingController(
    text: widget.athlete?.federationCertDate == null ? '' : formatDate(widget.athlete!.federationCertDate),
  );
  PickedImage? _fedPhoto;
  bool _removeFedPhoto = false;

  // Officials only (every position but võ sinh): the board's personal fields.
  late final _ethnicity = TextEditingController(text: widget.athlete?.ethnicity);
  late final _religion = TextEditingController(text: widget.athlete?.religion);
  late final _education = TextEditingController(text: widget.athlete?.education);
  late final _occupation = TextEditingController(text: widget.athlete?.occupation);
  late final _workplace = TextEditingController(text: widget.athlete?.workplace);
  late final _qualification = TextEditingController(text: widget.athlete?.qualification);
  late String? _hometown = widget.athlete?.hometown;
  late String? _residence = widget.athlete?.residence;
  late final List<String> _files = [...?widget.athlete?.qualificationPaths];
  final List<PickedFile> _newFiles = [];
  static const _maxFiles = 5;
  String? _clubId;
  PickedImage? _portrait;
  bool _removePortrait = false;

  /// Up to three certificates: saved storage paths (String) or new images (PickedImage),
  /// each with its A4 frame (true = portrait).
  late final List<Object> _certificates = [...?widget.athlete?.certificatePaths];
  late final List<bool> _portraitFrames = [
    for (var i = 0; i < _certificates.length; i++) widget.athlete!.isPortraitCertificate(i),
  ];

  /// The federation's decision founding the club (required for a Trưởng CLB).
  PickedImage? _decision;
  bool _removeDecision = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    _clubId = widget.athlete?.clubId ?? state.activeClubId;
  }

  @override
  void dispose() {
    for (final c in [_name, _year, _phone, _positionOther, _certNo, _certDate, _fedNo, _fedDate, _ethnicity, _religion, _education, _occupation, _workplace, _qualification]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final state = AppScope.read(context);
    final clubId = state.isStaff ? _clubId : state.session.club?.clubId;
    if (clubId == null) {
      setState(() => _error = 'Vui lòng chọn câu lạc bộ.');
      return;
    }
    if (_position == MemberPosition.other && _positionOther.text.trim().isEmpty) {
      setState(() => _error = 'Vui lòng ghi rõ chức vụ "Khác".');
      return;
    }
    final hasDecision = _decision != null || (!_removeDecision && widget.athlete?.clubDecisionPath != null);
    final newHead = widget.athlete == null || widget.athlete!.position != MemberPosition.clubHead;
    if (_position == MemberPosition.clubHead && !hasDecision && newHead) {
      setState(() => _error = 'Trưởng CLB cần ảnh chụp quyết định thành lập câu lạc bộ của liên đoàn (khổ A4 dọc).');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await state.saveAthlete(
        Athlete(
          id: widget.athlete?.id,
          clubId: clubId,
          fullName: _name.text,
          birthYear: int.parse(_year.text.trim()),
          phone: _phone.text,
          gender: _gender,
          beltRank: _belt,
          beltCertificateNo: _certNo.text,
          beltCertificateDate: parseDate(_certDate.text),
          federationCertNo: _fedNo.text,
          federationCertDate: parseDate(_fedDate.text),
          position: _position,
          positionOther: _positionOther.text,
          certificatePortrait: _portraitFrames,
          residence: _residence,
          hometown: _hometown,
          ethnicity: _ethnicity.text,
          religion: _religion.text,
          education: _education.text,
          occupation: _occupation.text,
          workplace: _workplace.text,
          qualification: _qualification.text,
          qualificationPaths: _files,
        ),
        portrait: _portrait,
        removePortrait: _removePortrait,
        certificates: _certificates,
        clubDecision: _decision,
        removeClubDecision: _removeDecision,
        federationCert: _fedPhoto,
        removeFederationCert: _removeFedPhoto,
        addFiles: _position.isOfficial ? _newFiles : const [],
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Frame of slot [i] (a new slot follows the last choice, landscape by default).
  bool _isPortrait(int i) => i < _portraitFrames.length ? _portraitFrames[i] : false;

  Future<void> _pickCertificate(int i, PickedImage img) async {
    // Choose the frame from the picture itself (taller than wide = A4 portrait).
    var portrait = _isPortrait(i);
    try {
      final decoded = await decodeImageFromList(img.bytes);
      portrait = decoded.height > decoded.width;
      decoded.dispose();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      if (i < _certificates.length) {
        _certificates[i] = img;
        _portraitFrames[i] = portrait;
      } else {
        _certificates.add(img);
        _portraitFrames.add(portrait);
      }
    });
  }

  Widget _certificateSlot(int i) {
    final has = i < _certificates.length;
    final portrait = _isPortrait(i);
    return SizedBox(
      width: 330,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (has) ...[
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text('A4 ngang', style: AppTextStyle.label)),
              ButtonSegment(value: true, label: Text('A4 dọc', style: AppTextStyle.label)),
            ],
            selected: {portrait},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _portraitFrames[i] = v.first),
          ),
          const SizedBox(height: 6),
        ],
        ImagePickField(
          label: 'Giấy chứng nhận ${i + 1}',
          frameText: portrait ? 'A4 dọc' : 'A4 ngang',
          width: portrait ? 120 : 170,
          height: portrait ? 170 : 120,
          fit: BoxFit.contain,
          picked: has && _certificates[i] is PickedImage ? _certificates[i] as PickedImage : null,
          existingPath: has && _certificates[i] is String ? _certificates[i] as String : null,
          onPicked: (img) => _pickCertificate(i, img),
          onRemove: () => setState(() {
            if (has) {
              _certificates.removeAt(i);
              _portraitFrames.removeAt(i);
            }
          }),
          camera: portrait ? CameraGuide.documentPortrait : CameraGuide.document,
        ),
      ]),
    );
  }

  /// "Giấy chứng nhận Liên đoàn": the federation's membership certificate (number, date of issue,
  /// photo), apart from the belt certificates above.
  Widget _federationCertSection() => Container(
        key: const ValueKey('federation-cert-section'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: UIColor.surfaceSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: UIColor.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Giấy chứng nhận Liên đoàn', style: AppTextStyle.h3),
          const SizedBox(height: 4),
          Text('Giấy chứng nhận do Liên đoàn Karate tỉnh Lâm Đồng cấp. Không bắt buộc.', style: AppTextStyle.muted),
          const SizedBox(height: 14),
          FormRow(children: [
            AppTextField(label: 'Số giấy chứng nhận', controller: _fedNo, maxLength: 100),
            AppTextField(
              label: 'Ngày cấp',
              controller: _fedDate,
              hint: 'dd/mm/yyyy',
              validator: (v) => (v == null || v.trim().isEmpty || parseDate(v) != null) ? null : 'Ngày không hợp lệ (dd/mm/yyyy).',
            ),
          ]),
          const SizedBox(height: 14),
          ImagePickField(
            label: 'Ảnh giấy chứng nhận',
            frameText: 'Ảnh giấy\nchứng nhận',
            width: 170,
            height: 120,
            fit: BoxFit.contain,
            picked: _fedPhoto,
            existingPath: _removeFedPhoto ? null : widget.athlete?.federationCertPath,
            onPicked: (img) => setState(() {
              _fedPhoto = img;
              _removeFedPhoto = false;
            }),
            onRemove: () => setState(() {
              _fedPhoto = null;
              _removeFedPhoto = true;
            }),
            camera: CameraGuide.document,
          ),
        ]),
      );

  /// "Thông tin cán bộ CLB": the board's personal fields, for every position but võ sinh.
  Widget _officialSection(AppState state) => Container(
        key: const ValueKey('official-section'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: UIColor.surfaceSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: UIColor.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Thông tin cán bộ CLB', style: AppTextStyle.h3),
          const SizedBox(height: 4),
          Text(
            'Như hồ sơ Ban chấp hành, để liên đoàn quản lý cán bộ CLB. Không bắt buộc; ai xem được hồ sơ thành viên thì xem được phần này.',
            style: AppTextStyle.muted,
          ),
          const SizedBox(height: 14),
          FormRow(children: [
            AppTextField(label: 'Dân tộc', controller: _ethnicity, maxLength: 60, hint: 'VD: Kinh'),
            AppTextField(label: 'Tôn giáo', controller: _religion, maxLength: 60, hint: 'VD: Không'),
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
            AppTextField(label: 'Trình độ văn hóa', controller: _education, maxLength: 120, hint: 'VD: 12/12'),
            AppTextField(label: 'Nghề nghiệp', controller: _occupation, maxLength: 160),
          ]),
          const SizedBox(height: 14),
          AppTextField(label: 'Nơi công tác', controller: _workplace, maxLength: 200),
          const SizedBox(height: 14),
          AppTextField(
            label: 'Trình độ chuyên môn',
            controller: _qualification,
            maxLength: 500,
            maxLines: 3,
            hint: 'Ví dụ: Cử nhân Giáo dục thể chất; HLV Karate quốc gia; Đai đen 4 Dan',
          ),
          const SizedBox(height: 8),
          QualificationFiles(
            existing: _files,
            added: _newFiles,
            max: _maxFiles,
            onAdd: (f) => setState(() => _newFiles.add(f)),
            onRemoveExisting: (p) => setState(() => _files.remove(p)),
            onRemoveAdded: (f) => setState(() => _newFiles.remove(f)),
            signedUrl: state.officialFileUrl,
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final editing = widget.athlete != null;
    return AppDialog(
      title: editing ? 'Chỉnh sửa hồ sơ' : 'Thêm hồ sơ',
      subtitle: 'Các trường có dấu * là bắt buộc.',
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ImagePickField(
            label: 'Ảnh chân dung',
            frameText: 'Khung ảnh\n3 × 4',
            width: 120,
            height: 160,
            picked: _portrait,
            existingPath: _removePortrait ? null : widget.athlete?.portraitPath,
            onPicked: (img) => setState(() {
              _portrait = img;
              _removePortrait = false;
            }),
            onRemove: () => setState(() {
              _portrait = null;
              _removePortrait = true;
            }),
          ),
          const SizedBox(height: 18),
          FormRow(children: [
            AppTextField(label: 'Họ và tên *', controller: _name, maxLength: 120, validator: _required),
            AppTextField(
              label: 'Năm sinh *',
              controller: _year,
              keyboardType: TextInputType.number,
              maxLength: 4,
              validator: _validYear,
            ),
          ]),
          const SizedBox(height: 16),
          FormRow(children: [
            AppDropdown<MemberPosition>(
              label: 'Chức vụ *',
              value: _position,
              items: [for (final p in MemberPosition.values) (p, p.label)],
              onChanged: (v) => setState(() => _position = v ?? MemberPosition.student),
            ),
            if (_position == MemberPosition.other)
              AppTextField(label: 'Ghi rõ chức vụ *', controller: _positionOther, maxLength: 80, hint: 'VD: Kế toán CLB')
            else
              const SizedBox(),
          ]),
          if (_position == MemberPosition.clubHead) ...[
            const SizedBox(height: 16),
            ImagePickField(
              label: 'Quyết định thành lập CLB của liên đoàn * (ảnh chụp, khổ A4 dọc)',
              frameText: 'A4 dọc',
              width: 120,
              height: 170,
              fit: BoxFit.contain,
              picked: _decision,
              existingPath: _removeDecision ? null : widget.athlete?.clubDecisionPath,
              onPicked: (img) => setState(() {
                _decision = img;
                _removeDecision = false;
              }),
              onRemove: () => setState(() {
                _decision = null;
                _removeDecision = true;
              }),
              camera: CameraGuide.documentPortrait,
              note: 'Bắt buộc khi thêm Trưởng CLB: chụp rõ toàn bộ quyết định của Liên đoàn Karate tỉnh Lâm Đồng.',
            ),
          ],
          if (_position.isOfficial) ...[
            const SizedBox(height: 16),
            _officialSection(state),
          ],
          const SizedBox(height: 16),
          FormRow(children: [
            AppTextField(label: 'Số điện thoại', controller: _phone, keyboardType: TextInputType.phone, maxLength: 30),
            if (state.isStaff)
              AppDropdown<String>(
                label: 'Câu lạc bộ *',
                value: _clubId,
                hint: 'Chọn câu lạc bộ',
                items: [for (final c in state.clubs) (c.id, c.label)],
                onChanged: (v) => setState(() => _clubId = v),
              )
            else
              AppField(
                label: 'Câu lạc bộ *',
                child: InputDecorator(
                  decoration: appInputDecoration(),
                  child: Text(state.session.club?.clubName ?? '—', style: AppTextStyle.input),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          FormRow(children: [
            AppDropdown<String>(
              label: 'Giới tính',
              value: _gender,
              hint: 'Chọn giới tính',
              items: [for (final g in kGenders) (g, g)],
              onChanged: (v) => setState(() => _gender = v),
            ),
            AppDropdown<String?>(
              label: 'Cấp đai hiện tại',
              value: _belt,
              hint: 'Chọn cấp đai',
              items: [(null, 'Chưa có cấp đai'), for (final b in kBeltRanks) (b, b)],
              onChanged: (v) => setState(() => _belt = v),
            ),
          ]),
          const SizedBox(height: 16),
          FormRow(children: [
            AppTextField(label: 'Số chứng nhận cấp đai', controller: _certNo, maxLength: 100),
            AppTextField(
              label: 'Ngày cấp chứng nhận',
              controller: _certDate,
              hint: 'dd/mm/yyyy',
              validator: (v) => (v == null || v.trim().isEmpty || parseDate(v) != null) ? null : 'Ngày không hợp lệ (dd/mm/yyyy).',
            ),
          ]),
          const SizedBox(height: 18),
          Text('Giấy chứng nhận (tối đa 3 giấy cao nhất · khung A4 ngang hoặc dọc)', style: AppTextStyle.label),
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (var i = 0; i < _certificates.length + 1 && i < 3; i++) _certificateSlot(i),
          ]),
          const SizedBox(height: 6),
          Text('Ảnh được lưu trên máy chủ, chỉ câu lạc bộ của bạn và liên đoàn xem được.', style: AppTextStyle.small),
          const SizedBox(height: 18),
          _federationCertSection(),
          if (_error != null) ...[const SizedBox(height: 16), AppNotice(_error!, error: true)],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(label: editing ? 'Lưu thay đổi' : 'Lưu hồ sơ', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}

String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null;

String? _validYear(String? v) {
  final y = int.tryParse(v?.trim() ?? '');
  if (y == null || y < 1900 || y > DateTime.now().year) return 'Năm sinh không hợp lệ.';
  return null;
}

/// Read-only martial-arts profile ("hồ sơ võ sư"): portrait, belt, club, certificate.
Future<void> showAthleteDetail(BuildContext context, Athlete a) => showDialog(
      context: context,
      builder: (_) => _AthleteDetailDialog(athlete: a),
    );

class _AthleteDetailDialog extends StatelessWidget {
  final Athlete athlete;

  const _AthleteDetailDialog({required this.athlete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // Show the latest saved version (after "Chỉnh sửa" from here).
    final a = state.athleteById(athlete.id) ?? athlete;
    final phone = isPhone(context);
    final certified = a.isCertified;

    Widget info(IconData icon, String label, String value) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppIconBadge(icon, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: AppTextStyle.small),
              const SizedBox(height: 2),
              Text(value, style: AppTextStyle.bodyStrong),
            ]),
          ),
        ]);

    final identity = Column(
      crossAxisAlignment: phone ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text('HỒ SƠ THÀNH VIÊN · ${a.positionLabel.toUpperCase()}', style: AppTextStyle.eyebrow.copyWith(color: UIColor.brandRing)),
        const SizedBox(height: 8),
        Text(
          a.fullName,
          textAlign: phone ? TextAlign.center : TextAlign.start,
          style: AppTextStyle.h1.copyWith(color: UIColor.white, fontSize: phone ? 24 : 28),
        ),
        const SizedBox(height: 6),
        Text(
          state.clubName(a.clubId),
          textAlign: phone ? TextAlign.center : TextAlign.start,
          style: AppTextStyle.body.copyWith(color: UIColor.sidebarText),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: phone ? WrapAlignment.center : WrapAlignment.start,
          children: [
            BeltBadge(a.beltRank, onDark: true),
            _DarkChip('${a.birthYear} · ${ageFromBirthYear(a.birthYear)} tuổi'),
            if (a.gender != null) _DarkChip(a.gender!),
            if (certified) const _DarkChip('Có chứng nhận', icon: Icons.workspace_premium_rounded),
          ],
        ),
      ],
    );

    final header = Container(
      padding: EdgeInsets.all(phone ? 18 : 22),
      decoration: BoxDecoration(
        color: UIColor.sidebar,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: beltColor(a.beltRank), width: 6)),
      ),
      child: phone
          ? Column(children: [
              FramedPortrait(path: a.portraitPath, beltRank: a.beltRank, width: 120),
              const SizedBox(height: 16),
              identity,
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              FramedPortrait(path: a.portraitPath, beltRank: a.beltRank, width: 132),
              const SizedBox(width: 24),
              Expanded(child: identity),
            ]),
    );

    final certNo = a.beltCertificateNo?.trim();
    return AppDialog(
      title: 'Hồ sơ thành viên',
      subtitle: 'Liên đoàn Karate tỉnh Lâm Đồng',
      maxWidth: 720,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        header,
        const SizedBox(height: 20),
        FormRow(children: [
          info(Icons.phone_outlined, 'Số điện thoại', a.phone ?? '—'),
          info(Icons.sports_martial_arts_rounded, 'Cấp đai', a.beltRank ?? 'Chưa cập nhật'),
        ]),
        const SizedBox(height: 16),
        FormRow(children: [
          info(Icons.badge_outlined, 'Số chứng nhận cấp đai', (certNo?.isEmpty ?? true) ? '—' : certNo!),
          info(Icons.event_outlined, 'Ngày cấp chứng nhận', formatDate(a.beltCertificateDate)),
        ]),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: UIColor.surfaceSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: UIColor.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Giấy chứng nhận', style: AppTextStyle.h3),
            const SizedBox(height: 4),
            Text(
              a.certificatePaths.isEmpty
                  ? 'Chưa tải giấy chứng nhận. Bấm “Chỉnh sửa” để chụp hoặc tải tối đa 3 giấy (A4 ngang hoặc dọc).'
                  : 'Bấm vào ảnh để xem lớn, phóng to bằng hai ngón tay hoặc con lăn chuột.',
              style: AppTextStyle.muted,
            ),
            if (a.certificatePaths.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final (i, path) in a.certificatePaths.indexed)
                  InkWell(
                    onTap: () => showImageViewer(context, path, 'Giấy chứng nhận ${i + 1}'),
                    child: StorageImage(
                      path: path,
                      width: a.isPortraitCertificate(i) ? 120 : 170,
                      height: a.isPortraitCertificate(i) ? 170 : 120,
                      fit: BoxFit.contain,
                      placeholder: 'Giấy ${i + 1}',
                      radius: 6,
                    ),
                  ),
              ]),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        Container(
          key: const ValueKey('federation-cert-view'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: UIColor.surfaceSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: UIColor.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Giấy chứng nhận Liên đoàn', style: AppTextStyle.h3),
            const SizedBox(height: 10),
            if (!a.hasFederationCert)
              Text('Chưa có giấy chứng nhận Liên đoàn.', style: AppTextStyle.muted)
            else ...[
              FormRow(children: [
                info(Icons.badge_outlined, 'Số giấy chứng nhận', a.federationCertNo ?? '—'),
                info(Icons.event_outlined, 'Ngày cấp', a.federationCertDate == null ? '—' : formatDate(a.federationCertDate)),
              ]),
              if (a.federationCertPath != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    onTap: () => showImageViewer(context, a.federationCertPath!, 'Giấy chứng nhận Liên đoàn'),
                    child: StorageImage(
                      path: a.federationCertPath,
                      width: 170,
                      height: 120,
                      fit: BoxFit.contain,
                      placeholder: 'Giấy chứng nhận',
                      radius: 6,
                    ),
                  ),
                ),
              ],
            ],
          ]),
        ),
        if (a.position == MemberPosition.clubHead) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: UIColor.surfaceSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: UIColor.line),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Quyết định thành lập câu lạc bộ', style: AppTextStyle.h3),
              const SizedBox(height: 6),
              if (a.clubDecisionPath == null)
                Text('Chưa tải ảnh quyết định thành lập CLB của liên đoàn (khổ A4 dọc).', style: AppTextStyle.muted.copyWith(color: UIColor.redText))
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    onTap: () => showImageViewer(context, a.clubDecisionPath!, 'Quyết định thành lập CLB'),
                    child: StorageImage(path: a.clubDecisionPath, width: 120, height: 170, fit: BoxFit.contain, placeholder: 'A4 dọc', radius: 6),
                  ),
                ),
            ]),
          ),
        ],
        if (a.position.isOfficial) ...[
          const SizedBox(height: 12),
          _OfficialInfo(athlete: a),
        ],
        const SizedBox(height: 20),
        _Achievements(athlete: a),
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        if (state.canEdit)
          AppButton(
            label: 'Chỉnh sửa',
            icon: Icons.edit_outlined,
            onPressed: () => showAthleteForm(context, athlete: a),
          ),
      ],
    );
  }
}

/// "Thông tin cán bộ CLB" of an official's profile: the board's personal fields and the files.
class _OfficialInfo extends StatelessWidget {
  final Athlete athlete;

  const _OfficialInfo({required this.athlete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final a = athlete;
    final rows = [
      ('Dân tộc', a.ethnicity),
      ('Tôn giáo', a.religion),
      ('Quê quán', a.hometown),
      ('Thường trú / tạm trú', a.residence),
      ('Trình độ văn hóa', a.education),
      ('Nghề nghiệp', a.occupation),
      ('Nơi công tác', a.workplace),
      ('Trình độ chuyên môn', a.qualification),
    ];
    final filled = rows.where((r) => r.$2 != null).toList();
    return Container(
      key: const ValueKey('official-info'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: UIColor.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Thông tin cán bộ CLB', style: AppTextStyle.h3),
        const SizedBox(height: 6),
        if (filled.isEmpty && a.qualificationPaths.isEmpty)
          Text('Chưa cập nhật. Bấm “Chỉnh sửa” để thêm dân tộc, quê quán, trình độ chuyên môn…', style: AppTextStyle.muted)
        else
          for (final (label, value) in filled)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '$label: ', style: AppTextStyle.small),
                TextSpan(text: value, style: AppTextStyle.bodyStrong),
              ])),
            ),
        if (a.qualificationPaths.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, p) in a.qualificationPaths.indexed)
              AppOutlineButton(
                label: a.qualificationPaths.length == 1 ? 'Xem văn bằng' : 'Văn bằng ${i + 1}',
                icon: Icons.description_outlined,
                compact: true,
                onPressed: () => showFilePreview(
                  context,
                  title: 'Trình độ chuyên môn – ${a.fullName}',
                  fileName: p.split('/').last,
                  signedUrl: () => state.officialFileUrl(p),
                ),
              ),
          ]),
        ],
      ]),
    );
  }
}

class _DarkChip extends StatelessWidget {
  final String text;
  final IconData? icon;

  const _DarkChip(this.text, {this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: UIColor.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: UIColor.brandRing), const SizedBox(width: 5)],
          Text(text, style: AppTextStyle.pill.copyWith(color: UIColor.white)),
        ]),
      );
}


/// Tournament results of one athlete; federation-entered ones are marked verified.
class _Achievements extends StatelessWidget {
  final Athlete athlete;

  const _Achievements({required this.athlete});

  Future<void> _delete(BuildContext context, Achievement x) async {
    final ok = await confirmDialog(context, title: 'Xóa thành tích', message: 'Xóa "${x.medal.label} – ${x.eventName}"?');
    if (!ok || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteAchievement(x.id!), success: 'Đã xóa thành tích.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = state.achievementsOf(athlete.id);
    final counts = {for (final m in Medal.values) m: list.where((x) => x.medal == m).length};
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: UIColor.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Thành tích thi đấu', style: AppTextStyle.h3),
            const SizedBox(height: 4),
            Wrap(spacing: 10, children: [
              for (final m in [Medal.gold, Medal.silver, Medal.bronze])
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.military_tech_rounded, size: 16, color: medalColor(m)),
                  Text(' ${counts[m]}', style: AppTextStyle.small.copyWith(fontWeight: FontWeight.w700)),
                ]),
            ]),
          ]),
          if (state.canEditAchievements)
            AppOutlineButton(
              label: 'Thêm thành tích',
              icon: Icons.add_rounded,
              compact: true,
              onPressed: () => showDialog(context: context, builder: (_) => _AchievementForm(athlete: athlete)),
            ),
        ]),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Chưa có thành tích. Thư ký giải cập nhật kết quả các giải của liên đoàn vào đây.',
              style: AppTextStyle.muted,
            ),
          )
        else
          for (final x in list)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
              decoration: BoxDecoration(
                color: UIColor.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: UIColor.lineSoft),
              ),
              child: Row(children: [
                Icon(Icons.military_tech_rounded, size: 28, color: medalColor(x.medal)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${x.medal.label} · ${x.eventName}', style: AppTextStyle.bodyStrong),
                    Text(
                      [?x.category, if (x.achievedOn != null) formatDate(x.achievedOn)].join(' · '),
                      style: AppTextStyle.small,
                    ),
                  ]),
                ),
                if (x.verified)
                  const Tooltip(
                    message: 'Liên đoàn xác nhận',
                    child: Icon(Icons.verified_rounded, size: 18, color: UIColor.success),
                  ),
                if (state.canEditAchievements) ...[
                  AppIconButton(
                    icon: Icons.edit_outlined,
                    tooltip: 'Sửa',
                    onPressed: () => showDialog(context: context, builder: (_) => _AchievementForm(athlete: athlete, existing: x)),
                  ),
                  AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Gỡ', onPressed: () => _delete(context, x)),
                ],
              ]),
            ),
      ]),
    );
  }
}

class _AchievementForm extends StatefulWidget {
  final Athlete athlete;
  final Achievement? existing;

  const _AchievementForm({required this.athlete, this.existing});

  @override
  State<_AchievementForm> createState() => _AchievementFormState();
}

class _AchievementFormState extends State<_AchievementForm> {
  final _form = GlobalKey<FormState>();
  late final _event = TextEditingController(text: widget.existing?.eventName);
  late final _category = TextEditingController(text: widget.existing?.category);
  late final _date = TextEditingController(text: widget.existing?.achievedOn == null ? '' : formatDate(widget.existing!.achievedOn));
  late String? _tournamentId = widget.existing?.tournamentId;
  late Medal _medal = widget.existing?.medal ?? Medal.gold;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_event, _category, _date]) {
      c.dispose();
    }
    super.dispose();
  }

  void _useTournament(String? id) {
    final t = AppScope.read(context).tournamentById(id);
    setState(() {
      _tournamentId = id;
      if (t != null) {
        _event.text = t.name;
        _date.text = formatDate(t.startDate);
      }
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AppScope.read(context).saveAchievement(Achievement(
        id: widget.existing?.id,
        athleteId: widget.athlete.id!,
        clubId: widget.athlete.clubId,
        tournamentId: _tournamentId,
        eventName: _event.text,
        category: _category.text,
        medal: _medal,
        achievedOn: parseDate(_date.text),
        verified: true,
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
    final t = state.tournamentById(_tournamentId);
    return AppDialog(
      title: widget.existing == null ? 'Thêm thành tích' : 'Sửa thành tích',
      subtitle: widget.athlete.fullName,
      maxWidth: 560,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppDropdown<String?>(
            label: 'Giải của liên đoàn (nếu có)',
            value: _tournamentId,
            hint: 'Giải khác / nhập tay',
            items: [(null, 'Giải khác / nhập tay'), for (final t in state.tournaments) (t.id, t.name)],
            onChanged: _useTournament,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Tên giải *',
            controller: _event,
            maxLength: 200,
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null,
          ),
          const SizedBox(height: 16),
          FormRow(children: [
            if (t != null && t.categories.isNotEmpty)
              AppDropdown<String>(
                label: 'Nội dung',
                value: _category.text.isEmpty ? null : _category.text,
                hint: 'Chọn nội dung',
                items: [for (final c in t.categories) (c, c)],
                onChanged: (v) => setState(() => _category.text = v ?? ''),
              )
            else
              AppTextField(label: 'Nội dung', controller: _category, maxLength: 200, hint: 'VD: Kata cá nhân nam'),
            AppDropdown<Medal>(
              label: 'Thành tích *',
              value: _medal,
              items: [for (final m in Medal.values) (m, m.label)],
              onChanged: (v) => setState(() => _medal = v ?? Medal.gold),
            ),
          ]),
          const SizedBox(height: 16),
          DateField(label: 'Ngày thi đấu', controller: _date),
          const SizedBox(height: 10),
          Text('Thành tích do liên đoàn nhập được đánh dấu "đã xác nhận".', style: AppTextStyle.small),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(label: 'Lưu thành tích', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}
