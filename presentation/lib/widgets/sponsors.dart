import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Seconds a large banner stays before the next one.
const int kSponsorSeconds = 7;

/// Sponsors' upright banners on the home page: one under the other beside the news, in turn on
/// narrower screens, then the small logos. Visitors see nothing at all until a banner is switched on;
/// masters see the place and the banners being prepared, marked "Chỉ admin thấy".
class SponsorSection extends StatelessWidget {
  final EdgeInsets padding;

  /// Light heading, on a dark page background.
  final bool onDark;

  const SponsorSection({super.key, this.padding = EdgeInsets.zero, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.sponsorsOnPage;
    if (all.isEmpty && !state.canManageSponsors) return const SizedBox();
    final large = all.where((s) => s.look != SponsorLook.logo).toList();
    final logos = all.where((s) => s.look == SponsorLook.logo).toList();
    final dark = onDark || AppBackdrop.isDark(context);
    // the right column has the height for every brand at once; under the news on a phone they take turns
    final stacked = MediaQuery.sizeOf(context).width >= 1100;
    return Padding(
      key: const ValueKey('sponsors'),
      padding: padding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // says plainly that this is a sponsor's place
        Text('NHÀ TÀI TRỢ ĐỒNG HÀNH', style: AppTextStyle.th.copyWith(color: dark ? UIColor.onDarkMuted : null, letterSpacing: 1)),
        const SizedBox(height: 8),
        if (all.isEmpty)
          InkWell(
            key: const ValueKey('sponsors-empty'),
            onTap: () => showSponsorsDialog(context),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 26),
              decoration: BoxDecoration(
                color: UIColor.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: UIColor.inputLine),
              ),
              child: Column(children: [
                const Icon(Icons.add_photo_alternate_outlined, color: UIColor.textMuted),
                const SizedBox(height: 8),
                Text('Khu vực quảng cáo', style: AppTextStyle.bodyStrong, textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text('Chỉ admin thấy khung này. Khách thấy khi có nhà tài trợ được bật.', style: AppTextStyle.small, textAlign: TextAlign.center),
              ]),
            ),
          ),
        if (stacked)
          for (final (i, s) in large.indexed)
            Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 14), child: _OnPage(s))
        else if (large.isNotEmpty)
          _Rotator(key: ValueKey(large.map((s) => s.id).join()), sponsors: large),
        if (logos.isNotEmpty) ...[
          if (large.isNotEmpty) const SizedBox(height: 12),
          Wrap(spacing: 12, runSpacing: 12, children: [for (final s in logos) _OnPage(s)]),
        ],
      ]),
    );
  }
}

/// A banner on the page; one visitors cannot see yet says so.
class _OnPage extends StatelessWidget {
  final Sponsor sponsor;
  const _OnPage(this.sponsor);

  @override
  Widget build(BuildContext context) {
    final banner = SponsorBanner(sponsor: sponsor);
    if (sponsor.visibleAt(AppScope.of(context).clock())) return banner;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      AppPill('Chỉ admin thấy', key: ValueKey('sponsor-draft:${sponsor.id}'), red: true),
      const SizedBox(height: 6),
      banner,
    ]);
  }
}

/// Large banners one after the other, all in the height of the tallest so the page never jumps.
class _Rotator extends StatefulWidget {
  final List<Sponsor> sponsors;
  const _Rotator({super.key, required this.sponsors});

  @override
  State<_Rotator> createState() => _RotatorState();
}

class _RotatorState extends State<_Rotator> {
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _timer?.cancel();
    if (widget.sponsors.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: kSponsorSeconds), (_) => setState(() => _index = (_index + 1) % widget.sponsors.length));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.sponsors.length;
    if (count == 1) return _OnPage(widget.sponsors.first);
    return MouseRegion(
      // a banner being read stays
      onEnter: (_) => _timer?.cancel(),
      onExit: (_) => _start(),
      child: Column(children: [
        IndexedStack(
          index: _index,
          alignment: Alignment.center,
          children: [for (final s in widget.sponsors) _OnPage(s)],
        ),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < count; i++)
            InkWell(
              key: ValueKey('sponsor-dot:$i'),
              customBorder: const CircleBorder(),
              onTap: () => setState(() {
                _index = i;
                _start();
              }),
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: i == _index ? UIColor.red : UIColor.inputLine),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

/// One sponsor's banner in its look; a tap opens the brand's page. [picture] replaces the saved
/// picture (a new one in the editor); [preview] switches the link off.
class SponsorBanner extends StatelessWidget {
  final Sponsor sponsor;
  final PickedImage? picture;
  final bool preview;

  const SponsorBanner({super.key, required this.sponsor, this.picture, this.preview = false});

  @override
  Widget build(BuildContext context) {
    final url = sponsor.linkUrl;
    final open = preview || url == null ? null : () => openUrl(url);
    final radius = BorderRadius.circular(14);
    final body = switch (sponsor.look) {
      SponsorLook.picture => _picture(context),
      SponsorLook.logo => _logo(context),
      SponsorLook.dark => _dark(context),
      SponsorLook.light => _light(context),
    };
    return Semantics(
      label: 'Nhà tài trợ ${sponsor.name}',
      link: open != null,
      child: Material(
        key: ValueKey('sponsor:${sponsor.id}'),
        color: UIColor.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          body,
          // above the pictures, so the whole banner takes the tap
          if (open != null) Positioned.fill(child: Material(color: UIColor.transparent, child: InkWell(onTap: open))),
        ]),
      ),
    );
  }

  /// The picture whole, never cropped; nothing while there is none.
  Widget _image(BuildContext context, {double? width, double? height, Widget? missing}) {
    final none = missing ?? SizedBox(width: width, height: height);
    final path = sponsor.picturePath;
    final ImageProvider? source = picture != null
        ? MemoryImage(picture!.bytes)
        : path == null
            ? null
            : NetworkImage(AppScope.read(context).publicImageUrl(path));
    if (source == null) return none;
    return Image(
      image: width != null && height != null ? shownSize(context, source, width, height) : source,
      width: width,
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => none,
    );
  }

  Widget _picture(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 720),
        child: _image(
          context,
          width: double.infinity,
          missing: Container(
            height: 120,
            alignment: Alignment.center,
            color: UIColor.page,
            child: Text(sponsor.name, style: AppTextStyle.h2),
          ),
        ),
      );

  Widget _name(double size, Color color) =>
      Text(sponsor.name.toUpperCase(), style: AppTextStyle.display(size, color, height: 1.3));

  Widget _words(Color name, Color text, Color button, Color onButton) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _name(24, name),
          if (sponsor.tagline.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(sponsor.tagline, style: AppTextStyle.body.copyWith(color: text, fontSize: 14, height: 1.6)),
          ],
          if (sponsor.linkUrl != null) ...[const SizedBox(height: 18), _more(button, onButton)],
        ],
      );

  /// Looks like a button; the whole banner takes the tap.
  Widget _more(Color color, Color text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(9)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('Xem sản phẩm', style: AppTextStyle.button.copyWith(color: text)),
          const SizedBox(width: 8),
          Icon(Icons.open_in_new_rounded, size: 16, color: text),
        ]),
      );

  /// The brand's picture on a white tile, so any logo reads on a dark or red ground.
  Widget _tile(BuildContext context, double width, double height) => Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: UIColor.white, borderRadius: BorderRadius.circular(12)),
        child: _image(
          context,
          width: width - 24,
          height: height - 24,
          missing: const Icon(Icons.image_outlined, color: UIColor.iconMuted, size: 30),
        ),
      );

  Widget _dark(BuildContext context) => ColoredBox(
        color: UIColor.boardBlack,
        child: CustomPaint(
          painter: const _SlantPainter(),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _words(UIColor.boardGold, UIColor.white, UIColor.homeRed, UIColor.white),
              const SizedBox(height: 40),
              Center(child: _tile(context, 260, 270)),
            ]),
          ),
        ),
      );

  Widget _light(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: UIColor.white,
          border: Border.all(color: UIColor.line),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Center(child: _image(context, width: 270, height: 290)),
              const SizedBox(height: 14),
              _words(UIColor.boardRed, UIColor.textBody, UIColor.boardBlack, UIColor.white),
            ]),
          ),
          const SizedBox(height: 8, child: ColoredBox(color: UIColor.homeRed)),
        ]),
      );

  Widget _logo(BuildContext context) => Container(
        width: 150,
        height: 92,
        padding: const EdgeInsets.all(12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: UIColor.white,
          border: Border.all(color: UIColor.line),
          borderRadius: BorderRadius.circular(14),
        ),
        child: _image(
          context,
          width: 124,
          height: 66,
          missing: Text(sponsor.name, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppTextStyle.bodyStrong),
        ),
      );
}

/// The red field with a gold edge behind the picture of the black banner.
class _SlantPainter extends CustomPainter {
  const _SlantPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // the red field starts behind the middle of the picture
    Path field(double shift) =>
        Path()..addPolygon([Offset(0, h - 180 + shift), Offset(w, h - 240 + shift), Offset(w, h), Offset(0, h)], true);
    canvas
      ..drawPath(field(-7), Paint()..color = UIColor.boardGold)
      ..drawPath(field(0), Paint()..color = UIColor.boardRed);
  }

  @override
  bool shouldRepaint(_SlantPainter old) => false;
}

// ------------------------------------------------------------------ masters

Future<void> showSponsorsDialog(BuildContext context) => showDialog(context: context, builder: (_) => const _SponsorsDialog());

class _SponsorsDialog extends StatefulWidget {
  const _SponsorsDialog();

  @override
  State<_SponsorsDialog> createState() => _SponsorsDialogState();
}

class _SponsorsDialogState extends State<_SponsorsDialog> {
  bool _busy = false;

  Future<void> _do(Future<void> Function() action, {String? success}) async {
    setState(() => _busy = true);
    await runWithFeedback(context, action, success: success);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete(Sponsor s) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa banner nhà tài trợ?',
      message: 'Banner "${s.name}" và ảnh của banner sẽ bị xóa, không lấy lại được. Muốn tạm dừng thì mở "Sửa" và tắt hiển thị.',
    );
    if (ok && mounted) await _do(() => AppScope.read(context).deleteSponsor(s), success: 'Đã xóa banner "${s.name}".');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.sponsors;
    final now = state.clock();
    return AppDialog(
      title: 'Nhà tài trợ',
      subtitle: 'Banner dọc của các thương hiệu, bên phải trang chủ, xếp từ trên xuống theo thứ tự ở đây. '
          'Trên điện thoại và máy tính bảng thì lần lượt hiện, mỗi banner $kSponsorSeconds giây.',
      maxWidth: 760,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (all.isEmpty)
          Text('Chưa có nhà tài trợ nào, website không hiện gì thêm.', style: AppTextStyle.muted)
        else
          for (final (i, s) in all.indexed)
            Container(
              key: ValueKey('sponsor-row:${s.id}'),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: UIColor.lineSoft))),
              child: Wrap(spacing: 10, runSpacing: 8, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text(s.name, style: AppTextStyle.bodyStrong),
                      AppPill(s.statusAt(now), red: !s.visibleAt(now)),
                    ]),
                    const SizedBox(height: 3),
                    Text(
                      [
                        s.look.label,
                        if (s.startsOn != null) 'từ ${formatDate(s.startsOn!)}',
                        if (s.endsOn != null) 'đến hết ${formatDate(s.endsOn!)}',
                      ].join(' · '),
                      style: AppTextStyle.small,
                    ),
                  ]),
                ),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  AppIconButton(
                    icon: Icons.arrow_upward_rounded,
                    tooltip: 'Lên trước',
                    onPressed: _busy || i == 0 ? null : () => _do(() => state.moveSponsor(s, -1)),
                  ),
                  AppIconButton(
                    icon: Icons.arrow_downward_rounded,
                    tooltip: 'Xuống sau',
                    onPressed: _busy || i == all.length - 1 ? null : () => _do(() => state.moveSponsor(s, 1)),
                  ),
                  AppOutlineButton(
                    key: ValueKey('sponsor-edit:${s.id}'),
                    label: 'Sửa',
                    compact: true,
                    onPressed: _busy ? null : () => _edit(s),
                  ),
                  AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa', onPressed: _busy ? null : () => _delete(s)),
                ]),
              ]),
            ),
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppButton(key: const ValueKey('sponsor-add'), label: 'Thêm nhà tài trợ', icon: Icons.add_rounded, onPressed: _busy ? null : () => _edit(null)),
      ],
    );
  }

  void _edit(Sponsor? s) => showDialog<void>(context: context, barrierDismissible: false, builder: (_) => _SponsorForm(sponsor: s));
}

class _SponsorForm extends StatefulWidget {
  final Sponsor? sponsor;
  const _SponsorForm({this.sponsor});

  @override
  State<_SponsorForm> createState() => _SponsorFormState();
}

class _SponsorFormState extends State<_SponsorForm> {
  late final Sponsor _old = widget.sponsor ?? const Sponsor(name: '');
  late final _name = TextEditingController(text: _old.name);
  late final _tagline = TextEditingController(text: _old.tagline);
  late final _link = TextEditingController(text: _old.linkUrl ?? '');
  late final _from = TextEditingController(text: _old.startsOn == null ? '' : formatDate(_old.startsOn!));
  late final _to = TextEditingController(text: _old.endsOn == null ? '' : formatDate(_old.endsOn!));
  late SponsorLook _look = _old.look;
  // a new one waits for the master to switch it on
  late bool _shown = _old.id != null && _old.shown;
  PickedImage? _picture;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _tagline, _link, _from, _to]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _hasPicture => _picture != null || _old.picturePath != null;

  Sponsor get _current => Sponsor(
        id: _old.id,
        name: _name.text.trim(),
        tagline: _tagline.text.trim(),
        linkUrl: Sponsor.tidyLink(_link.text),
        picturePath: _old.picturePath,
        look: _look,
        startsOn: parseDate(_from.text),
        endsOn: parseDate(_to.text),
        shown: _shown,
        sortOrder: _old.sortOrder,
      );

  /// What stops the save, null when nothing does.
  String? _problem(Sponsor s) {
    if (s.name.isEmpty) return 'Nhập tên nhà tài trợ.';
    if (!_hasPicture) return 'Chọn ảnh banner hoặc logo của nhà tài trợ.';
    if (_link.text.trim().isNotEmpty && s.linkUrl == null) return 'Đường dẫn chưa đúng, ví dụ: https://tenmien.vn';
    if (_from.text.trim().isNotEmpty && s.startsOn == null) return 'Ngày bắt đầu chưa đúng (dd/mm/yyyy).';
    if (_to.text.trim().isNotEmpty && s.endsOn == null) return 'Ngày kết thúc chưa đúng (dd/mm/yyyy).';
    if (s.startsOn != null && s.endsOn != null && s.endsOn!.isBefore(s.startsOn!)) return 'Ngày kết thúc phải sau ngày bắt đầu.';
    return null;
  }

  Future<void> _pick() async {
    final img = await pickImageFile(context, maxWidth: 2400, maxHeight: 2400, kind: PictureKind.background);
    if (img != null && mounted) setState(() => _picture = img);
  }

  Future<void> _save() async {
    final s = _current;
    final problem = _problem(s);
    setState(() => _error = problem);
    if (problem != null) return;
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveSponsor(s, picture: _picture),
      success: 'Đã lưu banner "${s.name}".',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  Widget _chip(String key, String label, bool selected, VoidCallback onPick) => ChoiceChip(
        key: ValueKey(key),
        label: Text(label, style: AppTextStyle.label.copyWith(color: selected ? UIColor.white : UIColor.textLabel)),
        selected: selected,
        showCheckmark: false,
        selectedColor: UIColor.ink,
        backgroundColor: UIColor.white,
        side: const BorderSide(color: UIColor.line),
        onSelected: (_) => setState(onPick),
      );

  void _changed(String _) => setState(() {});

  @override
  Widget build(BuildContext context) {
    final s = _current;
    const gap = SizedBox(height: 14);
    final shownAs = s.name.isEmpty
        ? Sponsor(name: 'Tên thương hiệu', tagline: s.tagline, linkUrl: s.linkUrl, picturePath: s.picturePath, look: s.look)
        : s;
    // the ready-made picture and the small logo carry no words of ours
    final words = _look != SponsorLook.picture && _look != SponsorLook.logo;
    return AppDialog(
      title: widget.sponsor == null ? 'Thêm nhà tài trợ' : 'Sửa nhà tài trợ',
      subtitle: 'Khung xem trước đổi theo ngay khi bạn chọn kiểu và nhập chữ.',
      maxWidth: 860,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          key: const ValueKey('sponsor-preview'),
          padding: const EdgeInsets.all(10),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: UIColor.page, borderRadius: BorderRadius.circular(14)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: SponsorBanner(sponsor: shownAs, picture: _picture, preview: true),
          ),
        ),
        gap,
        Text('Kiểu banner', style: AppTextStyle.label),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final l in SponsorLook.values) _chip('sponsor-look:${l.value}', l.label, l == _look, () => _look = l),
        ]),
        gap,
        Align(
          alignment: Alignment.centerLeft,
          child: AppOutlineButton(
            key: const ValueKey('sponsor-picture'),
            label: _hasPicture ? 'Đổi ảnh' : 'Chọn ảnh *',
            icon: Icons.add_photo_alternate_outlined,
            compact: true,
            onPressed: _saving ? null : _pick,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _look == SponsorLook.picture
              ? 'Ảnh dọc nhãn hàng thiết kế sẵn, khoảng 800 × 1600 px. Ảnh hiện trọn vẹn, không bị cắt.'
              : 'Logo hoặc ảnh sản phẩm, nên dùng ảnh PNG nền trong suốt hoặc nền trắng.',
          style: AppTextStyle.small,
        ),
        gap,
        AppTextField(key: const ValueKey('sponsor-name'), label: 'Tên nhà tài trợ *', controller: _name, maxLength: Sponsor.maxName, onChanged: _changed),
        if (words) ...[
          gap,
          AppTextField(
            key: const ValueKey('sponsor-tagline'),
            label: 'Câu giới thiệu',
            hint: 'VD: Võ phục Karate thi đấu và tập luyện',
            controller: _tagline,
            maxLength: Sponsor.maxTagline,
            maxLines: 3,
            onChanged: _changed,
          ),
        ],
        gap,
        AppTextField(
          key: const ValueKey('sponsor-link'),
          label: 'Trang web, Fanpage hoặc gian hàng',
          hint: 'https://…',
          controller: _link,
          keyboardType: TextInputType.url,
          onChanged: _changed,
        ),
        gap,
        _Dates(from: _from, to: _to),
        const SizedBox(height: 6),
        Text('Hết ngày kết thúc, banner tự ẩn. Để trống nếu không giới hạn.', style: AppTextStyle.small),
        const SizedBox(height: 8),
        Row(children: [
          Switch(
            key: const ValueKey('sponsor-shown'),
            value: _shown,
            activeTrackColor: UIColor.red,
            onChanged: (v) => setState(() => _shown = v),
          ),
          const SizedBox(width: 6),
          Expanded(child: Text('Hiện cho khách xem', style: AppTextStyle.body)),
        ]),
        if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(key: const ValueKey('sponsor-save'), label: 'Lưu', loading: _saving, onPressed: _save),
      ],
    );
  }
}

/// First and last day, side by side when there is room.
class _Dates extends StatelessWidget {
  final TextEditingController from;
  final TextEditingController to;
  const _Dates({required this.from, required this.to});

  @override
  Widget build(BuildContext context) {
    final a = DateField(key: const ValueKey('sponsor-from'), label: 'Từ ngày', controller: from);
    final b = DateField(key: const ValueKey('sponsor-to'), label: 'Đến hết ngày', controller: to);
    return isPhone(context)
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 14), b])
        : Row(children: [Expanded(child: a), const SizedBox(width: 14), Expanded(child: b)]);
  }
}
