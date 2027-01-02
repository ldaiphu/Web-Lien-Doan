import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/widgets/common.dart' show shownSize;
import 'package:ui_kit/ui_kit.dart';

/// A club's round logo (public-media [path], or [bytes] picked in a form and not saved yet);
/// without one, the club's initials, or [fallback] when given.
class ClubLogo extends StatelessWidget {
  final String name;
  final String? path;
  final Uint8List? bytes;
  final double size;
  final Widget? fallback;

  const ClubLogo({super.key, required this.name, this.path, this.bytes, this.size = 46, this.fallback});

  @override
  Widget build(BuildContext context) {
    final initials = fallback ??
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: UIColor.redSoft, borderRadius: BorderRadius.circular(size * 0.28)),
          child: Text(clubInitials(name), style: (size >= 72 ? AppTextStyle.h2 : AppTextStyle.h3).copyWith(color: UIColor.red)),
        );
    final url = path == null ? null : AppScope.of(context).publicImageUrl(path!);
    if (bytes == null && url == null) return initials;
    final image = bytes != null
        ? Image.memory(bytes!, fit: BoxFit.cover)
        : Image(image: shownSize(context, NetworkImage(url!), size, size), fit: BoxFit.cover, errorBuilder: (_, _, _) => initials);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: UIColor.white, border: Border.all(color: UIColor.line)),
      child: ClipOval(child: image),
    );
  }
}
