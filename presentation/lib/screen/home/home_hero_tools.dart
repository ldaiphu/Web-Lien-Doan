import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/home/slogan_view.dart';
import 'package:presentation/screen/overview/guide_videos_section.dart' show kGuideVideoAccept, kGuideVideoMaxBytes;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/web_frame.dart';
import 'package:presentation/widgets/color_picker.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/sponsors.dart';
import 'package:ui_kit/ui_kit.dart';

/// Masters' buttons under the home photos: the slogan, the photos, the clip and the band colour.
class HomeMasterTools extends StatelessWidget {
  final WrapAlignment alignment;

  const HomeMasterTools({super.key, this.alignment = WrapAlignment.end});

  @override
  Widget build(BuildContext context) {
    final f = AppScope.of(context).federation;
    final sponsors = AppScope.of(context).sponsors.length;
    return Wrap(spacing: 8, runSpacing: 8, alignment: alignment, children: [
      AppOutlineButton(
        key: const ValueKey('home-slogan-edit'),
        label: 'Sửa slogan',
        icon: Icons.text_fields_rounded,
        compact: true,
        onPressed: () => showSloganDialog(context),
      ),
      AppOutlineButton(
        key: const ValueKey('home-photos-edit'),
        label: f.heroImages.isEmpty ? 'Ảnh trang chủ' : 'Ảnh trang chủ (${f.heroImages.length})',
        icon: Icons.collections_outlined,
        compact: true,
        onPressed: () => showHeroPhotosDialog(context),
      ),
      AppOutlineButton(
        key: const ValueKey('home-clip-edit'),
        label: f.homeClipPath == null ? 'Thêm clip 9:16' : 'Clip 9:16',
        icon: Icons.smart_display_outlined,
        compact: true,
        onPressed: () => showHomeClipDialog(context),
      ),
      AppOutlineButton(
        key: const ValueKey('sponsors-edit'),
        label: sponsors == 0 ? 'Nhà tài trợ' : 'Nhà tài trợ ($sponsors)',
        icon: Icons.handshake_outlined,
        compact: true,
        onPressed: () => showSponsorsDialog(context),
      ),
      const FederationColorButton(which: FederationColor.homeBand),
    ]);
  }
}

// ------------------------------------------------------------------ slogan

Future<void> showSloganDialog(BuildContext context) => showDialog(context: context, builder: (_) => const _SloganDialog());

class _SloganDialog extends StatefulWidget {
  const _SloganDialog();

  @override
  State<_SloganDialog> createState() => _SloganDialogState();
}

class _SloganDialogState extends State<_SloganDialog> {
  late HomeSlogan _s = AppScope.read(context).federation.slogan;
  late final _line1 = TextEditingController(text: _s.line1);
  late final _line2 = TextEditingController(text: _s.line2);
  int _replay = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // the faces show in the font list as soon as they are loaded
    for (final f in SloganFace.values) {
      if (!f.ready) f.load().then((_) => mounted ? setState(() {}) : null);
    }
  }

  @override
  void dispose() {
    _line1.dispose();
    _line2.dispose();
    super.dispose();
  }

  HomeSlogan get _current => _s.copyWith(line1: _line1.text, line2: _line2.text);

  Future<void> _save({bool reset = false}) async {
    final s = _current;
    if (!reset && s.line1.trim().isEmpty && s.line2.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nhập ít nhất một dòng slogan.')));
      return;
    }
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveHomeSlogan(reset ? null : s),
      success: reset ? 'Đã xóa slogan.' : 'Đã lưu slogan.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  Widget _chips<T>(List<T> values, T selected, String Function(T) label, ValueChanged<T> onPick, String keyPrefix) =>
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final v in values)
          ChoiceChip(
            key: ValueKey('$keyPrefix:${label(v)}'),
            label: Text(label(v), style: AppTextStyle.label.copyWith(color: v == selected ? UIColor.white : UIColor.textLabel)),
            selected: v == selected,
            showCheckmark: false,
            selectedColor: UIColor.ink,
            backgroundColor: UIColor.white,
            side: const BorderSide(color: UIColor.line),
            onSelected: (_) => setState(() => onPick(v)),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = _current;
    final band = state.federationColor(FederationColor.homeBand);
    return AppDialog(
      title: 'Slogan trang chủ',
      subtitle: 'Dòng 1 chữ lớn, dòng 2 trên dải đỏ. Thay đổi hiện ngay ở khung xem trước.',
      maxWidth: 760,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // live preview on the band colour
        Container(
          key: const ValueKey('slogan-preview'),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: band, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // sized like the home page: auto fits the width, a chosen size shrinks on a narrow preview
            LayoutBuilder(builder: (context, c) {
              final size = s.size == null ? c.maxWidth / 8.8 : s.size!.toDouble() * math.min(1.0, c.maxWidth / 680);
              return SloganView(slogan: s, size: size.clamp(20.0, 64.0), onDark: UIColor.isDark(band), replay: _replay);
            }),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => setState(() => _replay++),
                icon: Icon(Icons.replay_rounded, size: 16, color: UIColor.isDark(band) ? UIColor.onDarkMuted : UIColor.textMuted),
                label: Text(
                  'Xem lại hiệu ứng',
                  style: AppTextStyle.small.copyWith(color: UIColor.isDark(band) ? UIColor.onDarkMuted : UIColor.textMuted),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        FormRow(children: [
          AppTextField(
            key: const ValueKey('slogan-line1'),
            label: 'Dòng 1',
            controller: _line1,
            maxLength: 80,
            onChanged: (_) => setState(() {}),
          ),
          AppTextField(
            key: const ValueKey('slogan-line2'),
            label: 'Dòng 2 (trên dải đỏ, để trống nếu không dùng)',
            controller: _line2,
            maxLength: 80,
            onChanged: (_) => setState(() {}),
          ),
        ]),
        const SizedBox(height: 14),
        FormRow(children: [
          AppDropdown<SloganFont>(
            key: const ValueKey('slogan-font'),
            label: 'Font chữ',
            value: s.font,
            items: [for (final f in SloganFont.values) (f, f.label)],
            onChanged: (v) => setState(() => _s = _s.copyWith(font: v)),
          ),
          AppDropdown<SloganEffect>(
            key: const ValueKey('slogan-effect'),
            label: 'Hiệu ứng xuất hiện',
            value: s.effect,
            items: [for (final e in SloganEffect.values) (e, e.label)],
            onChanged: (v) => setState(() {
              _s = _s.copyWith(effect: v);
              _replay++;
            }),
          ),
        ]),
        if (s.effect == SloganEffect.marquee && SloganView.lessMotion(context)) ...[
          const SizedBox(height: 6),
          Text(
            key: const ValueKey('slogan-marquee-still'),
            'Máy này đang tắt hiệu ứng động của Windows nên chữ chạy liên tục đứng yên. '
            'Khách tắt hiệu ứng động cũng thấy chữ đứng yên; các hiệu ứng khác vẫn chạy.',
            style: AppTextStyle.small,
          ),
        ],
        const SizedBox(height: 16),
        Text('Cỡ chữ', style: AppTextStyle.label),
        Row(children: [
          Switch(
            key: const ValueKey('slogan-auto-size'),
            value: s.size == null,
            activeTrackColor: UIColor.red,
            onChanged: (auto) => setState(() => _s = _s.copyWith(size: () => auto ? null : 56)),
          ),
          const SizedBox(width: 6),
          Text(s.size == null ? 'Tự động vừa cột' : '${s.size} px', style: AppTextStyle.body),
          if (s.size != null)
            Expanded(
              child: Slider(
                key: const ValueKey('slogan-size'),
                value: s.size!.toDouble(),
                min: HomeSlogan.minSize.toDouble(),
                max: HomeSlogan.maxSize.toDouble(),
                divisions: HomeSlogan.maxSize - HomeSlogan.minSize,
                label: '${s.size}',
                onChanged: (v) => setState(() => _s = _s.copyWith(size: () => v.round())),
              ),
            ),
        ]),
        Text('Trên điện thoại chữ tự thu nhỏ cho vừa màn hình.', style: AppTextStyle.small),
        const SizedBox(height: 16),
        Text('Vị trí so với ảnh', style: AppTextStyle.label),
        const SizedBox(height: 8),
        _chips(SloganPosition.values, s.position, (p) => p.label, (p) => _s = _s.copyWith(position: p), 'slogan-position'),
        const SizedBox(height: 14),
        Text('Canh chữ', style: AppTextStyle.label),
        const SizedBox(height: 8),
        _chips(SloganAlign.values, s.align, (a) => a.label, (a) => _s = _s.copyWith(align: a), 'slogan-align'),
        const SizedBox(height: 10),
        Row(children: [
          Switch(
            value: s.uppercase,
            activeTrackColor: UIColor.red,
            onChanged: (v) => setState(() => _s = _s.copyWith(uppercase: v)),
          ),
          const SizedBox(width: 6),
          Expanded(child: Text('Viết hoa toàn bộ', style: AppTextStyle.body)),
        ]),
      ]),
      actions: [
        AppOutlineButton(key: const ValueKey('slogan-clear'), label: 'Xóa slogan', danger: true, onPressed: _saving ? null : () => _save(reset: true)),
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(key: const ValueKey('slogan-save'), label: 'Lưu', loading: _saving, onPressed: _save),
      ],
    );
  }
}

// ------------------------------------------------------------------ photos

Future<void> showHeroPhotosDialog(BuildContext context) => showDialog(context: context, builder: (_) => const _HeroPhotosDialog());

class _HeroPhotosDialog extends StatefulWidget {
  const _HeroPhotosDialog();

  @override
  State<_HeroPhotosDialog> createState() => _HeroPhotosDialogState();
}

class _HeroPhotosDialogState extends State<_HeroPhotosDialog> {
  /// Saved paths (`String`) and new photos ([PickedImage]) in their order.
  late final List<Object> _items = [...AppScope.read(context).federation.heroImages];
  late bool _autoplay = AppScope.read(context).federation.heroAutoplay;
  bool _saving = false;

  Future<void> _add() async {
    // up to 3600 px wide, sharp on large screens (the bucket takes 5 MB)
    final img = await pickImageFile(context, maxWidth: 3600, maxHeight: 2400, kind: PictureKind.background);
    if (img != null && mounted) setState(() => _items.add(img));
  }

  void _move(int i, int by) => setState(() {
        final item = _items.removeAt(i);
        _items.insert(i + by, item);
      });

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveHeroPhotos(_items, autoplay: _autoplay),
      success: 'Đã lưu ảnh trang chủ.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  Widget _thumb(Object item) {
    final state = AppScope.read(context);
    final image = item is PickedImage
        ? Image.memory(item.bytes, fit: BoxFit.cover)
        : Image.network(state.publicImageUrl(item as String), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox());
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(width: 120, height: 72, child: ColoredBox(color: UIColor.homeBlackSoft, child: image)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final full = _items.length >= kMaxHeroPhotos;
    return AppDialog(
      title: 'Ảnh trang chủ',
      subtitle: 'Ảnh hiện lần lượt, khách lướt ngang để xem. Ảnh đầu tiên quyết định khung ảnh.',
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_items.isEmpty)
          Text('Chưa có ảnh: trang chủ không hiện ảnh.', style: AppTextStyle.muted)
        else
          for (final (i, item) in _items.indexed)
            Container(
              key: ValueKey('hero-photo-row:$i'),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: UIColor.lineSoft))),
              child: Row(children: [
                _thumb(item),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    [
                      'Ảnh ${i + 1}',
                      if (i == 0) 'ảnh đầu tiên',
                      if (item is PickedImage) 'mới, chưa lưu',
                    ].join(' · '),
                    style: AppTextStyle.bodyStrong,
                  ),
                ),
                AppIconButton(icon: Icons.arrow_upward_rounded, tooltip: 'Lên trước', onPressed: i == 0 ? null : () => _move(i, -1)),
                AppIconButton(
                  icon: Icons.arrow_downward_rounded,
                  tooltip: 'Xuống sau',
                  onPressed: i == _items.length - 1 ? null : () => _move(i, 1),
                ),
                AppIconButton(
                  icon: Icons.delete_outline_rounded,
                  tooltip: 'Bỏ ảnh này',
                  onPressed: () => setState(() => _items.removeAt(i)),
                ),
              ]),
            ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: AppOutlineButton(
            key: const ValueKey('hero-photo-add'),
            label: full ? 'Đã đủ $kMaxHeroPhotos ảnh' : 'Thêm ảnh',
            icon: Icons.add_photo_alternate_outlined,
            compact: true,
            onPressed: full || _saving ? null : _add,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Ảnh ngang, nên rộng từ 2400 px: dùng ảnh gốc, ảnh gửi qua Zalo bị nén nên hiện mờ. Tối đa $kMaxHeroPhotos ảnh, mỗi ảnh 5 MB.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 12),
        Row(children: [
          Switch(
            key: const ValueKey('hero-autoplay'),
            value: _autoplay,
            activeTrackColor: UIColor.red,
            onChanged: (v) => setState(() => _autoplay = v),
          ),
          const SizedBox(width: 6),
          Expanded(child: Text('Tự động chuyển ảnh sau $kHeroSeconds giây', style: AppTextStyle.body)),
        ]),
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(key: const ValueKey('hero-photos-save'), label: 'Lưu', loading: _saving, onPressed: _save),
      ],
    );
  }
}

/// Seconds between two home photos (said in the photos dialog).
const int kHeroSeconds = 5;

// ------------------------------------------------------------------ clip

Future<void> showHomeClipDialog(BuildContext context) => showDialog(context: context, builder: (_) => const _HomeClipDialog());

class _HomeClipDialog extends StatefulWidget {
  const _HomeClipDialog();

  @override
  State<_HomeClipDialog> createState() => _HomeClipDialogState();
}

class _HomeClipDialogState extends State<_HomeClipDialog> {
  bool _saving = false;
  String? _error;

  Future<void> _pick() async {
    PickedFile? f;
    try {
      f = await pickFile(accept: kGuideVideoAccept, maxBytes: kGuideVideoMaxBytes);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return;
    }
    if (f == null || !mounted) return;
    if (!RegExp(r'\.(mp4|m4v|webm|mov)$').hasMatch(f.name.toLowerCase())) {
      setState(() => _error = 'Chỉ nhận video MP4, WEBM hoặc MOV.');
      return;
    }
    await _save(f);
  }

  Future<void> _save(PickedFile? file) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveHomeClip(file),
      success: file == null ? 'Đã gỡ clip.' : 'Đã lưu clip.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok && file == null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final url = AppScope.of(context).homeClipUrl;
    return AppDialog(
      title: 'Clip ngắn 9:16',
      subtitle: 'Hiện bên trái ảnh trang chủ, tự phát không tiếng và lặp lại; khách bật tiếng ở nút trên clip.',
      maxWidth: 520,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (url != null)
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(width: 180, height: 320, child: ColoredBox(color: UIColor.boardBlack, child: webClip(url))),
            ),
          )
        else
          Text('Chưa có clip.', style: AppTextStyle.muted),
        const SizedBox(height: 14),
        Text(
          'Video dọc tỉ lệ 9:16 (quay bằng điện thoại cầm dọc), nên dưới 1 phút. MP4, WEBM hoặc MOV, tối đa 50 MB.',
          style: AppTextStyle.small,
        ),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
      ]),
      actions: [
        if (url != null) AppOutlineButton(label: 'Gỡ clip', onPressed: _saving ? null : () => _save(null)),
        AppOutlineButton(label: 'Đóng', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('home-clip-pick'),
          label: _saving ? 'Đang tải clip lên…' : (url == null ? 'Chọn clip' : 'Thay clip'),
          icon: Icons.video_file_outlined,
          loading: _saving,
          onPressed: _pick,
        ),
      ],
    );
  }
}
