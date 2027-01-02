/// Models for the contact page: the public club directory and the federation office.
library;

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v as String);

String? _blank(Object? v) {
  final t = (v as String?)?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

/// "Thứ 2" … "Thứ 7", "Chủ nhật" for ISO weekdays 1 … 7 (DateTime.monday … DateTime.sunday).
String weekdayLabel(int day) => day == DateTime.sunday ? 'Chủ nhật' : 'Thứ ${day + 1}';

/// Short form for chips: "T2" … "T7", "CN".
String weekdayShort(int day) => day == DateTime.sunday ? 'CN' : 'T${day + 1}';

/// "07:05" → minutes since midnight, or null when not a 24-hour time.
int? parseClock(String? v) {
  final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(v?.trim() ?? '');
  return m == null ? null : int.parse(m[1]!) * 60 + int.parse(m[2]!);
}

/// Minutes since midnight → "07:05".
String formatClock(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

/// One line of a club's training schedule: some weekdays, from [start] to [end] (24-hour clock).
class TrainingSlot {
  /// ISO weekdays, 1 = Monday … 7 = Sunday, sorted.
  final List<int> days;

  /// Minutes since midnight.
  final int start;
  final int end;

  TrainingSlot({required Iterable<int> days, required this.start, required this.end})
      : days = ({...days}.where((d) => d >= 1 && d <= 7).toList()..sort());

  /// Null when the entry is not a valid slot (older or hand-made data).
  static TrainingSlot? tryParse(Object? j) {
    if (j is! Map) return null;
    final days = j['days'];
    final start = parseClock(j['start'] as String?), end = parseClock(j['end'] as String?);
    if (days is! List || start == null || end == null || start >= end) return null;
    final slot = TrainingSlot(days: days.whereType<num>().map((d) => d.toInt()), start: start, end: end);
    return slot.days.isEmpty ? null : slot;
  }

  static List<TrainingSlot> listFrom(Object? j) => j is List ? [...j.map(tryParse).whereType<TrainingSlot>()] : const [];

  Map<String, dynamic> toJson() => {'days': days, 'start': formatClock(start), 'end': formatClock(end)};

  /// "Thứ 2, 4, 6", "Thứ 7, Chủ nhật", "Chủ nhật".
  String get daysLabel {
    final week = days.where((d) => d != DateTime.sunday).toList();
    return [
      if (week.isNotEmpty) 'Thứ ${week.map((d) => d + 1).join(', ')}',
      if (days.contains(DateTime.sunday)) 'Chủ nhật',
    ].join(', ');
  }

  /// "17:30–19:00".
  String get timeLabel => '${formatClock(start)}–${formatClock(end)}';

  /// "Thứ 2, 4, 6 · 17:30–19:00".
  String get label => '$daysLabel · $timeLabel';

  @override
  bool operator ==(Object other) =>
      other is TrainingSlot && other.start == start && other.end == end && other.days.join(',') == days.join(',');

  @override
  int get hashCode => Object.hash(start, end, days.join(','));
}

/// Readable schedule kept in `clubs.schedule` (directory, search and exports), e.g.
/// "Thứ 2, 4, 6 · 17:30–19:00; Chủ nhật · 07:00–09:00".
String scheduleText(List<TrainingSlot> slots) => slots.map((s) => s.label).join('; ');

/// One club in the public directory (contact fields only, never the access code).
class ClubContact {
  final String id;
  final String name;

  /// Town / district, used to group and filter the directory (e.g. "Đà Lạt").
  final String? area;

  /// Training address.
  final String? address;

  /// One or more numbers as typed, e.g. "0913 123 456 – 0263 3822 222".
  final String? phone;
  final String? email;

  /// Coach or person in charge.
  final String? contactPerson;

  /// Training schedule as readable text: generated from [scheduleSlots], or typed by hand
  /// before the weekday picker existed.
  final String? schedule;

  /// Training weekdays and hours (empty for clubs that only have the older free text).
  final List<TrainingSlot> scheduleSlots;
  final String? mapUrl;
  final String? facebookUrl;

  /// Shown on the public page (staff and the club itself also see hidden clubs).
  final bool listed;

  /// Athlete profiles kept by the club.
  final int athletes;
  final DateTime? updatedAt;

  /// Round club logo (PNG made by `circularLogo`, public-media `club-logos/<club>/`), null = initials.
  final String? logoPath;

  /// Photo behind the club's card on "Liên hệ" (public-media `club-backgrounds/<club>/`), null = plain card.
  final String? backgroundPath;

  /// Clubs of one Trưởng CLB who heads several share this key (the id of one of them, SQL
  /// club_directory `head_group`); null for a club whose head runs only it, or without a head.
  final String? headGroup;

  /// Name and phone of the club's verified Trưởng CLB (SQL club_head_contacts): shown while the club
  /// leaves [contactPerson] / [phone] empty, so they follow the profile.
  final String? headName;
  final String? headPhone;

  const ClubContact({
    required this.id,
    required this.name,
    this.area,
    this.address,
    this.phone,
    this.email,
    this.contactPerson,
    this.schedule,
    this.scheduleSlots = const [],
    this.mapUrl,
    this.facebookUrl,
    this.listed = true,
    this.athletes = 0,
    this.updatedAt,
    this.logoPath,
    this.backgroundPath,
    this.headGroup,
    this.headName,
    this.headPhone,
  });

  /// Person in charge as the page shows it: typed by the club, else its Trưởng CLB.
  String? get shownPerson => contactPerson ?? headName;

  /// Phone as the page shows it: typed by the club, else its Trưởng CLB's.
  String? get shownPhone => phone ?? headPhone;

  /// The same contact with its Trưởng CLB's name and phone.
  ClubContact withHead(String? name, String? phone) => ClubContact(
        id: id,
        name: this.name,
        area: area,
        address: address,
        phone: this.phone,
        email: email,
        contactPerson: contactPerson,
        schedule: schedule,
        scheduleSlots: scheduleSlots,
        mapUrl: mapUrl,
        facebookUrl: facebookUrl,
        listed: listed,
        athletes: athletes,
        updatedAt: updatedAt,
        logoPath: logoPath,
        backgroundPath: backgroundPath,
        headGroup: headGroup,
        headName: _blank(name),
        headPhone: _blank(phone),
      );

  /// ISO weekdays the club trains on (from [scheduleSlots]).
  Set<int> get trainingDays => {for (final s in scheduleSlots) ...s.days};

  factory ClubContact.fromJson(Map<String, dynamic> j) => ClubContact(
        id: j['id'] as String,
        name: j['name'] as String,
        area: _blank(j['area']),
        address: _blank(j['address']),
        phone: _blank(j['phone']),
        email: _blank(j['email']),
        contactPerson: _blank(j['contact_person']),
        schedule: _blank(j['schedule']),
        scheduleSlots: TrainingSlot.listFrom(j['schedule_slots']),
        mapUrl: _blank(j['map_url']),
        facebookUrl: _blank(j['facebook_url']),
        listed: j['listed'] as bool? ?? true,
        athletes: (j['athletes'] as num?)?.toInt() ?? 0,
        updatedAt: _date(j['updated_at']),
        logoPath: _blank(j['logo_path']),
        backgroundPath: _blank(j['contact_bg_path']),
        headGroup: _blank(j['head_group']),
      );

  /// Parameters of the `update_club_contact` RPC. [listed] is only applied for master/admin.
  Map<String, dynamic> toParams() => {
        'p_club': id,
        'p_area': area,
        'p_address': address,
        'p_phone': phone,
        'p_email': email,
        'p_contact_person': contactPerson,
        'p_schedule': schedule,
        'p_map_url': mapUrl,
        'p_facebook_url': facebookUrl,
        'p_listed': listed,
        'p_schedule_slots': [for (final s in scheduleSlots) s.toJson()],
      };

  /// True when at least an address or a phone number was entered.
  bool get hasContact => address != null || phone != null;

  ClubContact copyWith({
    String? area,
    String? address,
    String? phone,
    String? email,
    String? contactPerson,
    String? schedule,
    List<TrainingSlot>? scheduleSlots,
    String? mapUrl,
    String? facebookUrl,
    bool? listed,
  }) =>
      ClubContact(
        id: id,
        name: name,
        area: _blank(area ?? this.area),
        address: _blank(address ?? this.address),
        phone: _blank(phone ?? this.phone),
        email: _blank(email ?? this.email),
        contactPerson: _blank(contactPerson ?? this.contactPerson),
        schedule: _blank(schedule ?? this.schedule),
        scheduleSlots: scheduleSlots ?? this.scheduleSlots,
        mapUrl: _blank(mapUrl ?? this.mapUrl),
        facebookUrl: _blank(facebookUrl ?? this.facebookUrl),
        listed: listed ?? this.listed,
        athletes: athletes,
        updatedAt: updatedAt,
        logoPath: logoPath,
        backgroundPath: backgroundPath,
        headGroup: headGroup,
        headName: headName,
        headPhone: headPhone,
      );

  /// Same contact with another logo ([path] null: none).
  ClubContact withLogo(String? path) => ClubContact(
        id: id,
        name: name,
        area: area,
        address: address,
        phone: phone,
        email: email,
        contactPerson: contactPerson,
        schedule: schedule,
        scheduleSlots: scheduleSlots,
        mapUrl: mapUrl,
        facebookUrl: facebookUrl,
        listed: listed,
        athletes: athletes,
        updatedAt: updatedAt,
        logoPath: path,
        backgroundPath: backgroundPath,
        headGroup: headGroup,
        headName: headName,
        headPhone: headPhone,
      );

  /// Same contact with another background photo ([path] null: none).
  ClubContact withBackground(String? path) => ClubContact(
        id: id,
        name: name,
        area: area,
        address: address,
        phone: phone,
        email: email,
        contactPerson: contactPerson,
        schedule: schedule,
        scheduleSlots: scheduleSlots,
        mapUrl: mapUrl,
        facebookUrl: facebookUrl,
        listed: listed,
        athletes: athletes,
        updatedAt: updatedAt,
        logoPath: logoPath,
        backgroundPath: path,
        headGroup: headGroup,
        headName: headName,
        headPhone: headPhone,
      );
}

/// The directory in name order, with the clubs of one Trưởng CLB moved next to each other: a group
/// takes the place of its first club by name and keeps its clubs in name order.
List<ClubContact> orderByHead(List<ClubContact> clubs, int Function(String, String) compareNames) {
  final sorted = [...clubs]..sort((a, b) => compareNames(a.name, b.name));
  final placed = <String>{};
  return [
    for (final c in sorted)
      if (!placed.contains(c.id))
        for (final m in c.headGroup == null ? [c] : sorted.where((x) => x.headGroup == c.headGroup))
          if (placed.add(m.id)) m,
  ];
}

/// Background colours masters choose, each a `#RRGGBB` column of `federation_info`.
enum FederationColor {
  /// The "Liên hệ" page.
  contactPage('contact_bg_color'),

  /// The home page band with the federation name, the slogan and the photo.
  homeBand('home_band_color'),

  /// The home page below that band (news, schedule, coach guide).
  homeBackground('home_bg_color'),

  /// The other pages, each with its own colour.
  overviewPage('overview_bg_color'),
  tournamentsPage('tournaments_bg_color'),
  examsPage('exams_bg_color'),
  athletesPage('athletes_bg_color'),
  documentsPage('documents_bg_color'),
  adminPage('admin_bg_color');

  final String column;

  const FederationColor(this.column);
}

/// Display font of the home page slogan. Anton and Be Vietnam Pro are always there; the others are
/// loaded when first used.
enum SloganFont {
  anton('anton', 'Anton (mặc định)'),
  beVietnam('be_vietnam', 'Be Vietnam Pro'),
  paytone('paytone', 'Paytone One'),
  oswald('oswald', 'Oswald'),
  bungee('bungee', 'Bungee'),
  playfair('playfair', 'Playfair Display'),
  dancing('dancing', 'Dancing Script'),
  pacifico('pacifico', 'Pacifico');

  final String value;
  final String label;

  const SloganFont(this.value, this.label);

  static SloganFont parse(Object? v) => values.firstWhere((f) => f.value == v, orElse: () => anton);
}

/// Where the slogan sits next to the home photos.
enum SloganPosition {
  left('left', 'Bên trái ảnh'),
  right('right', 'Bên phải ảnh'),
  above('above', 'Phía trên ảnh'),
  below('below', 'Phía dưới ảnh');

  final String value;
  final String label;

  const SloganPosition(this.value, this.label);

  static SloganPosition parse(Object? v) => values.firstWhere((p) => p.value == v, orElse: () => left);

  bool get beside => this == left || this == right;
}

enum SloganAlign {
  start('start', 'Canh trái'),
  center('center', 'Canh giữa'),
  end('end', 'Canh phải');

  final String value;
  final String label;

  const SloganAlign(this.value, this.label);

  static SloganAlign parse(Object? v) => values.firstWhere((a) => a.value == v, orElse: () => start);
}

/// How the slogan appears when the page opens.
enum SloganEffect {
  none('none', 'Không hiệu ứng'),
  slideRight('slide_right', 'Chạy ngang từ phải sang'),
  slideLeft('slide_left', 'Chạy ngang từ trái sang'),
  slideUp('slide_up', 'Trồi lên từ dưới'),
  zoomIn('zoom_in', 'Phóng to dần (zoom in)'),
  zoomOut('zoom_out', 'Thu nhỏ dần (zoom out)'),
  fade('fade', 'Hiện dần'),
  bounce('bounce', 'Nảy vào'),
  typewriter('typewriter', 'Gõ từng chữ'),
  marquee('marquee', 'Chữ chạy liên tục');

  final String value;
  final String label;

  const SloganEffect(this.value, this.label);

  static SloganEffect parse(Object? v) => values.firstWhere((e) => e.value == v, orElse: () => slideRight);
}

/// The home page slogan, edited by masters: two lines (the second on the red band), font, size,
/// position next to the photos and an entrance effect. Empty lines show nothing: there is no built-in slogan.
class HomeSlogan {
  /// Smallest and largest [size] masters can pick (pixels on a wide screen; phones scale it down).
  static const minSize = 24;
  static const maxSize = 110;

  final String line1;

  /// Second line on the slanted red band; empty = no band.
  final String line2;
  final SloganFont font;

  /// Letter size in pixels on a wide screen; null = fitted to the column (the original look).
  final int? size;
  final SloganPosition position;
  final SloganAlign align;
  final SloganEffect effect;

  /// Capital letters throughout (the original look).
  final bool uppercase;

  const HomeSlogan({
    this.line1 = '',
    this.line2 = '',
    this.font = SloganFont.anton,
    this.size,
    this.position = SloganPosition.left,
    this.align = SloganAlign.start,
    this.effect = SloganEffect.slideRight,
    this.uppercase = true,
  });

  static const standard = HomeSlogan();

  factory HomeSlogan.fromJson(Map<String, dynamic> j) {
    final size = (j['size'] as num?)?.toInt();
    return HomeSlogan(
      line1: (j['line1'] as String?)?.trim() ?? '',
      line2: (j['line2'] as String?)?.trim() ?? '',
      font: SloganFont.parse(j['font']),
      size: size?.clamp(minSize, maxSize),
      position: SloganPosition.parse(j['position']),
      align: SloganAlign.parse(j['align']),
      effect: SloganEffect.parse(j['effect']),
      uppercase: j['uppercase'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'line1': line1.trim(),
        'line2': line2.trim(),
        'font': font.value,
        'size': size,
        'position': position.value,
        'align': align.value,
        'effect': effect.value,
        'uppercase': uppercase,
      };

  /// "Đoàn kết – Hội nhập" (the footer line); empty without a slogan.
  String get text => [line1.trim(), line2.trim()].where((l) => l.isNotEmpty).join(' – ');

  HomeSlogan copyWith({
    String? line1,
    String? line2,
    SloganFont? font,
    int? Function()? size,
    SloganPosition? position,
    SloganAlign? align,
    SloganEffect? effect,
    bool? uppercase,
  }) =>
      HomeSlogan(
        line1: line1 ?? this.line1,
        line2: line2 ?? this.line2,
        font: font ?? this.font,
        size: size == null ? this.size : size(),
        position: position ?? this.position,
        align: align ?? this.align,
        effect: effect ?? this.effect,
        uppercase: uppercase ?? this.uppercase,
      );
}

/// Most home photos masters can show (the carousel on the home page).
const int kMaxHeroPhotos = 10;

/// The federation office (a single row).
class FederationInfo {
  final String? officeName;
  final String? address;
  final String? phone;
  final String? email;
  final String? workingHours;
  final String? mapUrl;
  final String? facebookUrl;
  final String? websiteUrl;

  /// Zalo of the masters ("Zalo admin"): a phone number or a zalo.me link.
  final String? zalo;

  /// Zalo of the federation office, same form.
  final String? zaloOffice;

  /// Who signs certificates (shown on the QR check page).
  final String? signerName;
  final String? signerTitle;

  /// First home photo (public-media), null = default image. Older clients show only this one.
  final String? heroPath;

  /// Every home photo in order (public-media `hero/…`), shown one after the other.
  final List<String> heroPaths;

  /// The home photos slide to the next one every 5 seconds.
  final bool heroAutoplay;

  /// Short portrait (9:16) video left of the home photos (bucket `guide-videos`), null = none.
  final String? homeClipPath;

  /// The slogan as masters set it (the built-in one when they did not).
  final HomeSlogan slogan;

  /// Federation logo chosen by masters (public-media), null = the bundled logo.
  final String? logoPath;

  /// Background of the executive board section on "Tổng quan" (public-media), null = default.
  final String? boardBgPath;

  /// Built-in picture behind the sign-in panel (a key of the app's list), null = the first.
  final String? gateBackground;

  /// Business Zalo (Zalo OA) number the federation sends its notices from.
  final String? zaloBusiness;

  /// Background colours masters chose, as `#RRGGBB` (a missing one = the default).
  final Map<FederationColor, String> colors;

  /// Masters allow members' portraits on the result screen of belt exams; saved on its own.
  final bool examPhotos;
  final DateTime? updatedAt;

  /// The "Liên hệ" page.
  String? get contactBgColor => colors[FederationColor.contactPage];

  /// Home page band at the top (name, slogan, photo) and the part below it.
  String? get homeBandColor => colors[FederationColor.homeBand];
  String? get homeBgColor => colors[FederationColor.homeBackground];

  /// The home photos to show: the list, else the single older photo (empty = the built-in image).
  List<String> get heroImages => heroPaths.isNotEmpty ? heroPaths : [?heroPath];

  const FederationInfo({
    this.officeName,
    this.address,
    this.phone,
    this.email,
    this.workingHours,
    this.mapUrl,
    this.facebookUrl,
    this.websiteUrl,
    this.zalo,
    this.zaloOffice,
    this.signerName,
    this.signerTitle,
    this.heroPath,
    this.heroPaths = const [],
    this.heroAutoplay = true,
    this.homeClipPath,
    this.slogan = HomeSlogan.standard,
    this.logoPath,
    this.boardBgPath,
    this.gateBackground,
    this.zaloBusiness,
    this.colors = const {},
    this.examPhotos = false,
    this.updatedAt,
  });

  static const empty = FederationInfo();

  factory FederationInfo.fromJson(Map<String, dynamic> j) => FederationInfo(
        officeName: _blank(j['office_name']),
        address: _blank(j['address']),
        phone: _blank(j['phone']),
        email: _blank(j['email']),
        workingHours: _blank(j['working_hours']),
        mapUrl: _blank(j['map_url']),
        facebookUrl: _blank(j['facebook_url']),
        websiteUrl: _blank(j['website_url']),
        zalo: _blank(j['zalo']),
        zaloOffice: _blank(j['zalo_office']),
        signerName: _blank(j['signer_name']),
        signerTitle: _blank(j['signer_title']),
        heroPath: _blank(j['hero_path']),
        heroPaths: ((j['hero_paths'] as List?) ?? const []).cast<String>(),
        heroAutoplay: j['hero_autoplay'] as bool? ?? true,
        homeClipPath: _blank(j['home_clip_path']),
        slogan: j['slogan'] is Map ? HomeSlogan.fromJson((j['slogan'] as Map).cast<String, dynamic>()) : HomeSlogan.standard,
        logoPath: _blank(j['logo_path']),
        boardBgPath: _blank(j['board_bg_path']),
        gateBackground: _blank(j['gate_bg']),
        zaloBusiness: _blank(j['zalo_business']),
        colors: {
          for (final c in FederationColor.values) c: ?_blank(j[c.column]),
        },
        examPhotos: j['exam_photos'] as bool? ?? false,
        updatedAt: _date(j['updated_at']),
      );

  /// Every contact column (images and the business Zalo are saved on their own); blank values clear the field.
  Map<String, dynamic> toJson() => {
        'office_name': _blank(officeName),
        'address': _blank(address),
        'phone': _blank(phone),
        'email': _blank(email),
        'working_hours': _blank(workingHours),
        'map_url': _blank(mapUrl),
        'facebook_url': _blank(facebookUrl),
        'website_url': _blank(websiteUrl),
        'zalo': _blank(zalo),
        'zalo_office': _blank(zaloOffice),
        'signer_name': _blank(signerName),
        'signer_title': _blank(signerTitle),
      };

  /// Nothing entered yet (the page then shows a "being updated" note).
  bool get isEmpty =>
      address == null &&
      phone == null &&
      email == null &&
      workingHours == null &&
      facebookUrl == null &&
      websiteUrl == null &&
      zalo == null &&
      zaloOffice == null;

  /// The `#RRGGBB` a master chose for [which], null = the default.
  String? colorOf(FederationColor which) => colors[which];

  /// Same info with [which] set to [hex] (null: back to the default).
  FederationInfo withColor(FederationColor which, String? hex) => copyWith(colors: {
        for (final e in colors.entries)
          if (e.key != which) e.key: e.value,
        which: ?hex,
      });

  /// Same info with the home page parts replaced (a function gives a value that may be null).
  FederationInfo copyWith({
    List<String>? heroPaths,
    bool? heroAutoplay,
    String? Function()? homeClipPath,
    HomeSlogan? slogan,
    Map<FederationColor, String>? colors,
    String? Function()? gateBackground,
    bool? examPhotos,
  }) {
    final photos = heroPaths ?? this.heroPaths;
    return FederationInfo(
      officeName: officeName,
      address: address,
      phone: phone,
      email: email,
      workingHours: workingHours,
      mapUrl: mapUrl,
      facebookUrl: facebookUrl,
      websiteUrl: websiteUrl,
      zalo: zalo,
      zaloOffice: zaloOffice,
      signerName: signerName,
      signerTitle: signerTitle,
      // the first photo stays in hero_path for older clients
      heroPath: heroPaths == null ? heroPath : photos.firstOrNull,
      heroPaths: photos,
      heroAutoplay: heroAutoplay ?? this.heroAutoplay,
      homeClipPath: homeClipPath == null ? this.homeClipPath : homeClipPath(),
      slogan: slogan ?? this.slogan,
      logoPath: logoPath,
      boardBgPath: boardBgPath,
      gateBackground: gateBackground == null ? this.gateBackground : gateBackground(),
      zaloBusiness: zaloBusiness,
      colors: colors ?? this.colors,
      examPhotos: examPhotos ?? this.examPhotos,
      updatedAt: updatedAt,
    );
  }

  /// Fanpage, Zalo or phone: something a visitor can use to ask for a coach code.
  bool get hasContactChannel => facebookUrl != null || zalo != null || zaloOffice != null || phone != null || email != null;
}
