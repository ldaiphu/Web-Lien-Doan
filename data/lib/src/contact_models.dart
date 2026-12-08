/// Models for the contact page: the public club directory and the federation office.
library;

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v as String);

String? _blank(Object? v) {
  final t = (v as String?)?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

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

  /// Training schedule, free text.
  final String? schedule;
  final String? mapUrl;
  final String? facebookUrl;

  /// Shown on the public page (staff and the club itself also see hidden clubs).
  final bool listed;

  /// Athlete profiles kept by the club.
  final int athletes;
  final DateTime? updatedAt;

  const ClubContact({
    required this.id,
    required this.name,
    this.area,
    this.address,
    this.phone,
    this.email,
    this.contactPerson,
    this.schedule,
    this.mapUrl,
    this.facebookUrl,
    this.listed = true,
    this.athletes = 0,
    this.updatedAt,
  });

  factory ClubContact.fromJson(Map<String, dynamic> j) => ClubContact(
        id: j['id'] as String,
        name: j['name'] as String,
        area: _blank(j['area']),
        address: _blank(j['address']),
        phone: _blank(j['phone']),
        email: _blank(j['email']),
        contactPerson: _blank(j['contact_person']),
        schedule: _blank(j['schedule']),
        mapUrl: _blank(j['map_url']),
        facebookUrl: _blank(j['facebook_url']),
        listed: j['listed'] as bool? ?? true,
        athletes: (j['athletes'] as num?)?.toInt() ?? 0,
        updatedAt: _date(j['updated_at']),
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
        mapUrl: _blank(mapUrl ?? this.mapUrl),
        facebookUrl: _blank(facebookUrl ?? this.facebookUrl),
        listed: listed ?? this.listed,
        athletes: athletes,
        updatedAt: updatedAt,
      );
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
  final DateTime? updatedAt;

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

  /// Fanpage, Zalo or phone: something a visitor can use to ask for a coach code.
  bool get hasContactChannel => facebookUrl != null || zalo != null || phone != null || email != null;
}
