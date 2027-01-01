import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/e_certificate.dart';
import 'package:presentation/screen/athletes/portrait_export.dart';
import 'package:presentation/screen/exams/exams_page.dart' show ResultPill;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/belt.dart';
import 'package:presentation/utils/exports.dart' show certificateLink;
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/camera_dialog.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:presentation/widgets/qualification_files.dart';
import 'package:presentation/widgets/required_fields.dart';
import 'package:presentation/widgets/residence_fields.dart';
import 'package:presentation/widgets/search_pick_field.dart';
import 'package:ui_kit/ui_kit.dart';

/// Add / edit an athlete profile.
/// [clubId]: the unit a new profile belongs to (default: the club the page acts on).
Future<void> showAthleteForm(BuildContext context, {Athlete? athlete, String? clubId}) => showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => athlete != null ? AthleteFormDialog(athlete: athlete, clubId: clubId) : _AthleteAdder(clubId: clubId),
    );

/// New profiles one after the other: "Lưu & thêm người tiếp" gives an empty form again.
class _AthleteAdder extends StatefulWidget {
  final String? clubId;

  const _AthleteAdder({this.clubId});

  @override
  State<_AthleteAdder> createState() => _AthleteAdderState();
}

class _AthleteAdderState extends State<_AthleteAdder> {
  final List<String> _added = [];

  /// The club picked for the profile before (staff).
  String? _clubId;

  @override
  Widget build(BuildContext context) => AthleteFormDialog(
        key: ValueKey(_added.length),
        clubId: _clubId ?? widget.clubId,
        addedBefore: _added,
        onNext: (name, clubId) => setState(() {
          _added.add(name);
          _clubId = clubId;
        }),
      );
}

class AthleteFormDialog extends StatefulWidget {
  final Athlete? athlete;
  final String? clubId;

  /// Names added in this window before, newest last.
  final List<String> addedBefore;

  /// Set: "Lưu & thêm người tiếp" is offered, and called with the name saved and its club.
  final void Function(String name, String clubId)? onNext;

  const AthleteFormDialog({super.key, this.athlete, this.clubId, this.addedBefore = const [], this.onNext});

  @override
  State<AthleteFormDialog> createState() => _AthleteFormDialogState();
}

class _AthleteFormDialogState extends State<AthleteFormDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.athlete?.fullName);
  late final _year = TextEditingController(text: widget.athlete?.birthLabel);
  late final _phone = TextEditingController(text: widget.athlete?.phone);
  late final _positionOther = TextEditingController(text: widget.athlete?.positionOther);
  late String? _belt = normalizeBelt(widget.athlete?.beltRank);
  late MemberPosition _position = widget.athlete?.position ?? MemberPosition.student;
  late String? _gender = widget.athlete?.gender;

  /// What each certificate slot's paper says, and the decision recognising a belt earned elsewhere:
  /// a saved path (String) or a new image (PickedImage).
  late final List<String?> _slotBelt = [for (var i = 0; i < 3; i++) widget.athlete?.certificateDetail(i).belt];
  late final List<TextEditingController> _slotNo = [
    for (var i = 0; i < 3; i++) TextEditingController(text: widget.athlete?.certificateDetail(i).number),
  ];
  late final List<TextEditingController> _slotDate = [
    for (var i = 0; i < 3; i++)
      TextEditingController(text: widget.athlete?.certificateDetail(i).date == null ? '' : formatDate(widget.athlete!.certificateDetail(i).date)),
  ];
  late final List<Object?> _slotDecision = [for (var i = 0; i < 3; i++) widget.athlete?.certificateDetail(i).decisionPath];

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

  /// "Name|year" the person was told is already there: saving again goes ahead (namesakes).
  String? _twinTold;

  /// The certificates, folded until there is one to show.
  late bool _papersOpen = switch (widget.athlete) {
    final a? => a.certificatePaths.isNotEmpty || a.beltCertificateNo != null || a.federationCertNo != null || a.federationCertPath != null,
    null => false,
  };

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    _clubId = widget.athlete?.clubId ?? widget.clubId ?? state.activeClubId;
  }

  @override
  void dispose() {
    for (final c in [_name, _year, _phone, _positionOther, ..._slotNo, ..._slotDate, _fedNo, _fedDate, _ethnicity, _religion, _education, _occupation, _workplace, _qualification]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save({bool next = false}) async {
    if (!_form.currentState!.validate()) return;
    final state = AppScope.read(context);
    final clubId = state.isStaff ? _clubId : state.session.club?.clubId;
    final compact = state.isGuestClub(clubId);
    if (clubId == null) {
      setState(() => _error = 'Vui lòng chọn câu lạc bộ.');
      return;
    }
    if (_position == MemberPosition.other && _positionOther.text.trim().isEmpty) {
      setState(() => _error = 'Vui lòng ghi rõ chức vụ "Khác".');
      return;
    }
    final (birthYear, birthDate) = _birthOf(_year.text);
    final year = birthYear!;
    final twin = '${nameKey(_name.text)}|$year';
    if (widget.athlete == null &&
        _twinTold != twin &&
        state.athletes.any((a) => a.clubId == clubId && a.birthYear == year && nameKey(a.fullName) == nameKey(_name.text))) {
      setState(() {
        _twinTold = twin;
        _error = 'Câu lạc bộ đã có hồ sơ ${_name.text.trim()}, sinh năm $year. Nếu là người khác trùng tên thì bấm lưu lần nữa.';
      });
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
          birthYear: year,
          birthDate: birthDate,
          phone: _phone.text,
          gender: _gender,
          beltRank: _belt,
          // the first paper's number and date also stay in the old fields, for the exports
          beltCertificateNo: _slotNo[0].text,
          beltCertificateDate: parseDate(_slotDate[0].text),
          certificateDetails: [
            for (var i = 0; i < 3; i++)
              CertificateDetail(
                belt: _slotBelt[i],
                number: _slotNo[i].text,
                date: parseDate(_slotDate[i].text),
                decisionPath: _slotDecision[i] is String ? _slotDecision[i] as String : null,
              ),
          ],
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
        certificateDecisions: [for (final d in _slotDecision) d is PickedImage ? d : null],
        clubDecision: _decision,
        removeClubDecision: _removeDecision,
        federationCert: _fedPhoto,
        removeFederationCert: _removeFedPhoto,
        addFiles: _position.isOfficial && !compact ? _newFiles : const [],
      );
      if (!mounted) return;
      if (next) {
        widget.onNext!(_name.text.trim(), clubId);
      } else {
        Navigator.of(context).pop();
      }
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
              _shiftDetails(i);
            }
          }),
          camera: portrait ? CameraGuide.documentPortrait : CameraGuide.document,
        ),
        // What the paper says; the first slot keeps a number typed before any scan.
        if (has || i == 0) ...[
          const SizedBox(height: 10),
          AppDropdown<String?>(
            label: 'Cấp đai ghi trên giấy',
            value: _slotBelt[i],
            hint: 'Chọn cấp đai',
            items: [(null, 'Không ghi'), for (final b in kBeltRanks) (b, b)],
            onChanged: (v) => setState(() => _slotBelt[i] = v),
          ),
          const SizedBox(height: 10),
          FormRow(children: [
            AppTextField(label: 'Số chứng nhận', controller: _slotNo[i], maxLength: 100),
            AppTextField(
              label: 'Ngày cấp',
              controller: _slotDate[i],
              hint: 'dd/mm/yyyy',
              validator: (v) => (v == null || v.trim().isEmpty || parseDate(v) != null) ? null : 'Ngày không hợp lệ (dd/mm/yyyy).',
            ),
          ]),
        ],
        if (has) ...[
          const SizedBox(height: 10),
          ImagePickField(
            label: 'Quyết định công nhận (đai thi ở nơi khác)',
            frameText: 'Ảnh quyết\nđịnh A4',
            width: 90,
            height: 128,
            fit: BoxFit.contain,
            picked: _slotDecision[i] is PickedImage ? _slotDecision[i] as PickedImage : null,
            existingPath: _slotDecision[i] is String ? _slotDecision[i] as String : null,
            onPicked: (img) => setState(() => _slotDecision[i] = img),
            onRemove: () => setState(() => _slotDecision[i] = null),
            camera: CameraGuide.documentPortrait,
            note: 'Không bắt buộc. Đai thi qua web đã có quyết định trong mục "Giấy chứng nhận cấp đai" của hồ sơ.',
          ),
        ],
      ]),
    );
  }

  /// Slot [i] was removed: the papers after it move up, with what they say.
  void _shiftDetails(int i) {
    for (var j = i; j < 2; j++) {
      _slotBelt[j] = _slotBelt[j + 1];
      _slotNo[j].text = _slotNo[j + 1].text;
      _slotDate[j].text = _slotDate[j + 1].text;
      _slotDecision[j] = _slotDecision[j + 1];
    }
    _slotBelt[2] = null;
    _slotNo[2].clear();
    _slotDate[2].clear();
    _slotDecision[2] = null;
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
    // a unit outside the federation: what registering needs, kept only for its tournament
    final compact = state.isGuestClub(state.isStaff ? _clubId : state.session.club?.clubId);
    final positions = compact
        ? const [MemberPosition.student, MemberPosition.coach, MemberPosition.assistant, MemberPosition.other]
        : MemberPosition.values;
    return AppDialog(
      title: editing ? 'Chỉnh sửa hồ sơ' : 'Thêm hồ sơ',
      subtitle: compact
          ? 'Các trường có dấu * là bắt buộc. Hồ sơ được xóa 7 ngày sau khi giải kết thúc.'
          : 'Các trường có dấu * là bắt buộc.',
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.addedBefore.isNotEmpty) ...[
            AppNotice(
              key: const ValueKey('athlete-added'),
              'Đã lưu ${widget.addedBefore.last}. Vừa thêm ${widget.addedBefore.length} hồ sơ, nhập tiếp người khác bên dưới.',
            ),
            const SizedBox(height: 14),
          ],
          RequiredBox(
            fields: [
              ('Họ và tên', _name.text.trim().isNotEmpty),
              ('Năm sinh', _validYear(_year.text) == null),
              ('Giới tính', _gender != null),
            ],
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FormRow(children: [
                AppTextField(
                  label: 'Họ và tên *',
                  controller: _name,
                  maxLength: 120,
                  validator: _required,
                  onChanged: (_) => setState(() {}),
                ),
                AppTextField(
                  label: 'Năm sinh *',
                  controller: _year,
                  hint: 'VD: 15/03/2012, hoặc 2012',
                  // has "/" on phones, unlike the number pad
                  keyboardType: TextInputType.datetime,
                  maxLength: 10,
                  validator: _validYear,
                  onChanged: (_) => setState(() {}),
                ),
              ]),
              const SizedBox(height: 16),
              FormRow(children: [
                AppDropdown<String>(
                  label: 'Giới tính *',
                  value: _gender,
                  hint: 'Chọn giới tính',
                  items: [for (final g in kGenders) (g, g)],
                  // tournaments need it; an older profile without one can still be saved
                  validator: (v) => v == null && !editing ? 'Chọn giới tính.' : null,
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
            ]),
          ),
          const SizedBox(height: 16),
          ImagePickField(
            label: 'Ảnh chân dung (nên có: dùng cho thẻ thi đấu và giấy chứng nhận)',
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
          const SizedBox(height: 16),
          FormRow(children: [
            AppDropdown<MemberPosition>(
              label: 'Chức vụ *',
              value: positions.contains(_position) ? _position : null,
              hint: 'Chọn chức vụ',
              items: [for (final p in positions) (p, p.label)],
              onChanged: (v) => setState(() => _position = v ?? MemberPosition.student),
            ),
            if (_position == MemberPosition.other)
              AppTextField(
                label: 'Ghi rõ chức vụ *',
                controller: _positionOther,
                maxLength: 80,
                hint: compact ? 'VD: Trưởng đoàn, Săn sóc viên' : 'VD: Kế toán CLB',
              )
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
          if (_position.isOfficial && !compact) ...[
            const SizedBox(height: 16),
            _officialSection(state),
          ],
          const SizedBox(height: 16),
          FormRow(children: [
            AppTextField(label: 'Số điện thoại', controller: _phone, keyboardType: TextInputType.phone, maxLength: 30),
            if (state.isStaff && !compact)
              AppDropdown<String>(
                label: 'Câu lạc bộ *',
                value: _clubId,
                hint: 'Chọn câu lạc bộ',
                items: [for (final c in state.pickableClubs(keep: _clubId)) (c.id, c.label)],
                onChanged: (v) => setState(() => _clubId = v),
              )
            else
              AppField(
                label: 'Câu lạc bộ *',
                child: InputDecorator(
                  decoration: appInputDecoration(),
                  child: Text(state.isStaff ? state.clubName(_clubId) : state.session.club?.clubName ?? '—', style: AppTextStyle.input),
                ),
              ),
          ]),
          if (compact) ...[
            const SizedBox(height: 12),
            Text('Ảnh được lưu trên máy chủ, chỉ đơn vị của bạn và ban tổ chức giải xem được.', style: AppTextStyle.small),
          ] else ...[
            const SizedBox(height: 18),
            OptionalSection(
              toggleKey: const ValueKey('athlete-papers'),
              title: 'Giấy chứng nhận (không bắt buộc)',
              note: 'Giấy chứng nhận cấp đai và giấy chứng nhận Liên đoàn. Bổ sung sau cũng được.',
              open: _papersOpen,
              onToggle: () => setState(() => _papersOpen = !_papersOpen),
              children: [
            Text('Giấy chứng nhận cấp đai (tối đa 3 giấy cao nhất · khung A4 ngang hoặc dọc)', style: AppTextStyle.label),
            const SizedBox(height: 4),
            Text('Ghi số chứng nhận và ngày cấp ngay dưới từng giấy.', style: AppTextStyle.small),
            const SizedBox(height: 8),
            Wrap(spacing: 16, runSpacing: 16, children: [
              for (var i = 0; i < _certificates.length + 1 && i < 3; i++) _certificateSlot(i),
            ]),
            const SizedBox(height: 6),
            Text('Ảnh được lưu trên máy chủ, chỉ câu lạc bộ của bạn và liên đoàn xem được.', style: AppTextStyle.small),
            const SizedBox(height: 18),
            _federationCertSection(),
              ],
            ),
          ],
          if (_error != null) ...[const SizedBox(height: 16), AppNotice(_error!, error: true)],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        if (widget.onNext != null)
          AppOutlineButton(
            key: const ValueKey('athlete-save-next'),
            label: 'Lưu & thêm người tiếp',
            icon: Icons.person_add_alt_1_outlined,
            onPressed: _saving ? null : () => _save(next: true),
          ),
        AppButton(label: editing ? 'Lưu thay đổi' : 'Lưu hồ sơ', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}

String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null;

/// The birth year typed, and the full date when it is one ("15/03/2012").
(int?, DateTime?) _birthOf(String text) {
  final year = int.tryParse(text.trim());
  if (year != null) return (year, null);
  final date = parseDate(text);
  return (date?.year, date);
}

String? _validYear(String? v) {
  final (y, date) = _birthOf(v ?? '');
  if (y == null) return 'Ghi năm (2012) hoặc ngày/tháng/năm (15/03/2012).';
  if (y < 1900 || y > DateTime.now().year || (date?.isAfter(DateTime.now()) ?? false)) return 'Năm sinh không hợp lệ.';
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
    final guestUnit = state.isGuestClub(a.clubId);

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
            _DarkChip('${a.birthLabel} · ${ageFromBirthYear(a.birthYear)} tuổi'),
            if (a.gender != null) _DarkChip(a.gender!),
            if (certified) const _DarkChip('Có chứng nhận', icon: Icons.workspace_premium_rounded),
            for (final c in issuedBeltCertificates(state, a.id))
              if (certificateHonorOf(state, c) case final honor?) _DarkChip('${honor.label} ${certificateBeltOf(c)}', icon: Icons.emoji_events_rounded),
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
        const SizedBox(height: 20),
        // a guest unit's profile has no papers or medals of the federation
        if (!guestUnit) ...[
          _BeltCertificates(athlete: a),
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
              // number and date of issue on the title line, next to their paper
              Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('Giấy chứng nhận Liên đoàn', style: AppTextStyle.h3),
                if (a.hasFederationCert)
                  Text(
                    'Số ${a.federationCertNo ?? '—'} · Ngày cấp ${formatDate(a.federationCertDate)}',
                    key: const ValueKey('federation-cert-line'),
                    style: AppTextStyle.bodyStrong.copyWith(color: UIColor.redText),
                  ),
              ]),
              if (!a.hasFederationCert) ...[
                const SizedBox(height: 6),
                Text('Chưa có giấy chứng nhận Liên đoàn.', style: AppTextStyle.muted),
              ] else ...[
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
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        if (a.portraitPath != null && state.canDownloadPortraitsOf(a.clubId))
          AppOutlineButton(
            key: const ValueKey('portrait-download'),
            label: 'Tải ảnh thẻ',
            icon: Icons.download_rounded,
            onPressed: () => downloadPortraits(context, [a]),
          ),
        if (state.canEditAthletesOf(a.clubId))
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

/// Belt certificates the federation issued to [athleteId] through its exams on the site (QR), newest first.
List<Certificate> issuedBeltCertificates(AppState state, String? athleteId) => athleteId == null
    ? const []
    : (state.certificates.where((c) => c.forBelt && !c.revoked && c.athleteId == athleteId).toList()
      ..sort((a, b) => (b.eventDate ?? DateTime(0)).compareTo(a.eventDate ?? DateTime(0))));

/// "Giấy chứng nhận cấp đai": those issued through exams on the site (Thủ khoa / Á khoa, the
/// decision, the QR page), then the scans the club uploaded, each with what its paper says.
class _BeltCertificates extends StatelessWidget {
  final Athlete athlete;

  const _BeltCertificates({required this.athlete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final a = athlete;
    final issued = issuedBeltCertificates(state, a.id);
    final scans = a.certificatePaths;
    // a number typed before any scan (older profiles)
    final loose = a.certificateDetail(0);
    final hasLoose = scans.isEmpty && (loose.number != null || loose.date != null);
    return Container(
      key: const ValueKey('belt-certificates'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: UIColor.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Giấy chứng nhận cấp đai', style: AppTextStyle.h3),
        if (issued.isEmpty && scans.isEmpty && !hasLoose) ...[
          const SizedBox(height: 4),
          Text(
            'Chưa có giấy chứng nhận. Bấm “Chỉnh sửa” để chụp hoặc tải tối đa 3 giấy (A4 ngang hoặc dọc), kèm số và ngày cấp.',
            style: AppTextStyle.muted,
          ),
        ],
        for (final c in issued) _IssuedCertificate(certificate: c),
        if (scans.isNotEmpty || hasLoose) ...[
          const SizedBox(height: 12),
          Text('Giấy chứng nhận đã tải lên · bấm vào ảnh để xem lớn', style: AppTextStyle.label),
          for (final (i, path) in scans.indexed)
            _ScanRow(index: i, path: path, portrait: a.isPortraitCertificate(i), detail: a.certificateDetail(i)),
          if (hasLoose) _ScanRow(index: 0, path: null, portrait: false, detail: loose),
        ],
      ]),
    );
  }
}

/// One belt certificate issued through an exam on the site.
class _IssuedCertificate extends StatelessWidget {
  final Certificate certificate;

  const _IssuedCertificate({required this.certificate});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = certificate;
    final entry = certificateEntryOf(state, c);
    final exam = entry == null ? null : state.examById(entry.examId);
    final honor = certificateHonorOf(state, c);
    final belt = certificateBeltOf(c);
    // the decision recognising the results, which the certificate rests on; else the exam's own
    final decisionNo = (exam?.recognitionNo?.trim().isNotEmpty ?? false) ? exam!.recognitionNo!.trim() : exam?.decisionNo?.trim() ?? '';
    final decisions = exam == null
        ? const <ClubDocument>[]
        : state.documents.where((d) => d.kind == DocumentKind.examDecision && d.examId == exam.id).toList();
    return Container(
      key: ValueKey('issued-cert:${c.code}'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UIColor.lineSoft),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 4), child: BeltKnot(color: beltColor(belt), size: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(belt, style: AppTextStyle.bodyStrong),
                if (honor != null) ResultPill(honor),
              ]),
              const SizedBox(height: 2),
              Text(c.eventName, style: AppTextStyle.small),
              const SizedBox(height: 2),
              Text(
                [
                  if (c.serialLabel case final no?) 'Số $no',
                  if (decisionNo.isNotEmpty) 'Quyết định số $decisionNo',
                  'Ngày cấp ${formatDate(c.issuedOn)}', 'Mã ${c.code}'].join(' · '),
                style: AppTextStyle.small.copyWith(color: UIColor.textBody),
              ),
            ]),
          ),
          // the electronic copy: kế toán and above download it; the others view the copy
          // with "BẢN XEM" across it that the federation made, and a club may download that copy
          if (state.canDownloadECertificates)
            AppIconButton(
              key: ValueKey('ecert:${c.code}'),
              icon: Icons.download_rounded,
              tooltip: 'Tải giấy chứng nhận (bản điện tử)',
              onPressed: () => showECertificate(context, c),
            )
          else
            AppIconButton(
              key: ValueKey('ecert-view:${c.code}'),
              icon: Icons.visibility_outlined,
              tooltip: 'Xem giấy chứng nhận (bản điện tử)',
              onPressed: () => showECertificateView(context, c),
            ),
          AppIconButton(
            icon: Icons.qr_code_2_rounded,
            tooltip: 'Mở trang xác nhận giấy chứng nhận (QR)',
            onPressed: () => openUrl(certificateLink(c.code)),
          ),
        ]),
        for (final d in decisions)
          Padding(
            padding: const EdgeInsets.only(left: 30),
            child: _DecisionLink(
              key: ValueKey('exam-decision:${d.id}'),
              label: 'Quyết định công nhận kết quả thi${d.title.contains('chưa ký') ? ' (bản tự tạo, chưa ký)' : ''}',
              onTap: () => showFilePreview(
                context,
                title: d.title,
                fileName: d.fileName,
                mimeType: d.mimeType,
                signedUrl: () => state.documentUrl(d),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A certificate scan with what its paper says beside it: belt, number, date of issue, decision.
class _ScanRow extends StatelessWidget {
  final int index;
  final String? path;
  final bool portrait;
  final CertificateDetail detail;

  const _ScanRow({required this.index, required this.path, required this.portrait, required this.detail});

  @override
  Widget build(BuildContext context) {
    Widget line(String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$label: ', style: AppTextStyle.small),
            TextSpan(text: value, style: AppTextStyle.bodyStrong),
          ])),
        );
    return Container(
      key: ValueKey('cert-scan:$index'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UIColor.lineSoft),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (path != null) ...[
          InkWell(
            onTap: () => showImageViewer(context, path!, 'Giấy chứng nhận ${index + 1}'),
            child: StorageImage(
              path: path,
              width: portrait ? 96 : 140,
              height: portrait ? 136 : 99,
              fit: BoxFit.contain,
              placeholder: 'Giấy ${index + 1}',
              radius: 6,
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Giấy chứng nhận ${index + 1}', style: AppTextStyle.small),
            const SizedBox(height: 4),
            line('Cấp đai', detail.belt ?? '—'),
            line('Số chứng nhận', detail.number ?? '—'),
            line('Ngày cấp', formatDate(detail.date)),
            if (detail.decisionPath != null)
              _DecisionLink(
                key: ValueKey('cert-decision:$index'),
                label: 'Quyết định công nhận',
                onTap: () => showImageViewer(context, detail.decisionPath!, 'Quyết định công nhận – giấy ${index + 1}'),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// An underlined link to a decision: the photo of one for a belt earned elsewhere, or an exam's decision file.
class _DecisionLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _DecisionLink({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.description_outlined, size: 18, color: UIColor.red),
            const SizedBox(width: 6),
            Flexible(
              child: Text(label, style: AppTextStyle.bodyStrong.copyWith(color: UIColor.redText, decoration: TextDecoration.underline)),
            ),
          ]),
        ),
      );
}
