/// "Kho ảnh" of a VIP club: its private photos and the space they take.
library;

class ClubPhoto {
  /// Path in the club photos' bucket, `<club>/<id>.<ext>`.
  final String path;
  final int size;
  final DateTime at;

  /// Sent by the signed-in account, which may delete it.
  final bool mine;

  const ClubPhoto({required this.path, required this.size, required this.at, this.mine = false});

  factory ClubPhoto.fromJson(Map<String, dynamic> j) => ClubPhoto(
        path: j['path'] as String,
        size: (j['size'] as num?)?.toInt() ?? 0,
        at: DateTime.parse(j['at'] as String),
        mine: j['mine'] as bool? ?? false,
      );

  /// The small copy shown in the grid.
  String get thumbPath => clubPhotoThumb(path);
}

/// `<club>/<id>.<ext>` → `<club>/thumb/<id>.<ext>`.
String clubPhotoThumb(String path) {
  final slash = path.indexOf('/');
  return '${path.substring(0, slash)}/thumb/${path.substring(slash + 1)}';
}

class ClubPhotoBox {
  /// Limit and use of the VIP account, in bytes: all the clubs of one Trưởng CLB share them.
  final int quota;
  final int used;

  /// This club's photos, newest first.
  final List<ClubPhoto> photos;

  const ClubPhotoBox({required this.quota, required this.used, required this.photos});

  factory ClubPhotoBox.fromJson(Map<String, dynamic> j) => ClubPhotoBox(
        quota: (j['quota'] as num).toInt(),
        used: (j['used'] as num).toInt(),
        photos: [for (final p in j['photos'] as List) ClubPhoto.fromJson((p as Map).cast<String, dynamic>())],
      );

  bool get full => used >= quota;
}
