import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/contact/contact_dialogs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/club_logo.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// Public contact page: the federation office and the directory of member clubs.
class ContactPage extends StatelessWidget {
  const ContactPage({super.key});

  @override
  Widget build(BuildContext context) {
    // PageBody paints the colour masters chose; text outside the cards turns light on a dark one
    final dark = UIColor.isDark(AppScope.of(context).contactPageColor);
    return PageBody(children: [
      AppPageHeader(
        eyebrow: 'Liên đoàn Karate tỉnh Lâm Đồng',
        title: 'Liên hệ',
        subtitle: 'Văn phòng liên đoàn và danh bạ các câu lạc bộ trực thuộc: nơi tập luyện, số điện thoại, '
            'người phụ trách và lịch tập. Phụ huynh, võ sinh có thể gọi hoặc nhắn Zalo trực tiếp cho câu lạc bộ gần nhà.',
        onDark: dark,
      ),
      const SizedBox(height: 24),
      const _FederationPanel(),
      const SizedBox(height: 34),
      _Directory(onDark: dark),
    ]);
  }
}

// ------------------------------------------------------------------ federation office

class _FederationPanel extends StatelessWidget {
  const _FederationPanel();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final info = state.federation;
    final phone = isPhone(context);
    final numbers = phoneNumbers(info.phone);
    final map = mapsUrl(mapUrl: info.mapUrl, address: info.address);
    final items = [
      if (info.address != null) (Icons.place_outlined, 'Địa chỉ', info.address!, map),
      if (info.phone != null) (Icons.call_outlined, 'Điện thoại', info.phone!, numbers.isEmpty ? null : telUrl(numbers.first)),
      if (info.email != null) (Icons.mail_outline_rounded, 'Email', info.email!, 'mailto:${info.email}'),
      if (info.workingHours != null) (Icons.schedule_rounded, 'Giờ làm việc', info.workingHours!, null),
    ];
    final actions = [
      if (numbers.isNotEmpty)
        AppButton(label: 'Gọi văn phòng', icon: Icons.call_rounded, onPressed: () => openUrl(telUrl(numbers.first))),
      if (map != null) AppOutlineButton(label: 'Chỉ đường', icon: Icons.directions_outlined, onPressed: () => openUrl(map)),
      if (info.facebookUrl != null)
        AppOutlineButton(label: 'Fanpage', icon: Icons.thumb_up_alt_outlined, onPressed: () => openUrl(info.facebookUrl!)),
      if (federationZaloUrl(info.zalo) != null || federationZaloUrl(info.zaloOffice) != null) _ZaloMenu(info: info, isMaster: state.isMaster),
      if (info.websiteUrl != null)
        AppOutlineButton(label: 'Website', icon: Icons.language_rounded, onPressed: () => openUrl(info.websiteUrl!)),
      if (state.isMaster)
        AppOutlineButton(label: 'Sửa thông tin', icon: Icons.edit_outlined, onPressed: () => showFederationInfoDialog(context, info)),
    ];

    final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('VĂN PHÒNG LIÊN ĐOÀN', style: AppTextStyle.eyebrow.copyWith(color: UIColor.brandRing)),
      const SizedBox(height: 6),
      Text(
        info.officeName ?? 'Liên đoàn Karate tỉnh Lâm Đồng',
        style: AppTextStyle.h2.copyWith(color: UIColor.white, fontSize: phone ? 18 : 21),
      ),
    ]);

    return Container(
      padding: EdgeInsets.all(phone ? 20 : 28),
      decoration: BoxDecoration(color: UIColor.sidebar, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          FederationLogo(size: phone ? 54 : 72),
          SizedBox(width: phone ? 14 : 20),
          Expanded(child: title),
        ]),
        const SizedBox(height: 22),
        if (items.isEmpty)
          Text(
            state.isMaster
                ? 'Chưa có địa chỉ, số điện thoại của văn phòng. Bấm "Sửa thông tin" để nhập.'
                : 'Thông tin liên hệ của văn phòng liên đoàn đang được cập nhật.',
            style: AppTextStyle.body.copyWith(color: UIColor.sidebarText),
          )
        else
          LayoutBuilder(builder: (context, c) {
            final columns = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 520 ? 2 : 1);
            final w = (c.maxWidth - (columns - 1) * 18) / columns;
            return Wrap(spacing: 18, runSpacing: 16, children: [
              for (final (icon, label, value, url) in items)
                SizedBox(width: w, child: _OfficeItem(icon: icon, label: label, value: value, url: url)),
            ]);
          }),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 22),
          Wrap(spacing: 10, runSpacing: 10, children: actions),
        ],
      ]),
    );
  }
}

/// "Liên hệ": opens the masters' and the office's Zalo. A number not filled in is hidden, except
/// for masters, who see that it is missing.
class _ZaloMenu extends StatelessWidget {
  final FederationInfo info;
  final bool isMaster;

  const _ZaloMenu({required this.info, required this.isMaster});

  @override
  Widget build(BuildContext context) {
    Widget? line(String id, String label, String? value) {
      final url = federationZaloUrl(value);
      if (url == null && !isMaster) return null;
      return MenuItemButton(
        key: ValueKey('contact-zalo:$id'),
        leadingIcon: const Icon(Icons.chat_outlined, size: 18),
        onPressed: url == null ? null : () => openUrl(url),
        child: Text(url == null ? '$label (chưa có số)' : label),
      );
    }

    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      menuChildren: [?line('admin', 'Zalo admin', info.zalo), ?line('office', 'Zalo văn phòng', info.zaloOffice)],
      builder: (context, menu, _) => AppOutlineButton(
        key: const ValueKey('contact-zalo'),
        label: 'Liên hệ',
        icon: Icons.chat_outlined,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

class _OfficeItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? url;

  const _OfficeItem({required this.icon, required this.label, required this.value, this.url});

  @override
  Widget build(BuildContext context) {
    final content = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: UIColor.sidebarActive, borderRadius: BorderRadius.circular(11)),
        child: Icon(icon, size: 18, color: UIColor.brandRing),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: AppTextStyle.small.copyWith(color: UIColor.sidebarMuted)),
          const SizedBox(height: 2),
          Text(value, style: AppTextStyle.bodyStrong.copyWith(color: UIColor.white)),
        ]),
      ),
    ]);
    if (url == null) return content;
    return InkWell(onTap: () => openUrl(url!), borderRadius: BorderRadius.circular(10), child: content);
  }
}

// ------------------------------------------------------------------ club directory

class _Directory extends StatefulWidget {
  /// The page background is dark: light text outside the cards.
  final bool onDark;

  const _Directory({this.onDark = false});

  @override
  State<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends State<_Directory> with KeepOnBack {
  final _search = TextEditingController();

  /// Selected area; '' = clubs without an area.
  String? _area;

  static const _noArea = '';

  @override
  Map<String, Object?> keepOnBack() => {'contact-search': _search.text, 'contact-area': _area};

  @override
  void restoreOnBack(Map<String, Object?> kept) {
    if (kept['contact-search'] case final String text) _search.text = text;
    _area = kept['contact-area'] as String?;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(ClubContact c) {
    if (_area != null && (c.area ?? _noArea) != _area) return false;
    final text = [c.name, c.area, c.address, c.shownPerson, c.shownPhone, c.schedule].whereType<String>().join(' ');
    return searchMatches(text, _search.text);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.directory;
    final areas = <String, int>{};
    for (final c in all) {
      areas.update(c.area ?? _noArea, (n) => n + 1, ifAbsent: () => 1);
    }
    final named = areas.keys.where((a) => a != _noArea).toList()..sort(compareVi);
    if (_area != null && !areas.containsKey(_area)) _area = null;
    final shown = all.where(_matches).toList();
    final own = state.isClub ? state.contactFor(state.session.club?.clubId) : null;
    final muted = widget.onDark ? AppTextStyle.small.copyWith(color: UIColor.onDarkMuted) : AppTextStyle.small;

    Widget chip(String? area, String label) => ChoiceChip(
          label: Text(label, style: AppTextStyle.label.copyWith(color: _area == area ? UIColor.white : UIColor.textLabel)),
          selected: _area == area,
          showCheckmark: false,
          selectedColor: UIColor.ink,
          backgroundColor: UIColor.white,
          side: const BorderSide(color: UIColor.line),
          onSelected: (_) => setState(() => _area = area),
        );

    final search = SizedBox(
      width: isPhone(context) ? double.infinity : 300,
      child: AppTextField(
        controller: _search,
        hint: 'Tìm tên CLB, địa chỉ, HLV…',
        prefixIcon: Icons.search_rounded,
        onChanged: (_) => setState(() {}),
      ),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSectionHeader(
        onDark: widget.onDark,
        title: 'Câu lạc bộ trực thuộc',
        note: '${all.length} câu lạc bộ${named.isEmpty ? '' : ' · ${named.length} khu vực'}. '
            'Bấm số điện thoại để gọi, bấm địa chỉ để mở bản đồ.',
        trailing: search,
      ),
      if (state.isStaff && all.isNotEmpty) ...[
        const SizedBox(height: 12),
        Row(children: [
          Text('Xuất danh bạ:', style: muted),
          const SizedBox(width: 10),
          ExportButtons(table: () => contactsExport(state), fileName: exportFileName(['Danh ba cau lac bo'])),
        ]),
      ],
      if (named.isNotEmpty) ...[
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            chip(null, 'Tất cả (${all.length})'),
            for (final a in named) ...[const SizedBox(width: 8), chip(a, '$a (${areas[a]})')],
            if (areas.containsKey(_noArea)) ...[const SizedBox(width: 8), chip(_noArea, 'Chưa rõ khu vực (${areas[_noArea]})')],
          ]),
        ),
      ],
      if (own != null && !own.hasContact) ...[
        const SizedBox(height: 14),
        AppNotice('${own.name} chưa có địa chỉ và số điện thoại trong danh bạ. '
            'Bấm nút bút chì trên thẻ câu lạc bộ để cập nhật, giúp phụ huynh và võ sinh dễ liên hệ.'),
      ],
      const SizedBox(height: 16),
      if (all.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.apartment_outlined,
            title: 'Chưa có câu lạc bộ trong danh bạ',
            message: 'Danh bạ sẽ hiển thị khi liên đoàn thêm câu lạc bộ trực thuộc.',
          ),
        )
      else if (shown.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.search_off_rounded,
            title: 'Không tìm thấy câu lạc bộ',
            message: 'Thử từ khóa khác hoặc chọn "Tất cả" khu vực.',
          ),
        )
      else
        LayoutBuilder(builder: (context, c) {
          final columns = c.maxWidth >= 1080 ? 3 : (c.maxWidth >= 640 ? 2 : 1);
          return ResponsiveGrid(columns: columns, children: [for (final club in shown) ClubContactCard(contact: club)]);
        }),
      const SizedBox(height: 18),
      Text(
        state.hasDataAccess
            ? 'Thông tin do liên đoàn và huấn luyện viên các câu lạc bộ cập nhật.'
            : 'Câu lạc bộ của bạn chưa có trong danh bạ hoặc thông tin chưa đúng? HLV đăng nhập để tự cập nhật, '
                'hoặc liên hệ văn phòng liên đoàn.',
        style: muted,
      ),
    ]);
  }
}

/// Directory card: badge, area, address, phone, person in charge, schedule and quick actions.
class ClubContactCard extends StatelessWidget {
  final ClubContact contact;

  const ClubContactCard({super.key, required this.contact});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = contact;
    // the person and phone the club typed, else those of its verified Trưởng CLB
    final numbers = phoneNumbers(c.shownPhone);
    final map = mapsUrl(mapUrl: c.mapUrl, address: c.address);
    final zalo = numbers.map(zaloUrl).whereType<String>().firstOrNull;
    final canEdit = state.canEditContact(c.id);
    // with the club's photo behind it, the card turns dark and its text light
    final photo = c.backgroundPath;
    final onPhoto = photo != null;
    // the other clubs of its Trưởng CLB, shown next to it in the directory
    final siblings = [
      for (final x in state.directory)
        if (c.headGroup != null && x.headGroup == c.headGroup && x.id != c.id) x.name,
    ];

    final content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClubLogo(name: c.name, path: c.logoPath),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: onPhoto ? AppTextStyle.h3.copyWith(color: UIColor.onDark) : AppTextStyle.h3),
              // No member count on the card: the federation does not want it shown.
              if (c.area != null || !c.listed) ...[
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (c.area != null) AppPill(c.area!),
                  if (!c.listed) const AppPill('Đang ẩn khỏi danh bạ', red: true),
                ]),
              ],
            ]),
          ),
          if (canEdit)
            DecoratedBox(
              decoration: BoxDecoration(color: onPhoto ? UIColor.white : null, shape: BoxShape.circle),
              child: AppIconButton(
                icon: Icons.edit_outlined,
                tooltip: 'Cập nhật thông tin liên hệ',
                onPressed: () => showClubContactDialog(context, c),
              ),
            ),
        ]),
        const SizedBox(height: 14),
        Divider(height: 1, color: onPhoto ? UIColor.onDarkLine : UIColor.lineSoft),
        const SizedBox(height: 12),
        _InfoLine(
          icon: Icons.place_outlined,
          text: c.address ?? 'Chưa cập nhật địa chỉ tập luyện',
          muted: c.address == null,
          url: c.address == null ? null : map,
          onPhoto: onPhoto,
        ),
        _InfoLine(
          icon: Icons.call_outlined,
          text: numbers.isEmpty ? (c.shownPhone ?? 'Chưa cập nhật số điện thoại') : numbers.map(formatPhone).join('  ·  '),
          muted: c.shownPhone == null,
          strong: numbers.isNotEmpty,
          url: numbers.isEmpty ? null : telUrl(numbers.first),
          onPhoto: onPhoto,
        ),
        if (c.shownPerson != null)
          _InfoLine(icon: Icons.person_outline_rounded, text: 'Phụ trách: ${c.shownPerson}', onPhoto: onPhoto),
        if (siblings.isNotEmpty)
          _InfoLine(
            key: ValueKey('club-siblings:${c.id}'),
            icon: Icons.account_tree_outlined,
            text: 'Cùng Trưởng CLB với: ${siblings.join(', ')}',
            onPhoto: onPhoto,
          ),
        if (c.schedule != null)
          _InfoLine(
            icon: Icons.schedule_rounded,
            text: c.scheduleSlots.isEmpty ? c.schedule! : [for (final s in c.scheduleSlots) s.label].join('\n'),
            onPhoto: onPhoto,
          ),
        if (c.email != null)
          _InfoLine(icon: Icons.mail_outline_rounded, text: c.email!, url: 'mailto:${c.email}', onPhoto: onPhoto),
        const Spacer(),
        if (numbers.isNotEmpty || map != null || c.facebookUrl != null) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (numbers.isNotEmpty)
              AppOutlineButton(label: 'Gọi', icon: Icons.call_rounded, compact: true, onPressed: () => openUrl(telUrl(numbers.first))),
            if (zalo != null) AppOutlineButton(label: 'Zalo', icon: Icons.chat_bubble_outline_rounded, compact: true, onPressed: () => openUrl(zalo)),
            if (map != null)
              AppOutlineButton(label: 'Chỉ đường', icon: Icons.directions_outlined, compact: true, onPressed: () => openUrl(map)),
            if (c.facebookUrl != null)
              AppOutlineButton(label: 'Facebook', icon: Icons.thumb_up_alt_outlined, compact: true, onPressed: () => openUrl(c.facebookUrl!)),
          ]),
        ],
      ]);

    if (!onPhoto) return AppPanel(padding: const EdgeInsets.all(18), child: content);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: UIColor.boardBlack,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 18, offset: Offset(0, 5))],
      ),
      child: Stack(children: [
        Positioned.fill(
          child: Image.network(
            state.publicImageUrl(photo),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
        // darker at the bottom, where the details and buttons sit
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [UIColor.homeShadeSoft, UIColor.homeShade],
              ),
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.all(18), child: SizedBox(width: double.infinity, child: content)),
      ]),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool muted;
  final bool strong;
  final String? url;

  /// Over the club's background photo: light text.
  final bool onPhoto;

  const _InfoLine({super.key, required this.icon, required this.text, this.muted = false, this.strong = false, this.url, this.onPhoto = false});

  @override
  Widget build(BuildContext context) {
    var style = muted
        ? AppTextStyle.muted.copyWith(fontStyle: FontStyle.italic)
        : (strong || url != null ? AppTextStyle.bodyStrong : AppTextStyle.body);
    if (onPhoto) style = style.copyWith(color: muted ? UIColor.onDarkMuted : UIColor.onDark);
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 16, color: onPhoto ? UIColor.onDarkMuted : (muted ? UIColor.iconMuted : UIColor.iconFg)),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: style)),
      ]),
    );
    if (url == null) return row;
    return InkWell(onTap: () => openUrl(url!), borderRadius: BorderRadius.circular(6), child: row);
  }
}
