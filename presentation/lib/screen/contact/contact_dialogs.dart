import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/contact/schedule_editor.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/widgets/club_logo.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/search_pick_field.dart';
import 'package:ui_kit/ui_kit.dart';

Future<void> showClubContactDialog(BuildContext context, ClubContact contact) =>
    showDialog(context: context, builder: (_) => _ClubContactDialog(contact: contact));

Future<void> showFederationInfoDialog(BuildContext context, FederationInfo info) =>
    showDialog(context: context, builder: (_) => _FederationInfoDialog(info: info));

String? _phoneError(String? v) {
  final t = v?.trim() ?? '';
  if (t.isEmpty) return null;
  return phoneNumbers(t).isEmpty ? 'Số điện thoại chưa đúng (8–12 chữ số).' : null;
}

String? _emailError(String? v) {
  final t = v?.trim() ?? '';
  return t.isEmpty || isValidEmail(t) ? null : 'Email chưa đúng.';
}

String? _linkError(String? v) {
  final t = v?.trim() ?? '';
  return t.isEmpty || isValidLink(t) ? null : 'Liên kết phải bắt đầu bằng https://';
}

/// Shared shell: form, privacy note, cancel / save buttons with a spinner.
class _ContactForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final List<Widget> children;

  const _ContactForm({required this.formKey, required this.children});

  @override
  Widget build(BuildContext context) => Form(
        key: formKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 16), children[i]],
          const SizedBox(height: 16),
          Text(
            'Thông tin này hiển thị công khai trên trang Liên hệ. Chỉ nhập số điện thoại, email của người đã đồng ý công khai.',
            style: AppTextStyle.small,
          ),
        ]),
      );
}

// ------------------------------------------------------------------ club

class _ClubContactDialog extends StatefulWidget {
  final ClubContact contact;

  const _ClubContactDialog({required this.contact});

  @override
  State<_ClubContactDialog> createState() => _ClubContactDialogState();
}

class _ClubContactDialogState extends State<_ClubContactDialog> {
  final _form = GlobalKey<FormState>();
  // "Phường, xã, đặc khu" from the province's list; an older free-text area is kept until changed
  late String? _area = widget.contact.area;
  late final _address = TextEditingController(text: widget.contact.address);
  late final _phone = TextEditingController(text: widget.contact.phone);
  late final _email = TextEditingController(text: widget.contact.email);
  late final _person = TextEditingController(text: widget.contact.contactPerson);
  late final _slots = [for (final s in widget.contact.scheduleSlots) TrainingSlotDraft.of(s)];
  // free text typed before the weekday picker, kept until replaced or cleared
  late String? _legacySchedule = widget.contact.scheduleSlots.isEmpty ? widget.contact.schedule : null;
  String? _scheduleError;
  late final _map = TextEditingController(text: widget.contact.mapUrl);
  late final _facebook = TextEditingController(text: widget.contact.facebookUrl);
  late bool _listed = widget.contact.listed;
  bool _saving = false;

  // logo: a new round PNG not saved yet, or the saved one to be removed on save
  PickedImage? _logo;
  bool _removeLogo = false;
  bool _readingLogo = false;

  // photo behind the club's card: a new one not saved yet, or the saved one to be removed on save
  PickedImage? _background;
  bool _removeBackground = false;

  @override
  void dispose() {
    for (final c in [_address, _phone, _email, _person, _map, _facebook]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final picked = await pickImageFile(context, maxWidth: 1000, maxHeight: 1000);
    if (picked == null || !mounted) return;
    setState(() => _readingLogo = true);
    // let the spinner paint before the image work, which runs on the UI thread on the web
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final round = circularLogo(picked.bytes);
    if (!mounted) return;
    setState(() {
      _readingLogo = false;
      if (round != null) {
        _logo = PickedImage(round, 'image/png');
        _removeLogo = false;
      }
    });
    if (round == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không đọc được ảnh này. Hãy chọn ảnh JPG hoặc PNG khác.')),
      );
    }
  }

  Future<void> _pickBackground() async {
    final picked = await pickImageFile(context, maxWidth: 1600, maxHeight: 1200, kind: PictureKind.background);
    if (picked == null || !mounted) return;
    setState(() {
      _background = picked;
      _removeBackground = false;
    });
  }

  Future<void> _save() async {
    if (_readingLogo) return;
    final slotProblem = trainingSlotsProblem(_slots);
    setState(() => _scheduleError = slotProblem);
    if (!_form.currentState!.validate() || slotProblem != null) return;
    final state = AppScope.read(context);
    final slots = [for (final d in _slots) d.slot!];
    final updated = widget.contact.copyWith(
      area: _area ?? '',
      address: _address.text,
      phone: _phone.text,
      email: _email.text,
      contactPerson: _person.text,
      schedule: slots.isEmpty ? (_legacySchedule ?? '') : scheduleText(slots),
      scheduleSlots: slots,
      mapUrl: _map.text,
      facebookUrl: _facebook.text,
      listed: _listed,
    );
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => state.saveClubContact(
        updated,
        logo: _logo,
        removeLogo: _removeLogo,
        background: _background,
        removeBackground: _removeBackground,
      ),
      success: 'Đã cập nhật thông tin ${widget.contact.name}.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final head = widget.contact;
    final communes = [if (_area != null && !kLamDongCommunes.contains(_area)) _area!, ...kLamDongCommunes];
    return AppDialog(
      title: 'Thông tin liên hệ',
      subtitle: widget.contact.name,
      body: _ContactForm(formKey: _form, children: [
        _LogoField(
          name: widget.contact.name,
          path: _removeLogo ? null : widget.contact.logoPath,
          picked: _logo,
          busy: _readingLogo,
          onPick: _pickLogo,
          onRemove: () => setState(() {
            _logo = null;
            _removeLogo = widget.contact.logoPath != null;
          }),
        ),
        _BackgroundField(
          path: _removeBackground ? null : widget.contact.backgroundPath,
          picked: _background,
          onPick: _pickBackground,
          onRemove: () => setState(() {
            _background = null;
            _removeBackground = widget.contact.backgroundPath != null;
          }),
        ),
        FormRow(children: [
          SearchPickField(
            key: const ValueKey('contact-commune'),
            label: 'Phường, xã, đặc khu',
            title: 'Phường, xã, đặc khu nơi câu lạc bộ tập (tỉnh Lâm Đồng)',
            hint: 'Chọn phường, xã, đặc khu',
            value: _area,
            options: communes,
            onChanged: (v) => setState(() => _area = v),
          ),
          AppTextField(
            key: const ValueKey('contact-person'),
            label: 'Người phụ trách',
            controller: _person,
            hint: head.headName == null ? 'VD: HLV Nguyễn Văn A' : 'Để trống: tự lấy ${head.headName} (Trưởng CLB)',
            maxLength: 120,
          ),
        ]),
        AppTextField(
          label: 'Địa chỉ tập luyện',
          controller: _address,
          hint: 'Số nhà, đường, phường/xã (VD: Nhà văn hóa phường 1, Đà Lạt)',
          prefixIcon: Icons.place_outlined,
          maxLength: 300,
        ),
        FormRow(children: [
          AppTextField(
            label: 'Số điện thoại',
            controller: _phone,
            hint: head.headPhone == null ? 'VD: 0913 123 456' : 'Để trống: tự lấy số của Trưởng CLB ${head.headPhone}',
            prefixIcon: Icons.call_outlined,
            keyboardType: TextInputType.phone,
            maxLength: 60,
            validator: _phoneError,
          ),
          AppTextField(
            label: 'Email',
            controller: _email,
            hint: 'Không bắt buộc',
            prefixIcon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            maxLength: 120,
            validator: _emailError,
          ),
        ]),
        TrainingScheduleEditor(
          slots: _slots,
          legacy: _legacySchedule,
          onChanged: () => setState(() => _scheduleError = null),
          onClearLegacy: () => setState(() => _legacySchedule = null),
        ),
        if (_scheduleError != null) AppNotice(_scheduleError!, error: true),
        FormRow(children: [
          AppTextField(
            label: 'Link Google Maps',
            controller: _map,
            hint: 'Không bắt buộc, dán link chia sẻ vị trí',
            maxLength: 500,
            validator: _linkError,
          ),
          AppTextField(
            label: 'Facebook / Fanpage',
            controller: _facebook,
            hint: 'Không bắt buộc',
            maxLength: 300,
            validator: _linkError,
          ),
        ]),
        if (state.isMaster)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _listed,
            onChanged: (v) => setState(() => _listed = v),
            title: Text('Hiện trong danh bạ công khai', style: AppTextStyle.bodyStrong),
            subtitle: Text('Tắt để ẩn câu lạc bộ khỏi trang Liên hệ (dữ liệu vẫn giữ nguyên).', style: AppTextStyle.small),
          ),
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(label: 'Lưu thông tin', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}

/// The training schedule alone, opened from attendance; it saves the rest of the contact as it is.
Future<void> showClubScheduleDialog(BuildContext context, ClubContact contact) =>
    showDialog(context: context, builder: (_) => _ClubScheduleDialog(contact: contact));

class _ClubScheduleDialog extends StatefulWidget {
  final ClubContact contact;

  const _ClubScheduleDialog({required this.contact});

  @override
  State<_ClubScheduleDialog> createState() => _ClubScheduleDialogState();
}

class _ClubScheduleDialogState extends State<_ClubScheduleDialog> {
  late final _slots = [for (final s in widget.contact.scheduleSlots) TrainingSlotDraft.of(s)];
  late String? _legacy = widget.contact.scheduleSlots.isEmpty ? widget.contact.schedule : null;
  String? _error;
  bool _saving = false;

  Future<void> _save() async {
    final problem = trainingSlotsProblem(_slots);
    setState(() => _error = problem);
    if (problem != null) return;
    final state = AppScope.read(context);
    final slots = [for (final d in _slots) d.slot!];
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => state.saveClubContact(
        widget.contact.copyWith(schedule: slots.isEmpty ? (_legacy ?? '') : scheduleText(slots), scheduleSlots: slots),
      ),
      success: 'Đã lưu lịch tập của ${widget.contact.name}.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Lịch tập',
        subtitle: widget.contact.name,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TrainingScheduleEditor(
            slots: _slots,
            legacy: _legacy,
            onChanged: () => setState(() => _error = null),
            onClearLegacy: () => setState(() => _legacy = null),
          ),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
          const SizedBox(height: 16),
          Text(
            'Các buổi tập theo lịch hiện sẵn trong bảng điểm danh. Lịch cũng hiển thị công khai trên trang Liên hệ.',
            style: AppTextStyle.small,
          ),
        ]),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(label: 'Lưu lịch tập', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
        ],
      );
}

/// Club logo in the contact form: the round result as it will look, upload / remove buttons.
class _LogoField extends StatelessWidget {
  final String name;
  final String? path;
  final PickedImage? picked;
  final bool busy;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  const _LogoField({
    required this.name,
    required this.path,
    required this.picked,
    required this.busy,
    required this.onPick,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final has = picked != null || path != null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UIColor.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Logo câu lạc bộ', style: AppTextStyle.label),
        const SizedBox(height: 10),
        Wrap(spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ClubLogo(name: name, path: path, bytes: picked?.bytes, size: 84),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            AppOutlineButton(
              label: has ? 'Đổi logo' : 'Tải logo lên',
              icon: Icons.upload_outlined,
              compact: true,
              loading: busy,
              onPressed: busy ? null : onPick,
            ),
            if (has) ...[
              const SizedBox(height: 8),
              AppOutlineButton(
                label: 'Xóa logo',
                icon: Icons.close_rounded,
                danger: true,
                compact: true,
                onPressed: busy ? null : onRemove,
              ),
            ],
          ]),
        ]),
        const SizedBox(height: 8),
        Text(
          'Ảnh được tự cắt thành hình tròn quanh logo. Logo trên nền trắng hoặc nền trong suốt cho kết quả đẹp nhất.',
          style: AppTextStyle.small,
        ),
      ]),
    );
  }
}

/// Photo behind the club's card on "Liên hệ": a darkened preview as the card will show it,
/// upload / remove buttons.
class _BackgroundField extends StatelessWidget {
  final String? path;
  final PickedImage? picked;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  const _BackgroundField({required this.path, required this.picked, required this.onPick, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final has = picked != null || path != null;
    final Widget? image = picked != null
        ? Image.memory(picked!.bytes, fit: BoxFit.cover)
        : path != null
            ? Image.network(state.publicImageUrl(path!), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())
            : null;
    final preview = Container(
      width: 200,
      height: 112,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: image == null ? UIColor.white : UIColor.boardBlack,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UIColor.line),
      ),
      child: image == null
          ? Center(child: Text('Nền trắng (mặc định)', style: AppTextStyle.small))
          : Stack(fit: StackFit.expand, children: [
              image,
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [UIColor.homeShadeSoft, UIColor.homeShade],
                  ),
                ),
              ),
            ]),
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UIColor.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Ảnh nền thẻ liên hệ', style: AppTextStyle.label),
        const SizedBox(height: 10),
        Wrap(spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          preview,
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            AppOutlineButton(label: has ? 'Đổi ảnh nền' : 'Tải ảnh nền lên', icon: Icons.wallpaper_rounded, compact: true, onPressed: onPick),
            if (has) ...[
              const SizedBox(height: 8),
              AppOutlineButton(label: 'Xóa ảnh nền', icon: Icons.close_rounded, danger: true, compact: true, onPressed: onRemove),
            ],
          ]),
        ]),
        const SizedBox(height: 8),
        Text(
          'Ảnh ngang (sân tập, lớp học, đội tuyển…) làm nền cho thẻ câu lạc bộ ở trang Liên hệ. '
          'Ảnh được phủ màu tối để chữ trắng dễ đọc.',
          style: AppTextStyle.small,
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ federation office

class _FederationInfoDialog extends StatefulWidget {
  final FederationInfo info;

  const _FederationInfoDialog({required this.info});

  @override
  State<_FederationInfoDialog> createState() => _FederationInfoDialogState();
}

String? _zaloError(String? v) =>
    (v?.trim().isEmpty ?? true) || federationZaloUrl(v) != null ? null : 'Số hoặc đường dẫn Zalo chưa đúng.';

class _FederationInfoDialogState extends State<_FederationInfoDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.info.officeName);
  late final _address = TextEditingController(text: widget.info.address);
  late final _phone = TextEditingController(text: widget.info.phone);
  late final _email = TextEditingController(text: widget.info.email);
  late final _hours = TextEditingController(text: widget.info.workingHours);
  late final _map = TextEditingController(text: widget.info.mapUrl);
  late final _facebook = TextEditingController(text: widget.info.facebookUrl);
  late final _website = TextEditingController(text: widget.info.websiteUrl);
  late final _zalo = TextEditingController(text: widget.info.zalo);
  late final _zaloOffice = TextEditingController(text: widget.info.zaloOffice);
  late final _signer = TextEditingController(text: widget.info.signerName);
  late final _signerTitle = TextEditingController(text: widget.info.signerTitle);
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _address, _phone, _email, _hours, _map, _facebook, _website, _zalo, _zaloOffice, _signer, _signerTitle]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final state = AppScope.read(context);
    final info = FederationInfo(
      officeName: _name.text,
      address: _address.text,
      phone: _phone.text,
      email: _email.text,
      workingHours: _hours.text,
      mapUrl: _map.text,
      facebookUrl: _facebook.text,
      websiteUrl: _website.text,
      zalo: _zalo.text,
      zaloOffice: _zaloOffice.text,
      signerName: _signer.text,
      signerTitle: _signerTitle.text,
    );
    setState(() => _saving = true);
    final ok = await runWithFeedback(context, () => state.saveFederationInfo(info), success: 'Đã cập nhật thông tin văn phòng liên đoàn.');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Văn phòng liên đoàn',
        subtitle: 'Hiển thị ở trang Liên hệ, nút "Liên hệ đăng ký Trưởng CLB" ở trang chủ và trang xác nhận giấy chứng nhận',
        body: _ContactForm(formKey: _form, children: [
          AppTextField(label: 'Tên hiển thị', controller: _name, hint: 'Liên đoàn Karate tỉnh Lâm Đồng', maxLength: 160),
          AppTextField(label: 'Địa chỉ văn phòng', controller: _address, prefixIcon: Icons.place_outlined, maxLength: 300),
          FormRow(children: [
            AppTextField(
              label: 'Điện thoại',
              controller: _phone,
              prefixIcon: Icons.call_outlined,
              keyboardType: TextInputType.phone,
              maxLength: 60,
              validator: _phoneError,
            ),
            AppTextField(
              label: 'Email',
              controller: _email,
              prefixIcon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              maxLength: 120,
              validator: _emailError,
            ),
          ]),
          AppTextField(
            label: 'Giờ làm việc',
            controller: _hours,
            hint: 'VD: Thứ 2 – Thứ 6 · 7:30–11:30, 13:30–17:00',
            prefixIcon: Icons.schedule_rounded,
            maxLength: 200,
          ),
          AppTextField(label: 'Link Google Maps', controller: _map, hint: 'Không bắt buộc', maxLength: 500, validator: _linkError),
          FormRow(children: [
            AppTextField(
              label: 'Zalo admin',
              controller: _zalo,
              hint: 'Số điện thoại hoặc link zalo.me',
              prefixIcon: Icons.chat_outlined,
              maxLength: 200,
              validator: _zaloError,
            ),
            AppTextField(
              key: const ValueKey('federation-zalo-office'),
              label: 'Zalo văn phòng',
              controller: _zaloOffice,
              hint: 'Số điện thoại hoặc link zalo.me',
              prefixIcon: Icons.chat_outlined,
              maxLength: 200,
              validator: _zaloError,
            ),
          ]),
          FormRow(children: [
            AppTextField(label: 'Fanpage Facebook', controller: _facebook, hint: 'Không bắt buộc', maxLength: 300, validator: _linkError),
            AppTextField(label: 'Website', controller: _website, hint: 'Không bắt buộc', maxLength: 300, validator: _linkError),
          ]),
          Text('Người ký giấy chứng nhận (in trên trang xác nhận mã QR)', style: AppTextStyle.label),
          FormRow(children: [
            AppTextField(label: 'Họ tên người ký', controller: _signer, hint: 'VD: Nguyễn Văn A', maxLength: 120),
            AppTextField(label: 'Chức vụ', controller: _signerTitle, hint: 'VD: Chủ tịch Liên đoàn', maxLength: 120),
          ]),
        ]),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(label: 'Lưu thông tin', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
        ],
      );
}
