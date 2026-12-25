import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/home/home_hero_tools.dart' show showHeroPhotosDialog;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/default_art.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/color_picker.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/default_art_picker.dart';
import 'package:ui_kit/ui_kit.dart';

/// Master only: the federation logo, the home photo, the board background and the
/// business Zalo number the federation sends its notices from.
class AppearanceAdmin extends StatelessWidget {
  const AppearanceAdmin({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final f = state.federation;
    Widget preview(String? path, {String? fallbackAsset, double width = 220, double height = 124, bool round = false}) {
      // no picture and no built-in one: an empty frame
      final fallback = fallbackAsset == null
          ? SizedBox(width: width, height: height, child: Center(child: Text('Chưa có ảnh', style: AppTextStyle.small)))
          : Image.asset(fallbackAsset, width: width, height: height, fit: round ? BoxFit.contain : BoxFit.cover);
      final image = path == null
          ? fallback
          : Image.network(
              state.publicImageUrl(path),
              width: width,
              height: height,
              fit: round ? BoxFit.contain : BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            );
      return Container(
        decoration: BoxDecoration(
          color: UIColor.white,
          border: Border.all(color: UIColor.fieldLine),
          borderRadius: BorderRadius.circular(round ? width : 10),
        ),
        padding: EdgeInsets.all(round ? 1 : 3),
        child: ClipRRect(borderRadius: BorderRadius.circular(round ? width : 8), child: image),
      );
    }

    Widget item(String title, String note, Widget image, Widget button) => AppPanel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: AppTextStyle.h3),
            const SizedBox(height: 4),
            Text(note, style: AppTextStyle.small),
            const SizedBox(height: 12),
            image,
            const SizedBox(height: 12),
            button,
          ]),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const AppSectionHeader(
        title: 'Giao diện',
        note: 'Logo hiển thị ở thanh bên, trang chủ, trang xác nhận và thẻ VĐV; ảnh nền trang chủ và nền Ban chấp hành.',
      ),
      const SizedBox(height: 14),
      ResponsiveGrid(columns: isPhone(context) ? 1 : 3, children: [
        item(
          'Logo liên đoàn',
          'Ảnh vuông, nền trong suốt hoặc trắng (PNG).',
          Center(child: preview(f.logoPath, fallbackAsset: FederationLogo.asset, width: 124, height: 124, round: true)),
          const BackgroundImageButton(which: FederationImage.logo, label: 'Đổi logo'),
        ),
        item(
          f.heroImages.length > 1 ? 'Ảnh trang chủ (${f.heroImages.length} ảnh)' : 'Ảnh trang chủ',
          'Ảnh ngang, nên rộng từ 2400 px: dùng ảnh gốc, ảnh gửi qua Zalo bị nén nên hiện mờ. Nhiều ảnh thì lướt ngang.',
          preview(f.heroImages.firstOrNull),
          AppOutlineButton(
            label: 'Sửa ảnh trang chủ',
            icon: Icons.collections_outlined,
            compact: true,
            onPressed: () => showHeroPhotosDialog(context),
          ),
        ),
        item(
          'Nền Ban chấp hành',
          'Ảnh ngang ở trang Tổng quan; được phủ màu tối để thông tin dễ đọc.',
          f.boardBgPath == null
              ? Container(
                  width: 220,
                  height: 124,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: const LinearGradient(colors: [UIColor.sidebar, UIColor.sidebarActive, UIColor.ink]),
                  ),
                  alignment: Alignment.center,
                  child: Text('Nền mặc định', style: AppTextStyle.small.copyWith(color: UIColor.white)),
                )
              : preview(f.boardBgPath, fallbackAsset: 'assets/images/gate_bg.jpg'),
          const BackgroundImageButton(which: FederationImage.boardBackground, label: 'Đổi ảnh nền'),
        ),
      ]),
      const SizedBox(height: 24),
      const _GateBackground(),
      const SizedBox(height: 24),
      const _PortraitShrinkPanel(),
      const SizedBox(height: 24),
      const _SiteColors(),
      const SizedBox(height: 24),
      const _ZaloBusiness(),
    ]);
  }
}

/// The built-in picture behind the sign-in panel (request of 2026-12-22, masters pick it).
class _GateBackground extends StatelessWidget {
  const _GateBackground();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AppPanel(
      child: DefaultArtPicker(
        key: const ValueKey('gate-art-picker'),
        title: 'Nền trang đăng nhập',
        note: 'Ảnh phía sau khung đăng nhập, đăng ký và quên mật khẩu (được làm mờ). Bấm một ảnh để dùng ngay.',
        items: kGateArt,
        selected: state.federation.gateBackground,
        keyPrefix: 'gate-art',
        thumbWidth: 160,
        thumbHeight: 90,
        onChanged: (k) => runWithFeedback(
          context,
          () => state.saveGateBackground(k == kGateArt.first.key ? null : k),
          success: 'Đã đổi nền trang đăng nhập.',
        ),
      ),
    );
  }
}

/// "Thu nhỏ ảnh chân dung" (2026-12-25): member portraits sent before pictures were fitted on upload
/// are often 1–2 MB; this fits each to 900 × 1200 so lists and cards load faster.
class _PortraitShrinkPanel extends StatefulWidget {
  const _PortraitShrinkPanel();

  @override
  State<_PortraitShrinkPanel> createState() => _PortraitShrinkPanelState();
}

class _PortraitShrinkPanelState extends State<_PortraitShrinkPanel> {
  PortraitShrink? _progress;
  bool _running = false;
  bool _stop = false;

  static String _mb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';

  Future<void> _run() async {
    final state = AppScope.of(context);
    final n = state.shrinkablePortraits.length;
    final ok = await confirmDialog(
      context,
      title: 'Thu nhỏ ảnh chân dung?',
      message: 'Web sẽ xem lần lượt $n ảnh chân dung trong hồ sơ thành viên. Ảnh nào nặng sẽ được thu về '
          '900 × 1200 điểm ảnh (vẫn đủ nét để in thẻ A6) và lưu thành ảnh mới cho hồ sơ đó. Ảnh cũ vẫn giữ '
          'trong kho cho các đăng ký, thẻ và giấy chứng nhận đã làm. Giữ trang này mở cho tới khi xong.',
      confirmLabel: 'Bắt đầu',
    );
    if (!ok || !mounted) return;
    setState(() {
      _running = true;
      _stop = false;
      _progress = PortraitShrink(total: n);
    });
    try {
      final r = await state.shrinkPortraits(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        stop: () => _stop,
      );
      if (mounted) setState(() => _progress = r);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = _progress;
    return AppPanel(
      key: const ValueKey('portrait-shrink'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Thu nhỏ ảnh chân dung', style: AppTextStyle.h3),
        const SizedBox(height: 4),
        Text(
          'Ảnh tải lên từ nay được thu nhỏ sẵn. Nút này làm nhẹ các ảnh chân dung đã có '
          '(${state.shrinkablePortraits.length} ảnh), để danh sách thành viên và thẻ mở nhanh hơn trên điện thoại.',
          style: AppTextStyle.small,
        ),
        if (p != null) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(
            key: const ValueKey('portrait-shrink-progress'),
            value: p.total == 0 ? 1 : p.done / p.total,
            color: UIColor.red,
            backgroundColor: UIColor.iconBg,
          ),
          const SizedBox(height: 8),
          Text(
            key: const ValueKey('portrait-shrink-summary'),
            [
              'Đã xem ${p.done}/${p.total} ảnh',
              if (p.shrunk > 0) 'thu nhỏ ${p.shrunk} ảnh (${_mb(p.bytesBefore)} → ${_mb(p.bytesAfter)})',
              if (p.light > 0) '${p.light} ảnh đã nhẹ sẵn',
              if (p.failed > 0) '${p.failed} ảnh không đọc được',
            ].join(', ') +
                (_running ? '…' : '.'),
            style: AppTextStyle.small,
          ),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppButton(
            key: const ValueKey('portrait-shrink-run'),
            label: _running ? 'Đang thu nhỏ…' : 'Thu nhỏ ảnh chân dung',
            icon: Icons.photo_size_select_large_outlined,
            loading: _running,
            onPressed: _running || state.shrinkablePortraits.isEmpty ? null : _run,
          ),
          if (_running)
            AppOutlineButton(
              key: const ValueKey('portrait-shrink-stop'),
              label: _stop ? 'Đang dừng…' : 'Dừng',
              compact: true,
              onPressed: _stop ? null : () => setState(() => _stop = true),
            ),
        ]),
      ]),
    );
  }
}

/// Background colours of the site: the "Liên hệ" page and the two parts of the home page.
class _SiteColors extends StatelessWidget {
  const _SiteColors();

  @override
  Widget build(BuildContext context) => AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Màu nền', style: AppTextStyle.h3),
          const SizedBox(height: 4),
          Text(
            'Mỗi trang có màu nền riêng: chọn màu có sẵn hoặc nhập mã màu bất kỳ (#RRGGBB). Trên nền tối, tiêu đề và ghi chú '
            'tự chuyển sang chữ trắng. Các màu này cũng đổi được bằng nút "Đổi màu nền" ở đầu mỗi trang.',
            style: AppTextStyle.small,
          ),
          const SizedBox(height: 8),
          for (final which in FederationColor.values) _SiteColorRow(which: which),
        ]),
      );
}

/// One colour of the site: a swatch of the colour now in use, its name and its "Đổi màu" button.
class _SiteColorRow extends StatelessWidget {
  final FederationColor which;

  const _SiteColorRow({required this.which});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final color = state.federationColor(which);
    final custom = state.federation.colorOf(which) != null;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.lineSoft))),
      child: Row(children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: UIColor.fieldLine)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(which.label, style: AppTextStyle.label),
            Text(custom ? UIColor.toHex(color) : 'Màu mặc định', style: AppTextStyle.small),
          ]),
        ),
        const SizedBox(width: 8),
        FederationColorButton(which: which),
      ]),
    );
  }
}

/// The federation's business Zalo (Zalo OA) and the staff Zalo numbers it reaches.
class _ZaloBusiness extends StatelessWidget {
  const _ZaloBusiness();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final number = state.federation.zaloBusiness;
    final url = federationZaloUrl(number);
    final staff = state.staffMembers.where((s) => s.role != StaffRole.master && s.zalo != null).length;
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const AppIconBadge(Icons.chat_outlined, red: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Zalo doanh nghiệp', style: AppTextStyle.h3),
              Text(
                number == null ? 'Chưa có số Zalo doanh nghiệp.' : 'Số đang dùng: $number',
                style: AppTextStyle.body,
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Text(
          'Số Zalo doanh nghiệp (Zalo OA) dùng để gửi thông báo của liên đoàn. Số Zalo của từng tài khoản quản trị '
          'nhập ở "Tài khoản quản trị" ($staff tài khoản đã có số).',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppButton(
            label: number == null ? 'Thêm số Zalo doanh nghiệp' : 'Sửa số Zalo doanh nghiệp',
            icon: Icons.add_call,
            onPressed: () => showZaloBusinessDialog(context),
          ),
          if (url != null) AppOutlineButton(label: 'Mở Zalo', icon: Icons.open_in_new_rounded, onPressed: () => openUrl(url)),
        ]),
      ]),
    );
  }
}

Future<void> showZaloBusinessDialog(BuildContext context) => showDialog(context: context, builder: (_) => const _ZaloDialog());

class _ZaloDialog extends StatefulWidget {
  const _ZaloDialog();

  @override
  State<_ZaloDialog> createState() => _ZaloDialogState();
}

class _ZaloDialogState extends State<_ZaloDialog> {
  final _form = GlobalKey<FormState>();
  late final _number = TextEditingController(text: AppScope.read(context).federation.zaloBusiness);
  bool _saving = false;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _save({bool clear = false}) async {
    if (!clear && !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveZaloBusiness(clear ? null : _number.text),
      success: clear ? 'Đã xóa số Zalo doanh nghiệp.' : 'Đã lưu số Zalo doanh nghiệp.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Số Zalo doanh nghiệp',
        subtitle: 'Số điện thoại hoặc đường dẫn zalo.me của Zalo OA liên đoàn.',
        maxWidth: 460,
        body: Form(
          key: _form,
          child: AppTextField(
            label: 'Số Zalo / đường dẫn *',
            controller: _number,
            maxLength: 60,
            keyboardType: TextInputType.phone,
            hint: 'Ví dụ: 0912 345 678',
            validator: (v) {
              final t = v?.trim() ?? '';
              if (t.isEmpty) return 'Vui lòng nhập số Zalo.';
              return federationZaloUrl(t) == null ? 'Số hoặc đường dẫn Zalo chưa đúng.' : null;
            },
          ),
        ),
        actions: [
          if (AppScope.of(context).federation.zaloBusiness != null)
            AppOutlineButton(label: 'Xóa số', danger: true, onPressed: _saving ? null : () => _save(clear: true)),
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(label: 'Lưu', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
        ],
      );
}
