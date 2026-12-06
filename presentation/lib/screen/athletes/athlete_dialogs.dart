import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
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
  late final _belt = TextEditingController(text: widget.athlete?.beltRank);
  late final _certNo = TextEditingController(text: widget.athlete?.beltCertificateNo);
  late final _certDate = TextEditingController(
    text: widget.athlete?.beltCertificateDate == null ? '' : formatDate(widget.athlete!.beltCertificateDate),
  );
  late String? _gender = widget.athlete?.gender;
  String? _clubId;
  PickedImage? _portrait;
  PickedImage? _certificate;
  bool _removePortrait = false;
  bool _removeCertificate = false;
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
    for (final c in [_name, _year, _phone, _belt, _certNo, _certDate]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final state = AppScope.read(context);
    final clubId = state.isAdmin ? _clubId : state.session.club?.clubId;
    if (clubId == null) {
      setState(() => _error = 'Vui lòng chọn câu lạc bộ.');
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
          beltRank: _belt.text,
          beltCertificateNo: _certNo.text,
          beltCertificateDate: parseDate(_certDate.text),
        ),
        portrait: _portrait,
        certificate: _certificate,
        removePortrait: _removePortrait,
        removeCertificate: _removeCertificate,
      );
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
            AppTextField(label: 'Số điện thoại', controller: _phone, keyboardType: TextInputType.phone, maxLength: 30),
            if (state.isAdmin)
              AppDropdown<String>(
                label: 'Câu lạc bộ *',
                value: _clubId,
                hint: 'Chọn câu lạc bộ',
                items: [for (final c in state.clubs) (c.id, c.name)],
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
            AppTextField(label: 'Cấp đai', controller: _belt, maxLength: 100, hint: 'VD: Đai nâu 1 Kyu'),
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
          ImagePickField(
            label: 'Ảnh chứng nhận',
            frameText: 'Khung giấy A4',
            width: 124,
            height: 175,
            picked: _certificate,
            existingPath: _removeCertificate ? null : widget.athlete?.certificatePath,
            onPicked: (img) => setState(() {
              _certificate = img;
              _removeCertificate = false;
            }),
            onRemove: () => setState(() {
              _certificate = null;
              _removeCertificate = true;
            }),
            note: 'Ảnh được lưu trên máy chủ, chỉ câu lạc bộ của bạn và quản trị viên xem được.',
          ),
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

/// Read-only profile details.
Future<void> showAthleteDetail(BuildContext context, Athlete a) => showDialog(
      context: context,
      builder: (ctx) {
        final state = AppScope.of(ctx);
        Widget item(String label, String value) => Container(
              padding: const EdgeInsets.only(bottom: 12),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: UIColor.line))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: AppTextStyle.small),
                const SizedBox(height: 5),
                Text(value, style: AppTextStyle.bodyStrong),
              ]),
            );
        final cert = [a.beltCertificateNo, if (a.beltCertificateDate != null) formatDate(a.beltCertificateDate)]
            .whereType<String>()
            .where((s) => s.trim().isNotEmpty)
            .join(' · ');
        return AppDialog(
          title: 'Chi tiết hồ sơ',
          subtitle: a.fullName,
          body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 16, runSpacing: 16, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Ảnh chân dung', style: AppTextStyle.small),
                const SizedBox(height: 6),
                StorageImage(path: a.portraitPath, width: 150, height: 200, placeholder: 'Chưa có ảnh', radius: 8),
              ]),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Ảnh chứng nhận', style: AppTextStyle.small),
                const SizedBox(height: 6),
                StorageImage(
                  path: a.certificatePath,
                  width: 141,
                  height: 200,
                  fit: BoxFit.contain,
                  placeholder: 'Chưa có ảnh',
                  radius: 4,
                ),
              ]),
            ]),
            const SizedBox(height: 20),
            FormRow(children: [item('Họ và tên', a.fullName), item('Năm sinh', '${a.birthYear}')]),
            const SizedBox(height: 14),
            FormRow(children: [item('Câu lạc bộ', state.clubName(a.clubId)), item('Số điện thoại', a.phone ?? '—')]),
            const SizedBox(height: 14),
            FormRow(children: [item('Giới tính', a.gender ?? '—'), item('Cấp đai', a.beltRank ?? '—')]),
            const SizedBox(height: 14),
            item('Chứng nhận cấp đai', cert.isEmpty ? '—' : cert),
          ]),
          actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(ctx).pop())],
        );
      },
    );
