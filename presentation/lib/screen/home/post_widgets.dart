import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart' show KeepOnBack;
import 'package:ui_kit/ui_kit.dart';

/// Short date of a post: its event date, otherwise when it was published.
String postDate(Post p) => formatDate((p.eventDate ?? p.createdAt)?.toLocal());

(IconData, Color, Color) _categoryLook(PostCategory c) => switch (c) {
      PostCategory.announcement => (Icons.campaign_outlined, UIColor.red, UIColor.redSoft),
      PostCategory.event => (Icons.celebration_outlined, UIColor.iconFg, UIColor.iconBg),
      PostCategory.beltExam => (Icons.workspace_premium_outlined, UIColor.success, UIColor.successSoft),
      PostCategory.tournament => (Icons.emoji_events_outlined, UIColor.cardInk, UIColor.cardBg),
    };

/// Cover image of a post (public bucket) or a tinted category placeholder.
class PostCover extends StatelessWidget {
  final Post post;
  final double height;
  final double? width;

  const PostCover({super.key, required this.post, required this.height, this.width});

  @override
  Widget build(BuildContext context) {
    final (icon, fg, bg) = _categoryLook(post.category);
    final placeholder = Container(
      width: width,
      height: height,
      color: bg,
      alignment: Alignment.center,
      child: Icon(icon, size: height * 0.28, color: fg),
    );
    if (post.coverPath == null) return placeholder;
    return Image.network(
      AppScope.of(context).publicImageUrl(post.coverPath!),
      width: width,
      height: height,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}

class _CategoryTag extends StatelessWidget {
  final PostCategory category;

  const _CategoryTag(this.category);

  @override
  Widget build(BuildContext context) {
    final (icon, fg, bg) = _categoryLook(category);
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 4, 9, 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: fg),
        const SizedBox(width: 4),
        Text(category.label, style: AppTextStyle.pill.copyWith(color: fg)),
      ]),
    );
  }
}

/// News feed with category filter: a featured post and a grid of the rest.
class NewsSection extends StatefulWidget {
  /// Shown to the right of the feed (wide screens), its top edge level with the feed's first card.
  final Widget? aside;

  /// The home background is dark: light title and note.
  final bool onDark;

  const NewsSection({super.key, this.aside, this.onDark = false});

  @override
  State<NewsSection> createState() => _NewsSectionState();
}

class _NewsSectionState extends State<NewsSection> with KeepOnBack {
  PostCategory? _category;
  bool _all = false;

  @override
  Map<String, Object?> keepOnBack() => {'news-category': _category, 'news-all': _all};

  @override
  void restoreOnBack(Map<String, Object?> kept) {
    _category = kept['news-category'] as PostCategory?;
    if (kept['news-all'] case final bool all) _all = all;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final posts = state.posts.where((p) => _category == null || p.category == _category).toList();
    final shown = _all ? posts : posts.take(7).toList();
    Widget chip(PostCategory? c, String label) => ChoiceChip(
          label: Text(label, style: AppTextStyle.label.copyWith(color: _category == c ? UIColor.white : UIColor.textLabel)),
          selected: _category == c,
          showCheckmark: false,
          selectedColor: UIColor.ink,
          backgroundColor: UIColor.white,
          side: const BorderSide(color: UIColor.line),
          onSelected: (_) => setState(() {
            _category = c;
            _all = false;
          }),
        );
    final feed = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (shown.isEmpty)
        AppPanel(
          // Wide home page: a taller board (about 1.5x) with the message kept at the top.
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: widget.aside == null ? 0 : 330),
            child: const Align(
              alignment: Alignment.topCenter,
              child: AppEmptyState(
                icon: Icons.campaign_outlined,
                title: 'Chưa có bản tin',
                message: 'Tin tức mới của liên đoàn sẽ hiển thị tại đây.',
              ),
            ),
          ),
        )
      else
        LayoutBuilder(builder: (context, c) {
          final columns = c.maxWidth >= 620 ? 2 : 1;
          final w = (c.maxWidth - (columns - 1) * 14) / columns;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _FeaturedPost(post: shown.first, horizontal: c.maxWidth >= 620),
            if (shown.length > 1) ...[
              const SizedBox(height: 14),
              Wrap(spacing: 14, runSpacing: 14, children: [
                for (final p in shown.skip(1)) SizedBox(width: w, child: _PostCard(post: p)),
              ]),
            ],
          ]);
        }),
      if (!_all && posts.length > shown.length) ...[
        const SizedBox(height: 14),
        Center(
          child: AppOutlineButton(
            label: 'Xem thêm ${posts.length - shown.length} bản tin',
            icon: Icons.expand_more_rounded,
            onPressed: () => setState(() => _all = true),
          ),
        ),
      ],
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSectionHeader(
        onDark: widget.onDark,
        title: 'Tin tức',
        titleStyle: AppTextStyle.newsTitle,
        note: 'Sự kiện hằng tháng, giải đấu và các kỳ thi thăng đai của liên đoàn.',
      ),
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          chip(null, 'Tất cả'),
          // No "Thông báo" chip: older posts of that category still show under "Tất cả".
          for (final c in PostCategory.choices) ...[const SizedBox(width: 8), chip(c, c.label)],
        ]),
      ),
      const SizedBox(height: 14),
      if (widget.aside == null)
        feed
      else
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: feed),
          const SizedBox(width: 24),
          Expanded(flex: 2, child: widget.aside!),
        ]),
    ]);
  }
}

class _FeaturedPost extends StatelessWidget {
  final Post post;
  final bool horizontal;

  const _FeaturedPost({required this.post, required this.horizontal});

  @override
  Widget build(BuildContext context) {
    final text = Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _CategoryTag(post.category),
          if (post.pinned) const Icon(Icons.push_pin_rounded, size: 15, color: UIColor.red),
          Text(postDate(post), style: AppTextStyle.small),
        ]),
        const SizedBox(height: 10),
        Text(post.title, style: AppTextStyle.h2.copyWith(fontSize: 20)),
        if (post.summary != null) ...[
          const SizedBox(height: 8),
          Text(post.summary!, maxLines: 4, overflow: TextOverflow.ellipsis, style: AppTextStyle.body),
        ],
        const SizedBox(height: 12),
        Text(post.linkUrl != null ? 'Xem bài viết trên Facebook →' : 'Đọc tiếp →', style: AppTextStyle.meta),
      ]),
    );
    return _CardShell(
      onTap: () => openPost(context, post),
      child: horizontal
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PostCover(post: post, width: 260, height: 220),
              Expanded(child: text),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [PostCover(post: post, height: 180), text]),
    );
  }
}

class _PostCard extends StatelessWidget {
  final Post post;

  const _PostCard({required this.post});

  @override
  Widget build(BuildContext context) => _CardShell(
        onTap: () => openPost(context, post),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PostCover(post: post, width: 96, height: 112),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  _CategoryTag(post.category),
                  Text(postDate(post), style: AppTextStyle.small),
                  if (post.linkUrl != null) const Icon(Icons.open_in_new_rounded, size: 13, color: UIColor.iconMuted),
                ]),
                const SizedBox(height: 7),
                Text(post.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTextStyle.h3),
                if (post.summary != null)
                  Text(post.summary!, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.small),
              ]),
            ),
          ),
        ]),
      );
}

class _CardShell extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;

  const _CardShell({required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: UIColor.line),
            ),
            child: child,
          ),
        ),
      );
}

/// Full article.
/// A post with a Facebook link opens the Facebook post; others open in a dialog.
void openPost(BuildContext context, Post post) {
  final link = post.linkUrl;
  if (link != null && link.isNotEmpty) {
    openUrl(link);
  } else {
    showPostDialog(context, post);
  }
}

Future<void> showPostDialog(BuildContext context, Post post) => showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        title: post.title,
        subtitle: '${post.category.label} · ${postDate(post)}',
        maxWidth: 720,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (post.coverPath != null) ...[
            ClipRRect(borderRadius: BorderRadius.circular(12), child: PostCover(post: post, height: isPhone(ctx) ? 200 : 320)),
            const SizedBox(height: 18),
          ],
          if (post.eventDate != null) ...[
            Row(children: [
              const AppIconBadge(Icons.event_outlined, size: 30),
              const SizedBox(width: 10),
              Text('Ngày diễn ra: ${formatDate(post.eventDate)}', style: AppTextStyle.bodyStrong),
            ]),
            const SizedBox(height: 14),
          ],
          if (post.summary != null) ...[
            Text(post.summary!, style: AppTextStyle.bodyStrong),
            const SizedBox(height: 12),
          ],
          SelectableText(post.body ?? '', style: AppTextStyle.body.copyWith(fontSize: 14)),
        ]),
        actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(ctx).pop())],
      ),
    );
