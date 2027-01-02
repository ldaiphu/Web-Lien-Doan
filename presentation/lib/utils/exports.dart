import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';

/// Lists the federation prints or files: club members, belt-exam and competition entries,
/// and the certificate lists with QR codes.
/// A tournament's lists name the club by its unit name there ("tên đơn vị tham gia").
List<String> _issuer(AppState s, String? clubId, {String? tournamentId}) => [
      kFederationName,
      if (clubId != null) (tournamentId == null ? s.clubName(clubId) : s.unitName(tournamentId, clubId)).toUpperCase(),
    ];

String _scope(AppState s, String? clubId, {String? tournamentId}) => clubId == null
    ? (tournamentId == null ? 'Tất cả câu lạc bộ' : 'Tất cả đơn vị')
    : (tournamentId == null ? s.clubName(clubId) : s.unitName(tournamentId, clubId));

List<String> _signers(String? clubId) =>
    clubId == null ? const ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'] : const ['Người lập biểu', 'Huấn luyện viên'];

/// ASCII file name, e.g. "danh_sach_vo_sinh_clb_da_lat".
String exportFileName(List<String> parts) => parts
    .map((p) => foldVietnamese(p).replaceAll(RegExp(r'[^a-z0-9]+'), '_'))
    .join('_')
    .replaceAll(RegExp(r'_+'), '_')
    .replaceAll(RegExp(r'^_|_$'), '');

/// The federation's public address.
const String kSiteOrigin = 'https://karatelamdong.com';

/// Site address for links and QR codes printed on paper: always the public domain, whichever
/// address the page was opened from, so printed cards and certificates keep working.
/// A local run (localhost, or this computer's Wi-Fi address from a tablet) links to itself for testing.
String siteOrigin() {
  final b = Uri.base;
  final h = b.host;
  // a preview on this computer, or on another device of the same Wi-Fi (192.168.x.x, 10.x.x.x, 172.16-31.x.x)
  final lan = RegExp(r'^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)\d').hasMatch(h);
  final local = (b.scheme == 'http' || b.scheme == 'https') && (h == 'localhost' || h == '127.0.0.1' || lan);
  return local ? b.origin : kSiteOrigin;
}

/// Page that a certificate QR code opens.
String certificateLink(String code) => '${siteOrigin()}/xac-nhan/$code';

/// Page that the QR code on a tournament card (athlete or official) opens.
String cardLink(String code) => '${siteOrigin()}/the/$code';

ExportTable athletesExport(AppState s, {String? clubId}) {
  final list = s.athletes.where((a) => clubId == null || a.clubId == clubId).toList()
    ..sort((a, b) {
      final c = compareVi(s.clubName(a.clubId), s.clubName(b.clubId));
      return c != 0 ? c : compareMembers(a, b, compareVi);
    });
  return ExportTable(
    issuer: _issuer(s, clubId),
    title: 'Danh sách thành viên câu lạc bộ',
    subtitle: '${_scope(s, clubId)} · Cập nhật ngày ${formatDate(DateTime.now())}',
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Họ và tên', width: 26),
      const ExportColumn('Chức vụ', width: 14),
      const ExportColumn('Năm sinh', width: 12, center: true),
      const ExportColumn('Giới tính', width: 10, center: true),
      const ExportColumn('Cấp đai', width: 20),
      const ExportColumn('Số chứng nhận', width: 16),
      const ExportColumn('Ngày cấp', width: 12, center: true),
      const ExportColumn('Số GCN Liên đoàn', width: 16),
      const ExportColumn('Ngày cấp GCN', width: 12, center: true),
      const ExportColumn('Điện thoại', width: 14),
      if (clubId == null) const ExportColumn('Câu lạc bộ', width: 22),
    ],
    rows: [
      for (final (i, a) in list.indexed)
        [
          i + 1,
          a.fullName,
          a.positionLabel,
          if (a.birthDate == null) a.birthYear else a.birthLabel,
          a.gender ?? '',
          a.beltRank ?? '',
          a.beltCertificateNo ?? '',
          a.beltCertificateDate == null ? '' : formatDate(a.beltCertificateDate),
          a.federationCertNo ?? '',
          a.federationCertDate == null ? '' : formatDate(a.federationCertDate),
          a.phone ?? '',
          if (clubId == null) s.clubName(a.clubId),
        ],
    ],
    signers: _signers(clubId),
  );
}

/// The empty sheet "Nhập từ Excel" reads back (`readMemberSheet`): the columns of the member list
/// above without STT and club, a few empty rows, and how to fill them in the subtitle (it must not
/// name both heading words, or the reader would take it for the heading).
ExportTable memberImportTemplate(AppState s, String clubId) => ExportTable(
      issuer: _issuer(s, clubId),
      title: 'Danh sách thành viên câu lạc bộ (mẫu nhập)',
      subtitle: 'Mỗi người một dòng, bắt đầu ngay dưới dòng tiêu đề. Giới tính: Nam hoặc Nữ. Chức vụ: để trống là Võ sinh, '
          'hoặc HLV, Trợ giảng, chức vụ khác ghi rõ (Trưởng CLB thêm trên web vì cần ảnh quyết định). '
          'Năm sinh: ghi đủ ngày/tháng/năm (dd/mm/yyyy), không có thì ghi năm. '
          'Cấp đai: VD Đai vàng, Đai xanh lá, Huyền đai Nhất đẳng. Ngày: dd/mm/yyyy. '
          'Ảnh: chèn ảnh thật (không dán đường dẫn), mỗi dòng một ảnh, thu nhỏ cho vừa khít trong ô.',
      columns: [
        for (final c in kMemberImportColumns)
          ExportColumn(c, width: switch (c) { 'Họ và tên' => 26, 'Cấp đai' || 'Ảnh chân dung' => 20, 'Năm sinh' || 'Giới tính' => 10, _ => 15 }),
      ],
      // tall enough for a portrait
      sheetRowHeight: 120,
      rows: [for (var i = 0; i < 40; i++) [for (final _ in kMemberImportColumns) '']],
    );

/// "Chia nhóm thi" on paper: the candidates in calling order with empty columns for the marks; only
/// group [only] when given.
ExportTable examGroupSheet(AppState s, BeltExam exam, List<BeltExamEntry> entries, ExamGrouping groups, {int? only}) {
  final byId = {for (final e in entries) e.id: e};
  final showClub = {for (final e in entries) e.clubId}.length > 1;
  final list = [for (final g in groups.groups) if (only == null || g.no == only) g];
  final mat = only != null && groups.mats > 1 ? list.firstOrNull?.mat : null;
  return ExportTable(
    issuer: _issuer(s, exam.clubId),
    title: only == null ? 'Danh sách nhóm thi' : 'Nhóm $only · ${examLevelName(list.firstOrNull?.level ?? '')}${mat == null ? '' : ' · Sàn $mat'}',
    subtitle: [exam.name, 'Ngày thi ${formatDate(exam.examDate)}', if (exam.examTime != null) 'Giờ thi ${exam.examTime}', ?exam.location].join(' · '),
    columns: [
      if (only == null) const ExportColumn('Nhóm', width: 8, center: true),
      if (only == null && groups.mats > 1) const ExportColumn('Sàn', width: 7, center: true),
      const ExportColumn('Số báo danh', width: 9, center: true),
      const ExportColumn('Họ và tên', width: 26),
      const ExportColumn('Năm sinh', width: 10, center: true),
      if (showClub) const ExportColumn('Câu lạc bộ', width: 20),
      const ExportColumn('Cấp đai thi', width: 16),
      for (final p in ExamPart.values) ExportColumn(p.label, width: 9, center: true),
      const ExportColumn('Ghi chú', width: 14),
    ],
    rows: [
      for (final g in list)
        for (final seat in g.seats)
          if (byId[seat.entryId] case final e?)
            [
              if (only == null) g.no,
              if (only == null && groups.mats > 1) g.mat,
              seat.number,
              e.fullName,
              e.birthYear,
              if (showClub) s.clubName(e.clubId),
              examLevelName(e.targetBelt),
              for (final _ in ExamPart.values) '',
              '',
            ],
    ],
    unit: 'thí sinh',
  );
}

/// The grading sheet the judges fill in at the exam ("Danh sách thi đai", the clubs' own form):
/// candidates by level from the lowest belt up, then club, then entry order, with empty columns for
/// the marks and "Giám khảo 1" / "Giám khảo 2" under the table. The site keeps no birthplace, so
/// "Nơi sinh" reads "Lâm Đồng", as on the certificates.
///
/// With [marks] it prints what the club typed in on the web.
ExportTable examGradingSheet(AppState s, BeltExam exam, List<BeltExamEntry> entries, {Map<String, ExamMarks>? marks}) {
  final clubs = {for (final e in entries) e.clubId};
  final showClub = clubs.length > 1;
  final list = examSheetOrder(entries);
  final organizer = exam.isClubExam && exam.clubId != null ? exam.clubId! : (clubs.length == 1 ? clubs.first : null);
  final clubName = organizer == null ? '' : s.clubName(organizer).trim();
  final named = clubName.isEmpty ? '' : (RegExp(r'^(clb|câu lạc bộ)\b', caseSensitive: false).hasMatch(clubName) ? ' $clubName' : ' CLB $clubName');
  final d = exam.examDate;
  String two(int v) => v.toString().padLeft(2, '0');
  final day = ' ngày ${two(d.day)}-${two(d.month)}-${d.year}';
  final where = [if (exam.examTime != null) 'Giờ thi ${exam.examTime}', if (exam.location != null) exam.location!].join(' · ');
  ExportColumn markOf(String title) => ExportColumn(title, width: 9, center: true);
  return ExportTable(
    issuer: _issuer(s, organizer),
    title: 'Danh sách thi đai$named$day',
    subtitle: [exam.name, if (where.isNotEmpty) where].join(' · '),
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Họ và tên', width: 26),
      const ExportColumn('Năm sinh', width: 10, center: true),
      const ExportColumn('Nơi sinh', width: 12),
      if (showClub) const ExportColumn('Câu lạc bộ', width: 20),
      const ExportColumn('Cấp đai thi', width: 16),
      markOf('Kata'),
      markOf('Waza'),
      markOf('Kumite'),
      markOf('Kihon'),
      markOf('Thể lực'),
      const ExportColumn('Ghi chú', width: 14),
    ],
    rows: [
      for (final (i, e) in list.indexed)
        [
          i + 1,
          e.fullName,
          e.birthYear,
          'Lâm Đồng',
          if (showClub) s.clubName(e.clubId),
          examLevelName(e.targetBelt),
          for (final p in ExamPart.values) marks?[e.id]?.marks[p]?.label ?? '',
          _markNote(marks?[e.id]),
        ],
    ],
    unit: 'thí sinh',
    signers: const ['Giám khảo 1', 'Giám khảo 2'],
    signNote: '',
    signersInSheet: true,
  );
}

/// The note printed next to the marks: an honour or a result chosen by hand, then the judges' note.
String _markNote(ExamMarks? m) => m == null
    ? ''
    : [
        if (m.result != ExamResult.passed && m.result != ExamResult.pending) m.result.label,
        if (m.note.trim().isNotEmpty) m.note.trim(),
      ].join(' · ');

/// Candidates in the order of the grading sheet: level from the lowest belt up, then the club that
/// entered first, then the oldest.
List<BeltExamEntry> examSheetOrder(List<BeltExamEntry> entries) {
  int level(BeltExamEntry e) {
    final i = examLevelIndex(e.targetBelt);
    return i < 0 ? kExamTargetBelts.length : i;
  }

  // clubs in the order of their first entry
  final firstEntry = <String, DateTime>{};
  for (final e in entries) {
    final at = e.createdAt ?? DateTime(0);
    if (firstEntry[e.clubId] == null || at.isBefore(firstEntry[e.clubId]!)) firstEntry[e.clubId] = at;
  }
  return [...entries]
    ..sort((a, b) {
      final l = level(a).compareTo(level(b));
      if (l != 0) return l;
      final c = firstEntry[a.clubId]!.compareTo(firstEntry[b.clubId]!);
      if (c != 0) return c;
      final k = a.clubId.compareTo(b.clubId);
      if (k != 0) return k;
      final y = a.birthYear.compareTo(b.birthYear);
      return y != 0 ? y : compareVi(a.fullName, b.fullName);
    });
}

/// Positions counted as club officials (cán bộ CLB): everyone but the students.
const kClubOfficialPositions = [MemberPosition.clubHead, MemberPosition.coach, MemberPosition.assistant, MemberPosition.other];

/// Member profiles holding one of [positions], by club, then position, then name.
List<Athlete> clubOfficials(AppState s, {String? clubId, required Set<MemberPosition> positions}) =>
    s.athletes.where((a) => (clubId == null || a.clubId == clubId) && positions.contains(a.position)).toList()
      ..sort((a, b) {
        final c = compareVi(s.clubName(a.clubId), s.clubName(b.clubId));
        return c != 0 ? c : compareMembers(a, b, compareVi);
      });

/// Columns the club officials list can be exported with (STT and name are always printed). The
/// officials' personal fields (brief "điều chỉnh lần 5") are off until picked.
enum OfficialExportField {
  position('Chức vụ', 16),
  birthYear('Năm sinh', 10, center: true),
  gender('Giới tính', 10, center: true),
  belt('Cấp đai', 20),
  certificateNo('Số chứng nhận', 16),
  certificateDate('Ngày cấp', 12, center: true),
  phone('Điện thoại', 14),
  ethnicity('Dân tộc', 10, byDefault: false),
  religion('Tôn giáo', 10, byDefault: false),
  hometown('Quê quán', 16, byDefault: false),
  residence('Thường trú / tạm trú', 20, byDefault: false),
  education('Trình độ văn hóa', 12, byDefault: false),
  occupation('Nghề nghiệp', 16, byDefault: false),
  workplace('Nơi công tác', 22, byDefault: false),
  qualification('Trình độ chuyên môn', 26, byDefault: false),

  /// Printed only when the list covers every club.
  club('Câu lạc bộ', 22);

  final String label;
  final double width;
  final bool center;

  /// Picked when the export opens.
  final bool byDefault;

  const OfficialExportField(this.label, this.width, {this.center = false, this.byDefault = true});

  static Set<OfficialExportField> get defaults => {for (final f in values) if (f.byDefault) f};

  Object? of(AppState s, Athlete a) => switch (this) {
        position => a.positionLabel,
        birthYear => a.birthYear,
        gender => a.gender ?? '',
        belt => a.beltRank ?? '',
        certificateNo => a.beltCertificateNo ?? '',
        certificateDate => a.beltCertificateDate == null ? '' : formatDate(a.beltCertificateDate),
        phone => a.phone ?? '',
        ethnicity => a.ethnicity ?? '',
        religion => a.religion ?? '',
        hometown => a.hometown ?? '',
        residence => a.residence ?? '',
        education => a.education ?? '',
        occupation => a.occupation ?? '',
        workplace => a.workplace ?? '',
        qualification => a.qualification ?? '',
        club => s.clubName(a.clubId),
      };
}

ExportTable clubOfficialsExport(
  AppState s, {
  String? clubId,
  required Set<MemberPosition> positions,
  Set<OfficialExportField> fields = const {...OfficialExportField.values},
}) {
  final list = clubOfficials(s, clubId: clubId, positions: positions);
  final roles = [for (final p in kClubOfficialPositions) if (positions.contains(p)) p.label].join(', ');
  final chosen = [
    for (final f in OfficialExportField.values)
      if (fields.contains(f) && (f != OfficialExportField.club || clubId == null)) f,
  ];
  return ExportTable(
    issuer: _issuer(s, clubId),
    title: 'Danh sách cán bộ câu lạc bộ',
    subtitle: '${_scope(s, clubId)} · $roles · Cập nhật ngày ${formatDate(DateTime.now())}',
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Họ và tên', width: 26),
      for (final f in chosen) ExportColumn(f.label, width: f.width, center: f.center),
    ],
    rows: [
      for (final (i, a) in list.indexed) [i + 1, a.fullName, for (final f in chosen) f.of(s, a)],
    ],
    signers: _signers(clubId),
  );
}

ExportTable examExport(AppState s, BeltExam exam, {String? clubId}) {
  final list = s.examEntries.where((e) => e.examId == exam.id && (clubId == null || e.clubId == clubId)).toList()
    ..sort(s.compareExamEntries);
  final where = exam.location == null ? '' : ' · ${exam.location}';
  return ExportTable(
    issuer: _issuer(s, clubId),
    title: 'Danh sách đăng ký thi thăng đai',
    subtitle: '${exam.name} · Ngày thi ${formatDate(exam.examDate)}$where · ${_scope(s, clubId)}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 26),
      ExportColumn('Năm sinh', width: 10, center: true),
      ExportColumn('Giới tính', width: 10, center: true),
      ExportColumn('Câu lạc bộ', width: 22),
      ExportColumn('Đai hiện tại', width: 18),
      ExportColumn('Đai dự thi', width: 18),
      ExportColumn('Kết quả', width: 12, center: true),
    ],
    rows: [
      for (final (i, e) in list.indexed)
        [
          i + 1,
          e.fullName,
          e.birthYear,
          e.gender ?? '',
          s.clubName(e.clubId),
          e.currentBelt ?? '',
          e.targetBelt,
          e.result == ExamResult.pending ? '' : e.result.label,
        ],
    ],
    signers: _signers(clubId),
  );
}

/// Athletes registered for a tournament, one row per category, with the fee of each row and
/// the total for those who see the fees (officials are listed by [tournamentOfficialsExport]).
ExportTable tournamentExport(AppState s, Tournament t, {String? clubId, List<String>? signers, bool withFees = true}) {
  final fees = TournamentFees.compute(t, s.registrations);
  // the automatic order: Kata (individual, then team), then Kumite (individual, then team), then others
  final order = t.inCategoryOrder(t.categories);
  int categoryRank(String c) {
    final i = order.indexOf(c);
    return i < 0 ? order.length : i;
  }

  // Per unit, category by category in that order: individual entries by name, teams by number
  // with their members together.
  final list = s.registrations.where((r) => r.tournamentId == t.id && !r.isCoach && (clubId == null || r.clubId == clubId)).toList()
    ..sort((a, b) {
      final k = compareVi(s.unitName(t.id, a.clubId), s.unitName(t.id, b.clubId));
      if (k != 0) return k;
      final c = categoryRank(a.category).compareTo(categoryRank(b.category));
      if (c != 0) return c;
      if (t.isTeam(a.category)) {
        final n = (a.teamNo ?? 1).compareTo(b.teamNo ?? 1);
        if (n != 0) return n;
        // members in the order they were entered, so the team fee (on the first) heads the team
        final e = (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0));
        if (e != 0) return e;
      }
      final n = compareVi(a.fullName, b.fullName);
      if (n != 0) return n;
      return (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0));
    });
  final where = t.location == null ? '' : ' · ${t.location}';
  final showClub = clubId == null;
  final showTeam = t.teamCategories.isNotEmpty;
  // Fees only for the club itself, masters and the thư ký giải.
  final showFee = withFees && t.hasFees && s.canSeeTournamentFees(t.id);
  final people = {for (final r in list) r.personKey}.length;
  final teams = {for (final r in list) if (t.isTeam(r.category)) r.teamKey}.length;
  final total = list.fold<int>(0, (sum, r) => sum + fees.amountOf(r));
  // column of "Nội dung thi đấu" ("Đội" follows it)
  final category = showClub ? 5 : 4;
  final columns = [
    const ExportColumn('STT', width: 6, center: true),
    const ExportColumn('Họ và tên', width: 26),
    const ExportColumn('Năm sinh', width: 10, center: true),
    const ExportColumn('Giới tính', width: 10, center: true),
    if (showClub) const ExportColumn('Đơn vị', width: 22),
    const ExportColumn('Nội dung thi đấu', width: 32),
    if (showTeam) const ExportColumn('Đội', width: 8, center: true),
    if (showFee) const ExportColumn('Lệ phí (đ)', width: 14, money: true),
  ];
  return ExportTable(
    issuer: _issuer(s, clubId, tournamentId: t.id),
    title: 'Danh sách vận động viên đăng ký thi đấu',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}$where · ${_scope(s, clubId, tournamentId: t.id)}',
    columns: columns,
    rows: [
      for (final (i, r) in list.indexed)
        [
          i + 1,
          r.fullName,
          r.birthYear,
          r.gender,
          if (showClub) s.unitName(t.id, r.clubId),
          t.categoryLabel(r.category),
          if (showTeam) t.isTeam(r.category) ? 'Đội ${r.teamNo ?? 1}' : '',
          if (showFee) fees.amountOf(r),
        ],
    ],
    totalRow: showFee ? ['', 'Tổng cộng', for (var i = 2; i < columns.length - 1; i++) '', total] : null,
    // a team is one entry however many members it has
    summary: 'Tổng cộng: $people vận động viên, ${list.where((r) => !t.isTeam(r.category)).length + teams} nội dung thi đấu'
        '${teams > 0 ? ' (mỗi đội tính 1, trong đó $teams đội)' : ''}${showFee ? '; tổng lệ phí ${formatVnd(total)}' : ''}.',
    signers: signers ?? _signers(clubId),
    // a team's category and number print once over its members' rows; individual rows keep
    // their own category on every row, so the sheet can be filtered and checked in Excel
    mergeColumns: {category, if (showTeam) category + 1},
    rowGroups: [for (final r in list) t.isTeam(r.category) ? r.teamKey : null],
  );
}

/// Officials of the clubs (trưởng đoàn, huấn luyện viên, săn sóc viên).
ExportTable tournamentOfficialsExport(AppState s, Tournament t, {String? clubId}) {
  int rank(String role) {
    final i = kCoachRoles.indexOf(role);
    return i < 0 ? kCoachRoles.length : i;
  }

  final list = s.registrations.where((r) => r.tournamentId == t.id && r.isCoach && (clubId == null || r.clubId == clubId)).toList()
    ..sort((a, b) {
      final k = compareVi(s.unitName(t.id, a.clubId), s.unitName(t.id, b.clubId));
      if (k != 0) return k;
      final c = rank(a.category).compareTo(rank(b.category));
      return c != 0 ? c : compareVi(a.fullName, b.fullName);
    });
  final where = t.location == null ? '' : ' · ${t.location}';
  if (clubId == null) {
    // every unit (brief "điều chỉnh lần 5"): its number and name in one merged cell over the rows of
    // its officials; a unit with athletes but no official yet gets one row saying so
    final units = _tournamentUnits(s, t);
    final rows = <List<Object?>>[];
    for (final (i, u) in units.indexed) {
      final officials = list.where((r) => r.clubId == u).toList();
      if (officials.isEmpty) {
        rows.add([i + 1, s.unitName(t.id, u), 'Chưa đăng ký cán bộ', '', '', '']);
      } else {
        for (final r in officials) {
          rows.add([i + 1, s.unitName(t.id, u), r.fullName, r.category, r.birthYear, r.gender]);
        }
      }
    }
    return ExportTable(
      issuer: _issuer(s, null),
      title: 'Danh sách cán bộ đơn vị (trưởng đoàn, huấn luyện viên, săn sóc viên)',
      subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}$where',
      columns: const [
        ExportColumn('STT', width: 6, center: true),
        ExportColumn('Đơn vị', width: 28),
        ExportColumn('Họ và tên', width: 26),
        ExportColumn('Chức danh', width: 18),
        ExportColumn('Năm sinh', width: 10, center: true),
        ExportColumn('Giới tính', width: 10, center: true),
      ],
      rows: rows,
      mergeColumns: const {0, 1},
      summary: 'Tổng cộng: ${list.length} cán bộ của ${units.length} đơn vị.',
      signers: _signers(null),
    );
  }
  return ExportTable(
    issuer: _issuer(s, clubId, tournamentId: t.id),
    title: 'Danh sách cán bộ đơn vị (trưởng đoàn, huấn luyện viên, săn sóc viên)',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}$where · ${_scope(s, clubId, tournamentId: t.id)}',
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Họ và tên', width: 28),
      const ExportColumn('Năm sinh', width: 10, center: true),
      const ExportColumn('Giới tính', width: 10, center: true),
      const ExportColumn('Chức danh', width: 22),
    ],
    rows: [
      for (final (i, r) in list.indexed)
        [
          i + 1,
          r.fullName,
          r.birthYear,
          r.gender,
          r.category,
        ],
    ],
    signers: _signers(clubId),
  );
}

/// Units with any registration in [t], sorted by name.
List<String> _tournamentUnits(AppState s, Tournament t) =>
    TournamentOverview.compute(t, s.registrations).units.toList()..sort((a, b) => compareVi(s.unitName(t.id, a), s.unitName(t.id, b)));

/// Signature boxes of the copies handed to each unit to check and sign.
const kUnitCopySigners = ['Đại diện CLB', 'Tổ kiểm tra'];

/// The athletes list, one copy per unit from its own page (its own sheet in Excel), in the order of
/// "Tên các đơn vị tham gia", each signed by the unit and the checking team.
ExportTable tournamentExportByUnit(AppState s, Tournament t) => ExportTable(
      title: 'Danh sách vận động viên đăng ký thi đấu (từng đơn vị)',
      columns: const [ExportColumn('')],
      rows: const [],
      parts: [
        for (final (i, u) in tournamentUnitOrder(s, t).indexed)
          if (s.registrations.any((r) => r.tournamentId == t.id && r.clubId == u && !r.isCoach))
            // the checking team has no use for the fees
            _named(tournamentExport(s, t, clubId: u, signers: kUnitCopySigners, withFees: false), '${i + 1}. ${s.unitName(t.id, u)}'),
      ],
    );

/// The weigh-in sheet, one copy per unit with Kumite weight entries, in the order and numbers of
/// "Tên các đơn vị tham gia", each signed by the unit and the checking team.
ExportTable weighInByUnit(AppState s, Tournament t) {
  final order = tournamentUnitOrder(s, t);
  final parts = <ExportTable>[];
  for (final (i, u) in order.indexed) {
    final sheet = weighInSheet(t, s.registrations,
        unitName: (x) => s.unitName(t.id, x),
        clubId: u,
        unitOrder: order,
        signers: kUnitCopySigners,
        verdictOf: (r) => s.weighInOf(r)?.result,
        weightOf: (r) => s.weighInOf(r)?.weightKg,
        confirmationOf: (u) => s.weighConfirmationOf(t.id, u));
    if (sheet.rows.isNotEmpty) parts.add(_named(sheet, '${i + 1}. ${s.unitName(t.id, u)}'));
  }
  return ExportTable(title: 'Danh sách cân ký (từng đơn vị)', columns: const [ExportColumn('')], rows: const [], parts: parts);
}

/// [table] with an Excel sheet name, for a book.
ExportTable _named(ExportTable table, String sheet) => ExportTable(
      issuer: table.issuer,
      title: table.title,
      subtitle: table.subtitle,
      columns: table.columns,
      rows: table.rows,
      signers: table.signers,
      qrLinks: table.qrLinks,
      qrTitle: table.qrTitle,
      unit: table.unit,
      totalRow: table.totalRow,
      summary: table.summary,
      createdAt: table.createdAt,
      mergeColumns: table.mergeColumns,
      rowGroups: table.rowGroups,
      headingRows: table.headingRows,
      issuerNote: table.issuerNote,
      headerDate: table.headerDate,
      preamble: table.preamble,
      closing: table.closing,
      signerNames: table.signerNames,
      signerImages: table.signerImages,
      signNote: table.signNote,
      recipients: table.recipients,
      portrait: table.portrait,
      signersInSheet: table.signersInSheet,
      dated: table.dated,
      sheetName: sheet,
    );

/// The units of [t] in the order (and numbering) of "Tên các đơn vị tham gia", which the weigh-in sheet follows.
List<String> tournamentUnitOrder(AppState s, Tournament t) => _tournamentUnits(s, t);

/// The units taking part in [t] with their numbers (brief "điều chỉnh lần 5": "danh sách tên CLB").
ExportTable tournamentUnitsExport(AppState s, Tournament t) {
  final units = _tournamentUnits(s, t);
  final regs = s.registrations.where((r) => r.tournamentId == t.id).toList();
  final showTeam = t.teamCategories.isNotEmpty;
  final where = t.location == null ? '' : ' · ${t.location}';
  final guests = units.where((u) => s.clubs.any((c) => c.id == u && c.guest)).length;
  // a unit competing under another name than its club's shows both
  final renamed = units.any((u) => s.unitName(t.id, u) != s.clubName(u));
  return ExportTable(
    title: 'Danh sách đơn vị tham gia giải',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}$where',
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Tên đơn vị', width: 34),
      if (renamed) const ExportColumn('Câu lạc bộ', width: 26),
      const ExportColumn('Loại', width: 18),
      const ExportColumn('Số VĐV', width: 10, center: true),
      const ExportColumn('Tổng nội dung thi đấu', width: 12, center: true),
      if (showTeam) const ExportColumn('Số đội', width: 10, center: true),
      const ExportColumn('Cán bộ', width: 10, center: true),
    ],
    rows: [
      for (final (i, u) in units.indexed)
        () {
          final o = TournamentOverview.compute(t, regs.where((r) => r.clubId == u));
          final guest = s.clubs.any((c) => c.id == u && c.guest);
          return <Object?>[
            i + 1,
            s.unitName(t.id, u),
            if (renamed) s.clubName(u),
            guest ? 'Đơn vị ngoài liên đoàn' : 'CLB thành viên',
            o.athletes,
            o.entries,
            if (showTeam) o.teams,
            o.officials,
          ];
        }(),
    ],
    unit: 'đơn vị',
    summary: 'Tổng cộng: ${units.length} đơn vị'
        '${guests == 0 ? '' : ' (${units.length - guests} CLB thành viên, $guests đơn vị ngoài liên đoàn)'}.',
    signers: _signers(null),
  );
}

/// The federation's list of referees.
ExportTable refereesExport(AppState s) => ExportTable(
      title: 'Danh sách trọng tài',
      columns: const [
        ExportColumn('STT', width: 6, center: true),
        ExportColumn('Họ và tên', width: 28),
        ExportColumn('Năm sinh', width: 10, center: true),
        ExportColumn('Cấp bậc', width: 20),
        ExportColumn('Bằng cấp', width: 20),
        ExportColumn('Đơn vị', width: 26),
        ExportColumn('Số điện thoại', width: 16, center: true),
      ],
      rows: [
        for (final (i, r) in s.referees.indexed)
          [i + 1, r.fullName, r.birthYear, r.level == RefereeLevel.none ? '' : r.level.label, r.licence, r.unit, r.phone],
      ],
      unit: 'trọng tài',
      issuer: _issuer(s, null),
      signers: _signers(null),
    );

/// The referees of a tournament, without phone numbers: the whole list, then one copy per mat for its
/// head to check attendance on and sign. Before anyone has a mat, the list alone.
ExportTable tournamentRefereesExport(AppState s, Tournament t, List<TournamentReferee> people) {
  final subtitle = '${t.name} · ${formatDateRange(t.startDate, t.days)}${t.location == null ? '' : ' · ${t.location}'}';
  final table = people.any((p) => p.atTable);
  final title = table ? 'Danh sách trọng tài, thư ký và tổ bảng điểm' : 'Danh sách trọng tài';
  final whole = ExportTable(
    title: title,
    subtitle: subtitle,
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 28),
      ExportColumn('Nhiệm vụ', width: 20),
      ExportColumn('Sàn', width: 8, center: true),
      ExportColumn('Cấp bậc', width: 20),
      ExportColumn('Bằng cấp', width: 18),
      ExportColumn('Đơn vị', width: 26),
    ],
    rows: [
      for (final (i, p) in people.indexed)
        [i + 1, p.name, p.role, p.mat, p.level == RefereeLevel.none ? '' : p.level.label, p.licence, p.unit],
    ],
    unit: 'người',
    issuer: _issuer(s, null),
    signers: _signers(null),
    sheetName: 'Toàn giải',
  );
  final mats = {for (final p in people) ?p.mat}.toList()..sort();
  if (mats.isEmpty) return whole;
  return ExportTable(
    title: title,
    columns: const [ExportColumn('')],
    rows: const [],
    parts: [whole, for (final m in mats) _matReferees(s, t, m, people, subtitle)],
  );
}

/// One mat's copy: a morning and an afternoon box per day (up to two days) and a note.
ExportTable _matReferees(AppState s, Tournament t, int mat, List<TournamentReferee> people, String subtitle) {
  final own = [for (final p in people) if (p.mat == mat) p]..sort(TournamentReferee.compare);
  String names(String role) => [for (final p in people) if (p.role == role && (p.mat == mat || p.wholeTournament)) p.name].join(', ');
  final chief = names(TournamentReferee.chief);
  final head = names(TournamentReferee.matChief);
  return ExportTable(
    title: 'Danh sách trọng tài sàn $mat',
    subtitle: chief.isEmpty ? subtitle : '$subtitle · Tổng trọng tài: $chief',
    columns: [
      const ExportColumn('STT', width: 8, center: true),
      const ExportColumn('Họ và tên', width: 28),
      const ExportColumn('Nhiệm vụ', width: 16),
      const ExportColumn('Đơn vị', width: 24),
      if (t.days <= 2)
        for (var d = 1; d <= t.days; d++) ...[
          ExportColumn(t.days == 1 ? 'Sáng' : 'Sáng ngày $d', width: 9, center: true),
          ExportColumn(t.days == 1 ? 'Chiều' : 'Chiều ngày $d', width: 9, center: true),
        ]
      else
        for (var d = 1; d <= t.days && d <= 6; d++) ExportColumn('Ngày $d', width: 8, center: true),
      const ExportColumn('Ghi chú', width: 18),
    ],
    rows: [
      for (final (i, p) in own.indexed)
        [
          i + 1, p.name, p.role, p.unit, //
          for (var k = 0; k < (t.days <= 2 ? t.days * 2 : t.days.clamp(1, 6)); k++) null,
          null,
        ],
    ],
    unit: 'người',
    issuer: _issuer(s, null),
    signers: const ['Tổng trọng tài', 'Trưởng sàn'],
    signerNames: [chief, head],
    portrait: t.days == 1,
    sheetName: 'Sàn $mat',
  );
}

/// Medal standings by unit ("tổng sắp huy chương"): gold, then silver, then bronze.
ExportTable medalTallyExport(AppState s, Tournament t) {
  final tally = s.medalTallyOf(t);
  final where = t.location == null ? '' : ' · ${t.location}';
  return ExportTable(
    title: 'Bảng tổng sắp huy chương',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}$where',
    columns: const [
      ExportColumn('Hạng', width: 8, center: true),
      ExportColumn('Đơn vị', width: 40),
      ExportColumn('Vàng', width: 10, center: true),
      ExportColumn('Bạc', width: 10, center: true),
      ExportColumn('Đồng', width: 10, center: true),
      ExportColumn('Tổng', width: 10, center: true),
    ],
    rows: [for (final r in tally.rows) <Object?>[r.rank, r.name, r.gold, r.silver, r.bronze, r.total]],
    totalRow: ['', 'Tổng cộng', tally.gold, tally.silver, tally.bronze, tally.total],
    unit: 'đơn vị',
    summary: '${tally.rows.length} đơn vị đoạt huy chương, ${tally.categories} nội dung đã có kết quả. '
        'Xếp hạng theo số huy chương vàng, rồi bạc, rồi đồng; đơn vị bằng nhau cùng hạng.',
    signers: _signers(null),
  );
}

/// "Báo cáo tổng kết giải": who took part, the categories held, the fees (for those who see them) and
/// the medal standings, on one A4 page to file after the tournament.
ExportTable tournamentReportExport(AppState s, Tournament t) {
  final o = TournamentOverview.compute(t, s.registrations);
  final tally = s.medalTallyOf(t);
  final guests = o.units.where(s.isGuestClub).length;
  final where = t.location == null ? '' : ' · ${t.location}';
  final entered = o.categories.where((c) => c.entries > 0).length;
  final showFees = t.hasFees && s.canSeeTournamentFees(t.id);
  final paragraphs = <ExportParagraph>[
    ExportParagraph(
      '${o.units.length} đơn vị${guests > 0 ? ' (${o.units.length - guests} câu lạc bộ của liên đoàn, $guests đơn vị ngoài liên đoàn)' : ''}.',
      lead: '1. Đơn vị tham gia:',
    ),
    ExportParagraph(
      '${o.athletes} vận động viên (${o.men} nam, ${o.women} nữ) và ${o.officials} cán bộ đơn vị; '
      '${o.entries} nội dung thi đấu đã đăng ký${o.teams > 0 ? ' (mỗi đội tính 1, trong đó ${o.teams} đội)' : ''}'
      '${o.late > 0 ? '; ${o.late} lượt đăng ký muộn' : ''}.',
      lead: '2. Vận động viên:',
    ),
    ExportParagraph(
      '$entered/${t.categories.length} nội dung có vận động viên đăng ký, ${tally.categories} nội dung đã có kết quả.',
      lead: '3. Nội dung thi đấu:',
    ),
  ];
  if (showFees) {
    final fees = TournamentFees.compute(t, s.registrations);
    final clubs = fees.byClub.values.toList();
    final paid = clubs.where((c) => s.feeConfirmed(FeeKind.tournament, t.id, c.clubId)).toList();
    final unpaid = [for (final c in clubs) if (!s.feeConfirmed(FeeKind.tournament, t.id, c.clubId)) c]
      ..sort((a, b) => compareVi(s.unitName(t.id, a.clubId), s.unitName(t.id, b.clubId)));
    final paidTotal = paid.fold<int>(0, (v, c) => v + c.total);
    paragraphs.add(ExportParagraph(
      'Tổng phải thu ${formatVnd(fees.total)}; đã xác nhận ${formatVnd(paidTotal)} của ${paid.length}/${clubs.length} đơn vị'
      '${unpaid.isEmpty ? '.' : '; chưa xác nhận ${formatVnd(fees.total - paidTotal)}: '
          '${unpaid.map((c) => '${s.unitName(t.id, c.clubId)} (${formatVnd(c.total)})').join(', ')}.'}',
      lead: '4. Lệ phí:',
    ));
  }
  paragraphs.add(ExportParagraph(
    tally.rows.isEmpty
        ? 'Chưa có kết quả.'
        : '${tally.rows.length} đơn vị đoạt huy chương: ${tally.gold} vàng, ${tally.silver} bạc, ${tally.bronze} đồng '
            '(xếp hạng theo vàng, rồi bạc, rồi đồng).',
    lead: '${showFees ? 5 : 4}. Tổng sắp huy chương:',
  ));
  return ExportTable(
    title: 'Báo cáo tổng kết giải',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}$where',
    portrait: true,
    preamble: paragraphs,
    columns: const [
      ExportColumn('Hạng', width: 8, center: true),
      ExportColumn('Đơn vị', width: 40),
      ExportColumn('Vàng', width: 10, center: true),
      ExportColumn('Bạc', width: 10, center: true),
      ExportColumn('Đồng', width: 10, center: true),
      ExportColumn('Tổng', width: 10, center: true),
    ],
    rows: [for (final r in tally.rows) <Object?>[r.rank, r.name, r.gold, r.silver, r.bronze, r.total]],
    totalRow: tally.rows.isEmpty ? null : ['', 'Tổng cộng', tally.gold, tally.silver, tally.bronze, tally.total],
    unit: 'đơn vị',
    signers: const ['Thư ký giải', 'Trưởng ban tổ chức'],
  );
}

/// Medal label of a place as the organisers' results sheet writes it: 3 and 4 are both bronze.
String _placeMedal(int place) => switch (place) { 1 => 'Huy chương vàng', 2 => 'Huy chương bạc', _ => 'Huy chương đồng' };

/// [t]'s categories that have a result, in the tournament's own order (age group, then weight
/// class): the sheet read out at a medal ceremony lists what was decided so far (the user,
/// 2027-01-01, instead of the order results came in). The results sheet and the certificate
/// print run use it.
List<String> resultCategoryOrder(AppState s, Tournament t) => t.inCategoryOrder({for (final r in s.resultsOf(t.id)) r.category});

/// Results of [t] as the organisers' sheet lays them out: a numbered heading per category with a
/// result ([resultCategoryOrder]), then the four places (vàng, bạc, đồng, đồng), left empty while
/// not entered. A team lists each member on a row of their own, as each gets a certificate, with
/// the medal and the unit printed once over them.
/// The results sheet; with [clubId] only that unit's medals, in the categories it won one.
ExportTable tournamentResultsExport(AppState s, Tournament t, {String? clubId}) {
  final results = s.resultsOf(t.id).where((r) => clubId == null || r.clubId == clubId).toList();
  final categories = resultCategoryOrder(s, t);
  String unitOf(TournamentResult r) =>
      (r.clubName?.trim().isNotEmpty ?? false) ? r.clubName!.trim() : s.unitName(t.id, r.clubId);
  // a team's members: from its certificates once written into profiles, else from its entries
  List<String> membersOf(TournamentResult r) {
    final certs = s.certificates.where((c) => !c.forBelt && !c.revoked && c.resultId == r.id).map((c) => c.fullName).toList();
    if (certs.isNotEmpty) return certs..sort(compareVi);
    final reg = s.registrations.where((x) => x.id == r.registrationId).firstOrNull;
    final names = reg == null ? <String>[] : s.teamMembers(reg.teamKey).map((m) => m.fullName).toList();
    return names.isEmpty ? [r.fullName] : (names..sort(compareVi));
  }

  final rows = <List<Object?>>[];
  final groups = <String?>[];
  final headings = <int>{};
  var full = 0;
  var n = 0;
  for (final c in categories) {
    // one unit's sheet leaves out the categories it won nothing in
    if (clubId != null && !results.any((x) => x.category == c)) continue;
    headings.add(rows.length);
    rows.add(['${++n}. ${t.categoryLabel(c)}']);
    groups.add(null);
    var filled = 0;
    for (final place in const [1, 2, 3, 4]) {
      final r = results.where((x) => x.category == c && x.place == place).firstOrNull;
      if (r == null) {
        if (clubId != null) continue;
        rows.add([_placeMedal(place), '', '']);
        groups.add(null);
        continue;
      }
      filled++;
      final team = t.isTeam(c);
      for (final name in team ? membersOf(r) : [r.fullName]) {
        rows.add([_placeMedal(place), name, unitOf(r)]);
        groups.add(team ? 'result:${r.id}' : null);
      }
    }
    if (filled == 4) full++;
  }

  final where = t.location == null ? '' : ' · ${t.location}';
  return ExportTable(
    title: clubId == null ? 'Kết quả thi đấu' : 'Kết quả thi đấu – ${s.unitName(t.id, clubId)}',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}$where',
    columns: const [
      ExportColumn('Thành tích', width: 22),
      ExportColumn('Họ và tên', width: 32),
      ExportColumn('Đơn vị', width: 32),
    ],
    rows: rows,
    headingRows: headings,
    mergeColumns: const {0, 2},
    rowGroups: groups,
    portrait: true,
    summary: clubId == null
        ? '${categories.length} nội dung thi đấu, $full nội dung đã nhập đủ 4 thành tích.'
        : '${results.length} thành tích trong $n nội dung thi đấu.',
    signers: _signers(null),
  );
}

/// Fee summary per club (the accountant's checklist), with the confirmation status.
ExportTable tournamentFeeSummaryExport(AppState s, Tournament t) {
  final fees = TournamentFees.compute(t, s.registrations);
  final clubs = fees.byClub.values.toList()..sort((a, b) => compareVi(s.unitName(t.id, a.clubId), s.unitName(t.id, b.clubId)));
  int sum(int Function(ClubFees c) f) => clubs.fold(0, (v, c) => v + f(c));
  final confirmed = clubs.where((c) => s.feeConfirmed(FeeKind.tournament, t.id, c.clubId)).toList();
  final where = t.location == null ? '' : ' · ${t.location}';
  String price(int? v) => v == null ? 'chưa đặt' : formatVnd(v);
  return ExportTable(
    title: 'Bảng tổng hợp lệ phí thi đấu',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}$where · '
        'Cá nhân nội dung 1: ${price(t.feeIndividual1)} · nội dung 2 trở đi: ${price(t.feeIndividual2 ?? t.feeIndividual1)} · '
        'đồng đội 4 người: ${price(t.feeTeam4)} · đồng đội 7 người: ${price(t.feeTeam7)}'
        '${t.feeLate == null ? '' : ' · đăng ký muộn: ${price(t.feeLate)}/VĐV'}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Đơn vị', width: 26),
      ExportColumn('Số VĐV', width: 9, center: true),
      ExportColumn('Số cán bộ', width: 9, center: true),
      ExportColumn('Cá nhân ND 1', width: 10, center: true),
      ExportColumn('Cá nhân ND 2+', width: 10, center: true),
      ExportColumn('Đội 4 người', width: 10, center: true),
      ExportColumn('Đội 7 người', width: 10, center: true),
      ExportColumn('VĐV đăng ký muộn', width: 10, center: true),
      ExportColumn('Tổng lệ phí (đ)', width: 15, money: true),
      ExportColumn('Xác nhận', width: 14, center: true),
    ],
    rows: [
      for (final (i, c) in clubs.indexed)
        [
          i + 1,
          s.unitName(t.id, c.clubId),
          c.athletes,
          c.officials,
          c.individualFirst,
          c.individualFurther,
          c.teams4,
          c.teams7,
          c.lateAthletes,
          c.total,
          s.feeConfirmed(FeeKind.tournament, t.id, c.clubId) ? 'Đã nộp đủ' : 'Chưa xác nhận',
        ],
    ],
    totalRow: [
      '',
      'Tổng cộng',
      sum((c) => c.athletes),
      sum((c) => c.officials),
      sum((c) => c.individualFirst),
      sum((c) => c.individualFurther),
      sum((c) => c.teams4),
      sum((c) => c.teams7),
      sum((c) => c.lateAthletes),
      fees.total,
      '${confirmed.length}/${clubs.length}',
    ],
    summary: 'Tổng cộng: ${clubs.length} đơn vị; tổng lệ phí ${formatVnd(fees.total)}; '
        'đã xác nhận ${confirmed.length} đơn vị (${formatVnd(confirmed.fold<int>(0, (v, c) => v + c.total))}).',
    signers: const ['Người lập biểu', 'Kế toán', 'Liên đoàn Karate tỉnh Lâm Đồng'],
  );
}

/// Club directory (contact page), grouped by area then name.
ExportTable contactsExport(AppState s) {
  final list = [...s.directory]
    ..sort((a, b) {
      final c = compareVi(a.area ?? '~', b.area ?? '~');
      return c != 0 ? c : compareVi(a.name, b.name);
    });
  return ExportTable(
    title: 'Danh bạ câu lạc bộ trực thuộc',
    subtitle: 'Cập nhật ngày ${formatDate(DateTime.now())}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Câu lạc bộ', width: 24),
      ExportColumn('Khu vực', width: 14),
      ExportColumn('Địa chỉ tập luyện', width: 34),
      ExportColumn('Điện thoại', width: 16),
      ExportColumn('Người phụ trách', width: 20),
      ExportColumn('Lịch tập', width: 24),
      ExportColumn('Email', width: 22),
      ExportColumn('Số võ sinh', width: 10, center: true),
    ],
    rows: [
      for (final (i, c) in list.indexed)
        [
          i + 1,
          c.listed ? c.name : '${c.name} (đang ẩn)',
          c.area ?? '',
          c.address ?? '',
          c.shownPhone ?? '',
          c.shownPerson ?? '',
          c.schedule ?? '',
          c.email ?? '',
          c.athletes,
        ],
    ],
    signers: const ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'],
  );
}

/// Medal winners of a tournament with their certificate QR codes (after
/// "Cập nhật thành tích vào hồ sơ").
ExportTable tournamentCertificatesExport(AppState s, Tournament t) {
  // Team rows have one certificate per member (linked by result id).
  final rows = <(TournamentResult, String, Certificate?)>[];
  for (final r in s.resultsOf(t.id)) {
    final members = s.certificates.where((c) => !c.forBelt && c.resultId == r.id).toList()
      ..sort((a, b) => compareVi(a.fullName, b.fullName));
    if (members.isEmpty) {
      rows.add((r, r.fullName, s.certificateFor(forBelt: false, sourceId: r.id)));
    } else {
      for (final c in members) {
        rows.add((r, c.fullName, c));
      }
    }
  }
  return ExportTable(
    title: 'Danh sách cấp giấy chứng nhận thành tích',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}${t.location == null ? '' : ' · ${t.location}'}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 24),
      ExportColumn('Câu lạc bộ', width: 20),
      ExportColumn('Nội dung', width: 28),
      ExportColumn('Huy chương', width: 13, center: true),
      ExportColumn('Mã chứng nhận', width: 16, center: true),
    ],
    rows: [
      for (final (i, (r, name, c)) in rows.indexed)
        [
          i + 1,
          name,
          r.clubName ?? s.clubName(r.clubId),
          t.categoryLabel(r.category),
          r.medal.label.replaceFirst('Huy chương ', ''),
          c?.code ?? 'Chưa cấp',
        ],
    ],
    qrLinks: [
      for (final (_, _, c) in rows)
        switch (c) {
          final c? when !c.revoked => certificateLink(c.code),
          _ => null,
        },
    ],
    unit: 'giấy chứng nhận',
    signers: const ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'],
  );
}

/// Passed members of a belt exam with their certificate QR codes (a passed check level gets none).
ExportTable examCertificatesExport(AppState s, BeltExam exam) {
  final list = s.examEntries.where((e) => e.examId == exam.id && e.result.passes && !isExamCheckLevel(e.targetBelt)).toList()
    ..sort((a, b) {
      final c = compareVi(s.clubName(a.clubId), s.clubName(b.clubId));
      return c != 0 ? c : compareVi(a.fullName, b.fullName);
    });
  return ExportTable(
    title: 'Danh sách cấp giấy chứng nhận thăng đai',
    subtitle: '${exam.name} · Ngày thi ${formatDate(exam.examDate)}${exam.location == null ? '' : ' · ${exam.location}'}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 22),
      ExportColumn('Năm sinh', width: 10, center: true),
      ExportColumn('Câu lạc bộ', width: 18),
      ExportColumn('Đai được cấp', width: 18),
      ExportColumn('Danh hiệu', width: 12, center: true),
      ExportColumn('Số giấy', width: 14, center: true),
      ExportColumn('Mã chứng nhận', width: 16, center: true),
    ],
    rows: [
      for (final (i, e) in list.indexed)
        [
          i + 1,
          e.fullName,
          e.birthYear,
          s.clubName(e.clubId),
          e.targetBelt,
          e.result.isHonor ? e.result.label : '',
          s.certificateFor(forBelt: true, sourceId: e.id)?.serialLabel ?? '',
          s.certificateFor(forBelt: true, sourceId: e.id)?.code ?? 'Chưa cấp',
        ],
    ],
    qrLinks: [
      for (final e in list)
        switch (s.certificateFor(forBelt: true, sourceId: e.id)) {
          final c? when !c.revoked => certificateLink(c.code),
          _ => null,
        },
    ],
    unit: 'giấy chứng nhận',
    signers: const ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'],
  );
}

/// The federation's decision recognising the results of a belt exam, in the layout of its own
/// paper: every candidate with a result goes in the appendix (passes and fails), ordered by level,
/// then by the order the clubs registered, then by entry. The number and the day stay blank for the
/// office; nothing about the federation is made up (an unknown signer's name stays blank).
ExamDecision examDecision(AppState s, BeltExam exam) {
  final entries = s.examEntries.where((e) => e.examId == exam.id && e.result != ExamResult.pending).indexed.toList()
    ..sort((a, b) {
      final at = a.$2.createdAt, bt = b.$2.createdAt;
      final c = at == null || bt == null ? 0 : at.compareTo(bt);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  final clubOrder = <String>[];
  for (final (_, e) in entries) {
    if (!clubOrder.contains(e.clubId)) clubOrder.add(e.clubId);
  }
  final rows = [
    for (final (_, e) in entries)
      (
        e.clubId,
        ExamDecisionRow(
          name: e.fullName,
          birthYear: e.birthYear,
          club: s.clubName(e.clubId),
          level: e.targetBelt,
          passed: e.result.passes,
          honor: e.result.isHonor ? e.result.label : '',
        ),
      ),
  ];
  final clubOf = {for (final (club, r) in rows) r: club};
  return ExamDecision(
    wording: s.formWording,
    examDate: exam.examDate,
    place: exam.location?.trim() ?? '',
    rows: ExamDecision.sortRows([for (final (_, r) in rows) r], clubOrder: (r) => clubOrder.indexOf(clubOf[r]!)),
    clubs: [for (final c in clubOrder) s.clubName(c)],
    signerTitle: s.federation.signerTitle?.trim() ?? '',
    signerName: s.federation.signerName?.trim() ?? '',
  );
}

/// Number of [exam]'s request ("Số: n/TTr-CLB"): the club's exams of the same year in order of exam date,
/// from 1 for its first exam of the year. Rejected proposals keep their place: their request was sent.
int examRequestSerial(AppState s, BeltExam exam) {
  final year = exam.examDate.year;
  final mine = [for (final e in s.beltExams) if (e.clubId == exam.clubId && e.examDate.year == year) e]
    ..sort((a, b) {
      final c = a.examDate.compareTo(b.examDate);
      return c != 0 ? c : (a.id ?? '').compareTo(b.id ?? '');
    });
  final i = mine.indexWhere((e) => e.id == exam.id);
  return i < 0 ? mine.length + 1 : i + 1;
}

/// The decision forming [exam]'s judging board, with [judges] and [number] as the kế toán typed them
/// (else those saved with the exam). The request it quotes is the organizer's latest application
/// sent for this exam.
ExamBoardDecision examBoardDecision(AppState s, BeltExam exam, {List<ExamJudge>? judges, String? number}) {
  final clubId = exam.clubId;
  DateTime? requestDate;
  if (clubId != null) {
    for (final d in s.documents) {
      if (d.kind != DocumentKind.examApplication || d.examId != exam.id || d.clubId != clubId) continue;
      final at = d.createdAt;
      if (at != null && (requestDate == null || at.isAfter(requestDate))) requestDate = at;
    }
  }
  return ExamBoardDecision(
    wording: s.formWording,
    examDate: exam.examDate,
    examTime: exam.examTime ?? '',
    commune: exam.commune?.trim() ?? '',
    location: exam.location?.trim() ?? '',
    clubs: clubId == null ? const [] : [for (final c in [clubId, ...exam.guestClubIds]) s.clubName(c)],
    requestSerial: clubId == null ? null : examRequestSerial(s, exam),
    requestDate: requestDate?.toLocal(),
    judges: judges ?? exam.judges,
    number: number ?? exam.decisionNo ?? '',
    signerTitle: s.federation.signerTitle?.trim() ?? '',
    signerName: s.federation.signerName?.trim() ?? '',
  );
}

/// The club's "Tờ trình tổ chức thi lên đai" for [exam], counted from the list as it stands now
/// (every candidate of the exam). Only club exams have one. [signature]: the signed-in head's,
/// drawn above their name.
ExamRequest examRequest(AppState s, BeltExam exam, {Uint8List? signature}) {
  final clubId = exam.clubId!;
  final entries = s.examEntries.where((e) => e.examId == exam.id).indexed.toList()
    ..sort((a, b) {
      final at = a.$2.createdAt, bt = b.$2.createdAt;
      final c = at == null || bt == null ? 0 : at.compareTo(bt);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return ExamRequest(
    wording: s.formWording,
    clubName: s.clubName(clubId),
    commune: exam.commune?.trim() ?? '',
    location: exam.location?.trim() ?? '',
    examDate: exam.examDate,
    examTime: exam.examTime ?? '',
    headName: clubHeadName(s, clubId),
    signature: signature,
    serial: examRequestSerial(s, exam),
    rows: [
      for (final (_, e) in entries)
        ExamRequestRow(
          name: e.fullName,
          birthYear: e.birthYear,
          gender: e.gender ?? '',
          club: s.clubName(e.clubId),
          currentBelt: e.currentBelt ?? '',
          level: e.targetBelt,
        ),
    ],
  );
}

/// "Nhóm 2: từ 11 đến 15 tuổi", or the range alone when the group's name only says it.
String entryGroupHeading(AgeGroup g) {
  final range = switch ((g.minAge, g.maxAge)) {
    (final a?, final b?) => 'từ $a đến $b tuổi',
    (final a?, null) => 'từ $a tuổi trở lên',
    (null, final b?) => 'đến $b tuổi',
    _ => '',
  };
  if (g.label == g.range) return range.isEmpty ? '' : '${range[0].toUpperCase()}${range.substring(1)}';
  return range.isEmpty ? g.name.trim() : '${g.name.trim()}: $range';
}

/// [clubId]'s "Danh sách đăng ký thi đấu" for [t] as entered now: the men's list, then the women's (the
/// user: "tách danh sách nam danh sách nữ ra"), each by age group (youngest first, categories without one
/// last), then the tournament's category order; individual entries by name, a team on one line over its
/// members ("Kumite đồng đội nam 2" when the unit has several in that category). A person goes by their
/// own gender, a team by its category's (else its first member's). The team leader is its "Trưởng đoàn"
/// entry, the phone from that person's profile. Signed by the Trưởng CLB, or by the unit's representative
/// for a unit outside the federation.
TournamentEntryList tournamentEntryList(AppState s, Tournament t, String clubId, {Uint8List? signature}) {
  final mine = [for (final r in s.registrations) if (r.tournamentId == t.id && r.clubId == clubId) r];
  final athletes = [for (final r in mine) if (!r.isCoach) r];
  final leaders = [for (final r in mine) if (r.isCoach && r.category == 'Trưởng đoàn') r];
  String phoneOf(Registration r) => s.athletes.where((a) => a.id != null && a.id == r.athleteId).firstOrNull?.phone?.trim() ?? '';
  String sex(String? g) => switch (composeVi(g ?? '').trim().toLowerCase()) { 'nam' => 'Nam', 'nữ' => 'Nữ', _ => '' };
  EntryPerson person(Registration r) => (name: r.fullName, year: r.birthYear, gender: r.gender);

  // the rows of one gender, by age group in age order; a category without one goes to a group
  // without a heading, last
  List<EntryListGroup> groupsOf(String gender) {
    final groups = <String, (AgeGroup?, List<EntryListRow>)>{};
    for (final c in t.inCategoryOrder({for (final r in athletes) r.category})) {
      final rows = <EntryListRow>[];
      final entries = athletes.where((r) => r.category == c);
      if (t.isTeam(c)) {
        final teams = <int, List<Registration>>{};
        for (final r in entries) {
          teams.putIfAbsent(r.teamNo ?? 1, () => []).add(r);
        }
        final numbers = teams.keys.toList()..sort();
        for (final no in numbers) {
          final members = teams[no]!;
          final teamSex = sex(t.categoryGenders[c]).isNotEmpty ? sex(t.categoryGenders[c]) : sex(members.first.gender);
          if (teamSex != gender) continue;
          rows.add(EntryListRow(numbers.length > 1 ? '$c $no' : c, [for (final r in members) person(r)]));
        }
      } else {
        for (final r in entries.where((r) => sex(r.gender) == gender).toList()..sort((a, b) => compareVi(a.fullName, b.fullName))) {
          rows.add(EntryListRow(c, [person(r)]));
        }
      }
      if (rows.isEmpty) continue;
      final g = t.categoryAges[c];
      groups.putIfAbsent(g == null ? '' : entryGroupHeading(g), () => (g, <EntryListRow>[])).$2.addAll(rows);
    }
    int byAge((AgeGroup?, List<EntryListRow>) a, (AgeGroup?, List<EntryListRow>) b) {
      if (a.$1 == null || b.$1 == null) return a.$1 == null ? (b.$1 == null ? 0 : 1) : -1;
      final min = (a.$1!.minAge ?? 0).compareTo(b.$1!.minAge ?? 0);
      return min != 0 ? min : (a.$1!.maxAge ?? 999).compareTo(b.$1!.maxAge ?? 999);
    }

    final ordered = groups.entries.toList()..sort((a, b) => byAge(a.value, b.value));
    return [
      // one group without age groups at all needs no heading
      for (final e in ordered) EntryListGroup(ordered.length == 1 && e.value.$1 == null ? '' : e.key, e.value.$2),
    ];
  }

  return TournamentEntryList(
    wording: s.formWording,
    tournamentName: t.name,
    unitName: s.unitName(t.id, clubId),
    leaderName: leaders.map((r) => r.fullName.trim()).where((n) => n.isNotEmpty).join(', '),
    leaderPhone: leaders.map(phoneOf).where((p) => p.isNotEmpty).join(', '),
    signerTitle: s.isGuestClub(clubId) ? 'ĐẠI DIỆN ĐƠN VỊ' : 'TRƯỞNG CÂU LẠC BỘ',
    signerName: s.isGuestClub(clubId) ? '' : clubHeadName(s, clubId),
    signature: signature,
    sections: [
      for (final (gender, title) in [('Nam', 'DANH SÁCH NAM'), ('Nữ', 'DANH SÁCH NỮ'), ('', 'CHƯA GHI GIỚI TÍNH')])
        if (groupsOf(gender) case final groups when groups.isNotEmpty) EntryListSection(title, groups),
    ],
  );
}

/// Name of [clubId]'s Trưởng CLB: the signed-in head's own profile, else the head account the
/// federation sees, else the member profile marked Trưởng CLB; empty when none is known.
String clubHeadName(AppState s, String clubId) {
  if (s.isClubHead && s.activeClubId == clubId) {
    final own = s.myProfile?.fullName.trim() ?? '';
    if (own.isNotEmpty) return own;
  }
  for (final p in s.clubPeople) {
    if (p.isHead && p.account.clubId == clubId && p.name.trim().isNotEmpty) return p.name.trim();
  }
  for (final a in s.athletes) {
    if (a.clubId == clubId && a.position == MemberPosition.clubHead && a.fullName.trim().isNotEmpty) return a.fullName.trim();
  }
  return '';
}

/// Quarterly income and expense report of the federation office: every line, or sums by category.
ExportTable financeExport(AppState s, FinanceReport r, {required bool summary}) {
  final rows = <List<Object?>>[];
  final headings = <int>{};
  void heading(String text) {
    headings.add(rows.length);
    rows.add([text]);
  }

  void part(String title, List<FinanceLine> lines, List<FinanceSum> sums, {required bool income}) {
    heading(title);
    if (summary) {
      for (final (i, x) in sums.indexed) {
        rows.add([i + 1, x.category, x.count, income ? x.amount : null, income ? null : x.amount]);
      }
    } else {
      for (final (i, l) in lines.indexed) {
        final e = l.line;
        rows.add([
          i + 1,
          formatDate(e.date),
          e.description,
          e.party ?? '',
          e.category,
          income ? e.amount : null,
          income ? null : e.amount,
          e.note ?? '',
        ]);
      }
    }
  }

  part('I. PHẦN THU', r.income, r.incomeByCategory, income: true);
  part('II. PHẦN CHI', r.expenses, r.expensesByCategory, income: false);
  final signer = s.federation.signerName ?? '';
  return ExportTable(
    title: 'Báo cáo ${summary ? 'tổng hợp' : 'chi tiết'} thu chi ${r.quarter.label}',
    subtitle: 'Từ ngày ${formatDate(r.quarter.start)} đến ngày ${formatDate(r.quarter.lastDay)}',
    columns: summary
        ? const [
            ExportColumn('STT', width: 6, center: true),
            ExportColumn('Khoản mục', width: 34),
            ExportColumn('Số khoản', width: 10, center: true),
            ExportColumn('Thu (đ)', width: 16, money: true),
            ExportColumn('Chi (đ)', width: 16, money: true),
          ]
        : const [
            ExportColumn('STT', width: 6, center: true),
            ExportColumn('Ngày', width: 15, center: true),
            ExportColumn('Nội dung', width: 34),
            ExportColumn('Người nộp / nhận', width: 22),
            ExportColumn('Khoản mục', width: 20),
            ExportColumn('Thu (đ)', width: 15, money: true),
            ExportColumn('Chi (đ)', width: 15, money: true),
            ExportColumn('Ghi chú', width: 18),
          ],
    rows: rows,
    headingRows: headings,
    totalRow: summary
        ? ['', 'Cộng phát sinh', r.income.length + r.expenses.length, r.totalIncome, r.totalExpense]
        : ['', '', 'Cộng phát sinh', '', '', r.totalIncome, r.totalExpense, ''],
    summary: 'Tồn đầu quý: ${formatVnd(r.opening)}; tổng thu: ${formatVnd(r.totalIncome)}; '
        'tổng chi: ${formatVnd(r.totalExpense)}; tồn cuối quý: ${formatVnd(r.closing)}.',
    portrait: summary,
    signers: ['Người lập biểu', s.federation.signerTitle ?? 'Chủ tịch'],
    signerNames: ['', signer],
  );
}

/// The confirmed VIP plans and website fees of [year], oldest first.
ExportTable webFeesExport(AppState s, int year) {
  final paid = [for (final p in s.webPayments) if (p.confirmed && p.day.year == year) p]..sort((a, b) => a.day.compareTo(b.day));
  return ExportTable(
    title: 'Sổ thu VIP và phí sử dụng web năm $year',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Ngày', width: 14, center: true),
      ExportColumn('Câu lạc bộ', width: 28),
      ExportColumn('Nội dung', width: 30),
      ExportColumn('Người nộp', width: 22),
      ExportColumn('Số tiền (đ)', width: 16, money: true),
      ExportColumn('Ghi chú', width: 20),
    ],
    rows: [
      for (final (i, p) in paid.indexed)
        [
          i + 1,
          formatDate(p.day),
          p.clubName,
          p.kind == WebPaymentKind.vip ? p.label : 'Phí web cho giải: ${p.label}',
          p.payerName ?? '',
          p.amount,
          p.note ?? '',
        ],
    ],
    totalRow: ['', '', 'Cộng', '', '', paid.fold<int>(0, (n, p) => n + p.amount), ''],
    unit: 'khoản',
  );
}

/// "Lịch thi đấu": one page (sheet) per mat with the expected start of each category, its entries and
/// bouts, for the tables at the mats and the units; [timeline] is the live one for the staff, the
/// saved one for everyone else.
ExportTable scheduleExport(AppState s, Tournament t, List<List<ScheduledCategory>> timeline, ScheduleSettings settings) {
  final days = t.days > 1;
  final awards = scheduleAwards(timeline, settings);
  return ExportTable(
    title: 'Lịch thi đấu',
    columns: const [ExportColumn('')],
    rows: const [],
    parts: [
      for (final (i, mat) in timeline.indexed)
        if (mat.isNotEmpty)
          _named(
            ExportTable(
              issuer: _issuer(s, null, tournamentId: t.id),
              title: 'LỊCH THI ĐẤU – THẢM ${i + 1}',
              subtitle: '${t.name} · giờ dự kiến, có thể sớm hoặc muộn hơn',
              columns: const [
                ExportColumn('STT', width: 6, center: true),
                ExportColumn('Giờ dự kiến', width: 12, center: true),
                ExportColumn('Nội dung thi đấu', width: 60),
              ],
              // the medal ceremonies among the categories, by time; every mat stops for them
              rows: [
                for (final (_, _, row) in [
                  for (final (n, c) in mat.indexed)
                    (c.empty ? 1 << 30 : c.start, n, <Object>[n + 1, c.empty ? 'Không đủ VĐV' : scheduleSpan(c.start, c.end, days: days), t.categoryLabel(c.category)]),
                  for (final a in awards) (a.start, -1, <Object>['', scheduleSpan(a.start, a.end, days: days), a.label.toUpperCase()]),
                ]..sort((x, y) => x.$1 != y.$1 ? x.$1.compareTo(y.$1) : x.$2.compareTo(y.$2)))
                  row,
              ],
              summary: '${mat.where((c) => !c.empty).length} nội dung'
                  '${mat.any((c) => !c.empty) ? ' · dự kiến xong lúc ${clockOf(mat.where((c) => !c.empty).last.end)}' : ''}',
            ),
            'Thảm ${i + 1}',
          ),
    ],
  );
}
