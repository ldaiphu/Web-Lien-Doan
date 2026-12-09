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
  });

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
      );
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

  /// Zalo of the federation: a phone number or a zalo.me link.
  final String? zalo;

  /// Who signs certificates (shown on the QR check page).
  final String? signerName;
  final String? signerTitle;

  /// Home page background chosen by the federation (public-media), null = default image.
  final String? heroPath;

  /// Federation logo chosen by masters (public-media), null = the bundled logo.
  final String? logoPath;

  /// Background of the executive board section on "Tổng quan" (public-media), null = default.
  final String? boardBgPath;

  /// Business Zalo (Zalo OA) number the federation sends its notices from.
  final String? zaloBusiness;

  /// Background colours masters chose, as `#RRGGBB` (a missing one = the default).
  final Map<FederationColor, String> colors;
  final DateTime? updatedAt;

  /// The "Liên hệ" page.
  String? get contactBgColor => colors[FederationColor.contactPage];

  /// Home page band at the top (name, slogan, photo) and the part below it.
  String? get homeBandColor => colors[FederationColor.homeBand];
  String? get homeBgColor => colors[FederationColor.homeBackground];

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
    this.signerName,
    this.signerTitle,
    this.heroPath,
    this.logoPath,
    this.boardBgPath,
    this.zaloBusiness,
    this.colors = const {},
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
        signerName: _blank(j['signer_name']),
        signerTitle: _blank(j['signer_title']),
        heroPath: _blank(j['hero_path']),
        logoPath: _blank(j['logo_path']),
        boardBgPath: _blank(j['board_bg_path']),
        zaloBusiness: _blank(j['zalo_business']),
        colors: {
          for (final c in FederationColor.values) c: ?_blank(j[c.column]),
        },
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
      zalo == null;

  /// The `#RRGGBB` a master chose for [which], null = the default.
  String? colorOf(FederationColor which) => colors[which];

  /// Same info with [which] set to [hex] (null: back to the default).
  FederationInfo withColor(FederationColor which, String? hex) => FederationInfo(
        officeName: officeName,
        address: address,
        phone: phone,
        email: email,
        workingHours: workingHours,
        mapUrl: mapUrl,
        facebookUrl: facebookUrl,
        websiteUrl: websiteUrl,
        zalo: zalo,
        signerName: signerName,
        signerTitle: signerTitle,
        heroPath: heroPath,
        logoPath: logoPath,
        boardBgPath: boardBgPath,
        zaloBusiness: zaloBusiness,
        colors: {
          for (final e in colors.entries)
            if (e.key != which) e.key: e.value,
          which: ?hex,
        },
        updatedAt: updatedAt,
      );

  /// Fanpage, Zalo or phone: something a visitor can use to ask for a coach code.
  bool get hasContactChannel => facebookUrl != null || zalo != null || phone != null || email != null;
}
