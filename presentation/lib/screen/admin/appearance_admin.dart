import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Master only: the federation logo, the home photo, the board background and the
/// business Zalo number the federation sends its notices from.
class AppearanceAdmin extends StatelessWidget {
  const AppearanceAdmin({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final f = state.federation;
    Widget preview(String? path, {required String fallbackAsset, double width = 220, double height = 124, bool round = false}) {
      final fallback = Image.asset(fallbackAsset, width: width, height: height, fit: round ? BoxFit.contain : BoxFit.cover);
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
        padding: const EdgeInsets.all(3),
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
          'Ảnh nền trang chủ',
          'Ảnh ngang, tối thiểu 1600 px chiều rộng.',
          preview(f.heroPath, fallbackAsset: 'assets/images/home_hero.jpg'),
          const BackgroundImageButton(which: FederationImage.hero, label: 'Đổi ảnh nền'),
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
      const _ContactPageColor(),
      const SizedBox(height: 24),
      const _ZaloBusiness(),
    ]);
  }
}

/// Background colour of the "Liên hệ" page: a preset or any #RRGGBB the master types.
class _ContactPageColor extends StatefulWidget {
  const _ContactPageColor();

  @override
  State<_ContactPageColor> createState() => _ContactPageColorState();
}

class _ContactPageColorState extends State<_ContactPageColor> {
  late final _hex = TextEditingController(text: UIColor.toHex(AppScope.read(context).contactPageColor));

  /// Colour being tried, not saved yet (null: the saved one).
  Color? _draft;
  bool _saving = false;

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _try(Color c) => setState(() {
        _draft = c;
        _hex.text = UIColor.toHex(c);
      });

  Future<void> _save(Color? c) async {
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveContactPageColor(c),
      success: c == null ? 'Trang Liên hệ đã về màu nền mặc định.' : 'Đã đổi màu nền trang Liên hệ.',
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) {
        _draft = null;
        _hex.text = UIColor.toHex(AppScope.read(context).contactPageColor);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final saved = state.contactPageColor;
    final shown = _draft ?? saved;
    final dark = UIColor.isDark(shown);
    final typed = UIColor.fromHex(_hex.text);

    Widget swatch(Color c) {
      final selected = c.toARGB32() == shown.toARGB32();
      return Tooltip(
        message: UIColor.toHex(c),
        child: InkWell(
          onTap: () => _try(c),
          customBorder: const CircleBorder(),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: c,
              shape: BoxShape.circle,
              border: Border.all(color: selected ? UIColor.red : UIColor.fieldLine, width: selected ? 3 : 1),
            ),
          ),
        ),
      );
    }

    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Màu nền trang Liên hệ', style: AppTextStyle.h3),
        const SizedBox(height: 4),
        Text(
          'Chọn một màu có sẵn hoặc nhập mã màu bất kỳ (#RRGGBB). Trên nền tối, tiêu đề và ghi chú của trang tự chuyển sang chữ trắng.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, children: [for (final c in UIColor.contactPresets) swatch(c)]),
        const SizedBox(height: 14),
        Wrap(spacing: 14, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          // what the page title will look like
          Container(
            width: 220,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: shown, borderRadius: BorderRadius.circular(10), border: Border.all(color: UIColor.fieldLine)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Liên hệ', style: AppTextStyle.h2.copyWith(color: dark ? UIColor.onDark : null)),
              Text('Danh bạ câu lạc bộ', style: AppTextStyle.small.copyWith(color: dark ? UIColor.onDarkMuted : null)),
            ]),
          ),
          SizedBox(
            width: 160,
            child: AppTextField(
              controller: _hex,
              maxLength: 7,
              hint: '#1D3A40',
              onChanged: (v) {
                final c = UIColor.fromHex(v);
                setState(() => _draft = c ?? _draft);
              },
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppButton(
            label: 'Lưu màu nền',
            icon: Icons.check_rounded,
            loading: _saving,
            onPressed: _saving || typed == null || typed.toARGB32() == saved.toARGB32() ? null : () => _save(typed),
          ),
          if (state.federation.contactBgColor != null)
            AppOutlineButton(label: 'Về mặc định', danger: true, onPressed: _saving ? null : () => _save(null)),
        ]),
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
