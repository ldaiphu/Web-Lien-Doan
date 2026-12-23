// Local preview of a club's reminders on "Giải đấu" ("Việc cần làm cho giải này"), on made-up demo
// data: no Supabase, nothing leaves the browser.
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_club_reminders.dart
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:image/image.dart' as img;
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

/// Demo sign-ins, shown at the bottom left of the preview.
const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập sẵn Trưởng CLB Quang Trung (${FakeRepository.coachEmail}, có sẵn chữ ký mẫu)  ·  Master: ${FakeRepository.masterEmail}\n'
    'Giải 1: còn 2 ngày, chưa gửi danh sách ký, chưa nộp lệ phí → tab "Danh sách có chữ ký" → "Tạo danh sách" · Giải 2: chưa đăng ký ai';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  final now = DateTime.now();
  DateTime at(int days) => DateTime(now.year, now.month, now.day, 17).add(Duration(days: days));
  repo.tournamentList
    ..clear()
    ..addAll([
      Tournament(
        id: 't1',
        name: 'Giải Karate các CLB mẫu (còn 2 ngày)',
        startDate: at(10),
        days: 2,
        location: 'Nhà thi đấu mẫu',
        categories: const ['Kata cá nhân nam', 'Kata cá nhân nữ', 'Kumite cá nhân nam 45kg', 'Kumite đồng đội nam', 'Kata cá nhân nam trên 15'],
        categoryGenders: const {'Kata cá nhân nam': 'Nam', 'Kata cá nhân nữ': 'Nữ', 'Kumite cá nhân nam 45kg': 'Nam', 'Kumite đồng đội nam': 'Nam'},
        categoryAges: const {
          'Kata cá nhân nam': AgeGroup('Nhóm 2', minAge: 11, maxAge: 15),
          'Kata cá nhân nữ': AgeGroup('Nhóm 2', minAge: 11, maxAge: 15),
          'Kumite cá nhân nam 45kg': AgeGroup('Nhóm 2', minAge: 11, maxAge: 15),
          'Kumite đồng đội nam': AgeGroup('Nhóm 2', minAge: 11, maxAge: 15),
          'Kata cá nhân nam trên 15': AgeGroup('Nhóm 3', minAge: 16),
        },
        categoryKinds: const {'Kumite đồng đội nam': CategoryKind.team7},
        registrationDeadline: at(2),
        feeIndividual1: 200000,
        feeIndividual2: 100000,
      ),
      Tournament(
        id: 't2',
        name: 'Giải trẻ mẫu (còn 9 ngày)',
        startDate: at(20),
        days: 1,
        categories: const ['Kata cá nhân nam'],
        registrationDeadline: at(9),
      ),
    ]);
  Registration r(String id, String name, String gender, String category, {int year = 2013, int? team, bool coach = false, String? athleteId}) =>
      Registration(
        id: id,
        tournamentId: 't1',
        clubId: 'c1',
        athleteId: athleteId,
        fullName: name,
        birthYear: year,
        gender: gender,
        category: category,
        teamNo: team,
        isCoach: coach,
      );
  repo.athleteList.add(const Athlete(id: 'lead', clubId: 'c1', fullName: 'Trần Văn Đoàn', birthYear: 1985, phone: '0123 456 789'));
  repo.registrationList.addAll([
    r('r1', 'Phạm Minh Mẫu', 'Nam', 'Kata cá nhân nam'),
    r('r2', 'Phạm Minh Mẫu', 'Nam', 'Kumite cá nhân nam 45kg'),
    r('r3', 'Lê Thị Mẫu', 'Nữ', 'Kata cá nhân nữ'),
    for (final (i, n) in ['Võ Sinh Một', 'Võ Sinh Hai', 'Võ Sinh Ba', 'Võ Sinh Bốn', 'Võ Sinh Năm'].indexed)
      r('t$i', n, 'Nam', 'Kumite đồng đội nam', year: 2011 + i % 3, team: 1),
    r('s1', 'Võ Sinh Sáu', 'Nam', 'Kata cá nhân nam trên 15', year: 2009),
    r('o1', 'Trần Văn Đoàn', 'Nam', 'Trưởng đoàn', year: 1985, coach: true, athleteId: 'lead'),
  ]);
  // the demo coach is the club's Trưởng CLB, with a made-up signature kept in "Hồ sơ của tôi"
  repo.positions[FakeRepository.coachEmail] = MemberPosition.clubHead;
  final page = img.Image(width: 400, height: 200)..clear(img.ColorRgb8(240, 238, 232));
  for (var x = 80; x < 320; x++) {
    img.fillCircle(page, x: x, y: 100 + (x % 40) - 20, radius: 2, color: img.ColorRgb8(15, 30, 120));
  }
  repo.signatures['u-${FakeRepository.coachEmail}'] = signatureFromPicture(Uint8List.fromList(img.encodeJpg(page)))!;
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
  // starts signed in as the demo coach, on "Giải đấu"
  await state.signIn(FakeRepository.coachEmail, FakeRepository.password);
  state.go(AppPage.tournaments);
}
