import 'package:data/data.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';

String _nn(int n) => n.toString().padLeft(2, '0');

/// The report as the site can write it by itself: names, dates and figures from the tournament's
/// entries and results. What the site does not know (referees or a committee never typed) is left as
/// "……" for the organisers to fill in.
ReportContent tournamentReportDraft(AppState s, Tournament t, TournamentDecisions decisions) {
  const blank = ReportContent.blank;
  final request = s.tournamentRequests.where((r) => r.approved && r.tournamentId == t.id).firstOrNull;
  final no = (decisions.planNo ?? '').trim();
  final chief = decisions.committee.where((m) => m.role == 'Trưởng ban').firstOrNull;
  return withReportFigures(
    s,
    t,
    ReportContent(
      organizer: request == null ? 'Ban tổ chức giải' : 'CLB Karate ${ExamDecision.shortClubName(s.clubName(request.clubId))}',
      place: 'Lâm Đồng',
      date: DateTime.now(),
      tournamentName: t.name.trim(),
      grounds: [
        if (no.isNotEmpty)
          'Căn cứ Quyết định số ${no.contains('/') ? no : '$no/QĐ-LĐKRT'} của Liên đoàn Karate tỉnh Lâm Đồng về việc tổ chức ${t.name.trim()};',
        'Căn cứ Điều lệ ${t.name.trim()};',
      ].join('\n'),
      time: tournamentDatesPhrase(t.startDate, t.days),
      location: (t.location ?? '').trim().isEmpty ? blank : t.location!.trim(),
      committee: decisions.committee.isEmpty
          ? '- Trưởng ban: $blank;\n- Phó Trưởng ban: $blank;\n- Các thành viên: $blank.'
          : [
              for (final m in decisions.committee)
                '- ${m.role.trim().isEmpty ? 'Ủy viên' : m.role.trim()}: ${m.salutation} ${m.name.trim()}'
                    '${m.position.trim().isEmpty ? '' : ', ${m.position.trim()}'};',
            ].join('\n'),
      referees: s.refereesOf(t.id).isNotEmpty
          ? refereeReportText(s.refereesOf(t.id))
          : '- Số lượng: $blank trọng tài. Trong đó:\n+ Trọng tài quốc tế: $blank trọng tài;\n+ Trọng tài quốc gia: $blank trọng tài;\n'
          '+ Trọng tài tỉnh: $blank trọng tài.',
      signerTitle: 'TM. BAN TỔ CHỨC\nTRƯỞNG BAN',
      signerName: chief?.name.trim() ?? '',
    ),
  );
}

/// [c] with the figures (units, athletes, categories, standings) counted again from the site.
ReportContent withReportFigures(AppState s, Tournament t, ReportContent c) {
  final o = TournamentOverview.compute(t, s.registrations);
  final tally = s.medalTallyOf(t);
  final guests = o.units.where(s.isGuestClub).length;
  final own = o.units.length - guests;
  final held = [
    for (final k in o.categories)
      if (k.entries > 0) k.category,
  ];
  final ages = <String>[];
  for (final k in held) {
    final label = t.categoryAges[k]?.label;
    if (label != null && !ages.contains(label)) ages.add(label);
  }
  // "Kata cá nhân nam, nữ", one line per discipline and kind
  final kinds = <String, Set<int>>{};
  for (final k in held) {
    final key = CategorySortKey.of(k, age: t.categoryAges[k], kind: t.kindOf(k), gender: t.categoryGenders[k]);
    final name = key.discipline == CategoryDiscipline.other ? 'Nội dung khác' : '${key.discipline.label} ${key.team ? 'đồng đội' : 'cá nhân'}';
    (kinds[name] ??= {}).add(key.gender);
  }
  String genders(Set<int> g) => [if (g.contains(0)) ' nam', if (g.contains(1)) ' nữ', if (g.contains(2)) ' nam nữ phối hợp'].join(',');
  String units(Iterable<MedalTallyRow> rows) => rows.map((r) => r.name).join('; ');
  final rows = tally.rows;
  return ReportContent(
    organizer: c.organizer,
    number: c.number,
    place: c.place,
    date: c.date,
    tournamentName: c.tournamentName,
    grounds: c.grounds,
    time: c.time,
    location: c.location,
    committee: c.committee,
    referees: c.referees,
    remarks: c.remarks,
    signerTitle: c.signerTitle,
    signerName: c.signerName,
    photos: c.photos,
    units: '- Tổng số đoàn tham dự: ${_nn(o.units.length)} đoàn'
        '${guests == 0 ? '' : ', trong đó: ${_nn(own)} câu lạc bộ của Liên đoàn, ${_nn(guests)} đơn vị ngoài Liên đoàn'};\n'
        '- Tổng số VĐV tham dự: ${o.athletes} VĐV (${o.men} nam, ${o.women} nữ).',
    categories: [
      if (ages.isNotEmpty) '- Các lứa tuổi: ${_nn(ages.length)} lứa tuổi tham gia thi đấu, gồm: ${ages.join(', ')}.',
      '- Tổng số nội dung thi đấu cá nhân và đồng đội: ${_nn(held.length)} nội dung${kinds.isEmpty ? '.' : ', bao gồm:'}',
      for (final e in kinds.entries) '+ ${e.key}${genders(e.value)};',
      if (tally.total > 0)
        '- Tổng số huy chương được trao: ${tally.total} huy chương, trong đó HCV ${tally.gold}, HCB ${tally.silver}, HCĐ ${tally.bronze}.',
    ].join('\n'),
    results: rows.isEmpty
        ? '- Giải Nhất toàn đoàn: ${ReportContent.blank};\n- Giải Nhì toàn đoàn: ${ReportContent.blank};\n- Giải Ba toàn đoàn: ${ReportContent.blank}.'
        : [
            '- Giải Nhất toàn đoàn: ${rows.first.name};',
            if (rows.length > 1) '- Giải Nhì toàn đoàn: ${rows[1].name};',
            // two third prizes, as the federation's tournaments give them
            if (rows.length > 2) '- Giải Ba toàn đoàn: ${units(rows.skip(2).take(2))}.',
          ].join('\n'),
    tally: [
      for (final r in rows) ReportMedalRow(rank: r.rank, name: r.name, gold: r.gold, silver: r.silver, bronze: r.bronze),
    ],
  );
}

/// "Đã gửi 27/12/2026 lúc 14:05".
String reportSentLabel(DateTime? at) => at == null
    ? 'Đã gửi Liên đoàn'
    : 'Đã gửi Liên đoàn ${formatDate(at)} lúc ${_nn(at.hour)}:${_nn(at.minute)}';
