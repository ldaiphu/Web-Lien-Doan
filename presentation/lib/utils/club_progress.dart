import 'package:data/data.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/club_people_export.dart';
import 'package:presentation/utils/exports.dart' show exportFileName;
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/head_message.dart' show headMessage;

/// How far a club has come in moving onto the site, the least far first.
enum ClubStage {
  notRegistered('Chưa đăng ký'),
  noProfile('Chưa có hồ sơ hợp lệ'),
  waiting('Chờ liên đoàn duyệt'),
  noClub('Chưa thêm CLB'),
  noMembers('Chưa nhập võ sinh'),
  done('Đã nhập võ sinh');

  final String label;

  const ClubStage(this.label);
}

/// One line of "Tiến độ CLB": a club, or a Trưởng CLB who has none yet.
class ClubProgress {
  final String id;
  final ClubStage stage;

  /// Null while the person has no approved club.
  final String? clubName;
  final String? headName;
  final String? phone;

  /// The Trưởng CLB's own profile; null while there is no account.
  final ProfileState? profile;

  /// Võ sinh with a profile; officials are not counted.
  final int students;

  /// What to write to them by Zalo; null when there is nothing to ask.
  final String? message;

  const ClubProgress({
    required this.id,
    required this.stage,
    this.clubName,
    this.headName,
    this.phone,
    this.profile,
    this.students = 0,
    this.message,
  });

  String get title => clubName ?? headName ?? '';
}

const _hello = 'Liên đoàn Karate tỉnh Lâm Đồng xin thông báo:';

/// Every federation club and every Trưởng CLB on the way to one, the least far first, then by name.
List<ClubProgress> clubProgress(AppState state) {
  final students = <String, int>{};
  for (final a in state.athletes) {
    if (a.position == MemberPosition.student) students.update(a.clubId, (n) => n + 1, ifAbsent: () => 1);
  }
  final out = <ClubProgress>[
    for (final i in state.headInvites)
      if (!i.used)
        ClubProgress(
          id: 'invite:${i.id}',
          stage: ClubStage.notRegistered,
          headName: i.fullName,
          phone: i.phone,
          message: 'Chào ${i.fullName}, $_hello\nLiên đoàn đã lập hồ sơ Trưởng CLB của anh/chị. Mời anh/chị mở karatelamdong.com, bấm '
              '"Đăng ký tài khoản", chọn "Trưởng CLB" rồi nhập đúng họ tên ${i.fullName}'
              '${i.phone == null ? '' : ' và số điện thoại ${i.phone}'} để tạo tài khoản.',
        ),
  ];
  for (final (:head, :clubs) in headsWithClubs(state)) {
    final approved = [for (final h in clubs) if (h.approved) h];
    final pending = head.profileState == ProfileState.pending || clubs.any((h) => h.pending);
    final own = switch (head.profileState) {
      ProfileState.missing || ProfileState.rejected => ClubStage.noProfile,
      _ when pending => ClubStage.waiting,
      _ => null,
    };
    if (approved.isEmpty) {
      out.add(ClubProgress(
        id: 'head:${head.userId}',
        stage: own ?? ClubStage.noClub,
        headName: head.name,
        phone: head.phone,
        profile: head.profileState,
        message: own == ClubStage.waiting ? null : headMessage(head, clubs),
      ));
    }
    for (final h in approved) {
      final n = students[h.clubId] ?? 0;
      // a second club waiting for approval does not hold back the ones that work already
      final stage = head.profileState == ProfileState.approved || own == null
          ? (n == 0 ? ClubStage.noMembers : ClubStage.done)
          : own;
      out.add(ClubProgress(
        id: 'club:${h.clubId}',
        stage: stage,
        clubName: state.clubName(h.clubId),
        headName: head.name,
        phone: head.phone,
        profile: head.profileState,
        students: n,
        message: switch (stage) {
          ClubStage.noProfile => headMessage(head, clubs),
          ClubStage.noMembers => 'Chào ${head.name}, $_hello\n${state.clubName(h.clubId)} chưa có võ sinh nào trên web. Anh/chị đăng nhập '
              'karatelamdong.com bằng tài khoản "${loginName(head.account.email)}", mở "Hồ sơ thành viên" rồi bấm "Thêm hồ sơ" để nhập '
              'họ tên, năm sinh, giới tính và cấp đai của từng võ sinh.',
          _ => null,
        },
      ));
    }
  }
  // clubs of the federation nobody signed up for yet
  for (final c in clubsWithoutHead(state)) {
    final contact = state.contactFor(c.id);
    out.add(ClubProgress(
      id: 'club:${c.id}',
      stage: ClubStage.notRegistered,
      clubName: c.name,
      headName: contact?.shownPerson,
      phone: contact?.shownPhone,
      students: students[c.id] ?? 0,
      message: 'Chào ${contact?.shownPerson ?? 'anh/chị'}, $_hello\n${c.name} chưa có tài khoản Trưởng CLB trên karatelamdong.com. Anh/chị gửi '
          'Văn phòng Liên đoàn họ tên và số điện thoại của Trưởng CLB để được lập hồ sơ và đăng ký tài khoản.',
    ));
  }
  return out
    ..sort((a, b) {
      final s = a.stage.index.compareTo(b.stage.index);
      return s != 0 ? s : compareVi(a.title, b.title);
    });
}

/// "Tiến độ CLB" as a file: the lines given, those of the filter and search on screen.
ExportTable clubProgressExport(List<ClubProgress> lines, {ClubStage? stage}) => ExportTable(
      issuer: const [kFederationName],
      title: 'Tiến độ câu lạc bộ',
      subtitle: '${stage == null ? '' : '${stage.label} · '}${lines.length} dòng · Cập nhật ngày ${formatDate(DateTime.now())}',
      columns: const [
        ExportColumn('STT', width: 6, center: true),
        ExportColumn('Câu lạc bộ', width: 30),
        ExportColumn('Trưởng CLB', width: 24),
        ExportColumn('Điện thoại', width: 14),
        ExportColumn('Hồ sơ Trưởng CLB', width: 22),
        ExportColumn('Hồ sơ võ sinh', width: 22),
        ExportColumn('Tiến độ', width: 22),
      ],
      rows: [
        for (final (i, p) in lines.indexed)
          [
            i + 1,
            p.clubName ?? 'Chưa có câu lạc bộ',
            p.headName ?? '',
            p.phone ?? '',
            p.profile?.label ?? 'Chưa có tài khoản',
            p.students > 0 ? 'Đã có hồ sơ võ sinh' : 'Chưa có hồ sơ võ sinh',
            p.stage.label,
          ],
      ],
      signers: const ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'],
    );

String clubProgressFileName(ClubStage? stage) => exportFileName(['tien do clb', ?stage?.label]);
