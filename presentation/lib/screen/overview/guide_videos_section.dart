import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/utils/web_frame.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Largest guide file, the limit of the `guide-videos` bucket. Longer videos go on YouTube or
/// Google Drive and are added as a link.
const int kGuideVideoMaxBytes = 50 * 1024 * 1024;
const String kGuideVideoAccept = '.mp4,.m4v,.webm,.mov,video/mp4,video/webm,video/quicktime';

/// What the guide dialog takes: a PDF document or a video.
const String kGuideFileAccept = '.pdf,application/pdf,$kGuideVideoAccept';

/// "Tài liệu hướng dẫn sử dụng website" on "Tổng quan", below "Hồ sơ pháp lý": PDF documents and videos
/// (until 2026-12-24 "Video hướng dẫn"). Everyone opens them; masters add, edit and delete them. The
/// home page's button opens "Tổng quan" scrolled to here.
class GuideVideosSection extends StatefulWidget {
  const GuideVideosSection({super.key});

  @override
  State<GuideVideosSection> createState() => _GuideVideosSectionState();
}

class _GuideVideosSectionState extends State<GuideVideosSection> {
  final _header = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.takeScrollTarget(AppState.guideVideosSection)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _header.currentContext;
        // the header (short) is aligned a little below the top, so it never ends under the top bar
        if (mounted && target != null) {
          Scrollable.ensureVisible(target, alignment: 0.06, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
        }
      });
    }
    final videos = state.guideVideosAt(GuideVideoPlacement.overview);
    final manage = state.canManageGuideVideos;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSectionHeader(
        key: _header,
        title: 'Tài liệu hướng dẫn sử dụng website',
        note: 'Tài liệu PDF và video: đăng ký tài khoản, nhập hồ sơ thành viên, thi thăng đai, đăng ký thi đấu và các thao tác thường dùng.',
        trailing: manage
            ? AppButton(
                key: const ValueKey('guide-video-add'),
                label: 'Thêm tài liệu',
                icon: Icons.note_add_outlined,
                onPressed: () => showGuideVideoDialog(context, null),
              )
            : null,
      ),
      const SizedBox(height: 16),
      if (videos.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.menu_book_outlined,
            title: 'Đang cập nhật',
            message: 'Tài liệu hướng dẫn sử dụng website sẽ được đăng tại đây.',
          ),
        )
      else
        AppPanel(padding: EdgeInsets.zero, child: GuideVideoRows(videos: videos, manage: manage)),
    ]);
  }
}

/// Where a guide comes from, for the line under its title.
String _sourceOf(GuideVideo v) {
  if (v.isFile) return v.fileName ?? (v.isPdf ? 'Tệp PDF' : 'Tệp video');
  final url = v.videoUrl ?? '';
  if (GuideVideo.youtubeId(url) != null) return 'YouTube';
  if (GuideVideo.driveFileId(url) != null) return 'Google Drive';
  final host = Uri.tryParse(url)?.host ?? '';
  return host.isEmpty ? 'Liên kết' : host.replaceFirst(RegExp(r'^www\.'), '');
}

/// Guides one row each: a click opens the PDF or plays the video; masters also edit and delete.
class GuideVideoRows extends StatelessWidget {
  final List<GuideVideo> videos;
  final bool manage;

  const GuideVideoRows({super.key, required this.videos, required this.manage});

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (i, v) in videos.indexed) _VideoRow(video: v, first: i == 0, manage: manage),
      ]);
}

class _VideoRow extends StatelessWidget {
  final GuideVideo video;
  final bool first;
  final bool manage;

  const _VideoRow({required this.video, required this.first, required this.manage});

  @override
  Widget build(BuildContext context) {
    final v = video;
    return InkWell(
      key: ValueKey('guide-video:${v.id}'),
      onTap: () => showGuideVideo(context, v),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: UIColor.line))),
        child: Row(children: [
          AppIconBadge(v.isPdf ? Icons.picture_as_pdf_outlined : Icons.play_arrow_rounded, red: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v.title, style: AppTextStyle.bodyStrong),
              if (v.note != null) Text(v.note!, style: AppTextStyle.small),
              Text('${_sourceOf(v)} · ${formatDate(v.createdAt)}', style: AppTextStyle.small),
            ]),
          ),
          AppIconButton(
            icon: v.isPdf ? Icons.open_in_new_rounded : Icons.play_circle_outline_rounded,
            tooltip: v.isPdf ? 'Mở tài liệu' : 'Xem video',
            onPressed: () => showGuideVideo(context, v),
          ),
          if (manage) ...[
            AppIconButton(icon: Icons.edit_outlined, tooltip: 'Sửa', onPressed: () => showGuideVideoDialog(context, v)),
            AppIconButton(
              icon: Icons.delete_outline_rounded,
              tooltip: 'Xóa',
              onPressed: () async {
                final ok = await confirmDialog(
                  context,
                  title: 'Xóa tài liệu?',
                  message: v.isFile ? 'Xóa "${v.title}" và tệp đã tải lên.' : 'Xóa "${v.title}" khỏi danh sách.',
                );
                if (ok && context.mounted) {
                  await runWithFeedback(context, () => AppScope.read(context).deleteGuideVideo(v), success: 'Đã xóa tài liệu.');
                }
              },
            ),
          ],
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ units outside the federation

/// "Tài liệu hướng dẫn cho đơn vị ngoài liên đoàn" on "Giải đấu": how a unit outside the federation
/// creates its tournament account, enters its profiles and registers. A single guide opens at once;
/// masters always get the list, where they add, edit and delete them.
Future<void> showGuestGuideVideos(BuildContext context) {
  final state = AppScope.read(context);
  final videos = state.guideVideosAt(GuideVideoPlacement.tournamentGuest);
  if (videos.length == 1 && !state.canManageGuideVideos) return showGuideVideo(context, videos.single);
  return showDialog(context: context, builder: (_) => const _GuestVideosDialog());
}

class _GuestVideosDialog extends StatelessWidget {
  const _GuestVideosDialog();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final videos = state.guideVideosAt(GuideVideoPlacement.tournamentGuest);
    final manage = state.canManageGuideVideos;
    return AppDialog(
      title: 'Tài liệu hướng dẫn cho đơn vị ngoài liên đoàn',
      subtitle: 'Đơn vị ngoài liên đoàn tự tạo tài khoản giải đấu, nhập hồ sơ thành viên và đăng ký thi đấu một giải.',
      maxWidth: 720,
      body: videos.isEmpty
          ? AppEmptyState(
              icon: Icons.menu_book_outlined,
              title: 'Đang cập nhật',
              message: manage
                  ? 'Bấm "Thêm tài liệu" để tải tệp PDF, video lên hoặc dán đường dẫn.'
                  : 'Liên đoàn sẽ đăng tài liệu hướng dẫn tại đây.',
            )
          : DecoratedBox(
              decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
              child: GuideVideoRows(videos: videos, manage: manage),
            ),
      actions: [
        if (manage)
          AppOutlineButton(
            key: const ValueKey('guest-video-add'),
            label: 'Thêm tài liệu',
            icon: Icons.note_add_outlined,
            onPressed: () => showGuideVideoDialog(context, null, placement: GuideVideoPlacement.tournamentGuest),
          ),
        AppButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

// ------------------------------------------------------------------ player

/// Opens [v]: a PDF in a new tab (the browser shows it and offers to download it; phones show no PDF
/// inside a page), an uploaded video or a YouTube / Google Drive link in a dialog; any other link
/// opens in a new tab, since most sites refuse to be shown inside another page.
Future<void> showGuideVideo(BuildContext context, GuideVideo v) {
  if (v.isPdf) {
    openUrl(AppScope.read(context).guideVideoUrl(v));
    return Future.value();
  }
  final embed = v.embedUrl;
  if (!v.isFile && embed == null) {
    openUrl(v.videoUrl ?? '');
    return Future.value();
  }
  final url = v.isFile ? AppScope.read(context).guideVideoUrl(v) : embed!;
  return showDialog(context: context, builder: (_) => _PlayerDialog(video: v, url: url));
}

class _PlayerDialog extends StatelessWidget {
  final GuideVideo video;
  final String url;

  const _PlayerDialog({required this.video, required this.url});

  @override
  Widget build(BuildContext context) => AppDialog(
        title: video.title,
        subtitle: video.note,
        maxWidth: 1000,
        body: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(
              color: UIColor.boardBlack,
              child: video.isFile ? webVideo(url) : webFrame(url, player: true),
            ),
          ),
        ),
        actions: [
          if (!video.isFile)
            AppOutlineButton(label: 'Mở trong tab mới', icon: Icons.open_in_new_rounded, onPressed: () => openUrl(video.videoUrl!)),
          AppButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        ],
      );
}

// ------------------------------------------------------------------ add / edit

/// Adds a guide at [placement], or edits [video] (which keeps its own placement).
Future<void> showGuideVideoDialog(BuildContext context, GuideVideo? video, {GuideVideoPlacement placement = GuideVideoPlacement.overview}) =>
    showDialog(context: context, builder: (_) => _GuideVideoDialog(video: video, placement: video?.placement ?? placement));

class _GuideVideoDialog extends StatefulWidget {
  final GuideVideo? video;
  final GuideVideoPlacement placement;

  const _GuideVideoDialog({required this.video, required this.placement});

  @override
  State<_GuideVideoDialog> createState() => _GuideVideoDialogState();
}

class _GuideVideoDialogState extends State<_GuideVideoDialog> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.video?.title);
  late final _note = TextEditingController(text: widget.video?.note);
  late final _link = TextEditingController(text: widget.video?.videoUrl);
  late final _order =
      TextEditingController(text: '${widget.video?.sortOrder ?? (AppScope.read(context).guideVideosAt(widget.placement).length + 1)}');

  /// Upload a file (true) or paste a link (false).
  late bool _useFile = widget.video?.videoUrl == null;
  PickedFile? _file;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _note, _link, _order]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    PickedFile? f;
    try {
      f = await pickFile(accept: kGuideFileAccept, maxBytes: kGuideVideoMaxBytes);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = '${e.message} Tệp lớn hơn: đăng lên Google Drive hoặc YouTube rồi dán đường dẫn.');
      return;
    }
    if (f == null || !mounted) return;
    final picked = f;
    final name = picked.name.toLowerCase();
    if (!RegExp(r'\.(pdf|mp4|m4v|webm|mov)$').hasMatch(name)) {
      setState(() => _error = 'Chỉ nhận tệp PDF hoặc video MP4, WEBM, MOV.');
      return;
    }
    setState(() {
      _file = picked;
      _error = null;
      if (_title.text.trim().isEmpty) {
        final dot = picked.name.lastIndexOf('.');
        _title.text = dot > 0 ? picked.name.substring(0, dot) : picked.name;
      }
    });
  }

  static String? _checkLink(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'Vui lòng dán đường dẫn.';
    final uri = Uri.tryParse(t);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https') || uri.host.isEmpty || t.contains(RegExp(r'\s'))) {
      return 'Đường dẫn cần bắt đầu bằng https:// (ví dụ https://youtu.be/…).';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final old = widget.video;
    if (_useFile && _file == null && old?.videoPath == null) {
      setState(() => _error = 'Chọn tệp PDF hoặc video để tải lên.');
      return;
    }
    final v = GuideVideo(
      id: old?.id,
      title: _title.text,
      note: _note.text,
      videoPath: old?.videoPath,
      fileName: old?.fileName,
      videoUrl: old?.videoUrl,
      sortOrder: int.tryParse(_order.text.trim()) ?? 0,
      placement: widget.placement,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveGuideVideo(v, file: _useFile ? _file : null, link: _useFile ? null : _link.text),
      success: 'Đã lưu "${v.title.trim()}".',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  Widget _sourceChip(String label, bool file) => ChoiceChip(
        key: ValueKey('guide-video-source:${file ? 'file' : 'link'}'),
        label: Text(label, style: AppTextStyle.label.copyWith(color: _useFile == file ? UIColor.white : UIColor.textLabel)),
        selected: _useFile == file,
        showCheckmark: false,
        selectedColor: UIColor.ink,
        backgroundColor: UIColor.white,
        side: const BorderSide(color: UIColor.line),
        onSelected: _saving
            ? null
            : (_) => setState(() {
                  _useFile = file;
                  _error = null;
                }),
      );

  @override
  Widget build(BuildContext context) {
    final current = _file?.name ?? widget.video?.fileName;
    return AppDialog(
      title: widget.video == null ? 'Thêm tài liệu hướng dẫn' : 'Sửa tài liệu hướng dẫn',
      subtitle: switch (widget.placement) {
        GuideVideoPlacement.overview => 'Công khai trên trang Tổng quan, mục "Tài liệu hướng dẫn sử dụng website".',
        GuideVideoPlacement.tournamentGuest =>
          'Công khai trên trang Giải đấu, nút "Tài liệu hướng dẫn cho đơn vị ngoài liên đoàn".',
      },
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            label: 'Tên tài liệu *',
            controller: _title,
            maxLength: 200,
            validator: (v) => (v?.trim().isEmpty ?? true) ? 'Vui lòng nhập tên tài liệu.' : null,
          ),
          const SizedBox(height: 14),
          FormRow(children: [
            AppTextField(label: 'Ghi chú (nội dung chính)', controller: _note, maxLength: 500),
            AppTextField(label: 'Thứ tự hiển thị', controller: _order, keyboardType: TextInputType.number, maxLength: 4),
          ]),
          const SizedBox(height: 16),
          Text('Nguồn', style: AppTextStyle.label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _sourceChip('Tải tệp lên (PDF hoặc video)', true),
            _sourceChip('Dán đường dẫn', false),
          ]),
          const SizedBox(height: 12),
          if (_useFile) ...[
            Row(children: [
              Expanded(child: Text(current ?? 'Chưa chọn tệp', style: AppTextStyle.body, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 10),
              AppOutlineButton(
                key: const ValueKey('guide-video-pick'),
                label: current == null ? 'Chọn tệp' : 'Thay tệp',
                icon: Icons.upload_file_outlined,
                compact: true,
                onPressed: _saving ? null : _pick,
              ),
            ]),
            const SizedBox(height: 6),
            Text(
              'Tệp PDF hoặc video MP4, WEBM, MOV, tối đa 50 MB. Người xem bấm vào PDF để mở và tải về. '
              'Video dài hơn: đăng lên YouTube (để "Không công khai" cũng được) rồi chọn "Dán đường dẫn".',
              style: AppTextStyle.small,
            ),
          ] else ...[
            AppTextField(
              key: const ValueKey('guide-video-link'),
              label: 'Đường dẫn *',
              hint: 'https://youtu.be/… hoặc https://drive.google.com/…',
              controller: _link,
              keyboardType: TextInputType.url,
              maxLength: 1000,
              validator: _checkLink,
            ),
            const SizedBox(height: 6),
            Text(
              'YouTube và Google Drive (đã chia sẻ "Bất kỳ ai có đường liên kết") phát ngay trên trang; '
              'đường dẫn khác mở trong tab mới.',
              style: AppTextStyle.small,
            ),
          ],
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('guide-video-save'),
          label: _saving && _file != null ? 'Đang tải tệp lên…' : 'Lưu',
          loading: _saving,
          onPressed: _save,
        ),
      ],
    );
  }
}
