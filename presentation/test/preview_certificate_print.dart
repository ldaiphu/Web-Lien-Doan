// Local preview of "In lên phôi" (achievement certificates printed onto the organisers' forms) on
// made-up demo data: no Supabase, nothing leaves the browser. It starts signed in as the master
// on "Quản trị viên"; open "Giải đấu" → "Kết quả & trao huy chương" → "In lên phôi".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_certificate_print.dart
// A form picture picked in the preview lives in this tab only (blob URL) and is gone on reload.
import 'dart:js_interop';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:web/web.dart' as web;

import 'fake_repository.dart';

const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập Master: tab "Giải đấu" → "Kết quả & trao huy chương" của giải mẫu → "In lên phôi".\n'
    '"Căn chỉnh vị trí in" → "Tải ảnh phôi": chọn ảnh phôi trên máy để làm nền. Thư ký giải: tk.giai';

/// The test repository, with the form picture kept as a blob URL so it shows.
class _PreviewRepository extends FakeRepository {
  final _urls = <String, String>{};
  var _n = 0;

  @override
  Future<String> uploadCertificateForm(String tournamentId, PickedFile file) async {
    final path = 'certificate-forms/$tournamentId/demo${++_n}.jpg';
    _urls[path] = web.URL.createObjectURL(web.Blob([file.bytes.toJS].toJS, web.BlobPropertyBag(type: file.mimeType)));
    return path;
  }

  @override
  Future<String?> documentUrl(String path) async => _urls[path];
}

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = _PreviewRepository();
  repo.users[loginToEmail('tk.giai')] = (StaffRole.tournamentSecretary, null, null);
  repo.clubList
    ..clear()
    ..addAll(const [
      Club(id: 'c1', name: 'CLB Karate Mẫu'),
      Club(id: 'c2', name: 'Võ đường Mẫu'),
      Club(id: 'c3', name: 'CLB Karate Thử Nghiệm'),
    ]);
  const young = AgeGroup('Thiếu niên', minAge: 12, maxAge: 14);
  repo.tournamentList
    ..clear()
    ..add(Tournament(
      id: 't1',
      name: 'Giải mẫu Karate mở rộng tranh cúp năm 2026',
      startDate: DateTime(2026, 12, 20),
      days: 1,
      location: 'Nhà thi đấu mẫu',
      registrationDeadline: DateTime(2026, 12, 10, 23, 59),
      categories: const ['Kata cá nhân nữ', 'Kumite cá nhân nam 45 kg', 'Kata đồng đội nam', 'Kata cá nhân nam'],
      categoryAges: const {'Kata cá nhân nữ': young, 'Kumite cá nhân nam 45 kg': young, 'Kata cá nhân nam': young},
      categoryGenders: const {'Kata cá nhân nữ': 'Nữ', 'Kumite cá nhân nam 45 kg': 'Nam', 'Kata đồng đội nam': 'Nam', 'Kata cá nhân nam': 'Nam'},
      categoryKinds: const {'Kata đồng đội nam': CategoryKind.team4},
      resultsPublishedAt: DateTime(2026, 12, 20, 17),
    ));

  // made-up medallists: (result id, category, place, club, name or team, members)
  const people = [
    ('res1', 'Kata cá nhân nữ', 1, 'c1', 'Nguyễn Thị Mẫu Một', <String>[]),
    ('res2', 'Kata cá nhân nữ', 2, 'c2', 'Trần Thị Mẫu Hai', <String>[]),
    ('res3', 'Kata cá nhân nữ', 3, 'c3', 'Lê Thị Mẫu Ba', <String>[]),
    ('res4', 'Kata cá nhân nữ', 4, 'c1', 'Phạm Thị Mẫu Bốn', <String>[]),
    ('res5', 'Kumite cá nhân nam 45 kg', 1, 'c2', 'Hoàng Văn Mẫu Năm', <String>[]),
    ('res6', 'Kumite cá nhân nam 45 kg', 2, 'c1', 'Vũ Văn Mẫu Sáu', <String>[]),
    ('res7', 'Kumite cá nhân nam 45 kg', 3, 'c3', 'Đặng Văn Mẫu Bảy', <String>[]),
    ('res8', 'Kata đồng đội nam', 1, 'c1', 'Đồng đội CLB Karate Mẫu', ['Bùi Văn Mẫu Tám', 'Ngô Văn Mẫu Chín', 'Đỗ Văn Mẫu Mười']),
  ];
  String unit(String club) => repo.clubList.firstWhere((c) => c.id == club).name;
  var n = 0;
  for (final (id, category, place, club, name, members) in people) {
    repo.resultList.add(TournamentResult(
      id: id,
      tournamentId: 't1',
      category: category,
      place: place,
      clubId: club,
      fullName: name,
      clubName: unit(club),
    ));
    for (final person in members.isEmpty ? [name] : members) {
      n++;
      repo.certificateList.add(Certificate(
        code: 'MAU${n.toString().padLeft(4, '0')}',
        forBelt: false,
        sourceId: members.isEmpty ? id : 'reg$n',
        resultId: id,
        clubId: club,
        fullName: person,
        clubName: unit(club),
        eventName: 'Giải mẫu Karate mở rộng tranh cúp năm 2026',
        eventDate: DateTime(2026, 12, 20),
        detail: 'Huy chương · $category',
        issuer: 'Ban tổ chức giải (mẫu)',
      ));
    }
  }
  // entered after the update into profiles: no certificate, so no QR code yet
  repo.resultList.add(const TournamentResult(
    id: 'res9',
    tournamentId: 't1',
    category: 'Kata cá nhân nam',
    place: 1,
    clubId: 'c2',
    fullName: 'Mai Văn Mẫu Mười Một',
    clubName: 'Võ đường Mẫu',
  ));

  final state = AppState(repo);
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(children: [
      LienDoanApp(state: state, location: Uri.base),
      Positioned(
        left: 8,
        bottom: 8,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: UIColor.overlay, borderRadius: BorderRadius.circular(8)),
            child: Text(_accounts, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.go(AppPage.admin);
}
