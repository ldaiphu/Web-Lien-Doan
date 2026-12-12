import 'package:data/data.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart' show exportFileName;
import 'package:presentation/utils/format.dart';

/// A Trưởng CLB account with its clubs: approved ones first (by name), then those waiting, then
/// the rejected ones.
typedef HeadWithClubs = ({ClubPerson head, List<HeadClub> clubs});

int _statusRank(HeadClub h) => switch (h.status) {
      HeadClubStatus.approved => 0,
      HeadClubStatus.pending => 1,
      HeadClubStatus.rejected => 2,
    };

/// Every Trưởng CLB account with its clubs, by name.
List<HeadWithClubs> headsWithClubs(AppState s) {
  final byUser = <String, List<HeadClub>>{};
  for (final h in s.headClubRequests) {
    if (h.userId != null) byUser.putIfAbsent(h.userId!, () => []).add(h);
  }
  return [
    for (final p in s.clubPeople)
      if (p.isHead)
        (
          head: p,
          clubs: [...?byUser[p.userId]]..sort((a, b) {
              final r = _statusRank(a).compareTo(_statusRank(b));
              return r != 0 ? r : compareVi(a.clubName, b.clubName);
            }),
        ),
  ]..sort((a, b) => compareVi(a.head.name, b.head.name));
}

/// Clubs of the federation (not guest units) with no approved Trưởng CLB account.
List<Club> clubsWithoutHead(AppState s) {
  final headed = {for (final h in s.headClubRequests) if (h.approved && h.clubId != null) h.clubId};
  return [for (final c in s.clubs) if (!c.guest && !headed.contains(c.id)) c];
}

/// Columns of the Trưởng CLB lists besides STT and the name.
enum PeopleExportField {
  birthYear('Năm sinh', 9, center: true),
  phone('Điện thoại', 14),
  residence('Thường trú / tạm trú', 20),
  hometown('Quê quán', 16, byDefault: false),
  ethnicity('Dân tộc', 10, byDefault: false),
  religion('Tôn giáo', 10, byDefault: false),
  education('Trình độ văn hóa', 12, byDefault: false),
  occupation('Nghề nghiệp', 16, byDefault: false),
  workplace('Nơi công tác', 22, byDefault: false),
  qualification('Trình độ chuyên môn', 26, byDefault: false),
  login('Tên đăng nhập', 16, byDefault: false),
  profile('Hồ sơ', 16);

  final String label;
  final double width;
  final bool center;
  final bool byDefault;

  const PeopleExportField(this.label, this.width, {this.center = false, this.byDefault = true});

  static Set<PeopleExportField> get defaults => {for (final f in values) if (f.byDefault) f};

  Object? of(ClubPerson? p) {
    if (p == null) return '';
    final pr = p.profile;
    return switch (this) {
      birthYear => pr?.birthYear ?? '',
      phone => p.phone ?? '',
      residence => pr?.residence ?? '',
      hometown => pr?.hometown ?? '',
      ethnicity => pr?.ethnicity ?? '',
      religion => pr?.religion ?? '',
      education => pr?.education ?? '',
      occupation => pr?.occupation ?? '',
      workplace => pr?.workplace ?? '',
      qualification => pr?.qualification ?? '',
      login => loginName(p.account.email),
      profile => p.profileState.label,
    };
  }
}

const _signers = ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'];

String _clubCell(HeadClub h) => switch (h.status) {
      HeadClubStatus.approved => '${h.clubName} · ${h.decisionConfirmed ? 'QĐ đã xác nhận' : 'QĐ chưa xác nhận'}',
      HeadClubStatus.pending => '${h.clubName} (chờ xác thực)',
      HeadClubStatus.rejected => '${h.clubName} (không được xác thực)',
    };

/// "Danh sách tổng quát": one row per Trưởng CLB with the clubs it heads.
ExportTable headsOverviewExport(AppState s, {Set<PeopleExportField> fields = const {...PeopleExportField.values}}) {
  final chosen = [for (final f in PeopleExportField.values) if (fields.contains(f)) f];
  final list = headsWithClubs(s);
  return ExportTable(
    issuer: const [kFederationName],
    title: 'Danh sách Trưởng câu lạc bộ',
    subtitle: 'Danh sách tổng quát · ${list.length} Trưởng CLB · Cập nhật ngày ${formatDate(DateTime.now())}',
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Họ và tên', width: 24),
      for (final f in chosen) ExportColumn(f.label, width: f.width, center: f.center),
      const ExportColumn('Số CLB', width: 8, center: true),
      const ExportColumn('Câu lạc bộ', width: 40),
    ],
    rows: [
      for (final (i, r) in list.indexed)
        [
          i + 1,
          r.head.name,
          for (final f in chosen) f.of(r.head),
          r.clubs.where((h) => h.approved).length,
          r.clubs.map(_clubCell).join('; '),
        ],
    ],
    signers: _signers,
  );
}

/// "Danh sách chi tiết": every club of each Trưởng CLB with its HLV and trợ giảng, one row per
/// person; the STT, the Trưởng CLB and the club span their rows. Clubs without a Trưởng CLB
/// account come last.
ExportTable headsDetailExport(AppState s, {Set<PeopleExportField> fields = const {...PeopleExportField.values}}) {
  final chosen = [for (final f in PeopleExportField.values) if (fields.contains(f)) f];
  final rows = <List<Object?>>[];
  var n = 0;
  List<Object?> row(String head, String club, String role, ClubPerson? p, {String? name}) =>
      [n, head, club, role, name ?? p?.name ?? 'Chưa có tài khoản', for (final f in chosen) f.of(p)];
  List<ClubPerson> staffOf(String? clubId) => [
        for (final p in s.clubPeople)
          if (!p.isHead && clubId != null && p.account.clubId == clubId) p,
      ]..sort((a, b) => a.position.index.compareTo(b.position.index));
  for (final r in headsWithClubs(s)) {
    n++;
    final clubs = [for (final h in r.clubs) if (h.status != HeadClubStatus.rejected) h];
    if (clubs.isEmpty) rows.add(row(r.head.name, 'Chưa có câu lạc bộ', MemberPosition.clubHead.label, r.head));
    for (final h in clubs) {
      final club = _clubCell(h);
      rows.add(row(r.head.name, club, MemberPosition.clubHead.label, r.head));
      if (!h.approved) continue;
      final staff = staffOf(h.clubId);
      for (final pos in const [MemberPosition.coach, MemberPosition.assistant]) {
        final p = staff.where((x) => x.position == pos).firstOrNull;
        rows.add(row(r.head.name, club, pos.label, p));
      }
    }
  }
  for (final c in clubsWithoutHead(s)) {
    n++;
    final staff = staffOf(c.id);
    const head = 'Chưa có tài khoản Trưởng CLB';
    if (staff.isEmpty) rows.add(row(head, c.name, '', null, name: 'Chưa có tài khoản'));
    for (final p in staff) {
      rows.add(row(head, c.name, p.position.label, p));
    }
  }
  return ExportTable(
    issuer: const [kFederationName],
    title: 'Danh sách Trưởng câu lạc bộ, HLV và trợ giảng',
    subtitle: 'Danh sách chi tiết · Cập nhật ngày ${formatDate(DateTime.now())}',
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Trưởng CLB', width: 22),
      const ExportColumn('Câu lạc bộ', width: 30),
      const ExportColumn('Chức vụ', width: 14),
      const ExportColumn('Họ và tên', width: 22),
      for (final f in chosen) ExportColumn(f.label, width: f.width, center: f.center),
    ],
    rows: rows,
    mergeColumns: const {0, 1, 2},
    signers: _signers,
  );
}

String headsExportFileName({required bool detail}) =>
    exportFileName(['danh sach truong clb', detail ? 'chi tiet' : 'tong quat']);
