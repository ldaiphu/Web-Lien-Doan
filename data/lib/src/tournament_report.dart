/// The organisers' written report on a tournament to the federation ("Báo cáo kết quả giải").
library;

/// One row of the medal standings as printed under the report.
class ReportMedalRow {
  final int rank;
  final String name;
  final int gold;
  final int silver;
  final int bronze;

  const ReportMedalRow({required this.rank, required this.name, required this.gold, required this.silver, required this.bronze});

  int get total => gold + silver + bronze;

  factory ReportMedalRow.fromJson(Map<String, dynamic> j) => ReportMedalRow(
        rank: (j['rank'] as num?)?.toInt() ?? 0,
        name: j['name'] as String? ?? '',
        gold: (j['gold'] as num?)?.toInt() ?? 0,
        silver: (j['silver'] as num?)?.toInt() ?? 0,
        bronze: (j['bronze'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {'rank': rank, 'name': name, 'gold': gold, 'silver': silver, 'bronze': bronze};
}

/// A picture attached to the report (private documents, `tournament-reports/<tournament>/…`).
class ReportPhoto {
  final String path;
  final String caption;

  const ReportPhoto(this.path, [this.caption = '']);

  factory ReportPhoto.fromJson(Map<String, dynamic> j) => ReportPhoto(j['path'] as String? ?? '', j['caption'] as String? ?? '');

  Map<String, dynamic> toJson() => {'path': path, 'caption': caption};
}

/// What the report says. Everything it prints is kept here, figures included, so it reads the same
/// after the units' entries are cleared or the results are archived. The sections are plain text,
/// one line per paragraph.
class ReportContent {
  static const maxPhotos = 10;

  /// Marks something still to be filled in.
  static const blank = '……';

  /// The body holding the tournament, under the federation's name in the heading.
  final String organizer;
  final String number;

  /// Where it is signed ("Đạ Tẻh, ngày …").
  final String place;
  final DateTime? date;
  final String tournamentName;
  final String grounds;
  final String time;
  final String location;
  final String committee;
  final String referees;
  final String units;
  final String categories;
  final String results;
  final String remarks;
  final String signerTitle;
  final String signerName;
  final List<ReportMedalRow> tally;
  final List<ReportPhoto> photos;

  const ReportContent({
    this.organizer = '',
    this.number = '',
    this.place = '',
    this.date,
    this.tournamentName = '',
    this.grounds = '',
    this.time = '',
    this.location = '',
    this.committee = '',
    this.referees = '',
    this.units = '',
    this.categories = '',
    this.results = '',
    this.remarks = '',
    this.signerTitle = '',
    this.signerName = '',
    this.tally = const [],
    this.photos = const [],
  });

  factory ReportContent.fromJson(Map<String, dynamic> j) {
    String s(String k) => j[k] as String? ?? '';
    List<Map<String, dynamic>> l(String k) => [for (final e in (j[k] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
    return ReportContent(
      organizer: s('organizer'),
      number: s('number'),
      place: s('place'),
      date: DateTime.tryParse(s('date')),
      tournamentName: s('name'),
      grounds: s('grounds'),
      time: s('time'),
      location: s('location'),
      committee: s('committee'),
      referees: s('referees'),
      units: s('units'),
      categories: s('categories'),
      results: s('results'),
      remarks: s('remarks'),
      signerTitle: s('signer_title'),
      signerName: s('signer_name'),
      tally: l('tally').map(ReportMedalRow.fromJson).toList(),
      photos: l('photos').map(ReportPhoto.fromJson).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'organizer': organizer.trim(),
        'number': number.trim(),
        'place': place.trim(),
        'date': date == null ? '' : date!.toIso8601String().substring(0, 10),
        'name': tournamentName.trim(),
        'grounds': grounds.trim(),
        'time': time.trim(),
        'location': location.trim(),
        'committee': committee.trim(),
        'referees': referees.trim(),
        'units': units.trim(),
        'categories': categories.trim(),
        'results': results.trim(),
        'remarks': remarks.trim(),
        'signer_title': signerTitle.trim(),
        'signer_name': signerName.trim(),
        'tally': [for (final r in tally) r.toJson()],
        'photos': [for (final p in photos) p.toJson()],
      };

  /// What still has to be filled in before the report can be sent, by the name of its field.
  List<String> get missing => [
        for (final (label, text) in [
          ('Đơn vị tổ chức', organizer),
          ('Nơi ký', place),
          ('Tên giải', tournamentName),
          ('Thời gian', time),
          ('Địa điểm', location),
          ('Ban Tổ chức', committee),
          ('Trọng tài', referees),
          ('Số lượng đoàn và VĐV', units),
          ('Lứa tuổi và nội dung', categories),
          ('Kết quả toàn đoàn', results),
          ('Chức danh người ký', signerTitle),
          ('Họ tên người ký', signerName),
        ])
          if (text.trim().isEmpty || text.contains(blank)) label,
        if (date == null) 'Ngày ký',
        if (grounds.contains(blank)) 'Căn cứ',
        if (remarks.contains(blank)) 'Đánh giá, kiến nghị',
      ];
}

/// A tournament's report: the organisers' draft, and the copy the federation received.
class TournamentReport {
  final String tournamentId;
  final ReportContent draft;
  final ReportContent? sent;
  final DateTime? sentAt;

  const TournamentReport({required this.tournamentId, required this.draft, this.sent, this.sentAt});

  factory TournamentReport.fromJson(Map<String, dynamic> j) => TournamentReport(
        tournamentId: j['tournament_id'] as String,
        draft: ReportContent.fromJson(Map<String, dynamic>.from(j['content'] as Map? ?? const {})),
        sent: j['sent_content'] == null ? null : ReportContent.fromJson(Map<String, dynamic>.from(j['sent_content'] as Map)),
        sentAt: DateTime.tryParse(j['sent_at'] as String? ?? '')?.toLocal(),
      );

  /// Every picture the draft or the sent copy still uses.
  Set<String> get photoPaths => {for (final p in draft.photos) p.path, for (final p in sent?.photos ?? const <ReportPhoto>[]) p.path};
}
