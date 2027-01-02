import 'dart:math' as math;
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// Stands in for the browser's file chooser in tests.
@visibleForTesting
Future<List<PickedImage>> Function()? debugPickPhotos;

/// Several pictures at once, made at most 2000 px by the browser while they are read.
Future<List<PickedImage>> _pickPhotos() async {
  if (debugPickPhotos != null) return debugPickPhotos!();
  final files = await ImagePicker().pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
  return [for (final f in files) PickedImage(await f.readAsBytes(), f.mimeType ?? 'image/jpeg')];
}

/// "Kho ảnh" of [clubId]: the space used, the photos, uploading (while VIP with the album runs), downloading and
/// deleting (the Trưởng CLB and masters any photo, HLV and trợ giảng their own).
class ClubPhotosSheet extends StatefulWidget {
  final String clubId;

  const ClubPhotosSheet({super.key, required this.clubId});

  @override
  State<ClubPhotosSheet> createState() => _ClubPhotosSheetState();
}

class _ClubPhotosSheetState extends State<ClubPhotosSheet> {
  ClubPhotoBox? _box;
  Map<String, String> _thumbs = {};
  final _picked = <String>{};
  String? _error;

  /// What is running, e.g. "Đang tải lên 3/12…"; null when idle.
  String? _busy;

  LienDoanRepository get _repo => AppScope.read(context).repo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final repo = _repo;
      final box = await repo.clubPhotos(widget.clubId);
      final thumbs = await repo.clubPhotoUrls([for (final p in box.photos) p.thumbPath]);
      if (!mounted) return;
      setState(() {
        _box = box;
        _thumbs = thumbs;
        _picked.retainAll([for (final p in box.photos) p.path]);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _upload() async {
    final repo = _repo;
    final List<PickedImage> files;
    try {
      files = await _pickPhotos();
    } catch (_) {
      if (mounted) _say('Không đọc được ảnh đã chọn. Hãy dùng ảnh JPG, PNG hoặc WebP.');
      return;
    }
    if (files.isEmpty || !mounted) return;
    var done = 0, unreadable = 0;
    String? stopped;
    for (final (i, f) in files.indexed) {
      setState(() => _busy = 'Đang tải lên ${i + 1}/${files.length}…');
      // let the count show before the picture is worked on
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return;
      final photo = f.bytes.length > 1536 * 1024 ? f.fitted(PictureKind.background) : f;
      if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(photo.mimeType) || photo.bytes.length > 5 * 1024 * 1024) {
        unreadable++;
        continue;
      }
      final thumb = photo.fitted(PictureKind.thumbnail);
      try {
        await repo.uploadClubPhoto(
          widget.clubId,
          photo: PickedFile(photo.bytes, 'photo', photo.mimeType),
          thumb: PickedFile(thumb.bytes, 'thumb', thumb.mimeType),
        );
        done++;
      } catch (e) {
        stopped = AppException.from(e).message;
        break;
      }
      if (!mounted) return;
    }
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    setState(() => _busy = null);
    _say([
      'Đã tải lên $done/${files.length} ảnh.',
      if (unreadable > 0) '$unreadable ảnh không dùng được (cần JPG, PNG hoặc WebP, tối đa 5 MB).',
      ?stopped,
    ].join(' '));
  }

  Future<void> _download() async {
    final repo = _repo;
    final photos = [for (final p in _box!.photos) if (_picked.contains(p.path)) p];
    final files = <String, Uint8List>{};
    await runWithFeedback(context, () async {
      for (final (i, p) in photos.indexed) {
        if (!mounted) return;
        setState(() => _busy = 'Đang tải về ${i + 1}/${photos.length}…');
        files[_fileName(p, i + 1)] = await repo.clubPhotoBytes(p.path);
      }
      if (files.length == 1) {
        downloadBytes(files.values.first, files.keys.first, _mime(photos.first.path));
      } else {
        downloadBytes(zipFiles(files), 'kho-anh-${files.length}-anh.zip', 'application/zip');
      }
    });
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _delete(List<ClubPhoto> photos, {bool all = false}) async {
    final repo = _repo;
    final size = formatBytes(photos.fold<int>(0, (s, p) => s + p.size));
    final ok = await confirmDialog(
      context,
      title: all ? 'Xóa toàn bộ kho ảnh?' : 'Xóa ${photos.length} ảnh?',
      message: '${all ? 'Tất cả ${photos.length} ảnh ($size) của ${AppScope.read(context).clubName(widget.clubId)} sẽ bị xóa. ' : ''}'
          'Ảnh xóa rồi không lấy lại được: hãy tải về trước nếu còn cần.',
      confirmLabel: all ? 'Xóa toàn bộ' : 'Xóa ảnh',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = 'Đang xóa…');
    var gone = 0;
    final done = await runWithFeedback(context, () async => gone = await repo.deleteClubPhotos([for (final p in photos) p.path]));
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    setState(() => _busy = null);
    if (done) _say('Đã xóa $gone ảnh.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final box = _box;
    if (_error != null) {
      return AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppNotice(_error!, error: true),
          const SizedBox(height: 12),
          AppOutlineButton(label: 'Thử lại', icon: Icons.refresh_rounded, onPressed: _load),
        ]),
      );
    }
    if (box == null) {
      return const AppPanel(child: Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())));
    }
    final idle = _busy == null;
    final owner = state.isMaster || state.isClubHead;
    final picked = [for (final p in box.photos) if (_picked.contains(p.path)) p];
    final deletable = picked.isNotEmpty && picked.every((p) => owner || p.mine);

    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 10, children: [
          Text('Kho ảnh câu lạc bộ', style: AppTextStyle.h3),
          if (state.canAddPhotos)
            AppButton(
              key: const ValueKey('club-photos-upload'),
              label: 'Tải ảnh lên',
              icon: Icons.add_photo_alternate_outlined,
              onPressed: idle && !box.full ? _upload : null,
            ),
        ]),
        // VIP running on the plan without the album
        if (state.canOpenManagement && !state.canAddPhotos) ...[
          const SizedBox(height: 10),
          const AppNotice(
            key: ValueKey('club-photos-no-album'),
            'Gói VIP hiện tại không có kho ảnh: ảnh cũ vẫn xem, tải về và xóa được. Cần tải thêm ảnh thì đăng ký Gói 2.',
          ),
        ],
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: math.min(1, box.used / math.max(1, box.quota)),
            minHeight: 8,
            color: UIColor.red,
            backgroundColor: UIColor.iconBg,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Đã dùng ${formatBytes(box.used)} / ${formatBytes(box.quota)} · ${box.photos.length} ảnh',
          key: const ValueKey('club-photos-used'),
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 4),
        Text(
          'Ảnh riêng của câu lạc bộ, khách vào web và câu lạc bộ khác không xem được. '
          'Dung lượng tính chung cho các câu lạc bộ của cùng một Trưởng CLB.',
          style: AppTextStyle.small,
        ),
        if (box.full && state.canAddPhotos) ...[
          const SizedBox(height: 10),
          const AppNotice('Kho ảnh đã đầy. Tải về rồi xóa bớt ảnh cũ để tải thêm.', error: true),
        ],
        if (_busy != null) ...[
          const SizedBox(height: 12),
          AppNotice(_busy!, key: const ValueKey('club-photos-busy')),
        ],
        const SizedBox(height: 16),
        if (box.photos.isEmpty)
          const AppEmptyState(icon: Icons.photo_library_outlined, title: 'Chưa có ảnh', message: 'Ảnh câu lạc bộ lưu sẽ hiện ở đây.')
        else ...[
          Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            AppOutlineButton(
              key: const ValueKey('club-photos-all'),
              label: picked.length == box.photos.length ? 'Bỏ chọn' : 'Chọn tất cả',
              icon: Icons.done_all_rounded,
              onPressed: !idle
                  ? null
                  : () => setState(() => picked.length == box.photos.length ? _picked.clear() : _picked.addAll([for (final p in box.photos) p.path])),
            ),
            if (picked.isNotEmpty) ...[
              AppOutlineButton(
                key: const ValueKey('club-photos-download'),
                label: 'Tải về ${picked.length} ảnh',
                icon: Icons.download_rounded,
                onPressed: idle ? _download : null,
              ),
              if (deletable)
                AppOutlineButton(
                  key: const ValueKey('club-photos-delete'),
                  label: 'Xóa ${picked.length} ảnh',
                  icon: Icons.delete_outline_rounded,
                  onPressed: idle ? () => _delete(picked) : null,
                )
              else
                Text('HLV và trợ giảng chỉ xóa được ảnh mình tải lên.', style: AppTextStyle.small),
            ],
          ]),
          const SizedBox(height: 12),
          PagedItems<ClubPhoto>(
            id: 'club-photos',
            unit: 'ảnh',
            items: box.photos,
            perPage: 24,
            builder: (shown) => LayoutBuilder(builder: (context, c) {
              final columns = math.max(2, (c.maxWidth / 170).floor());
              final side = (c.maxWidth - 8 * (columns - 1)) / columns;
              return Wrap(spacing: 8, runSpacing: 8, children: [for (final p in shown) _tile(p, side)]);
            }),
          ),
          // for a club that will not renew its VIP
          if (owner) ...[
            const SizedBox(height: 18),
            const Divider(height: 1, color: UIColor.line),
            const SizedBox(height: 14),
            Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              AppOutlineButton(
                key: const ValueKey('club-photos-clear'),
                label: 'Xóa toàn bộ ảnh',
                icon: Icons.delete_sweep_outlined,
                onPressed: idle ? () => _delete(box.photos, all: true) : null,
              ),
              Text('Dùng khi câu lạc bộ không gia hạn VIP nữa.', style: AppTextStyle.small),
            ]),
          ],
        ],
      ]),
    );
  }

  Widget _tile(ClubPhoto p, double side) {
    final url = _thumbs[p.thumbPath];
    const missing = ColoredBox(color: UIColor.iconBg, child: Center(child: Icon(Icons.image_outlined, color: UIColor.iconMuted)));
    return SizedBox(
      key: ValueKey('club-photo:${p.path}'),
      width: side,
      height: side,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(fit: StackFit.expand, children: [
          url == null ? missing : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => missing),
          Material(
            color: UIColor.transparent,
            child: InkWell(
              onTap: () => showDialog<void>(context: context, builder: (_) => _PhotoViewer(photos: _box!.photos, start: _box!.photos.indexOf(p))),
              child: Semantics(button: true, label: 'Xem ảnh ${formatDateTime(p.at.toLocal())}'),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: Material(
              color: UIColor.white,
              borderRadius: BorderRadius.circular(6),
              child: Checkbox(
                key: ValueKey('club-photo-pick:${p.path}'),
                semanticLabel: 'Chọn ảnh',
                value: _picked.contains(p.path),
                onChanged: _busy != null ? null : (v) => setState(() => v == true ? _picked.add(p.path) : _picked.remove(p.path)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

String _ext(String path) => path.substring(path.lastIndexOf('.') + 1);
String _mime(String path) => switch (_ext(path)) { 'png' => 'image/png', 'webp' => 'image/webp', _ => 'image/jpeg' };

/// "anh-20261229-01.jpg".
String _fileName(ClubPhoto p, int n) {
  final d = p.at.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return 'anh-${d.year}${two(d.month)}${two(d.day)}-${two(n)}.${_ext(p.path)}';
}

/// One photo large, with the previous and next ones.
class _PhotoViewer extends StatefulWidget {
  final List<ClubPhoto> photos;
  final int start;

  const _PhotoViewer({required this.photos, required this.start});

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late int _at = widget.start;
  final _urls = <String, String>{};

  @override
  void initState() {
    super.initState();
    _open(_at);
  }

  void _show(int at) {
    setState(() => _at = at);
    _open(at);
  }

  Future<void> _open(int at) async {
    final path = widget.photos[at].path;
    if (_urls.containsKey(path)) return;
    try {
      final urls = await AppScope.read(context).repo.clubPhotoUrls([path]);
      if (mounted) setState(() => _urls[path] = urls[path] ?? '');
    } catch (_) {
      if (mounted) setState(() => _urls[path] = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photos[_at];
    final url = _urls[p.path];
    const failed = Center(child: Icon(Icons.broken_image_outlined, size: 40, color: UIColor.iconMuted));
    return AppDialog(
      key: const ValueKey('club-photo-viewer'),
      title: 'Ảnh ${_at + 1}/${widget.photos.length}',
      subtitle: '${formatDateTime(p.at.toLocal())} · ${formatBytes(p.size)}',
      maxWidth: 900,
      body: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.55,
        child: url == null
            ? const Center(child: CircularProgressIndicator())
            : url.isEmpty
                ? failed
                : Image.network(url, key: ValueKey(p.path), fit: BoxFit.contain, errorBuilder: (_, _, _) => failed),
      ),
      actions: [
        AppIconButton(
          key: const ValueKey('club-photo-prev'),
          icon: Icons.chevron_left_rounded,
          tooltip: 'Ảnh trước',
          onPressed: _at == 0 ? null : () => _show(_at - 1),
        ),
        AppIconButton(
          key: const ValueKey('club-photo-next'),
          icon: Icons.chevron_right_rounded,
          tooltip: 'Ảnh sau',
          onPressed: _at == widget.photos.length - 1 ? null : () => _show(_at + 1),
        ),
        AppOutlineButton(
          label: 'Tải về',
          icon: Icons.download_rounded,
          onPressed: () {
            final repo = AppScope.read(context).repo;
            runWithFeedback(context, () async => downloadBytes(await repo.clubPhotoBytes(p.path), _fileName(p, 1), _mime(p.path)));
          },
        ),
        AppButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
