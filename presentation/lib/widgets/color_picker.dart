import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// What each colour is called, and the sample text its preview shows.
extension FederationColorLabel on FederationColor {
  String get label => switch (this) {
        FederationColor.homeBand => 'Màu dải đầu trang chủ',
        FederationColor.homeBackground => 'Màu nền phần dưới trang chủ',
        _ => 'Màu nền trang $sample',
      };

  String get sample => switch (this) {
        FederationColor.contactPage => 'Liên hệ',
        FederationColor.homeBand => 'LIÊN ĐOÀN KARATE',
        FederationColor.homeBackground => 'Tin tức',
        FederationColor.overviewPage => 'Tổng quan',
        FederationColor.tournamentsPage => 'Giải đấu',
        FederationColor.examsPage => 'Thi thăng đai',
        FederationColor.athletesPage => 'Hồ sơ thành viên',
        FederationColor.documentsPage => 'Văn bản',
        FederationColor.adminPage => 'Quản trị viên',
      };
}

/// Master only: a background colour of the site, picked from presets or typed as #RRGGBB, with a
/// preview of how the text on it will look. Saving or restoring the default calls [onSaved].
class FederationColorEditor extends StatefulWidget {
  final FederationColor which;
  final VoidCallback? onSaved;

  const FederationColorEditor({super.key, required this.which, this.onSaved});

  @override
  State<FederationColorEditor> createState() => _FederationColorEditorState();
}

class _FederationColorEditorState extends State<FederationColorEditor> {
  late final _hex = TextEditingController(text: UIColor.toHex(AppScope.read(context).federationColor(widget.which)));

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
      () => AppScope.read(context).saveFederationColor(widget.which, c),
      success: c == null ? '${widget.which.label}: đã về màu mặc định.' : 'Đã đổi ${widget.which.label.toLowerCase()}.',
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) {
        _draft = null;
        _hex.text = UIColor.toHex(AppScope.read(context).federationColor(widget.which));
      }
    });
    if (ok) widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final saved = state.federationColor(widget.which);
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

    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Wrap(spacing: 10, runSpacing: 10, children: [for (final c in UIColor.backgroundPresets) swatch(c)]),
      const SizedBox(height: 14),
      Wrap(spacing: 14, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        // what the text on this background will look like
        Container(
          width: 220,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: shown, borderRadius: BorderRadius.circular(10), border: Border.all(color: UIColor.fieldLine)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(widget.which.sample, style: AppTextStyle.h2.copyWith(color: dark ? UIColor.onDark : null)),
            Text('Chữ ghi chú', style: AppTextStyle.small.copyWith(color: dark ? UIColor.onDarkMuted : null)),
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
          label: 'Lưu màu',
          icon: Icons.check_rounded,
          loading: _saving,
          onPressed: _saving || typed == null || typed.toARGB32() == saved.toARGB32() ? null : () => _save(typed),
        ),
        if (state.federation.colorOf(widget.which) != null)
          AppOutlineButton(label: 'Về mặc định', danger: true, onPressed: _saving ? null : () => _save(null)),
      ]),
    ]);
  }
}

/// Master only: "Đổi màu" button that opens [FederationColorEditor] in a dialog.
class FederationColorButton extends StatelessWidget {
  final FederationColor which;
  final String label;

  const FederationColorButton({super.key, required this.which, this.label = 'Đổi màu'});

  @override
  Widget build(BuildContext context) => AppOutlineButton(
        label: label,
        icon: Icons.palette_outlined,
        compact: true,
        onPressed: () => showDialog<void>(
          context: context,
          builder: (dialogContext) => AppDialog(
            title: which.label,
            subtitle: 'Chọn màu có sẵn hoặc nhập mã màu bất kỳ (#RRGGBB). Trên nền tối, chữ tự chuyển sang màu trắng.',
            maxWidth: 520,
            body: FederationColorEditor(which: which, onSaved: () => Navigator.of(dialogContext).pop()),
            actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(dialogContext).pop())],
          ),
        ),
      );
}
