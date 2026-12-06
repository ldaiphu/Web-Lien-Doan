import 'dart:ui';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

/// Scrollable page body with responsive padding, the global notice and load errors.
class PageBody extends StatelessWidget {
  final List<Widget> children;

  const PageBody({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pad = contentPadding(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(pad, isWide(context) ? 34 : 20, pad, 60),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (state.notice != null) ...[
              AppNotice(state.notice!, error: state.noticeIsError, onClose: state.clearNotice),
              const SizedBox(height: 18),
            ],
            if (state.loadError != null) ...[
              AppNotice(state.loadError!, error: true),
              const SizedBox(height: 18),
            ],
            ...children,
          ]),
        ),
      ),
    );
  }
}

/// Blurred photo with a centered card asking for a code (club or admin).
class GatePanel extends StatelessWidget {
  final Widget child;

  const GatePanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(children: [
          Positioned.fill(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
              child: Image.asset('assets/images/gate_bg.jpg', fit: BoxFit.cover),
            ),
          ),
          const Positioned.fill(child: ColoredBox(color: UIColor.gateTint)),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 35, horizontal: isPhone(context) ? 12 : 24),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 440),
                padding: const EdgeInsets.all(25),
                decoration: BoxDecoration(
                  color: UIColor.white.withValues(alpha: 0.93),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 42, offset: Offset(0, 14))],
                ),
                child: child,
              ),
            ),
          ),
        ]),
      );
}

/// "Xác nhận câu lạc bộ" form: unlocks the club pages with the club's access code.
class ClubGate extends StatefulWidget {
  final String message;

  const ClubGate({super.key, required this.message});

  @override
  State<ClubGate> createState() => _ClubGateState();
}

class _ClubGateState extends State<ClubGate> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'Vui lòng nhập mã xác nhận.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.read(context).claimClub(_code.text);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => GatePanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Xác nhận câu lạc bộ', style: AppTextStyle.h3.copyWith(fontSize: 17)),
          const SizedBox(height: 8),
          Text(widget.message, style: AppTextStyle.body.copyWith(color: UIColor.textMuted)),
          const SizedBox(height: 14),
          AppTextField(
            label: 'Mã xác nhận',
            controller: _code,
            obscure: true,
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: AppTextStyle.muted.copyWith(color: UIColor.redText)),
          ],
          const SizedBox(height: 14),
          AppButton(label: 'Xác nhận', loading: _busy, onPressed: _submit),
        ]),
      );
}

/// Bar shown on club pages: which club is unlocked, plus "Thoát" (or a club picker for admins).
class ClubBar extends StatelessWidget {
  /// Admins may choose "all clubs" on list pages but must pick one to register.
  final bool allowAllForAdmin;

  const ClubBar({super.key, this.allowAllForAdmin = true});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.isAdmin) {
      return AppPanel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Wrap(spacing: 14, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const Icon(Icons.admin_panel_settings_outlined, size: 18, color: UIColor.iconFg),
          Text('Quản trị viên đang xem:', style: AppTextStyle.bodyStrong),
          SizedBox(
            width: 280,
            child: AppDropdown<String?>(
              value: state.adminClubId,
              hint: allowAllForAdmin ? 'Tất cả câu lạc bộ' : 'Chọn câu lạc bộ',
              items: [
                if (allowAllForAdmin) (null, 'Tất cả câu lạc bộ'),
                for (final c in state.clubs) (c.id, c.name),
              ],
              onChanged: state.selectAdminClub,
            ),
          ),
        ]),
      );
    }
    final club = state.session.club!;
    return AppPanel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          const AppIconBadge(Icons.verified_user_outlined, size: 30),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(club.clubName, style: AppTextStyle.bodyStrong),
              Text('Mã có hiệu lực đến ${formatDateTime(club.expiresAt)}', style: AppTextStyle.small),
            ]),
          ),
        ]),
        AppOutlineButton(
          label: 'Thoát câu lạc bộ',
          icon: Icons.logout_rounded,
          compact: true,
          onPressed: () => AppScope.read(context).releaseClub(),
        ),
      ]),
    );
  }
}

/// Image from the private bucket (signed URL), with a placeholder when missing.
class StorageImage extends StatelessWidget {
  final String? path;
  final double width;
  final double height;
  final BoxFit fit;
  final String placeholder;
  final double radius;

  const StorageImage({
    super.key,
    required this.path,
    required this.width,
    required this.height,
    this.fit = BoxFit.cover,
    this.placeholder = '—',
    this.radius = 5,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final url = path == null ? null : state.imageUrls[path];
    if (path != null && url == null) state.loadImageUrls([path!]);
    if (url == null) return AppImagePlaceholder(width: width, height: height, text: placeholder);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => AppImagePlaceholder(width: width, height: height, text: placeholder),
      ),
    );
  }
}

/// Image chooser with a fixed-ratio preview (3×4 portrait or A4 certificate).
class ImagePickField extends StatelessWidget {
  final String label;
  final String frameText;
  final double width;
  final double height;
  final PickedImage? picked;
  final String? existingPath;
  final ValueChanged<PickedImage> onPicked;
  final VoidCallback onRemove;
  final String? note;

  const ImagePickField({
    super.key,
    required this.label,
    required this.frameText,
    required this.width,
    required this.height,
    required this.picked,
    required this.existingPath,
    required this.onPicked,
    required this.onRemove,
    this.note,
  });

  static const _maxBytes = 5 * 1024 * 1024;

  Future<void> _pick(BuildContext context) async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1400, maxHeight: 1800, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!context.mounted) return;
    if (bytes.length > _maxBytes) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ảnh quá lớn (tối đa 5 MB).')));
      return;
    }
    onPicked(PickedImage(bytes, file.mimeType ?? 'image/jpeg'));
  }

  @override
  Widget build(BuildContext context) {
    final Widget preview;
    if (picked != null) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Image.memory(picked!.bytes, width: width, height: height, fit: BoxFit.cover),
      );
    } else if (existingPath != null) {
      preview = StorageImage(path: existingPath, width: width, height: height, placeholder: frameText);
    } else {
      preview = AppImagePlaceholder(width: width, height: height, text: frameText);
    }
    final hasImage = picked != null || existingPath != null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UIColor.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: AppTextStyle.label),
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
          preview,
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            AppOutlineButton(
              label: hasImage ? 'Chọn ảnh khác' : 'Chọn ảnh',
              icon: Icons.upload_outlined,
              compact: true,
              onPressed: () => _pick(context),
            ),
            if (hasImage) ...[
              const SizedBox(height: 8),
              AppOutlineButton(label: 'Xóa ảnh', icon: Icons.close_rounded, danger: true, compact: true, onPressed: onRemove),
            ],
          ]),
        ]),
        if (note != null) ...[const SizedBox(height: 8), Text(note!, style: AppTextStyle.small)],
      ]),
    );
  }
}

/// Asks for confirmation; returns true when confirmed.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Xóa',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AppDialog(
      title: title,
      maxWidth: 460,
      body: Text(message, style: AppTextStyle.body),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(ctx).pop(false)),
        AppButton(label: confirmLabel, onPressed: () => Navigator.of(ctx).pop(true)),
      ],
    ),
  );
  return ok ?? false;
}

/// Runs [action], showing its error (if any) in a snackbar. Returns true on success.
Future<bool> runWithFeedback(BuildContext context, Future<void> Function() action, {String? success}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text(AppException.from(e).message),
      backgroundColor: UIColor.redText,
    ));
    return false;
  }
}

/// Two-column form row on wide screens, single column on phones.
class FormRow extends StatelessWidget {
  final List<Widget> children;

  const FormRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 520) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 16), children[i]],
          ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 18), Expanded(child: children[i])],
        ]);
      });
}
