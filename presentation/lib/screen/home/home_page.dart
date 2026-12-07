import 'dart:async';

import 'package:flutter/material.dart';
import 'package:presentation/screen/home/post_widgets.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Federation slogan (top right of the home page).
const String kSlogan = 'Tinh thần võ đạo – kết nối câu lạc bộ';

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
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 56),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _Hero(),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 28, pad, 40),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (state.notice != null) ...[
                  AppNotice(state.notice!, error: state.noticeIsError, onClose: state.clearNotice),
                  const SizedBox(height: 18),
                ],
                if (wide)
                  const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 3, child: NewsSection()),
                    SizedBox(width: 24),
                    Expanded(flex: 2, child: _Upcoming()),
                  ])
                else ...const [NewsSection(), SizedBox(height: 24), _Upcoming()],
                const SizedBox(height: 28),
                const _CoachGuide(),
                const SizedBox(height: 28),
                Text(
                  '© ${DateTime.now().year} Liên đoàn Karate tỉnh Lâm Đồng · $kSlogan',
                  textAlign: TextAlign.center,
                  style: AppTextStyle.small,
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final phone = isPhone(context);
    final pad = contentPadding(context);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: phone ? 360 : 430),
      child: Stack(children: [
        Positioned.fill(child: Image.asset('assets/images/home_hero.jpg', fit: BoxFit.cover, alignment: Alignment.center)),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [UIColor.heroFadeStrong, UIColor.heroFadeWeak], stops: [0, 0.8]),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, phone ? 18 : 26, pad, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Align(alignment: Alignment.topRight, child: _Slogan(compact: phone)),
            SizedBox(height: phone ? 18 : 30),
            Text(
              'LIÊN ĐOÀN KARATE\nTỈNH LÂM ĐỒNG',
              style: AppTextStyle.banner.copyWith(fontSize: phone ? 26 : 38, letterSpacing: phone ? 1.5 : 4),
            ),
            const SizedBox(height: 22),
            Wrap(spacing: 10, runSpacing: 10, children: [
              AppButton(label: 'Lịch giải đấu', icon: Icons.emoji_events_outlined, onPressed: () => state.go(AppPage.tournaments)),
              AppOutlineButton(label: 'Thi thăng đai', icon: Icons.workspace_premium_outlined, onPressed: () => state.go(AppPage.exams)),
              AppOutlineButton(label: 'Tìm câu lạc bộ', icon: Icons.contact_phone_outlined, onPressed: () => state.go(AppPage.contact)),
              if (!state.hasDataAccess)
                AppOutlineButton(
                  label: 'Đăng ký tài khoản',
                  icon: Icons.person_add_alt_1_outlined,
                  onPressed: () => showAccessDialog(context, register: true),
                ),
            ]),
            SizedBox(height: phone ? 26 : 48),
            const _NewsTicker(),
          ]),
        ),
      ]),
    );
  }
}

/// The slogan on a translucent ribbon in the hero's top-right corner.
class _Slogan extends StatelessWidget {
  final bool compact;

  const _Slogan({required this.compact});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16, vertical: compact ? 7 : 9),
        decoration: BoxDecoration(
          color: UIColor.white.withValues(alpha: 0.86),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: UIColor.redLine),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.sports_martial_arts_rounded, size: compact ? 15 : 17, color: UIColor.red),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              kSlogan.toUpperCase(),
              style: AppTextStyle.eyebrow.copyWith(fontSize: compact ? 10.5 : 12, color: UIColor.redText),
              textAlign: TextAlign.right,
            ),
          ),
        ]),
      );
}

/// Floating "Liên hệ nhận mã HLV" button: fanpage, Zalo and phone of the federation.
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
            Text(phone ? 'Liên hệ nhận mã' : 'Liên hệ nhận mã đăng ký HLV', style: AppTextStyle.button),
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
          subtitle: 'Nhận mã đăng ký tài khoản Trưởng CLB / HLV / Trợ giảng',
          maxWidth: 480,
          body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(
              'Câu lạc bộ liên hệ quản trị viên liên đoàn (Fanpage hoặc Zalo) để được cấp mã. '
              'Mỗi mã câu lạc bộ tạo được 3 tài khoản: Trưởng CLB, HLV và Trợ giảng.',
              style: AppTextStyle.body,
            ),
            const SizedBox(height: 14),
            if (f.facebookUrl != null) row(Icons.thumb_up_alt_outlined, 'Fanpage liên đoàn', 'Nhắn tin qua Fanpage', f.facebookUrl),
            if (zalo != null) row(Icons.chat_outlined, 'Zalo liên đoàn', f.zalo!, zalo),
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
                  decoration: BoxDecoration(color: UIColor.red, borderRadius: BorderRadius.circular(8)),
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
        const AppSectionHeader(title: 'Lịch sắp tới', note: 'Giải đấu và kỳ thi theo quyết định của liên đoàn.'),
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
    (Icons.person_add_alt_1_outlined, 'Đăng ký tài khoản', 'Dùng mã câu lạc bộ do liên đoàn cấp: Trưởng CLB, HLV và Trợ giảng.'),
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
      decoration: BoxDecoration(color: UIColor.sidebar, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('DÀNH CHO HUẤN LUYỆN VIÊN', style: AppTextStyle.eyebrow.copyWith(color: UIColor.brandRing)),
        const SizedBox(height: 8),
        Text('Quản lý câu lạc bộ trực tuyến', style: AppTextStyle.h2.copyWith(color: UIColor.white, fontSize: 22)),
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
                    decoration: BoxDecoration(color: UIColor.sidebarActive, borderRadius: BorderRadius.circular(11)),
                    child: Icon(icon, size: 20, color: UIColor.brandRing),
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
        ]),
      ]),
    );
  }
}
