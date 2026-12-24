/// What the thư ký giải checks before the lists go to SET ("Kiểm tra trước khi chốt"), and the
/// weigh-in sheet of the Kumite weight categories ("Danh sách cân ký").
library;

import 'category_order.dart';
import 'export.dart';
import 'models.dart';
import 'weigh_in.dart';

/// One kind of problem, with a line per case.
class TournamentCheck {
  /// `single`, `short-team`, `duplicate`, `unfit`, `no-gender`, `no-portrait`, `unsigned`, `unpaid`, `empty`.
  final String key;
  final String title;

  /// Shown as a warning (red) or only for information (the categories nobody entered).
  final bool warn;
  final List<String> lines;

  const TournamentCheck(this.key, this.title, this.lines, {this.warn = true});
}

/// Vietnamese order without accents (đ after d), for sorting units and names.
int _compare(String a, String b) => _fold(a).compareTo(_fold(b));

String _fold(String s) {
  const accents = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  const plain = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final buf = StringBuffer();
  for (final ch in s.trim().toLowerCase().replaceAll(RegExp('[\u0300-\u036f]'), '').split('')) {
    final i = accents.indexOf(ch);
    buf.write(i >= 0 ? plain[i] : ch);
  }
  return buf.toString();
}

/// How many athletes (teams, for a team category) and different units [entries] of category [c]
/// have, and whether that meets the organisers' rule ([Tournament.minCategoryEntries],
/// [Tournament.minCategoryUnits]).
({int count, int units, bool enough}) categoryStrength(Tournament t, String c, Iterable<Registration> entries) {
  final count = t.isTeam(c) ? {for (final r in entries) r.teamKey}.length : {for (final r in entries) r.personKey}.length;
  final units = {for (final r in entries) r.clubId}.length;
  return (count: count, units: units, enough: count >= t.minCategoryEntries && units >= t.minCategoryUnits);
}

/// The rule as the organisers write it: "3 VĐV từ 3 đơn vị".
String categoryRule(Tournament t, {bool team = false}) =>
    '${t.minCategoryEntries} ${team ? 'đội' : 'VĐV'} từ ${t.minCategoryUnits} đơn vị';

/// Members a team needs to compete, as the federation counts them: Kumite three for a team of
/// seven (men), two for a team of four (women); Kata three.
int teamMinimum(String category, CategoryKind kind) => CategoryDiscipline.of(category) == CategoryDiscipline.kumite
    ? (kind == CategoryKind.team7 ? 3 : 2)
    : 3;

/// The checks of [t] that found something, in the order they are fixed. [signedUnits]: units that
/// sent their signed list; [paidUnits]: units whose fee is confirmed, null when the fees are not
/// shown to the account.
List<TournamentCheck> tournamentChecks(
  Tournament t,
  Iterable<Registration> all, {
  required String Function(String clubId) unitName,
  Set<String> signedUnits = const {},
  Set<String>? paidUnits,
}) {
  final regs = [for (final r in all) if (r.tournamentId == t.id) r];
  final athletes = [for (final r in regs) if (!r.isCoach) r];
  String who(Registration r) => '${r.fullName.trim()} (${r.birthYear}) · ${unitName(r.clubId)}';
  final single = <String>[], empty = <String>[], short = <String>[];
  for (final c in t.inCategoryOrder(t.categories)) {
    final inCat = athletes.where((r) => r.category == c).toList();
    if (inCat.isEmpty) {
      empty.add(t.categoryLabel(c));
      continue;
    }
    if (t.isTeam(c)) {
      final teams = <String, List<Registration>>{};
      for (final r in inCat) {
        (teams[r.teamKey] ??= []).add(r);
      }
      final s = categoryStrength(t, c, inCat);
      if (!s.enough) {
        // the whole category is cancelled: its short teams need no line of their own
        final names = [for (final m in teams.values) '${unitName(m.first.clubId)} Đội ${m.first.teamNo ?? 1}']..sort(_compare);
        single.add('${t.categoryLabel(c)} · ${s.count} đội, ${s.units} đơn vị (${names.join(', ')})');
        continue;
      }
      final need = teamMinimum(c, t.kindOf(c));
      for (final members in teams.values) {
        if (members.length < need) {
          final r = members.first;
          short.add('${t.categoryLabel(c)} · ${unitName(r.clubId)} · Đội ${r.teamNo ?? 1}: ${members.length}/$need người');
        }
      }
    } else {
      final s = categoryStrength(t, c, inCat);
      if (!s.enough) {
        final people = <String, Registration>{for (final r in inCat) r.personKey: r};
        single.add('${t.categoryLabel(c)} · ${s.count} VĐV, ${s.units} đơn vị (${[for (final r in people.values) who(r)].join('; ')})');
      }
    }
  }
  final seen = <String>{}, duplicate = <String>[];
  for (final r in athletes) {
    if (!seen.add('${r.personKey}|${r.category}')) duplicate.add('${who(r)} · ${t.categoryLabel(r.category)}');
  }
  final unfit = [
    for (final r in athletes)
      if (!t.fitsGender(r.category, r.gender.trim().isEmpty ? null : r.gender) || !t.fitsAge(r.category, r.birthYear))
        '${who(r)} · ${r.gender.trim().isEmpty ? '' : '${r.gender} · '}${t.categoryLabel(r.category)}',
  ];
  final people = <String, Registration>{};
  for (final r in athletes) {
    people.putIfAbsent(r.personKey, () => r);
  }
  final noGender = [for (final r in people.values) if (r.gender.trim().isEmpty) who(r)];
  final noPortrait = <String, Registration>{};
  for (final r in athletes.where((r) => (r.portraitPath ?? '').isEmpty)) {
    // a person counts as without portrait only if none of their entries has one
    if (athletes.any((x) => x.personKey == r.personKey && (x.portraitPath ?? '').isNotEmpty)) continue;
    noPortrait.putIfAbsent(r.personKey, () => r);
  }
  final units = {for (final r in regs) r.clubId}.toList()..sort((a, b) => _compare(unitName(a), unitName(b)));
  return [
    for (final c in [
      TournamentCheck('single', 'Nội dung chưa đủ ${categoryRule(t)} (đồng đội: ${categoryRule(t, team: true)})', single),
      TournamentCheck('short-team', 'Đội chưa đủ người thi', short),
      TournamentCheck('duplicate', 'VĐV đăng ký trùng một nội dung', duplicate),
      TournamentCheck('unfit', 'VĐV không hợp giới tính hoặc lứa tuổi của nội dung', unfit),
      TournamentCheck('no-gender', 'VĐV chưa có giới tính', noGender),
      TournamentCheck('no-portrait', 'VĐV chưa có ảnh chân dung (thẻ in không có ảnh)', [for (final r in noPortrait.values) who(r)]),
      TournamentCheck('unsigned', 'Đơn vị chưa gửi danh sách có chữ ký', [for (final u in units) if (!signedUnits.contains(u)) unitName(u)]),
      if (paidUnits != null)
        TournamentCheck('unpaid', 'Đơn vị chưa được xác nhận lệ phí', [for (final u in units) if (!paidUnits.contains(u)) unitName(u)]),
      TournamentCheck('empty', 'Nội dung chưa có VĐV đăng ký', empty, warn: false),
    ])
      if (c.lines.isNotEmpty) c,
  ];
}

/// The weigh-in sheet, unit by unit (the user: "danh sách cân ký theo CLB, xuất ra theo thứ tự xuất tên
/// đơn vị tham gia"): units in [unitOrder] (the order and numbers of "Tên các đơn vị tham gia"; by name
/// when null), a heading per unit, then its athletes in the individual Kumite categories with a weight, by
/// the tournament's category order and name, with empty cells for the weight read on the scale and the
/// verdict.
ExportTable weighInSheet(
  Tournament t,
  Iterable<Registration> all, {
  required String Function(String clubId) unitName,
  String? clubId,
  List<String>? unitOrder,
  List<String> signers = const ['Đại diện CLB', 'Tổ kiểm tra'],
  WeighResult? Function(Registration r)? verdictOf,
  double? Function(Registration r)? weightOf,
  WeighInConfirmation? Function(String clubId)? confirmationOf,
}) {
  final rows = <List<Object?>>[];
  final headings = <int>{};
  final order = t.inCategoryOrder(t.categories);
  final weighed = [
    for (final r in all)
      if (r.tournamentId == t.id &&
          !r.isCoach &&
          !t.isTeam(r.category) &&
          CategoryDiscipline.of(r.category) == CategoryDiscipline.kumite &&
          categoryWeight(r.category).$1 != null)
        r,
  ];
  final present = {for (final r in weighed) r.clubId};
  final units = [
    ...?unitOrder,
    ...([for (final u in present) if (!(unitOrder ?? const []).contains(u)) u]..sort((a, b) => _compare(unitName(a), unitName(b)))),
  ];
  String limitOf(String c) {
    final (weight, above) = categoryWeight(c);
    final kg = weight == weight!.roundToDouble() ? '${weight.toInt()}' : '$weight'.replaceAll('.', ',');
    return above ? 'Trên $kg kg' : 'Đến $kg kg';
  }

  var people = 0, unitsListed = 0;
  final counts = <WeighResult?, int>{};
  for (final (i, u) in units.indexed) {
    if (clubId != null && u != clubId) continue;
    final inUnit = [for (final r in weighed) if (r.clubId == u) r]..sort((a, b) {
        final c = order.indexOf(a.category).compareTo(order.indexOf(b.category));
        return c != 0 ? c : _compare(a.fullName, b.fullName);
      });
    if (inUnit.isEmpty) continue;
    headings.add(rows.length);
    rows.add(['${i + 1}. ${unitName(u)} (${inUnit.length} VĐV)']);
    unitsListed++;
    for (final (k, r) in inUnit.indexed) {
      // the verdict marked on the web, if any; the actual weight is written by hand on the day
      final v = verdictOf?.call(r);
      counts[v] = (counts[v] ?? 0) + 1;
      final kg = weightOf?.call(r);
      rows.add([k + 1, r.fullName.trim(), r.birthYear, t.categoryLabel(r.category), limitOf(r.category), kg == null ? '' : formatKg(kg), v?.label ?? '', '']);
      people++;
    }
  }
  // one unit's sheet carries the signature its trưởng đoàn drew at the scales
  final confirmed = clubId == null ? null : confirmationOf?.call(clubId);
  String two(int n) => n.toString().padLeft(2, '0');
  final at = confirmed?.confirmedAt;
  final confirmedLine = confirmed == null
      ? null
      : 'Đơn vị đã xác nhận kết quả cân trên web: ${confirmed.signerName}'
          '${at == null ? '' : ', lúc ${two(at.hour)}:${two(at.minute)} ngày ${two(at.day)}/${two(at.month)}/${at.year}'}.';
  return ExportTable(
    title: 'Danh sách cân ký',
    subtitle: '${t.name}${clubId == null ? '' : ' · ${unitName(clubId)}'}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 26),
      ExportColumn('Năm sinh', width: 10, center: true),
      ExportColumn('Nội dung', width: 24),
      ExportColumn('Hạng cân', width: 14, center: true),
      ExportColumn('Cân thực tế (kg)', width: 14, center: true),
      ExportColumn('Kết quả cân', width: 14, center: true),
      ExportColumn('Ghi chú', width: 16),
    ],
    rows: rows,
    headingRows: headings,
    summary: [
      'Tổng cộng: $people lượt cân của $unitsListed đơn vị.',
      if (verdictOf != null && people > 0)
        'Kết quả cân trên web: ${[
          for (final v in WeighResult.values) '${counts[v] ?? 0} ${v.label.toLowerCase()}',
          '${counts[null] ?? 0} chưa cân',
        ].join(', ')}.',
      ?confirmedLine,
    ].join(' '),
    signerNames: confirmed == null ? const [] : [confirmed.signerName, ''],
    signerImages: confirmed == null ? const [] : [confirmed.signature, null],
    signers: signers,
    // the weigh-in is signed the day the sheet is printed
    dated: true,
    signersInSheet: true,
  );
}
