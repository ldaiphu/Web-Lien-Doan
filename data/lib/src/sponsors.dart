/// How a sponsor's banner is drawn.
enum SponsorLook {
  picture('picture', 'Ảnh banner có sẵn'),
  dark('dark', 'Nền đen đỏ'),
  light('light', 'Nền trắng'),
  logo('logo', 'Ô logo nhỏ');

  final String value;
  final String label;
  const SponsorLook(this.value, this.label);

  static SponsorLook parse(Object? v) => values.firstWhere((l) => l.value == v, orElse: () => logo);
}

/// A sponsor's upright banner on the home page (request of 2026-12-27, mostly karate uniform brands). Masters
/// keep them; everyone sees those shown and within their dates.
class Sponsor {
  static const maxName = 80;
  static const maxTagline = 160;

  final String? id;
  final String name;

  /// One line under the name; the ready-made picture and the small logo leave it out.
  final String tagline;

  /// The brand's page, opened in a new tab.
  final String? linkUrl;

  /// Banner, logo or product photo in `public-media` (`sponsors/…`).
  final String? picturePath;
  final SponsorLook look;

  /// First and last day it is shown (both included); null = no limit.
  final DateTime? startsOn;
  final DateTime? endsOn;
  final bool shown;
  final int sortOrder;

  const Sponsor({
    this.id,
    required this.name,
    this.tagline = '',
    this.linkUrl,
    this.picturePath,
    this.look = SponsorLook.dark,
    this.startsOn,
    this.endsOn,
    this.shown = true,
    this.sortOrder = 0,
  });

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
  bool notYet(DateTime now) => startsOn != null && _day(now).isBefore(_day(startsOn!));
  bool ended(DateTime now) => endsOn != null && _day(now).isAfter(_day(endsOn!));

  /// Visitors see it on [now]'s day.
  bool visibleAt(DateTime now) => shown && !notYet(now) && !ended(now);

  /// "Đang hiện", or why visitors do not see it.
  String statusAt(DateTime now) => !shown
      ? 'Đang ẩn'
      : ended(now)
          ? 'Hết hạn'
          : notYet(now)
              ? 'Chưa tới ngày'
              : 'Đang hiện';

  /// A web address as typed ("vophuc.example") made whole, null when empty or not one.
  static String? tidyLink(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;
    final url = RegExp(r'^https?://', caseSensitive: false).hasMatch(t) ? t : 'https://$t';
    return RegExp(r'^https?://[^\s/]+\.[^\s]+$', caseSensitive: false).hasMatch(url) && url.length <= 500 ? url : null;
  }

  static String? _date(DateTime? d) =>
      d == null ? null : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  factory Sponsor.fromJson(Map<String, dynamic> j) => Sponsor(
        id: j['id'] as String?,
        name: '${j['name'] ?? ''}',
        tagline: '${j['tagline'] ?? ''}',
        linkUrl: j['link_url'] as String?,
        picturePath: j['picture_path'] as String?,
        look: SponsorLook.parse(j['look']),
        startsOn: DateTime.tryParse('${j['starts_on']}'),
        endsOn: DateTime.tryParse('${j['ends_on']}'),
        shown: j['shown'] as bool? ?? true,
        sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'tagline': tagline.trim(),
        'link_url': linkUrl,
        'picture_path': picturePath,
        'look': look.value,
        'starts_on': _date(startsOn),
        'ends_on': _date(endsOn),
        'shown': shown,
        'sort_order': sortOrder,
      };

  Sponsor copyWith({String? Function()? picturePath, int? sortOrder}) => Sponsor(
        id: id,
        name: name,
        tagline: tagline,
        linkUrl: linkUrl,
        picturePath: picturePath == null ? this.picturePath : picturePath(),
        look: look,
        startsOn: startsOn,
        endsOn: endsOn,
        shown: shown,
        sortOrder: sortOrder ?? this.sortOrder,
      );
}
