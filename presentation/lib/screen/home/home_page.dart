import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/home/hero_media.dart';
import 'package:presentation/screen/home/home_hero_tools.dart';
import 'package:presentation/screen/home/post_widgets.dart';
import 'package:presentation/screen/home/slogan_view.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/color_picker.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/sponsors.dart';
import 'package:ui_kit/ui_kit.dart';

/// Free width right of the page from which the upright sponsor banners stand there.
const double _sponsorMargin = 220;

/// Landing page: hero, rotating quick news, news feed, upcoming events and a coach guide,
/// with the "contact the federation" button in the lower right corner.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final phone = isPhone(context);
    return Stack(children: [
      Positioned.fill(child: _content(context, state)),
      // asking for a code only concerns visitors; signed in, it would just cover the page
      if (!state.hasDataAccess)
        Positioned(
          right: phone ? 12 : 24,
          bottom: phone ? 12 : 22,
          child: const ContactFederationButton(),
        ),
    ]);
  }

  Widget _content(BuildContext context, AppState state) {
    final pad = contentPadding(context);
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    // background below the band, chosen by masters; text outside the cards turns light on a dark one
    final background = state.federationColor(FederationColor.homeBackground);
    final dark = UIColor.isDark(background);
    return ColoredBox(
      color: background,
      child: PageScrollView(
        padding: const EdgeInsets.only(bottom: 56),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // "Quay lại" on the band, above the federation's name, when another page came before
          if (state.canGoBack)
            ColoredBox(
              color: state.federationColor(FederationColor.homeBand),
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, isPhone(context) ? 12 : 18, pad, 0),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
                    child: const Align(alignment: Alignment.centerLeft, child: PageBackButton()),
                  ),
                ),
              ),
            ),
          const _Hero(),
          LayoutBuilder(builder: (context, c) {
            // on large screens the upright banners stand in the empty margin right of the page
            final free = (c.maxWidth - kContentMaxWidth) / 2;
            final margin = free >= _sponsorMargin && (state.shownSponsors.isNotEmpty || state.canManageSponsors);
            final body = Padding(
            padding: EdgeInsets.fromLTRB(margin ? 0 : pad, state.isMaster ? 14 : 28, margin ? 0 : pad, 40),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (state.isMaster) ...[
                    const Align(
                      alignment: Alignment.centerRight,
                      child: FederationColorButton(which: FederationColor.homeBackground, label: 'Đổi màu nền'),
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (state.notice != null) ...[
                    AppNotice(state.notice!, error: state.noticeIsError, onClose: state.clearNotice),
                    const SizedBox(height: 18),
                  ],
                  if (wide)
                    NewsSection(
                      aside: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const _Upcoming(),
                        if (!margin) SponsorSection(onDark: dark, padding: const EdgeInsets.only(top: 22)),
                      ]),
                      onDark: dark,
                    )
                  else ...[NewsSection(onDark: dark), const SizedBox(height: 24), const _Upcoming()],
                  if (!wide) SponsorSection(onDark: dark, padding: const EdgeInsets.only(top: 24)),
                  const SizedBox(height: 28),
                  const _CoachGuide(),
                  const SizedBox(height: 28),
                  Text(
                    ['© ${DateTime.now().year} Liên đoàn Karate tỉnh Lâm Đồng', state.federation.slogan.text].where((s) => s.isNotEmpty).join(' · '),
                    textAlign: TextAlign.center,
                    style: dark ? AppTextStyle.small.copyWith(color: UIColor.onDarkMuted) : AppTextStyle.small,
                  ),
                ]),
              ),
            ),
          );
            if (!margin) return body;
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: free),
              SizedBox(width: kContentMaxWidth, child: body),
              SizedBox(
                width: free,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: SponsorSection(onDark: dark, padding: const EdgeInsets.fromLTRB(14, 28, 14, 40)),
                  ),
                ),
              ),
            ]);
          }),
        ]),
      ),
    );
  }
}

/// Black-belt band with the federation name, the slogan, quick links and the news ticker, the home
/// photos (sliding one after the other) and the masters' short portrait clip left of them. Masters
/// choose where the slogan sits: beside the photos (left or right) on wide screens, above or below
/// them. Nothing is drawn over the photos, which keep their proportions.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final phone = isPhone(context);
    final pad = contentPadding(context);
    final slogan = state.federation.slogan;

    // black belt unless a master chose another colour; on a light one the name and slogan turn dark
    final band = state.federationColor(FederationColor.homeBand);
    final dark = UIColor.isDark(band);
    final cross = switch (slogan.align) {
      SloganAlign.start => CrossAxisAlignment.start,
      SloganAlign.center => CrossAxisAlignment.center,
      SloganAlign.end => CrossAxisAlignment.end,
    };
    final wrapAlign = switch (slogan.align) {
      SloganAlign.start => WrapAlignment.start,
      SloganAlign.center => WrapAlignment.center,
      SloganAlign.end => WrapAlignment.end,
    };
    return ColoredBox(
      color: band,
      child: Padding(
        padding: EdgeInsets.fromLTRB(pad, phone ? 14 : 22, pad, phone ? 18 : 24),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
            child: LayoutBuilder(builder: (context, c) {
              final split = c.maxWidth >= 980;
              final clip = state.federation.homeClipPath != null;
              // with neither photos nor a clip the slogan and the buttons take the whole width
              final hasMedia = clip || state.federation.heroImages.isNotEmpty;
              final beside = split && hasMedia && slogan.position.beside;
              // beside the photos the slogan takes 4/11 of the width (3/11 when a clip is there too)
              final textFlex = clip ? 3 : 4;
              final textWidth = beside ? (c.maxWidth - 40) * textFlex / 11 : c.maxWidth;
              final auto = (textWidth / 8.8).clamp(phone ? 30.0 : 34.0, 64.0);
              // a size masters chose holds on wide screens and shrinks with narrower ones
              final chosen = slogan.size?.toDouble();
              final size = chosen == null ? auto : (split ? chosen : (chosen * c.maxWidth / 980).clamp(22.0, chosen));
              final media = HeroMedia(maxHeight: split ? 600 : (phone ? 380 : 460));
              final buttons = Wrap(spacing: 10, runSpacing: 10, alignment: wrapAlign, children: [
                AppButton(label: 'Lịch giải đấu', icon: Icons.emoji_events_outlined, onPressed: () => state.go(AppPage.tournaments)),
                AppOutlineButton(label: 'Thi thăng đai', icon: Icons.workspace_premium_outlined, onPressed: () => state.go(AppPage.exams)),
                AppOutlineButton(label: 'Tìm câu lạc bộ', icon: Icons.contact_phone_outlined, onPressed: () => state.go(AppPage.contact)),
                if (!state.hasDataAccess)
                  AppOutlineButton(
                    label: 'Đăng ký tài khoản',
                    icon: Icons.person_add_alt_1_outlined,
                    onPressed: () => showAccessDialog(context, register: true),
                  ),
              ]);
              final text = Column(crossAxisAlignment: cross, mainAxisSize: MainAxisSize.min, children: [
                if (slogan.text.isNotEmpty) ...[
                  SizedBox(
                    width: double.infinity,
                    child: Column(crossAxisAlignment: cross, children: [
                      SloganView(key: const ValueKey('home-slogan'), slogan: slogan, size: size, onDark: dark),
                    ]),
                  ),
                  SizedBox(height: phone ? 20 : 28),
                ],
                buttons,
              ]);
              // masters change the slogan, the photos, the clip and the band colour from below the photos
              final tools = state.isMaster
                  ? [SizedBox(height: phone ? 10 : 12), const Align(alignment: Alignment.centerRight, child: HomeMasterTools())]
                  : const <Widget>[];
              final gap = SizedBox(height: phone ? 20 : 26);
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _FederationTitle(onDark: dark),
                SizedBox(height: phone ? 18 : 28),
                if (beside)
                  Row(
                    children: [
                      if (slogan.position == SloganPosition.left) ...[Expanded(flex: textFlex, child: text), const SizedBox(width: 40)],
                      Expanded(flex: 11 - textFlex, child: Column(children: [media, ...tools])),
                      if (slogan.position == SloganPosition.right) ...[const SizedBox(width: 40), Expanded(flex: textFlex, child: text)],
                    ],
                  )
                else if (slogan.position == SloganPosition.above) ...[
                  text,
                  if (hasMedia) ...[gap, media],
                  ...tools,
                ] else ...[
                  // below the photos, and on narrow screens whatever the masters chose for wide ones
                  if (hasMedia) media,
                  ...tools,
                  if (hasMedia || state.isMaster) gap,
                  text,
                ],
                SizedBox(height: phone ? 22 : 30),
                const _NewsTicker(),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

/// "LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG", large and centred at the top of the home page, with the logo.
class _FederationTitle extends StatelessWidget {
  /// White on a dark band, black on a light one.
  final bool onDark;

  const _FederationTitle({required this.onDark});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final phone = width < 700;
    final size = phone ? 23.0 : (width >= 1300 ? 46.0 : (width >= 1000 ? 40.0 : 32.0));
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      FederationLogo(size: phone ? 52 : size * 1.9),
      SizedBox(width: phone ? 12 : 20),
      Flexible(
        child: Text(
          phone ? 'LIÊN ĐOÀN KARATE\nTỈNH LÂM ĐỒNG' : 'LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG',
          textAlign: TextAlign.center,
          style: onDark
              ? AppTextStyle.heroTitle.copyWith(fontSize: size)
              : AppTextStyle.heroTitle.copyWith(fontSize: size, color: UIColor.boardBlack, shadows: const []),
        ),
      ),
    ]);
  }
}

/// Floating "Liên hệ đăng ký Trưởng CLB" button: fanpage, Zalo and phone of the federation.
class ContactFederationButton extends StatelessWidget {
  const ContactFederationButton({super.key});

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    return Material(
      color: UIColor.red,
      elevation: 6,
      shadowColor: UIColor.shadow,
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: () => showContactFederationDialog(context),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: phone ? 14 : 18, vertical: phone ? 11 : 13),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.support_agent_rounded, size: 20, color: UIColor.white),
            const SizedBox(width: 8),
            Text(phone ? 'Liên hệ liên đoàn' : 'Liên hệ đăng ký Trưởng CLB', style: AppTextStyle.button),
          ]),
        ),
      ),
    );
  }
}

Future<void> showContactFederationDialog(BuildContext context) => showDialog(
      context: context,
      builder: (ctx) {
        final state = AppScope.of(ctx);
        final f = state.federation;
        final zalo = federationZaloUrl(f.zalo);
        final phones = phoneNumbers(f.phone);
        Widget row(IconData icon, String label, String value, String? url) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: url == null ? null : () => openUrl(url),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
                  child: Row(children: [
                    AppIconBadge(icon, red: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(label, style: AppTextStyle.small),
                        Text(value, style: AppTextStyle.bodyStrong, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                    if (url != null) const Icon(Icons.open_in_new_rounded, size: 16, color: UIColor.iconMuted),
                  ]),
                ),
              ),
            );
        return AppDialog(
          title: 'Liên hệ liên đoàn',
          subtitle: 'Đăng ký tài khoản Trưởng CLB',
          maxWidth: 480,
          body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(
              'Trưởng CLB liên hệ quản trị viên liên đoàn (Fanpage hoặc Zalo) để được ghi họ tên và số điện thoại vào danh sách '
              'Trưởng CLB, rồi tự đăng ký tài khoản bằng đúng họ tên và số điện thoại đó. '
              'Tài khoản HLV và trợ giảng của từng câu lạc bộ do Trưởng CLB tạo.',
              style: AppTextStyle.body,
            ),
            const SizedBox(height: 14),
            if (f.facebookUrl != null) row(Icons.thumb_up_alt_outlined, 'Fanpage liên đoàn', 'Nhắn tin qua Fanpage', f.facebookUrl),
            if (zalo != null) row(Icons.chat_outlined, 'Zalo admin', f.zalo!, zalo),
            if (federationZaloUrl(f.zaloOffice) case final office?) row(Icons.chat_outlined, 'Zalo văn phòng', f.zaloOffice!, office),
            for (final p in phones) row(Icons.call_outlined, 'Điện thoại', formatPhone(p), telUrl(p)),
            if (f.email != null) row(Icons.mail_outline_rounded, 'Email', f.email!, 'mailto:${f.email}'),
            if (!f.hasContactChannel)
              AppNotice(state.isMaster
                  ? 'Chưa có Fanpage / Zalo / điện thoại của liên đoàn. Vào trang Liên hệ → "Sửa thông tin" để nhập.'
                  : 'Thông tin liên hệ của liên đoàn đang được cập nhật.'),
          ]),
          actions: [
            AppOutlineButton(label: 'Trang Liên hệ', icon: Icons.contact_phone_outlined, onPressed: () {
              Navigator.of(ctx).pop();
              state.go(AppPage.contact);
            }),
            if (!state.hasDataAccess)
              AppButton(label: 'Đã có mã? Đăng ký', icon: Icons.person_add_alt_1_outlined, onPressed: () {
                Navigator.of(ctx).pop();
                showAccessDialog(context, register: true);
              }),
          ],
        );
      },
    );

/// "Thông báo nhanh": rotates through the latest posts every few seconds.
class _NewsTicker extends StatefulWidget {
  const _NewsTicker();

  @override
  State<_NewsTicker> createState() => _NewsTickerState();
}

class _NewsTickerState extends State<_NewsTicker> {
  Timer? _timer;
  int _index = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final count = AppScope.of(context).posts.take(5).length;
    _timer?.cancel();
    _timer = count < 2 ? null : Timer.periodic(const Duration(seconds: 6), (_) => setState(() => _index = (_index + 1) % count));
    if (_index >= count) _index = 0;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final posts = AppScope.of(context).posts.take(5).toList();
    if (posts.isEmpty) return const SizedBox();
    final post = posts[_index % posts.length];
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Material(
          color: UIColor.white,
          borderRadius: BorderRadius.circular(12),
          elevation: 2,
          shadowColor: UIColor.shadow,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => openPost(context, post),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: UIColor.homeRed, borderRadius: BorderRadius.circular(8)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.campaign_rounded, size: 15, color: UIColor.white),
                    const SizedBox(width: 5),
                    Text('MỚI', style: AppTextStyle.pill.copyWith(color: UIColor.white)),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    child: Align(
                      key: ValueKey(post.id),
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '${post.category.label} · ', style: AppTextStyle.meta),
                          TextSpan(text: post.title, style: AppTextStyle.bodyStrong),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                if (posts.length > 1) Text('${_index % posts.length + 1}/${posts.length}', style: AppTextStyle.small),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded, size: 18, color: UIColor.textMuted),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Upcoming tournaments and belt exams, soonest first.
class _Upcoming extends StatelessWidget {
  const _Upcoming();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final items = <(DateTime, String, String, String?, DateTime?, AppPage)>[
      for (final t in state.tournaments)
        if (!t.endDate.isBefore(today)) (t.startDate, 'Giải đấu', t.name, t.location, t.registrationDeadline, AppPage.tournaments),
      for (final e in state.beltExams)
        if (!e.examDate.isBefore(today)) (e.examDate, 'Thi thăng đai', e.name, e.location, e.registrationDeadline, AppPage.exams),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return AppPanel(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Lịch sắp tới',
          titleStyle: AppTextStyle.homeSection,
          note: 'Giải đấu và kỳ thi theo quyết định của liên đoàn.',
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          const AppEmptyState(icon: Icons.event_available_outlined, title: 'Chưa có lịch mới', message: 'Lịch giải đấu và thi đai sẽ hiển thị tại đây.')
        else
          for (final (date, kind, name, place, deadline, page) in items.take(6))
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => state.go(page),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.lineSoft))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  DateBlock(date),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Wrap(spacing: 6, runSpacing: 6, children: [AppPill(kind), DeadlinePill(deadline)]),
                      const SizedBox(height: 6),
                      Text(name, style: AppTextStyle.bodyStrong),
                      if (place != null) Text(place, style: AppTextStyle.small),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 18, color: UIColor.iconMuted),
                ]),
              ),
            ),
      ]),
    );
  }
}

/// Calendar-style day + month block.
class DateBlock extends StatelessWidget {
  final DateTime date;

  const DateBlock(this.date, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 54,
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: UIColor.redSoft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: UIColor.redLine),
        ),
        child: Column(children: [
          Text('${date.day}'.padLeft(2, '0'), style: AppTextStyle.statText.copyWith(color: UIColor.red, height: 1.1)),
          Text('TH ${date.month}/${date.year % 100}', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
        ]),
      );
}

/// Four steps for coaches, with sign-up / open buttons.
class _CoachGuide extends StatelessWidget {
  const _CoachGuide();

  static const _steps = [
    (Icons.person_add_alt_1_outlined, 'Đăng ký tài khoản', 'Trưởng CLB đăng ký bằng họ tên và số điện thoại có trong danh sách của liên đoàn; HLV và trợ giảng nhận tài khoản từ Trưởng CLB.'),
    (Icons.photo_camera_front_outlined, 'Nhập hồ sơ thành viên', 'Chụp ảnh chân dung, chọn chức vụ, cấp đai và tải giấy chứng nhận.'),
    (Icons.assignment_turned_in_outlined, 'Đăng ký thi đai, giải đấu', 'Mở kỳ thi, lập danh sách, gửi đơn có chữ ký; đăng ký VĐV và HLV.'),
    (Icons.mark_email_read_outlined, 'Nhận quyết định', 'Nhận quyết định thăng đai và văn bản của liên đoàn ngay trên trang.'),
  ];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final phone = isPhone(context);
    return Container(
      padding: EdgeInsets.all(phone ? 20 : 28),
      decoration: BoxDecoration(color: UIColor.boardBlack, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('DÀNH CHO HUẤN LUYỆN VIÊN', style: AppTextStyle.eyebrow.copyWith(color: UIColor.boardGold)),
        const SizedBox(height: 8),
        Text('QUẢN LÝ CÂU LẠC BỘ TRỰC TUYẾN', style: AppTextStyle.display(phone ? 24 : 30, UIColor.white)),
        const SizedBox(height: 20),
        LayoutBuilder(builder: (context, c) {
          final columns = c.maxWidth >= 1000 ? 4 : (c.maxWidth >= 560 ? 2 : 1);
          final w = (c.maxWidth - (columns - 1) * 16) / columns;
          return Wrap(spacing: 16, runSpacing: 16, children: [
            for (final (i, (icon, title, text)) in _steps.indexed)
              SizedBox(
                width: w,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: UIColor.homeRed, borderRadius: BorderRadius.circular(11)),
                    child: Icon(icon, size: 20, color: UIColor.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${i + 1}. $title', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.white)),
                      const SizedBox(height: 4),
                      Text(text, style: AppTextStyle.muted.copyWith(color: UIColor.sidebarText)),
                    ]),
                  ),
                ]),
              ),
          ]);
        }),
        const SizedBox(height: 22),
        Wrap(spacing: 10, runSpacing: 10, children: [
          if (state.hasDataAccess)
            AppButton(label: 'Mở hồ sơ thành viên', icon: Icons.people_outline_rounded, onPressed: () => state.go(AppPage.athletes))
          else ...[
            AppButton(
              label: 'Đăng ký tài khoản',
              icon: Icons.person_add_alt_1_outlined,
              onPressed: () => showAccessDialog(context, register: true),
            ),
            AppOutlineButton(label: 'Đã có tài khoản? Đăng nhập', icon: Icons.login_rounded, onPressed: () => showAccessDialog(context)),
          ],
          // the guides (PDF documents and videos) sit on "Tổng quan", below "Hồ sơ pháp lý"; the section
          // shows only once there is one (masters see it to add the first)
          if (state.canOpen(AppPage.overview) &&
              (state.guideVideosAt(GuideVideoPlacement.overview).isNotEmpty || state.canManageGuideVideos))
            AppOutlineButton(
              key: const ValueKey('home-guide-videos'),
              label: 'Tài liệu hướng dẫn sử dụng website',
              icon: Icons.menu_book_outlined,
              onPressed: () => state.openSection(AppPage.overview, AppState.guideVideosSection),
            ),
        ]),
      ]),
    );
  }
}
