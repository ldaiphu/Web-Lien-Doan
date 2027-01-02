import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// Opens a stored paper: a profile file (documents bucket, PDF or picture) or an older
/// founding-decision photo (athlete-files bucket).
Future<void> openProfileFile(BuildContext context, String path, String title) {
  if (!isProfileDocumentPath(path)) return showImageViewer(context, path, title);
  final state = AppScope.read(context);
  return showFilePreview(context, title: title, fileName: path.split('/').last, signedUrl: () => state.profileFileUrl(path));
}

/// A list-sized portrait: a person icon instead of the "3×4" text when there is no photo.
class SmallPortrait extends StatelessWidget {
  final String? path;
  final double width;
  final double height;

  const SmallPortrait({super.key, required this.path, this.width = 36, this.height = 48});

  @override
  Widget build(BuildContext context) => StorageImage(
        path: path,
        width: width,
        height: height,
        fallback: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: UIColor.iconBg,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: UIColor.line),
          ),
          child: Icon(Icons.person_rounded, size: width * 0.62, color: UIColor.iconMuted),
        ),
      );
}

bool _isPicture(String path) => const ['jpg', 'jpeg', 'png', 'webp'].contains(path.split('.').last.toLowerCase());

/// Small thumbnail of a stored paper (a PDF shows as an icon); a tap opens it whole.
class ProfileFileThumb extends StatelessWidget {
  final String? path;
  final String title;
  final double width;
  final double height;

  const ProfileFileThumb({super.key, required this.path, required this.title, this.width = 60, this.height = 84});

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (p == null) return AppImagePlaceholder(width: width, height: height, text: 'Chưa có');
    final Widget face = _isPicture(p)
        ? StorageImage(path: p, width: width, height: height, fit: BoxFit.contain, placeholder: 'Tệp')
        : Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: UIColor.redSoft,
              border: Border.all(color: UIColor.redLine),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.picture_as_pdf_outlined, color: UIColor.red, size: 22),
              const SizedBox(height: 2),
              Text(p.split('.').last.toUpperCase(), style: AppTextStyle.small),
            ]),
          );
    return Tooltip(
      message: 'Xem $title',
      child: InkWell(borderRadius: BorderRadius.circular(5), onTap: () => openProfileFile(context, p, title), child: face),
    );
  }
}

/// Where a profile stands, as a pill (green when verified or filled in).
class ProfileStatePill extends StatelessWidget {
  final ProfileState state;

  const ProfileStatePill(this.state, {super.key});

  @override
  Widget build(BuildContext context) => AppPill(state.label, red: state != ProfileState.approved && state != ProfileState.filled);
}

/// The papers a Trưởng CLB sends with the profile, side by side.
class ProfilePapers extends StatelessWidget {
  final AccountProfile profile;
  final double width;

  const ProfilePapers(this.profile, {super.key, this.width = 64});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 12, runSpacing: 10, children: [
        for (final f in ProfileFile.values)
          SizedBox(
            width: width + 30,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ProfileFileThumb(path: profile.files[f], title: '${f.label} · ${profile.fullName}', width: width, height: width * 1.4),
              const SizedBox(height: 4),
              Text(f.label, style: AppTextStyle.small),
              if (profile.isLost(f)) Text('Báo thất lạc', style: AppTextStyle.small.copyWith(color: UIColor.warning)),
            ]),
          ),
      ]);
}

/// Read-only profile of a club account: portrait, the board-like fields, qualification files and,
/// for a Trưởng CLB, the four papers.
class PersonProfileView extends StatelessWidget {
  final AccountProfile profile;

  /// "Trưởng CLB", "HLV" …, shown under the name.
  final String? role;
  final bool showPapers;

  const PersonProfileView(this.profile, {super.key, this.role, this.showPapers = false});

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final rows = <(String, String?)>[
      ('Năm sinh', p.birthYear?.toString()),
      ('Số điện thoại', p.phone),
      ('Thường trú / tạm trú', p.residence),
      ('Quê quán', p.hometown),
      ('Dân tộc', p.ethnicity),
      ('Tôn giáo', p.religion),
      ('Trình độ văn hóa', p.education),
      ('Nghề nghiệp', p.occupation),
      ('Nơi công tác', p.workplace),
      ('Trình độ chuyên môn', p.qualification),
    ];
    final details = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(p.fullName, style: AppTextStyle.h2),
      if (role != null) Text(role!, style: AppTextStyle.muted),
      const SizedBox(height: 8),
      for (final (label, value) in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$label: ', style: AppTextStyle.label),
            TextSpan(text: value ?? '—', style: AppTextStyle.body),
          ])),
        ),
    ]);
    final portrait = StorageImage(path: p.portraitPath, width: 96, height: 128, placeholder: '3×4');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (isPhone(context)) ...[
        Align(alignment: Alignment.centerLeft, child: portrait),
        const SizedBox(height: 12),
        details,
      ] else
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [portrait, const SizedBox(width: 18), Expanded(child: details)]),
      if (p.qualificationPaths.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('Tệp trình độ chuyên môn', style: AppTextStyle.label),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, path) in p.qualificationPaths.indexed)
            AppOutlineButton(
              label: 'Tệp ${i + 1}',
              icon: Icons.visibility_outlined,
              compact: true,
              onPressed: () => openProfileFile(context, path, 'Trình độ chuyên môn · ${p.fullName}'),
            ),
        ]),
      ],
      if (showPapers) ...[
        const SizedBox(height: 14),
        Text('Giấy tờ gửi liên đoàn', style: AppTextStyle.label),
        const SizedBox(height: 8),
        ProfilePapers(p),
      ],
    ]);
  }
}
