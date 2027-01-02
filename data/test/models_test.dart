import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('Athlete', () {
    test('round-trips JSON and trims blank optional fields to null', () {
      final a = Athlete.fromJson({
        'id': 'a1',
        'club_id': 'c1',
        'full_name': 'Nguyễn Văn A',
        'birth_year': 2010,
        'phone': null,
        'gender': 'Nam',
        'belt_rank': 'Đai xanh',
        'belt_certificate_no': null,
        'belt_certificate_date': '2024-05-01',
        'portrait_path': 'c1/p.jpg',
        'certificate_path': null,
      });
      expect(a.beltCertificateDate, DateTime(2024, 5, 1));
      expect(a.isCertified, isFalse);

      final json = Athlete(clubId: 'c1', fullName: '  Trần B ', birthYear: 2012, phone: '  ', beltCertificateDate: DateTime(2024, 1, 9))
          .toJson();
      expect(json['full_name'], 'Trần B');
      expect(json['phone'], isNull);
      expect(json['belt_certificate_date'], '2024-01-09');
    });

    test('is certified with a certificate number or image', () {
      expect(const Athlete(clubId: 'c', fullName: 'x', birthYear: 2000, beltCertificateNo: '123').isCertified, isTrue);
      expect(const Athlete(clubId: 'c', fullName: 'x', birthYear: 2000, certificatePaths: ['c/x.jpg']).isCertified, isTrue);
    });
  });

  test('Registration.personKey ignores case and surrounding spaces of the name', () {
    const a = Registration(tournamentId: 't', clubId: 'c', fullName: 'Lê C ', birthYear: 2011, gender: 'Nữ', category: 'Kata');
    const b = Registration(tournamentId: 't', clubId: 'c', fullName: 'lê c', birthYear: 2011, gender: 'Nữ', category: 'Kumite');
    expect(a.personKey, b.personKey);
  });

  test('Tournament serializes date, categories and blank optional fields as null', () {
    final t = Tournament(name: ' Giải A ', startDate: DateTime(2027, 3, 12), days: 3, categories: const ['Kata'], location: '  ');
    expect(t.toJson(), {
      'name': 'Giải A',
      'start_date': '2027-03-12',
      'days': 3,
      'categories': ['Kata'],
      'location': null,
      'decision_no': null,
      'registration_deadline': null,
      'description': null,
      'category_ages': <String, dynamic>{},
      'regulation_path': null,
      'regulation_name': null,
      'athlete_card_path': null,
      'coach_card_path': null,
      'category_kinds': <String, dynamic>{},
      'category_genders': <String, dynamic>{},
      'allow_age_up': true,
      'draws_in_set': true,
      'fee_individual_1': null,
      'fee_individual_2': null,
      'fee_team_4': null,
      'fee_team_7': null,
      'signer_name': null,
      'signer_title': null,
      'cover_path': null,
      'logo_path': null,
      'registration_opens_at': null,
      'certificate_issuer': null,
      'fee_late': null,
      'card_layout': <String, dynamic>{},
    });
    expect(t.endDate, DateTime(2027, 3, 14));
  });

  test('registration deadline closes a tournament and an exam after the moment passes', () {
    final deadline = DateTime.utc(2027, 3, 1, 16, 59, 59);
    final t = Tournament(name: 'A', startDate: DateTime(2027, 3, 12), days: 1, categories: const ['K'], registrationDeadline: deadline);
    expect(t.isOpenAt(deadline), isTrue);
    expect(t.isOpenAt(deadline.add(const Duration(seconds: 1))), isFalse);
    expect(t.toJson()['registration_deadline'], '2027-03-01T16:59:59.000Z');
    final e = BeltExam(name: 'Thi', examDate: DateTime(2027, 3, 5), registrationDeadline: deadline);
    expect(e.isOpenAt(DateTime.utc(2027, 3, 2)), isFalse);
    expect(Tournament(name: 'B', startDate: DateTime(2027), days: 1, categories: const ['K']).isOpen, isTrue);
  });

  test('federation models parse their database values', () {
    expect(StaffRole.parse('master'), StaffRole.master);
    expect(StaffRole.parse('boss'), isNull);
    expect(StaffRole.parse('viewer'), StaffRole.generalSecretary);
    expect(StaffRole.parse('thu_ky_giai'), StaffRole.tournamentSecretary);
    expect(PostCategory.parse('thi_dai'), PostCategory.beltExam);
    expect(Medal.parse('silver').label, 'Huy chương Bạc');
    final doc = ClubDocument.fromJson({
      'id': 'd1',
      'club_id': null,
      'direction': 'to_club',
      'kind': 'exam_decision',
      'exam_id': 'e1',
      'tournament_id': null,
      'title': 'Quyết định',
      'file_path': 'federation/x.pdf',
      'file_name': 'qd.pdf',
      'mime_type': 'application/pdf',
      'size_bytes': 2048,
      'created_at': '2026-12-06T10:00:00Z',
    });
    expect(doc.toFederation, isFalse);
    expect(doc.kind, DocumentKind.examDecision);
    expect(doc.toJson()['direction'], 'to_club');
    // the decision to hold the exam is a kind of its own (round 6), not an exam result
    expect(DocumentKind.parse('exam_plan'), DocumentKind.examPlan);
    const plan = ClubDocument(toFederation: false, kind: DocumentKind.examPlan, examId: 'e1', title: 'QĐ tổ chức', fileName: 'qd.pdf');
    expect(plan.toJson()['kind'], 'exam_plan');
    expect(plan.toJson()['is_exam_result'], isFalse);
    final entry = BeltExamEntry(examId: 'e1', clubId: 'c1', fullName: ' An ', birthYear: 2010, targetBelt: 'Đai tím', currentBelt: ' ');
    expect(entry.toJson()['full_name'], 'An');
    expect(entry.toJson()['current_belt'], isNull);
    expect(entry.copyWith(result: ExamResult.passed).toJson()['result'], 'passed');
    expect(entry.copyWith(result: ExamResult.top).toJson()['result'], 'top');
    expect(entry.copyWith(result: ExamResult.runnerUp).toJson()['result'], 'runner_up');
    expect(ExamResult.parse('top'), ExamResult.top);
    expect(ExamResult.parse('runner_up'), ExamResult.runnerUp);
    expect([for (final r in ExamResult.values) if (r.passes) r], [ExamResult.passed, ExamResult.top, ExamResult.runnerUp]);
    expect([for (final r in ExamResult.values) if (r.isHonor) r.label], ['Thủ khoa', 'Á khoa']);
    final stats = ExamStats.fromJson({'entries': 5, 'passed': 3, 'failed': 1, 'top': 1, 'runner_up': 1});
    expect((stats.passed, stats.top, stats.runnerUp), (3, 1, 1));
    expect(ExamStats.fromJson(const {}).top, 0);
  });

  group('AppException.from', () {
    test('maps Edge Function error codes', () {
      final e = AppException.from(const FunctionException(status: 409, details: {'error': 'email_exists'}));
      expect(e.message, contains('đã có tài khoản'));
      final unknown = AppException.from(const FunctionException(status: 500, details: 'boom'));
      expect(unknown.message, contains('Vui lòng thử lại'));
    });

    test('maps duplicate registration', () {
      final e = AppException.from(const PostgrestException(
        message: 'duplicate key value violates unique constraint "registrations_unique_entry"',
        code: '23505',
      ));
      expect(e.message, 'Vận động viên này đã đăng ký nội dung đó.');
    });

    test('maps invalid club code raised by claim_club', () {
      final e = AppException.from(const PostgrestException(message: 'invalid_code', code: 'P0001'));
      expect(e.message, contains('Mã không hợp lệ'));
    });

    test('maps foreign key violation on delete', () {
      final e = AppException.from(const PostgrestException(message: 'violates foreign key', code: '23503'));
      expect(e.message, contains('Không thể xóa'));
    });

    test('maps unknown errors to a network message', () {
      expect(AppException.from(Exception('boom')).message, contains('Không thể kết nối'));
    });

    test('maps a coach editing another club contact', () {
      final e = AppException.from(const PostgrestException(message: 'not_allowed_contact', code: '42501'));
      expect(e.message, contains('câu lạc bộ mình'));
    });

    test('maps athlete loan errors; the home club comes in the details', () {
      final other = AppException.from(const PostgrestException(message: 'athlete_of_other_club', code: 'P0001', details: 'Karate Center'));
      expect(other.message, contains('có hồ sơ ở CLB Karate Center'));
      expect(AppException.from(const PostgrestException(message: 'athlete_of_other_club', code: 'P0001')).message,
          contains('có hồ sơ ở CLB khác'));
      final active = AppException.from(const PostgrestException(
        message: 'duplicate key value violates unique constraint "athlete_loans_one_active"',
        code: '23505',
      ));
      expect(active.message, contains('Đã có phiếu mượn'));
      expect(AppException.from(const PostgrestException(message: 'loan_in_use', code: 'P0001')).message, contains('xóa các đăng ký'));
    });
  });

  group('tournament overview (brief "điều chỉnh lần 5")', () {
    test('counts units, people, entries, teams, officials and late entries per tournament', () {
      final t = Tournament(
        id: 't1',
        name: 'Giải A',
        startDate: DateTime(2099, 3, 1),
        days: 1,
        categories: const ['Kata nam', 'Kata đồng đội', 'Kumite nữ'],
        categoryKinds: const {'Kata đồng đội': CategoryKind.team4},
      );
      Registration r(String club, String name, String gender, String category, {int? team, bool coach = false, bool late = false}) =>
          Registration(
            tournamentId: 't1',
            clubId: club,
            fullName: name,
            birthYear: 2010,
            gender: gender,
            category: category,
            teamNo: team,
            isCoach: coach,
            isLate: late,
          );
      final o = TournamentOverview.compute(t, [
        r('c1', 'An', 'Nam', 'Kata nam'),
        r('c1', 'An', 'Nam', 'Kata đồng đội', team: 1),
        r('c1', 'Bình', 'Nam', 'Kata đồng đội', team: 1),
        r('c1', 'Cường', 'Nam', 'Kata đồng đội', team: 2),
        r('c1', 'Thầy Dũng', 'Nam', 'Huấn luyện viên', coach: true),
        r('c2', 'Hoa', 'Nữ', 'Kata đồng đội', team: 1, late: true),
        r('c3', 'Trưởng đoàn E', 'Nam', 'Trưởng đoàn', coach: true),
        const Registration(tournamentId: 't2', clubId: 'c9', fullName: 'Khác', birthYear: 2010, gender: 'Nam', category: 'Kata nam'),
      ]);
      expect(o.units, {'c1', 'c2', 'c3'});
      expect((o.athletes, o.men, o.women), (4, 3, 1));
      // one individual entry and three teams: four entries in all
      expect((o.entries, o.teams, o.officials, o.late), (4, 3, 2, 1));
      expect(o.unitsWithoutOfficials, {'c2'});
      expect([for (final c in o.categories) (c.category, c.entries, c.teams, c.men, c.women)], [
        ('Kata nam', 1, 0, 1, 0),
        ('Kata đồng đội', 4, 3, 3, 1),
        ('Kumite nữ', 0, 0, 0, 0),
      ]);
    });
  });

  group('athlete loans', () {
    test('AthleteLoan parses the list row and gives the borrower a profile of the home club', () {
      final l = AthleteLoan.fromJson({
        'id': 'l1',
        'tournament_id': 't1',
        'athlete_id': 'a3',
        'from_club_id': 'c2',
        'to_club_id': 'c1',
        'from_club_name': 'Karate Center',
        'to_club_name': 'Quang Trung Karate',
        'status': 'approved',
        'note': null,
        'created_at': '2026-12-09T08:00:00+00:00',
        'decided_at': '2026-12-09T09:00:00+00:00',
        'full_name': 'Lê Văn Cường',
        'birth_year': 2009,
        'gender': 'Nam',
        'portrait_path': 'c2/p.jpg',
        'belt_rank': null,
      });
      expect(l.isApproved, isTrue);
      expect((l.athlete.id, l.athlete.clubId, l.athlete.birthYear, l.athlete.portraitPath), ('a3', 'c2', 2009, 'c2/p.jpg'));
      expect(LoanStatus.parse('unknown'), LoanStatus.pending);
      final refused = l.withStatus(LoanStatus.rejected);
      expect((refused.status, refused.fullName, refused.toClubName), (LoanStatus.rejected, 'Lê Văn Cường', 'Quang Trung Karate'));
    });
  });

  group('contact page', () {
    test('ClubContact parses the directory row and builds RPC params', () {
      final c = ClubContact.fromJson({
        'id': 'c1',
        'name': 'Quang Trung Karate',
        'area': 'Đà Lạt',
        'address': ' 12 Quang Trung ',
        'phone': '0913 123 456',
        'email': '',
        'contact_person': null,
        'schedule': 'Thứ 2, 4, 6',
        'map_url': null,
        'facebook_url': null,
        'listed': false,
        'athletes': 7,
        'updated_at': '2026-12-07T01:00:00Z',
      });
      expect(c.address, '12 Quang Trung');
      expect(c.email, isNull);
      expect(c.listed, isFalse);
      expect(c.athletes, 7);
      expect(c.hasContact, isTrue);
      final p = c.copyWith(email: 'clb@example.com', address: '').toParams();
      expect(p['p_club'], 'c1');
      expect(p['p_email'], 'clb@example.com');
      expect(p['p_address'], isNull); // blank clears the field
      expect(p['p_listed'], isFalse);
    });

    test('FederationInfo is empty until something is entered', () {
      expect(FederationInfo.empty.isEmpty, isTrue);
      final f = FederationInfo.fromJson({'id': 1, 'phone': '0263 3822 222', 'office_name': ' '});
      expect(f.isEmpty, isFalse);
      expect(f.officeName, isNull);
      expect(f.toJson()['phone'], '0263 3822 222');
      expect(f.toJson().containsKey('updated_at'), isFalse);
    });
  });

  group('federation update', () {
    test('legacy belt names map to the new list', () {
      expect(normalizeBelt('Đai cam 7 Kyu'), 'Đai cam');
      expect(normalizeBelt('Huyền đai 1 Đẳng'), 'Huyền đai Nhất đẳng');
      expect(normalizeBelt('Huyền đai 3 Đẳng'), 'Huyền đai Tam đẳng');
      expect(normalizeBelt('Đai xanh dương 4 Kyu'), 'Đai xanh dương');
      expect(normalizeBelt('Đai xanh lá 6 Kyu'), 'Đai xanh lá');
      expect(normalizeBelt('Đai nâu 1 Kyu'), 'Đai nâu cấp 1');
      expect(normalizeBelt('Đai đỏ'), 'Đai đỏ');
      expect(normalizeBelt('  '), isNull);
      expect(normalizeBelt('Đai tím'), isNull);
      expect(kBeltRanks, hasLength(14));
      expect(kBeltRanks.last, 'Huyền đai Thất đẳng');
    });

    test('exam levels are the belts above the current one, black belt and the check levels', () {
      expect(kExamTargetBelts, [
        'Đai vàng', 'Đai cam', 'Đai xanh lá', 'Đai xanh dương', 'Kiểm tra đai đỏ', 'Đai đỏ', 'Đai nâu cấp 1',
        'Kiểm tra đai nâu lần 2', 'Huyền đai Nhất đẳng',
      ]);
      expect(examTargetsAbove('Đai cam'), [
        'Đai xanh lá', 'Đai xanh dương', 'Kiểm tra đai đỏ', 'Đai đỏ', 'Đai nâu cấp 1', 'Kiểm tra đai nâu lần 2',
        'Huyền đai Nhất đẳng',
      ]);
      expect(examTargetsAbove(null), kExamTargetBelts);
      // the red check is for members below red; the second brown check is for brown belts too
      expect(examTargetsAbove('Đai đỏ'), ['Đai nâu cấp 1', 'Kiểm tra đai nâu lần 2', 'Huyền đai Nhất đẳng']);
      expect(examTargetsAbove('Đai nâu cấp 1'), ['Kiểm tra đai nâu lần 2', 'Huyền đai Nhất đẳng']);
      expect(examTargetsAbove('Huyền đai Nhất đẳng'), isEmpty);
      expect(isExamCheckLevel('Kiểm tra đai đỏ'), isTrue);
      expect(isExamCheckLevel('Đai đỏ'), isFalse);
      expect(examLevelIndex('Huyền đai Nhất đẳng'), greaterThan(examLevelIndex('Kiểm tra đai nâu lần 2')));
    });

    test('athletes read legacy data and save the new form', () {
      final a = Athlete.fromJson({
        'id': 'a1',
        'club_id': 'c1',
        'full_name': 'An',
        'birth_year': 2010,
        'belt_rank': 'Đai cam 7 Kyu',
        'certificate_path': 'c1/old.jpg',
        'certificate_paths': <String>[],
        'position': 'khac',
        'position_other': 'Kế toán CLB',
      });
      expect(a.beltRank, 'Đai cam');
      expect(a.certificatePaths, ['c1/old.jpg']);
      expect(a.positionLabel, 'Kế toán CLB');
      final json = a.toJson();
      expect(json['belt_rank'], 'Đai cam');
      expect(json['certificate_paths'], ['c1/old.jpg']);
      expect(json['certificate_path'], isNull);
      expect(json['position'], 'khac');
      const coach = Athlete(clubId: 'c', fullName: 'B', birthYear: 1990, position: MemberPosition.coach, positionOther: 'x');
      expect(coach.toJson()['position_other'], isNull);
    });

    test('members sort by position, then by name', () {
      const list = [
        Athlete(clubId: 'c', fullName: 'Võ sinh A', birthYear: 2012),
        Athlete(clubId: 'c', fullName: 'Trợ giảng', birthYear: 2000, position: MemberPosition.assistant),
        Athlete(clubId: 'c', fullName: 'Trưởng', birthYear: 1980, position: MemberPosition.clubHead),
        Athlete(clubId: 'c', fullName: 'HLV', birthYear: 1985, position: MemberPosition.coach),
      ];
      final sorted = [...list]..sort((a, b) => compareMembers(a, b, (x, y) => x.compareTo(y)));
      expect(sorted.map((a) => a.position), [
        MemberPosition.clubHead,
        MemberPosition.coach,
        MemberPosition.assistant,
        MemberPosition.student,
      ]);
    });

    test('usernames sign in with the internal domain', () {
      expect(loginToEmail(' KeToan01 '), 'ketoan01@$kUsernameDomain');
      expect(loginToEmail('a@b.vn'), 'a@b.vn');
      expect(loginName('ketoan01@$kUsernameDomain'), 'ketoan01');
      expect(loginName('a@b.vn'), 'a@b.vn');
      expect(isValidUsername('ke.toan_1'), isTrue);
      expect(isValidUsername('ab'), isFalse);
      expect(isValidUsername('có dấu'), isFalse);
      final m = StaffMember.fromJson({'user_id': 'u', 'email': 'x@y.z', 'role': 'master', 'master_slot': 2});
      expect(m.roleLabel, 'Admin Liên đoàn 2');
    });

    test('categories carry an age group', () {
      final t = Tournament.fromJson({
        'id': 't1',
        'name': 'Giải',
        'start_date': '2027-05-01',
        'days': 2,
        'categories': ['Kata nam', 'Kumite nữ'],
        'category_ages': {
          'Kata nam': {'name': 'Thiếu niên', 'min': 12, 'max': 14},
        },
      });
      expect(t.categoryLabel('Kata nam'), 'Kata nam · Thiếu niên (12–14 tuổi)');
      expect(t.categoryLabel('Kumite nữ'), 'Kumite nữ');

      // a name that already gives the age group (and the gender) prints alone, as on the live
      // tournament; "nữ" typed with a combining mark counts, "namtừ" (a typo) does not name a gender
      const nfdNu = 'nữ';
      final named = Tournament.fromJson({
        'id': 't9',
        'name': 'Giải',
        'start_date': '2027-05-01',
        'days': 1,
        'categories': ['Kata cá nhân $nfdNu từ 11-15 tuổi', 'Kumite cá nhân nam đến 10 30kg', 'Kumite đồng đội namtừ 11-15 tuổi', 'Kata nam 30kg'],
        'category_kinds': {'Kumite đồng đội namtừ 11-15 tuổi': 'team7'},
        'category_ages': {
          'Kata cá nhân $nfdNu từ 11-15 tuổi': {'name': 'từ 11 đên 15 tuổi', 'min': 11, 'max': 15},
          'Kumite cá nhân nam đến 10 30kg': {'name': 'Đến 10 tuổi', 'max': 10},
          'Kumite đồng đội namtừ 11-15 tuổi': {'name': '11-15', 'min': 11, 'max': 15},
          'Kata nam 30kg': {'name': 'Trên 30', 'min': 30},
        },
        'category_genders': {'Kata cá nhân $nfdNu từ 11-15 tuổi': 'Nữ', 'Kumite đồng đội namtừ 11-15 tuổi': 'Nam'},
      });
      expect(named.categoryLabel('Kata cá nhân $nfdNu từ 11-15 tuổi'), 'Kata cá nhân $nfdNu từ 11-15 tuổi');
      expect(named.categoryLabel('Kumite cá nhân nam đến 10 30kg'), 'Kumite cá nhân nam đến 10 30kg');
      expect(named.categoryLabel('Kumite đồng đội namtừ 11-15 tuổi'), 'Kumite đồng đội namtừ 11-15 tuổi · Nam');
      // a weight is not an age
      expect(named.categoryLabel('Kata nam 30kg'), 'Kata nam 30kg · Trên 30 (từ 30 tuổi)');
      expect(t.fitsAge('Kata nam', 2014), isTrue);
      expect(t.fitsAge('Kata nam', 2010), isFalse);
      expect(t.fitsAge('Kata nam', 2016), isFalse); // no younger group to move up from
      expect(t.fitsAge('Kumite nữ', 1950), isTrue);
      expect(t.toJson()['category_ages'], {
        'Kata nam': {'name': 'Thiếu niên', 'min': 12, 'max': 14},
      });
      expect(const AgeGroup('', minAge: 18).label, 'từ 18 tuổi');
      // a name that only repeats the range is not printed twice ("Đến 10 tuổi (đến 10 tuổi)")
      expect(const AgeGroup('Đến 10 tuổi', maxAge: 10).label, 'đến 10 tuổi');
      expect(const AgeGroup('Nhi đồng', maxAge: 10).label, 'Nhi đồng (đến 10 tuổi)');
      // the same name typed with combining marks, or with a hyphen and without "tuổi"
      expect(const AgeGroup('Đến 10 tưỏi', maxAge: 10).label, 'đến 10 tuổi');
      expect(const AgeGroup('11-15', minAge: 11, maxAge: 15).label, '11–15 tuổi');
      expect(const AgeGroup('từ 11 đến 15 tuổi', minAge: 11, maxAge: 15).label, 'từ 11 đến 15 tuổi (11–15 tuổi)');
    });

    test('an athlete may register one age group up, never down', () {
      final t = Tournament(
        name: 'Giải',
        startDate: DateTime(2027, 5, 1),
        days: 1,
        categories: const ['Kata U10', 'Kata 11–15', 'Kata 16–18'],
        categoryAges: const {
          'Kata U10': AgeGroup('', maxAge: 10),
          'Kata 11–15': AgeGroup('', minAge: 11, maxAge: 15),
          'Kata 16–18': AgeGroup('', minAge: 16, maxAge: 18),
        },
      );
      expect(t.fitsAge('Kata 11–15', 2018), isTrue); // 9: one group up
      expect(t.movesUp('Kata 11–15', 2018), isTrue);
      expect(t.fitsAge('Kata 11–15', 2015), isTrue); // 12: its own group
      expect(t.movesUp('Kata 11–15', 2015), isFalse);
      expect(t.fitsAge('Kata 16–18', 2013), isTrue); // 14: one group up
      expect(t.fitsAge('Kata 16–18', 2018), isFalse); // 9: two groups up
      expect(t.fitsAge('Kata 11–15', 2011), isFalse); // 16: never down
      expect(t.fitsAge('Kata U10', 2016), isFalse);
      expect(t.lowerAgeGroup('Kata U10'), isNull);
      expect(t.ageRule('Kata U10'), 'đến 10 tuổi');
      expect(t.ageRule('Kata 11–15'), '11–15 tuổi, hoặc vượt lên từ nhóm đến 10 tuổi');

      // a tournament whose regulations forbid it keeps every group strict
      final strict = Tournament.fromJson({...t.toJson(), 'id': 't', 'allow_age_up': false});
      expect(strict.allowAgeUp, isFalse);
      expect(strict.fitsAge('Kata 11–15', 2018), isFalse);
      expect(strict.fitsAge('Kata 11–15', 2015), isTrue);
      expect(strict.ageRule('Kata 11–15'), '11–15 tuổi');
      expect(Tournament.fromJson({...t.toJson(), 'id': 't'}..remove('allow_age_up')).allowAgeUp, isTrue);

      // ages between two groups count with the lower one
      final gap = Tournament(
        name: 'Giải',
        startDate: DateTime(2027, 5, 1),
        days: 1,
        categories: const ['A', 'B'],
        categoryAges: const {'A': AgeGroup('', minAge: 6, maxAge: 8), 'B': AgeGroup('', minAge: 12, maxAge: 14)},
      );
      expect(gap.fitsAge('B', 2017), isTrue); // 10
      expect(gap.fitsAge('B', 2021), isTrue); // 6
      expect(gap.fitsAge('B', 2022), isFalse); // 5: younger than the lower group
    });

    test('club exams: proposal, confirmation and results window', () {
      final now = DateTime.utc(2027, 4, 1);
      final proposal = BeltExam(name: 'Thi', examDate: DateTime(2027, 4, 20), clubId: 'c1');
      expect(proposal.isOpenAt(now), isTrue);
      expect(proposal.resultsOpenAt(now), isFalse);
      final confirmed = proposal.copyWith(status: ExamStatus.confirmed, resultsDue: DateTime.utc(2027, 4, 30));
      expect(confirmed.isOpenAt(now), isFalse);
      expect(confirmed.resultsOpenAt(now), isTrue);
      expect(confirmed.resultsOpenAt(DateTime.utc(2027, 5, 1)), isFalse);
      expect(confirmed.toJson()['status'], 'confirmed');
    });

    test('exam result documents are stored as a flagged "other" document', () {
      const doc = ClubDocument(toFederation: true, kind: DocumentKind.examResult, examId: 'e1', title: 'KQ', fileName: 'kq.pdf');
      expect(doc.toJson()['kind'], 'other');
      expect(doc.toJson()['is_exam_result'], isTrue);
      final back = ClubDocument.fromJson({
        ...doc.toJson(),
        'id': 'd1',
        'created_at': null,
      });
      expect(back.kind, DocumentKind.examResult);
    });

    test('registrations of coaches keep their kind', () {
      const r = Registration(tournamentId: 't', clubId: 'c', fullName: 'HLV A', birthYear: 1985, gender: 'Nam', category: 'Huấn luyện viên', isCoach: true);
      expect(r.toJson()['kind'], 'coach');
      expect(Registration.fromJson({...r.toJson(), 'id': 'r1'}).isCoach, isTrue);
    });

    test('maps the new server errors', () {
      expect(AppException.from(const PostgrestException(message: 'max_masters', code: 'P0001')).message, contains('Admin Liên đoàn 1'));
      expect(AppException.from(const FunctionException(status: 409, details: {'error': 'position_taken'})).message,
          contains('1 HLV và 1 trợ giảng'));
      expect(AppException.from(const PostgrestException(message: 'exam_results_closed', code: 'P0001')).message,
          contains('hết thời hạn'));
    });
  });

  group('federation brief round two', () {
    final t = Tournament(
      id: 't1',
      name: 'Giải A',
      startDate: DateTime(2099, 3, 1),
      days: 1,
      categories: const ['Kata nam', 'Kumite nam', 'Kata đồng đội', 'Kumite đồng đội'],
      categoryKinds: const {'Kata đồng đội': CategoryKind.team4, 'Kumite đồng đội': CategoryKind.team7},
      feeIndividual1: 200000,
      feeIndividual2: 100000,
      feeTeam4: 300000,
      feeTeam7: 500000,
      signerName: 'Nguyễn Văn Ký',
      signerTitle: 'Chủ tịch',
    );
    Registration reg(String name, String category, {String club = 'c1', int? team, bool coach = false, int minute = 0}) =>
        Registration(
          id: '$name|$category',
          tournamentId: 't1',
          clubId: club,
          fullName: name,
          birthYear: 2010,
          gender: 'Nam',
          category: category,
          teamNo: team,
          isCoach: coach,
          createdAt: DateTime(2099, 1, 1, 8, minute),
        );

    test('tournament keeps category kinds, fees and the signer', () {
      final json = t.toJson();
      expect(json['category_kinds'], {'Kata đồng đội': 'team4', 'Kumite đồng đội': 'team7'});
      final back = Tournament.fromJson({...json, 'id': 't1'});
      expect(back.kindOf('Kata nam'), CategoryKind.individual);
      expect(back.kindOf('Kumite đồng đội').maxPeople, 7);
      expect(back.teamCategories, ['Kata đồng đội', 'Kumite đồng đội']);
      expect(back.feeTeam7, 500000);
      expect(back.signerName, 'Nguyễn Văn Ký');
      expect(t.copyWith(clearDeadline: true).feeIndividual2, 100000);
    });

    test('category genders: stored per category, label and fit', () {
      final g = Tournament(
        id: 't2',
        name: 'Giải B',
        startDate: DateTime(2099, 3, 1),
        days: 1,
        categories: const ['Kata cá nhân', 'Kumite cá nhân nam', 'Kata đồng đội'],
        categoryGenders: const {'Kata cá nhân': 'Nữ', 'Kumite cá nhân nam': 'Nam', 'Đã xóa': 'Nam'},
      );
      final json = g.toJson();
      expect(json['category_genders'], {'Kata cá nhân': 'Nữ', 'Kumite cá nhân nam': 'Nam'}); // removed categories dropped
      final back = Tournament.fromJson({...json, 'id': 't2', 'category_genders': {...json['category_genders'] as Map, 'Kata đồng đội': 'x'}});
      expect(back.categoryGenders, {'Kata cá nhân': 'Nữ', 'Kumite cá nhân nam': 'Nam'}); // unknown values ignored
      expect(back.copyWith(clearDeadline: true).categoryGenders, back.categoryGenders);
      expect(back.categoryLabel('Kata cá nhân'), 'Kata cá nhân · Nữ');
      expect(back.categoryLabel('Kumite cá nhân nam'), 'Kumite cá nhân nam'); // the name says it already
      expect(back.fitsGender('Kata cá nhân', 'Nữ'), isTrue);
      expect(back.fitsGender('Kata cá nhân', 'Nam'), isFalse);
      expect(back.fitsGender('Kata cá nhân', null), isTrue); // asked in the form
      expect(back.fitsGender('Kata đồng đội', 'Nam'), isTrue); // open to both
    });

    test('fees: first individual category, further ones, one fee per team, officials free', () {
      final fees = TournamentFees.compute(t, [
        reg('An', 'Kata nam', minute: 1),
        reg('An', 'Kumite nam', minute: 2),
        reg('Bình', 'Kata nam', minute: 3),
        reg('An', 'Kata đồng đội', team: 1, minute: 4),
        reg('Bình', 'Kata đồng đội', team: 1, minute: 5),
        reg('Cường', 'Kata đồng đội', team: 2, minute: 6),
        reg('Dũng', 'Kumite đồng đội', club: 'c2', team: 1, minute: 7),
        reg('HLV', 'Huấn luyện viên', coach: true, minute: 8),
      ]);
      final c1 = fees.of('c1');
      expect(c1.individualFirst, 2);
      expect(c1.individualFurther, 1);
      expect(c1.teams4, 2);
      expect(c1.athletes, 3);
      expect(c1.officials, 1);
      expect(c1.total, 200000 * 2 + 100000 + 300000 * 2);
      expect(fees.of('c2').total, 500000);
      expect(fees.total, c1.total + 500000);
      expect(fees.amountOf(reg('Bình', 'Kata đồng đội', team: 1, minute: 5)), 0); // team fee sits on the first member
      expect(formatVnd(1250000), '1.250.000 đ');
    });

    test('board tiers build the pyramid', () {
      expect(BoardTier.of('Chủ tịch Liên đoàn'), BoardTier.chairman);
      expect(BoardTier.of('Phó Chủ tịch thường trực'), BoardTier.deputy);
      expect(BoardTier.of('Tổng thư ký Liên đoàn'), BoardTier.deputy);
      expect(BoardTier.of('Ủy viên'), BoardTier.member);
      expect(BoardTier.of(null), BoardTier.member);
    });

    test('athletes keep certificate frames and the club decision', () {
      const a = Athlete(
        clubId: 'c1',
        fullName: 'Trưởng',
        birthYear: 1980,
        position: MemberPosition.clubHead,
        certificatePaths: ['c1/a.jpg', 'c1/b.jpg'],
        certificatePortrait: [false, true],
        clubDecisionPath: 'c1/qd.jpg',
      );
      final json = a.toJson();
      expect(json['certificate_portrait'], [false, true]);
      final back = Athlete.fromJson({...json, 'id': 'a1'});
      expect(back.isPortraitCertificate(1), isTrue);
      expect(back.isPortraitCertificate(2), isFalse);
      expect(back.imagePaths, ['c1/a.jpg', 'c1/b.jpg', 'c1/qd.jpg']);
    });

    test('usernames, the president role and the card QR helpers', () {
      expect(isValidUsername('hlv.quangtrung'), isTrue);
      expect(isValidUsername('Có dấu'), isFalse);
      expect(loginToEmail('hlv01'), 'hlv01@$kUsernameDomain');
      expect(StaffRole.parse('chu_tich'), StaffRole.president);
      expect(StaffRole.lower.first, StaffRole.president);
      final modules = qrModules('https://karatelamdong.pages.dev/the/ABC123');
      expect(modules.length, greaterThanOrEqualTo(21));
      expect(modules.every((row) => row.length == modules.length), isTrue);
    });

    test('team registrations carry the team number, individual ones do not', () {
      final team = reg('An', 'Kata đồng đội', team: 2);
      expect(team.toJson()['team_no'], 2);
      expect(team.teamKey, 't1|c1|Kata đồng đội|2');
      expect(reg('HLV', 'Huấn luyện viên', coach: true, team: 3).toJson()['team_no'], isNull);
      final back = Registration.fromJson({...team.toJson(), 'id': 'r1', 'card_code': 'ABCDEF123456'});
      expect(back.cardCode, 'ABCDEF123456');
      expect(back.teamNo, 2);
    });
  });

  group('federation brief round three', () {
    test('CardLayout reads, clamps and writes the per-tournament layout', () {
      expect(CardLayout.fromJson(null), CardLayout.standard);
      expect(CardLayout.standard.toJson(), isEmpty);
      final l = CardLayout.fromJson({'info_top': 40, 'info_bottom': 200, 'margin': 1, 'qr_size': 22, 'qr_top_right': false});
      expect(l.infoTop, 40);
      expect(l.infoBottom, 145);
      expect(l.margin, 2);
      expect(l.qrSize, 22);
      expect(l.qrTopRight, isFalse);
      expect(CardLayout.fromJson(l.toJson()), l);
      // the details area keeps a usable height
      final squeezed = CardLayout.fromJson({'info_top': 70, 'info_bottom': 95});
      expect(squeezed.infoBottom - squeezed.infoTop, CardLayout.minInfoHeight);
      final t = Tournament.fromJson({
        'id': 't1',
        'name': 'Giải',
        'start_date': '2027-03-13',
        'days': 1,
        'categories': ['Kata'],
        'card_layout': {'info_top': 38},
        'registration_opens_at': '2027-02-01T00:00:00Z',
        'certificate_issuer': 'Sở VH-TT-DL',
        'fee_late': 50000,
      });
      expect(t.cardLayout.infoTop, 38);
      expect(t.certificateIssuer, 'Sở VH-TT-DL');
      expect(t.toJson()['card_layout'], containsPair('info_top', 38.0));
      expect(t.copyWith(cardLayout: CardLayout.standard).toJson()['card_layout'], isEmpty);
    });

    test('cards print the tournament logo unless the federation logo is chosen; the choice is not the details area', () {
      expect(CardLayout.standard.logo, CardLogo.tournament);
      expect(CardLayout.fromJson(const {}).logo, CardLogo.tournament); // saved before the choice existed
      expect(CardLayout.fromJson(const {'info_top': 40}).logo, CardLogo.tournament);
      final federation = CardLayout.fromJson(const {'logo': 'federation'});
      expect(federation.logo, CardLogo.federation);
      expect(federation.toJson(), containsPair('logo', 'federation'));
      expect(CardLayout.fromJson(federation.toJson()), federation);
      expect(federation == CardLayout.standard, isFalse);
      expect(federation.sameArea(CardLayout.standard), isTrue);
      expect(federation.copyWith(infoTop: 40).sameArea(CardLayout.standard), isFalse);
      expect(CardLayout.fromJson(const {'logo': 'nonsense'}).logo, CardLogo.tournament);
    });

    test('the built-in cover and card background ride in card_layout, apart from the details area', () {
      expect(CardLayout.standard.cover, isEmpty);
      expect(CardLayout.standard.background, isEmpty);
      final picked = CardLayout.fromJson(const {'cover': 'podium', 'background': 'gold'});
      expect(picked.cover, 'podium');
      expect(picked.background, 'gold');
      expect(picked.toJson(), allOf(containsPair('cover', 'podium'), containsPair('background', 'gold')));
      expect(CardLayout.fromJson(picked.toJson()), picked);
      expect(picked.sameArea(CardLayout.standard), isTrue);
      expect(picked == CardLayout.standard, isFalse);
      // a key that is not a plain word reads as the first picture
      expect(CardLayout.fromJson(const {'cover': '../x.jpg', 'background': 3}).cover, isEmpty);
      expect(CardLayout.fromJson(const {'cover': '../x.jpg', 'background': 3}).background, isEmpty);
      // the layout dialog's reset keeps them
      expect(picked.copyWith(infoTop: 40).copyWith(cover: 'kata').cover, 'kata');
      expect(CardLayout.standard.toJson(), isEmpty);
      expect(FederationInfo.fromJson(const {'gate_bg': 'dojo'}).gateBackground, 'dojo');
      expect(FederationInfo.fromJson(const {}).gateBackground, isNull);
      expect(FederationInfo.fromJson(const {'gate_bg': 'dojo'}).copyWith(gateBackground: () => null).gateBackground, isNull);
    });

    test('registration window opens and closes', () {
      final t = Tournament(
        name: 'Giải',
        startDate: DateTime(2027, 3, 13),
        days: 1,
        categories: const ['Kata'],
        registrationOpensAt: DateTime.utc(2027, 2, 1),
        registrationDeadline: DateTime.utc(2027, 3, 1),
      );
      expect(t.isOpenAt(DateTime.utc(2027, 1, 31)), isFalse);
      expect(t.notYetOpenAt(DateTime.utc(2027, 1, 31)), isTrue);
      expect(t.isOpenAt(DateTime.utc(2027, 2, 15)), isTrue);
      expect(t.isOpenAt(DateTime.utc(2027, 3, 2)), isFalse);
    });

    test('board titles: second row order and control committee', () {
      expect(BoardTier.of('Kế toán'), BoardTier.deputy);
      expect(BoardTier.of('Trưởng ban Kiểm tra'), BoardTier.deputy);
      expect(BoardTier.of('Uỷ viên Ban kiểm tra'), BoardTier.deputy);
      expect(BoardTier.of('Ủy viên Ban chấp hành'), BoardTier.member);
      expect(BoardTier.of('Chủ tịch Liên đoàn'), BoardTier.chairman);
      expect(BoardRank.of('Uỷ viên Ban kiểm tra'), BoardRank.controlMember);
      expect(BoardRank.of('Phó ban Kiểm tra'), BoardRank.controlDeputy);
      expect(BoardRank.of('Phó Chủ tịch Liên đoàn'), BoardRank.viceChairman);
      expect(BoardRank.of('Tổng thư ký'), BoardRank.generalSecretary);
      final order = [
        for (final t in ['Ủy viên ban Kiểm tra', 'Phó Chủ tịch', 'Kế toán', 'Trưởng ban Kiểm tra', 'Tổng thư ký'])
          BoardRank.of(t)!,
      ]..sort((a, b) => a.index.compareTo(b.index));
      expect(order.map((r) => r.label), [
        'Kế toán',
        'Tổng thư ký',
        'Phó Chủ tịch',
        'Trưởng ban Kiểm tra',
        'Ủy viên ban Kiểm tra',
      ]);
      final m = BoardMember.fromJson({
        'id': 'b1',
        'full_name': 'Nguyễn Văn A',
        'title': 'Kế toán',
        'qualification': 'Cử nhân kế toán',
        'qualification_paths': ['board/a.pdf'],
      });
      expect(m.qualificationPaths, ['board/a.pdf']);
      expect(m.toJson()['qualification'], 'Cử nhân kế toán');
    });

    test('late entries add the late fee once per athlete', () {
      final t = Tournament(
        id: 't1',
        name: 'Giải',
        startDate: DateTime(2027, 3, 13),
        days: 1,
        categories: const ['Kata', 'Kumite'],
        feeIndividual1: 200000,
        feeIndividual2: 100000,
        feeLate: 50000,
      );
      Registration reg(String name, String category, {bool late = false}) => Registration(
            tournamentId: 't1',
            clubId: 'c1',
            fullName: name,
            birthYear: 2010,
            gender: kGenderMale,
            category: category,
            isLate: late,
          );
      final fees = TournamentFees.compute(t, [
        reg('An', 'Kata'),
        reg('Bình', 'Kata', late: true),
        reg('Bình', 'Kumite', late: true),
      ]);
      final c = fees.of('c1');
      expect(c.lateAthletes, 1);
      expect(c.lateTotal, 50000);
      expect(c.total, 200000 + 200000 + 100000 + 50000);
      expect(fees.lines[1].label, contains('đăng ký muộn'));
      expect(Registration.fromJson({
        'id': 'r1',
        'club_id': 'c1',
        'full_name': 'A',
        'birth_year': 2010,
        'gender': 'Nam',
        'category': 'Kata',
        'is_late': true,
      }).isLate, isTrue);
    });

    test('legal documents, staff Zalo and guest units', () {
      final d = LegalDocument.fromJson({
        'id': 'l1',
        'title': 'Điều lệ',
        'note': ' ',
        'file_path': 'legal/x.pdf',
        'file_name': 'dieu-le.pdf',
      });
      expect(d.toJson()['note'], isNull);
      final s = StaffMember.fromJson({'user_id': 'u', 'email': 'tk@karatelamdong.test', 'role': 'thu_ky_giai', 'zalo': '0912 345 678', 'tournament_id': 't1'});
      expect(s.zalo, '0912 345 678');
      expect(s.tournamentId, 't1');
      final c = Club.fromJson({'id': 'c', 'name': 'Đơn vị khách', 'guest': true, 'guest_tournament_id': 't1'});
      expect(c.guest, isTrue);
      expect(c.withTournamentCode(null, null).guestTournamentId, 't1');
      final f = FederationInfo.fromJson({'logo_path': 'brand/logo.png', 'board_bg_path': 'brand/bg.jpg', 'zalo_business': '0900'});
      expect(f.logoPath, 'brand/logo.png');
      expect(f.toJson().containsKey('logo_path'), isFalse);
      expect(FederationInfo.fromJson({'contact_bg_color': '#1D3A40'}).contactBgColor, '#1D3A40');
      final colors = FederationInfo.fromJson({'zalo_business': '0900', 'home_band_color': '#15181A', 'home_bg_color': '#FBF3E4'});
      expect(colors.colorOf(FederationColor.homeBand), '#15181A');
      expect(colors.colorOf(FederationColor.homeBackground), '#FBF3E4');
      expect(colors.colorOf(FederationColor.contactPage), isNull);
      final changed = colors.withColor(FederationColor.homeBand, null);
      expect(changed.homeBandColor, isNull);
      expect(changed.homeBgColor, '#FBF3E4'); // the others are kept
      expect(changed.zaloBusiness, '0900');
      expect(FederationColor.homeBackground.column, 'home_bg_color');
      expect(f.contactBgColor, isNull);
      // every other page has its own colour
      final pages = FederationInfo.fromJson({'tournaments_bg_color': '#15181A', 'admin_bg_color': ''});
      expect(pages.colorOf(FederationColor.tournamentsPage), '#15181A');
      expect(pages.colorOf(FederationColor.adminPage), isNull); // blank = the default
      final recoloured = pages.withColor(FederationColor.examsPage, '#FBF3E4');
      expect(recoloured.colors, {FederationColor.tournamentsPage: '#15181A', FederationColor.examsPage: '#FBF3E4'});
      expect(FederationColor.athletesPage.column, 'athletes_bg_color');
      expect(
        AppException.from(const PostgrestException(
          message: 'new row for relation "federation_info" violates check constraint "federation_info_exams_bg_color_valid"',
          code: '23514',
        )).message,
        'Mã màu chưa đúng: dùng dạng #RRGGBB, ví dụ #1D3A40.',
      );
      final t = Tournament.fromJson({
        'id': 't',
        'name': 'Giải',
        'start_date': '2027-03-12',
        'days': 1,
        'categories': <String>[],
        'logo_path': 'tournament-logos/a.png',
      });
      expect(t.logoPath, 'tournament-logos/a.png');
      expect(t.copyWith(cardLayout: CardLayout.standard).logoPath, 'tournament-logos/a.png');
      expect(t.toJson()['logo_path'], 'tournament-logos/a.png');
      final club = ClubContact.fromJson({'id': 'c', 'name': 'CLB', 'contact_bg_path': 'club-backgrounds/c/b.jpg', 'logo_path': 'club-logos/c/l.png'});
      expect(club.backgroundPath, 'club-backgrounds/c/b.jpg');
      expect(club.withLogo(null).backgroundPath, 'club-backgrounds/c/b.jpg'); // a new logo keeps the photo
      expect(club.copyWith(phone: '0900').backgroundPath, 'club-backgrounds/c/b.jpg');
      expect(club.withBackground(null).backgroundPath, isNull);
      expect(club.withBackground(null).logoPath, 'club-logos/c/l.png');
    });

    test('clubs of one Trưởng CLB sit next to each other in the directory', () {
      ClubContact c(String id, String name, [String? group]) =>
          ClubContact.fromJson({'id': id, 'name': name, 'head_group': ?group});
      final head = c('z', 'Võ đường Zeta', 'g');
      expect(head.headGroup, 'g');
      expect(head.copyWith(phone: '0900').headGroup, 'g');
      expect(head.withLogo(null).headGroup, 'g');
      expect(head.withBackground(null).headGroup, 'g');
      final ordered = orderByHead([
        c('m', 'CLB Mai'),
        head,
        c('b', 'CLB Bình', 'g'),
        c('a', 'CLB An'),
        c('k', 'CLB Khánh', 'g'),
      ], (a, b) => a.compareTo(b));
      // the group takes the place of "CLB Bình", its first club by name
      expect(ordered.map((x) => x.name), ['CLB An', 'CLB Bình', 'CLB Khánh', 'Võ đường Zeta', 'CLB Mai']);
    });
  });

  group('Trưởng CLB of several clubs', () {
    test('own clubs: current flag, pending typed-in name, rejection note', () {
      final current = HeadClub.fromJson({
        'id': 'l1',
        'club_id': 'c1',
        'club_name': 'Quang Trung Karate',
        'decision_path': 'heads/u1/a.jpg',
        'status': 'approved',
        'is_current': true,
      });
      expect(current.approved, isTrue);
      expect(current.isCurrent, isTrue);
      final typed = HeadClub.fromJson({'id': 'l2', 'club_id': null, 'club_name': 'CLB Đà Lạt', 'status': 'pending', 'review_note': ' '});
      expect(typed.pending, isTrue);
      expect(typed.clubId, isNull);
      expect(typed.reviewNote, isNull);
      expect(HeadClub.fromJson({'id': 'l3', 'club_name': 'X', 'status': 'rejected', 'review_note': 'Ảnh mờ'}).status,
          HeadClubStatus.rejected);
    });

    test('reviewers\' list carries the account and marks the club it works on', () {
      final h = HeadClub.fromJson({
        'id': 'l1',
        'user_id': 'u1',
        'email': 'truong.clb@$kUsernameDomain',
        'full_name': 'Lê Văn Trưởng',
        'phone': '',
        'current_club_id': 'c1',
        'club_id': 'c1',
        'club_name': 'Quang Trung Karate',
        'status': 'approved',
      });
      expect(h.isCurrent, isTrue);
      expect(h.login, 'truong.clb');
      expect(h.phone, isNull);
      expect(HeadClubStatus.parse('nonsense'), HeadClubStatus.pending);
    });
  });

  group('Board profiles (brief "điều chỉnh lần 3")', () {
    test('personal details round-trip and blank values become null', () {
      final m = BoardMember.fromJson({
        'id': 'b1',
        'full_name': 'Nguyễn Văn A',
        'title': 'Phó Chủ tịch Liên đoàn',
        'birth_year': 1975,
        'residence': 'Phường Xuân Hương - Đà Lạt',
        'ethnicity': 'Kinh',
        'religion': ' ',
        'hometown': 'Tỉnh Nghệ An',
        'education': '12/12',
        'occupation': 'Giáo viên',
      });
      expect(m.birthYear, 1975);
      expect(m.religion, isNull);
      expect(m.group, BoardGroup.viceChairman);
      final j = m.toJson();
      expect(j['birth_year'], 1975);
      expect(j['hometown'], 'Tỉnh Nghệ An');
      expect(j['religion'], isNull);
    });

    test('"Ban Thường vụ" joins the title with a dash, stays public and round-trips', () {
      final m = BoardMember.fromJson({
        'id': 'b2',
        'full_name': 'Trần Văn B',
        'title': 'Phó Chủ tịch Liên đoàn',
        'phone': '0900 000 002',
        'standing_committee': true,
      });
      expect(m.standingCommittee, isTrue);
      expect(m.titleLabel, 'Phó Chủ tịch Liên đoàn – Ban Thường vụ');
      expect(m.group, BoardGroup.viceChairman); // the button stays the title's
      expect(m.toJson()['standing_committee'], isTrue);
      expect(m.publicView.titleLabel, 'Phó Chủ tịch Liên đoàn – Ban Thường vụ');
      expect(m.phoneView.standingCommittee, isTrue);
      expect(const BoardMember(fullName: 'C', standingCommittee: true).titleLabel, 'Ban Thường vụ');
      expect(const BoardMember(fullName: 'D', title: 'Kế toán').titleLabel, 'Kế toán');
      // rows of board_list before the column existed
      expect(BoardMember.fromJson({'id': 'b3', 'full_name': 'E'}).standingCommittee, isFalse);
    });

    test('titles fall into the buttons of the board', () {
      expect(BoardGroup.of('Chủ tịch Liên đoàn'), BoardGroup.chairman);
      expect(BoardGroup.of('Phó Chủ tịch thường trực'), BoardGroup.viceChairman);
      expect(BoardGroup.of('Tổng thư ký Liên đoàn'), BoardGroup.generalSecretary);
      expect(BoardGroup.of('Kế toán'), BoardGroup.accountant);
      expect(BoardGroup.of('Uỷ viên Ban kiểm tra'), BoardGroup.control);
      expect(BoardGroup.of('Trưởng ban Kiểm tra'), BoardGroup.control);
      expect(BoardGroup.of('Ủy viên Ban chấp hành'), BoardGroup.member);
      expect(BoardGroup.of(null), BoardGroup.member);
      expect([for (final g in BoardGroup.values) if (g.standard) g.label], [
        'Chủ tịch Liên đoàn',
        'Phó Chủ tịch Liên đoàn',
        'Tổng thư ký Liên đoàn',
        'Ban Kiểm tra',
        'Ủy viên Ban chấp hành',
      ]);
    });

    test('34 provinces and the 124 communes of Lâm Đồng', () {
      expect(kVietnamProvinces, hasLength(34));
      expect(kVietnamProvinces.toSet(), hasLength(34));
      expect(kLamDongCommunes, hasLength(124));
      expect(kLamDongCommunes.toSet(), hasLength(124));
      expect(kLamDongCommunes.where((c) => c.startsWith('Phường ')), hasLength(20));
      expect(kLamDongCommunes.where((c) => c.startsWith('Xã ')), hasLength(103));
      expect(kLamDongCommunes.where((c) => c.startsWith('Đặc khu ')), ['Đặc khu Phú Quý']);
    });

    test('every province has its communes, and a residence keeps both', () {
      final all = {for (final p in kVietnamProvinces) p: communesOf(p)};
      expect(all.values.fold<int>(0, (n, c) => n + c.length), 3321);
      expect(kCommunesByProvince, hasLength(33));
      for (final MapEntry(:key, :value) in all.entries) {
        expect(value.toSet(), hasLength(value.length), reason: key);
        expect(value.every(RegExp(r'^(Phường|Xã|Đặc khu) [^,]+$').hasMatch), isTrue, reason: key);
        expect(value.every((c) => '$c, $key'.length <= 120), isTrue, reason: key);
        final r = Residence.parse('${value.first}, $key');
        expect([r.commune, r.province, r.text], [value.first, key, '${value.first}, $key']);
      }
      expect(kResidenceProvinces.first, 'Tỉnh Lâm Đồng');
      expect(kResidenceProvinces, hasLength(34));
      expect(Residence.parse('Phường Lâm Viên - Đà Lạt').province, 'Tỉnh Lâm Đồng');
      expect(Residence.parse('Nơi khác').commune, 'Nơi khác');
      expect(Residence.parse('Phường Tam Hiệp, Tỉnh Đồng Nai').province, 'Thành phố Đồng Nai');
      expect(Residence.parse(' ').text, isNull);
    });
  });

  group('Training schedule', () {
    test('slots read, label and write 24-hour times', () {
      final c = ClubContact.fromJson({
        'id': 'c1',
        'name': 'CLB A',
        'schedule_slots': [
          {'days': [5, 1, 3, 3], 'start': '17:30', 'end': '19:00'},
          {'days': [6, 7], 'start': '07:00', 'end': '09:00'},
          {'days': [2], 'start': '19:00', 'end': '18:00'}, // ends before it starts: dropped
          {'days': [], 'start': '07:00', 'end': '09:00'}, // no day: dropped
          'nonsense',
        ],
      });
      expect(c.scheduleSlots, hasLength(2));
      expect(c.scheduleSlots.first.days, [1, 3, 5]);
      expect(c.scheduleSlots.first.label, 'Thứ 2, 4, 6 · 17:30–19:00');
      expect(c.scheduleSlots.last.label, 'Thứ 7, Chủ nhật · 07:00–09:00');
      expect(TrainingSlot(days: [7], start: 0, end: 90).label, 'Chủ nhật · 00:00–01:30');
      expect(scheduleText(c.scheduleSlots), 'Thứ 2, 4, 6 · 17:30–19:00; Thứ 7, Chủ nhật · 07:00–09:00');
      expect(c.trainingDays, {1, 3, 5, 6, 7});
      expect(c.toParams()['p_schedule_slots'], [
        {'days': [1, 3, 5], 'start': '17:30', 'end': '19:00'},
        {'days': [6, 7], 'start': '07:00', 'end': '09:00'},
      ]);
      expect(ClubContact.fromJson({'id': 'c2', 'name': 'CLB B'}).scheduleSlots, isEmpty);
    });

    test('clock helpers', () {
      expect(parseClock('07:05'), 425);
      expect(parseClock('24:00'), isNull);
      expect(parseClock('7:05'), isNull);
      expect(formatClock(425), '07:05');
      expect(weekdayLabel(1), 'Thứ 2');
      expect(weekdayLabel(7), 'Chủ nhật');
      expect(weekdayShort(6), 'T7');
    });
  });

  group('guide videos', () {
    test('YouTube and Google Drive links play inside the page', () {
      for (final url in [
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=10s',
        'https://youtu.be/dQw4w9WgXcQ?si=abc',
        'https://m.youtube.com/shorts/dQw4w9WgXcQ',
        'https://www.youtube.com/live/dQw4w9WgXcQ',
      ]) {
        expect(GuideVideo.youtubeId(url), 'dQw4w9WgXcQ', reason: url);
      }
      expect(GuideVideo.youtubeId('https://www.youtube.com/@karate'), isNull);
      expect(GuideVideo.youtubeId('https://example.com/watch?v=dQw4w9WgXcQ'), isNull);
      expect(GuideVideo.driveFileId('https://drive.google.com/file/d/1AbCdEfGhIjKlMnOp/view?usp=sharing'), '1AbCdEfGhIjKlMnOp');
      expect(GuideVideo.driveFileId('https://drive.google.com/open?id=1AbCdEfGhIjKlMnOp'), '1AbCdEfGhIjKlMnOp');
      expect(GuideVideo.driveFileId('https://drive.google.com/drive/folders/1AbCdEfGhIjKlMnOp'), isNull);

      expect(const GuideVideo(title: 'a', videoUrl: 'https://youtu.be/dQw4w9WgXcQ').embedUrl, 'https://www.youtube.com/embed/dQw4w9WgXcQ');
      expect(const GuideVideo(title: 'a', videoUrl: 'https://drive.google.com/file/d/1AbCdEfGhIjKlMnOp/view').embedUrl,
          'https://drive.google.com/file/d/1AbCdEfGhIjKlMnOp/preview');
      expect(const GuideVideo(title: 'a', videoUrl: 'https://vimeo.com/123').embedUrl, isNull);
      expect(const GuideVideo(title: 'a', videoPath: 'x.mp4').embedUrl, isNull);
    });

    test('a video has a file or a link, never both', () {
      final v = GuideVideo.fromJson({
        'id': 'v1',
        'title': ' Đăng ký tài khoản ',
        'note': ' ',
        'video_path': 'abc.mp4',
        'file_name': 'dang-ky.mp4',
        'sort_order': 2,
        'created_at': '2026-12-09T08:00:00Z',
      });
      expect(v.isFile, isTrue);
      expect(v.toJson(), {
        'title': 'Đăng ký tài khoản',
        'note': null,
        'video_path': 'abc.mp4',
        'file_name': 'dang-ky.mp4',
        'video_url': null,
        'sort_order': 2,
        'placement': 'overview',
      });
      const both = GuideVideo(title: 'a', videoPath: 'x.mp4', fileName: 'x.mp4', videoUrl: 'https://youtu.be/dQw4w9WgXcQ');
      expect(both.toJson()['video_url'], isNull);
      const link = GuideVideo(title: 'a', fileName: 'x.mp4', videoUrl: ' https://youtu.be/dQw4w9WgXcQ ');
      expect(link.toJson()['file_name'], isNull);
      expect(link.toJson()['video_url'], 'https://youtu.be/dQw4w9WgXcQ');
    });

    test('named checks of guide_videos read as Vietnamese', () {
      AppException check(String name) => AppException.from(
          PostgrestException(message: 'new row for relation "guide_videos" violates check constraint "$name"', code: '23514'));
      expect(check('guide_videos_url_valid').message, contains('https://'));
      expect(check('guide_videos_one_source').message, contains('đúng một nguồn'));
      expect(check('guide_videos_title_valid').message, 'Tên tài liệu cần 1–200 ký tự.');
    });

    test('an uploaded PDF is a guide document, not a video', () {
      expect(const GuideVideo(title: 'a', videoPath: 'abc.pdf').isPdf, isTrue);
      expect(const GuideVideo(title: 'a', videoPath: 'abc.PDF').isPdf, isTrue);
      expect(const GuideVideo(title: 'a', videoPath: 'abc.mp4').isPdf, isFalse);
      expect(const GuideVideo(title: 'a', videoUrl: 'https://example.com/x.pdf').isPdf, isFalse);
    });
  });

  group('brief "điều chỉnh lần 5": unit names, officials, tournament accounts', () {
    test('an official profile keeps the board fields through JSON; blanks are dropped', () {
      final a = Athlete.fromJson({
        'id': 'a1',
        'club_id': 'c1',
        'full_name': 'Đỗ Huấn Luyện',
        'birth_year': 1990,
        'position': 'hlv',
        'residence': 'Phường Xuân Hương - Đà Lạt',
        'hometown': 'Lâm Đồng',
        'ethnicity': 'Kinh',
        'religion': '  ',
        'education': '12/12',
        'occupation': 'Giáo viên',
        'workplace': 'Trường THPT Đà Lạt',
        'qualification': 'HLV Karate quốc gia',
        'qualification_paths': ['officials/c1/x.pdf'],
      });
      expect(a.position.isOfficial, isTrue);
      expect(a.religion, isNull);
      final j = a.toJson();
      expect([j['residence'], j['ethnicity'], j['workplace'], j['qualification']],
          ['Phường Xuân Hương - Đà Lạt', 'Kinh', 'Trường THPT Đà Lạt', 'HLV Karate quốc gia']);
      expect(j['qualification_paths'], ['officials/c1/x.pdf']);
      expect(a.copyWith(beltRank: 'Đai đen 1 Dan').qualification, 'HLV Karate quốc gia');
      expect(a.copyWith(qualificationPaths: const []).qualificationPaths, isEmpty);
      expect(MemberPosition.student.isOfficial, isFalse);
      expect(MemberPosition.other.isOfficial, isTrue);
    });

    test('unit names and tournament-only accounts', () {
      final u = TournamentUnit.fromJson({'tournament_id': 't1', 'club_id': 'c1', 'unit_name': 'Đội tuyển Quang Trung'});
      expect(u.key, 't1|c1');
      final bound = Coach.fromJson({'user_id': 'u1', 'full_name': 'A', 'club_id': 'c1', 'scope': 'tournament', 'tournament_id': 't1'});
      expect(bound.boundToTournament, isTrue);
      final old = Coach.fromJson({'user_id': 'u2', 'full_name': 'B', 'club_id': 'c1', 'scope': 'tournament'});
      expect(old.boundToTournament, isFalse);
      final full = Coach.fromJson({'user_id': 'u3', 'full_name': 'C', 'club_id': 'c1', 'scope': 'full', 'position': 'hlv'});
      expect(full.boundToTournament, isFalse);
    });

    test('their errors read as Vietnamese', () {
      AppException db(String m) => AppException.from(PostgrestException(message: m, code: 'P0001'));
      expect(db('invalid_unit_name').message, contains('2–120 ký tự'));
      // units added by the organisers of a tournament name the unit to pick instead
      AppException unit(String m, [String? name]) => AppException.from(PostgrestException(message: m, code: 'P0001', details: name));
      expect(unit('unit_is_federation_club', 'CLB Karate Mẫu').message, contains('câu lạc bộ "CLB Karate Mẫu" của liên đoàn'));
      expect(unit('unit_in_tournament', 'Võ đường Mẫu').message, contains('Giải đã có đơn vị "Võ đường Mẫu"'));
      expect(unit('unit_in_tournament').message, contains('đơn vị này'));
      expect(unit('unit_name_invalid').message, 'Tên đơn vị cần 2–120 ký tự.');
      expect(db('new row violates check constraint "tournament_units_name_valid"').message, contains('tên câu lạc bộ'));
      expect(db('new row violates check constraint "athletes_official_fields_valid"').message, contains('5 tệp'));
      final fn = AppException.from(const FunctionException(status: 403, details: {'error': 'not_allowed'}));
      expect(fn.message, contains('thư ký của giải'));
    });
  });

  group('club accounts\' own profiles and personal Trưởng CLB codes', () {
    test('a profile reads and writes the board fields and the four papers', () {
      final p = AccountProfile.fromJson({
        'user_id': 'u1',
        'full_name': 'Lê Văn Trưởng',
        'birth_year': 1978,
        'phone': ' 0912 345 678 ',
        'residence': 'Phường Lâm Viên - Đà Lạt',
        'religion': '',
        'qualification_paths': ['profiles/u1/q1.pdf'],
        'id_front_path': 'profiles/u1/a.jpg',
        'id_back_path': 'profiles/u1/b.jpg',
        'application_path': 'profiles/u1/don.pdf',
        'decision_path': 'profiles/u1/qd.pdf',
        'status': 'pending',
      });
      expect(p.phone, '0912 345 678');
      expect(p.religion, isNull);
      expect(p.papersComplete, isTrue);
      expect(p.files[ProfileFile.decision], 'profiles/u1/qd.pdf');
      expect(p.filePaths, hasLength(5));
      final json = p.toJson();
      expect(json.containsKey('status'), isFalse); // the server decides it
      expect(json['decision_path'], 'profiles/u1/qd.pdf');
      expect(json['religion'], isNull);
      final moved = p.withFiles(portraitPath: 'profiles/u1/p.jpg', files: const {}, qualificationPaths: const []);
      expect(moved.papersComplete, isFalse);
      expect(moved.status, ProfileStatus.pending);
      expect(p.reviewed(ProfileStatus.approved).approved, isTrue);
      expect(isProfileDocumentPath('profiles/u1/qd.pdf'), isTrue);
      expect(isProfileDocumentPath('heads/u1/qd.jpg'), isFalse); // older decisions: athlete-files photos
    });

    test('where a profile stands, for a Trưởng CLB and for HLV / trợ giảng', () {
      const p = AccountProfile(userId: 'u1', fullName: 'A');
      expect(ProfileState.of(null, head: true), ProfileState.missing);
      expect(ProfileState.of(p, head: false), ProfileState.filled);
      expect(ProfileState.of(p, head: true), ProfileState.pending);
      expect(ProfileState.of(p.reviewed(ProfileStatus.rejected), head: true), ProfileState.rejected);
      expect(ProfileState.of(p.reviewed(ProfileStatus.approved), head: true).open, isFalse);
      final person = ClubPerson.fromJson({
        'user_id': 'u2',
        'email': 'tg.a@$kUsernameDomain',
        'full_name': 'Tên tài khoản',
        'club_id': 'c1',
        'active': true,
        'scope': 'full',
        'position': 'tro_giang',
        'profile': {'full_name': 'Trần Trợ Giảng', 'phone': '0911'},
      });
      expect(person.name, 'Trần Trợ Giảng'); // the profile's name first
      expect(person.profile?.userId, 'u2');
      expect(person.isHead, isFalse);
      expect(person.profileState, ProfileState.filled);
    });

    test('Trưởng CLB records and founding decisions', () {
      final i = HeadInvite.fromJson({
        'id': 'i1',
        'full_name': 'Nguyễn Văn Mẫu',
        'phone': '0123 456 789',
        'code': 'TRABCDEFGH',
        'id_front_path': 'head-records/invites/a.jpg',
        'decision_path': ' ',
        'note': 'Bản scan',
        // records made before carry an end date, no longer read
        'expires_at': '2026-12-01T00:00:00Z',
      });
      expect(i.used, isFalse);
      expect(i.missingPhone, isFalse);
      expect(i.files, {ProfileFile.idFront: 'head-records/invites/a.jpg'});
      expect(i.note, 'Bản scan');
      // name: case, accents, spaces; phone: spaces, dots, +84, a missing 0
      expect(i.matches('nguyen van mau', '+84 123.456.789'), isTrue);
      expect(i.matches('NGUYỄN  VĂN MẪU', '123456789'), isTrue);
      expect(i.matches('Nguyễn Văn Mẩu', '0123456789'), isTrue); // accents are not compared
      expect(i.matches('Nguyễn Văn Mẫn', '0123456789'), isFalse);
      expect(i.matches('Nguyễn Văn Mẫu', '0123456788'), isFalse);
      expect(i.matches('Nguyễn Văn Mẫu', ''), isFalse);
      expect(const HeadInvite(id: 'i0', fullName: 'Người Cũ').missingPhone, isTrue);
      // a record is used while an account holds it; an account removed leaves used_at alone
      final used = HeadInvite.fromJson({'id': 'i2', 'full_name': 'B', 'used_by': 'u1', 'used_at': '2026-11-30T00:00:00Z'});
      expect(used.used, isTrue);
      expect(HeadInvite.fromJson({'id': 'i3', 'full_name': 'C', 'used_at': '2026-11-30T00:00:00Z'}).used, isFalse);
      expect(used.copyWith(free: true).usedAt, isNull);
      expect(phoneKey('84912345678'), '0912345678');
      expect(phoneKey('(0263) 382 2222'), '02633822222');
      expect(nameKey('Lê  Thị-Mới'), 'lethimoi');
      final h = HeadClub.fromJson({'id': 'h1', 'club_id': 'c1', 'club_name': 'X', 'status': 'approved', 'decision_path': 'profiles/u/qd.pdf'});
      expect(h.decisionConfirmed, isFalse);
      expect(h.decisionLabel, contains('chờ xác nhận'));
      final ok = HeadClub.fromJson({...{'id': 'h1', 'club_name': 'X'}, 'decision_path': 'p', 'decision_confirmed_at': '2026-12-13T00:00:00Z'});
      expect(ok.decisionLabel, contains('đã xác nhận'));
      expect(const HeadClub(id: 'h', clubName: 'X').decisionLabel, 'Chưa nộp quyết định thành lập');
    });

    test('the new server errors read as Vietnamese', () {
      String msg(String m) => AppException.from(PostgrestException(message: m, code: 'P0001')).message;
      String fn(String e) => AppException.from(FunctionException(status: 400, details: {'error': e})).message;
      expect(msg('profile_not_approved'), contains('gửi hồ sơ'));
      expect(msg('head_profile_first'), contains('hồ sơ Trưởng CLB trước'));
      expect(msg('profile_incomplete'), contains('CCCD'));
      expect(msg('invite_used'), contains('đã được dùng'));
      expect(fn('club_code_retired'), contains('họ tên và số điện thoại'));
      expect(msg('head_not_found'), contains('Zalo admin'));
      expect(fn('head_not_found'), contains('danh sách của liên đoàn'));
      expect(fn('head_already_registered'), contains('đã được dùng'));
      expect(msg('head_record_exists'), contains('chưa đăng ký'));
      expect(msg('invalid_phone'), contains('8–12'));
      expect(fn('not_club_staff'), isNot(contains('Đã có lỗi')));
    });

    test('a sign-up code is checked before the form asks for the rest (suggestion 13)', () {
      final head = SignupCode.fromJson({'kind': 'head', 'full_name': 'Lê Thị Mới', 'phone': ' ', 'expires_at': '2099-01-01T00:00:00Z'});
      expect([head.head, head.fullName, head.phone, head.clubName], [true, 'Lê Thị Mới', null, null]);
      expect(head.expiresAt, DateTime.utc(2099));
      final club = SignupCode.fromJson({'kind': 'tournament', 'club_name': 'Karate Center', 'expires_at': null});
      expect([club.head, club.clubName, club.expiresAt], [false, 'Karate Center', null]);
      String msg(String m) => AppException.from(PostgrestException(message: m, code: 'P0001')).message;
      expect(msg('invalid_code'), 'Mã không hợp lệ hoặc đã hết hạn.');
      expect(msg('invite_used'), 'Hồ sơ này đã được dùng để tạo tài khoản Trưởng CLB.');
      expect(msg('invite_expired'), contains('hết hạn'));
      expect(msg('club_code_retired'), contains('họ tên và số điện thoại'));
    });

    test('a "Lưu tạm" reads like the profile and is offered only when newer (suggestion 14)', () {
      final d = ProfileDraft.fromRow({
        'user_id': 'u1',
        'data': {'full_name': 'Lê Thị Mới', 'birth_year': 1980, 'id_front_path': 'profiles/u1/a.jpg', 'status': 'approved'},
        'updated_at': '2026-12-13T10:00:00Z',
      });
      expect([d.profile.fullName, d.profile.birthYear, d.profile.files[ProfileFile.idFront]], ['Lê Thị Mới', 1980, 'profiles/u1/a.jpg']);
      expect(d.profile.status, isNull); // a draft is never reviewed
      expect(ProfileDraft.fromRow({'user_id': 'u1', 'data': null}).profile.fullName, '');
      AccountProfile sentAt(String? at) => AccountProfile.fromJson({'user_id': 'u1', 'full_name': 'X', 'updated_at': at});
      expect(d.newerThan(null), isTrue);
      expect(d.newerThan(sentAt(null)), isTrue);
      expect(d.newerThan(sentAt('2026-12-13T09:00:00Z')), isTrue);
      expect(d.newerThan(sentAt('2026-12-13T11:00:00Z')), isFalse); // sent after it: left over
    });
  });

  group('brief of 2026-12-12 (round 6)', () {
    test('one age group up even when the groups share their boundary age', () {
      // the live tournament: "Đến 10", "11-15" and "trên 15" entered as from 15
      final t = Tournament(
        name: 'Giải',
        startDate: DateTime(2026, 12, 20),
        days: 1,
        categories: const ['Kumite nam đến 10', 'Kata nam 11-15', 'Kumite nam trên 15'],
        categoryAges: const {
          'Kumite nam đến 10': AgeGroup('Đến 10 tuổi', maxAge: 10),
          'Kata nam 11-15': AgeGroup('11-15', minAge: 11, maxAge: 15),
          'Kumite nam trên 15': AgeGroup('trên 15', minAge: 15),
        },
      );
      expect(t.lowerAgeGroup('Kumite nam trên 15')?.minAge, 11);
      expect(t.fitsAge('Kumite nam trên 15', 2014), isTrue); // 12: one group up
      expect(t.movesUp('Kumite nam trên 15', 2014), isTrue);
      expect(t.fitsAge('Kumite nam trên 15', 2018), isFalse); // 8: two groups up
      expect(t.fitsAge('Kumite nam trên 15', 2016), isFalse); // 10: two groups up
      expect(t.fitsAge('Kata nam 11-15', 2016), isTrue); // 10: one group up
      expect(t.fitsAge('Kumite nam trên 15', 2011), isTrue); // 15: its own group
      expect(t.ageRule('Kumite nam trên 15'), contains('vượt lên từ nhóm 11–15 tuổi'));
    });

    test('members list the highest belt first within each position', () {
      int byName(String a, String b) => a.compareTo(b);
      const head = Athlete(clubId: 'c', fullName: 'Z', birthYear: 1980, position: MemberPosition.clubHead);
      const white = Athlete(clubId: 'c', fullName: 'A', birthYear: 2015, beltRank: 'Đai trắng');
      const blue = Athlete(clubId: 'c', fullName: 'B', birthYear: 2012, beltRank: 'Đai xanh dương');
      const black = Athlete(clubId: 'c', fullName: 'C', birthYear: 2000, beltRank: 'Huyền đai Nhất đẳng');
      const none = Athlete(clubId: 'c', fullName: 'D', birthYear: 2016);
      final list = [none, white, black, head, blue]..sort((a, b) => compareMembers(a, b, byName));
      expect(list.map((a) => a.fullName), ['Z', 'C', 'B', 'A', 'D']);
    });

    test('people sort by belt then birth year, or by birth year then belt; no belt last', () {
      Athlete p(String name, int year, String? belt) => Athlete(clubId: 'c', fullName: name, birthYear: year, beltRank: belt);
      final list = [
        p('A', 2014, 'Đai vàng'),
        p('B', 2010, 'Đai vàng'),
        p('C', 2012, 'Đai đỏ'),
        p('D', 2009, null),
        p('E', 2010, 'Đai đỏ'),
      ];
      String by(PersonSort s) => ([...list]..sort((a, b) => compareMembers(a, b, (x, y) => x.compareTo(y), sort: s))).map((a) => a.fullName).join();
      expect(by(PersonSort.beltDown), 'ECBAD');
      expect(by(PersonSort.beltUp), 'BAECD');
      expect(by(PersonSort.oldest), 'DEBCA');
      expect(by(PersonSort.youngest), 'ACEBD');
    });

    test('federation certificate on the member profile', () {
      final a = Athlete.fromJson({
        'id': 'a1',
        'club_id': 'c1',
        'full_name': 'Lê Văn A',
        'birth_year': 2012,
        'federation_cert_no': ' LĐ-2026/015 ',
        'federation_cert_date': '2026-11-30',
        'federation_cert_path': 'c1/cert.jpg',
      });
      expect(a.federationCertNo, 'LĐ-2026/015');
      expect(a.federationCertDate, DateTime(2026, 11, 30));
      expect(a.hasFederationCert, isTrue);
      expect(a.imagePaths, contains('c1/cert.jpg'));
      final j = a.toJson();
      expect([j['federation_cert_no'], j['federation_cert_date'], j['federation_cert_path']],
          ['LĐ-2026/015', '2026-11-30', 'c1/cert.jpg']);
      expect(a.copyWith(clearFederationCert: true).federationCertPath, isNull);
      expect(a.copyWith(beltRank: 'Đai vàng').federationCertNo, 'LĐ-2026/015');
    });

    test('home slogan, photos and clip', () {
      final f = FederationInfo.fromJson({
        'hero_path': 'hero/a.jpg',
        'hero_paths': ['hero/a.jpg', 'hero/b.png'],
        'hero_autoplay': false,
        'home_clip_path': 'abc.mp4',
        'slogan': {'line1': 'Võ đạo', 'line2': '', 'font': 'pacifico', 'size': 300, 'position': 'above', 'effect': 'zoom_in'},
      });
      expect(f.heroImages, ['hero/a.jpg', 'hero/b.png']);
      expect(f.heroAutoplay, isFalse);
      expect(f.homeClipPath, 'abc.mp4');
      expect(f.slogan.font, SloganFont.pacifico);
      expect(f.slogan.size, HomeSlogan.maxSize);
      expect(f.slogan.position, SloganPosition.above);
      expect(f.slogan.effect, SloganEffect.zoomIn);
      expect(f.slogan.text, 'Võ đạo');
      expect(f.slogan.uppercase, isTrue);
      // an older row: one photo, no slogan
      final old = FederationInfo.fromJson({'hero_path': 'hero/a.jpg'});
      expect(old.heroImages, ['hero/a.jpg']);
      expect(old.heroAutoplay, isTrue);
      expect(old.slogan.text, isEmpty); // no slogan until masters set one
      expect(old.slogan.position, SloganPosition.left);
      expect(FederationInfo.empty.heroImages, isEmpty);
      // the first photo follows the list
      final moved = f.copyWith(heroPaths: ['hero/b.png']);
      expect(moved.heroPath, 'hero/b.png');
      expect(f.copyWith(heroPaths: const []).heroPath, isNull);
      expect(f.copyWith(homeClipPath: () => null).homeClipPath, isNull);
      expect(f.withColor(FederationColor.homeBand, '#000000').heroPaths, f.heroPaths);
      final s = const HomeSlogan().copyWith(size: () => 40, uppercase: false);
      expect(HomeSlogan.fromJson(s.toJson()).size, 40);
      expect(HomeSlogan.fromJson(s.toJson()).uppercase, isFalse);
    });

    test('tournament athletes from the public search', () {
      final a = TournamentAthlete.fromJson({
        'key': 'k1',
        'full_name': 'Trần B',
        'birth_year': 2013,
        'gender': 'Nữ',
        'unit_name': 'CLB X',
        'portrait_path': 'c1/p.jpg',
        'tournaments': [
          {'name': 'Giải 2026', 'start_date': '2026-12-20', 'unit_name': 'CLB X', 'categories': ['Kumite', 'Kata']},
        ],
        'achievements': [
          {'event_name': 'Giải 2026', 'event_date': '2026-12-20', 'detail': 'Huy chương Bạc – Kata', 'code': 'ABC'},
        ],
      });
      expect(a.tournaments.single.categories, ['Kata', 'Kumite']);
      expect(a.results.single.medal, Medal.silver);
      expect(a.results.single.code, 'ABC');
      expect(const PublishedResult(eventName: 'G', detail: 'Huy chương Vàng – Kata (đồng đội)').medal, Medal.gold);
      expect(const PublishedResult(eventName: 'G', detail: 'Huy chương Đồng – Kata').medal, Medal.bronze);
    });

    test('guide videos keep their placement', () {
      final v = GuideVideo.fromJson({'id': 'v', 'title': 'T', 'video_url': 'https://youtu.be/abcdefgh', 'placement': 'tournament_guest'});
      expect(v.placement, GuideVideoPlacement.tournamentGuest);
      expect(v.toJson()['placement'], 'tournament_guest');
      expect(GuideVideo.fromJson({'id': 'v', 'title': 'T'}).placement, GuideVideoPlacement.overview);
      expect(v.copyWith(title: 'U').placement, GuideVideoPlacement.tournamentGuest);
    });

    test('their errors read as Vietnamese', () {
      AppException db(String m) => AppException.from(PostgrestException(message: m, code: '23514'));
      expect(db('violates check constraint "federation_info_hero_paths_valid"').message, contains('tối đa 10 ảnh'));
      expect(db('violates check constraint "federation_info_slogan_valid"').message, contains('slogan'));
      expect(db('violates check constraint "federation_info_home_clip_path_valid"').message, contains('clip'));
      expect(db('violates check constraint "athletes_federation_cert_valid"').message, contains('60 ký tự'));
    });
  });

  test('an exam entry whose result the server kept back reads pending and saves without it', () {
    final row = {
      'id': 'e1', 'exam_id': 'x1', 'club_id': 'c1', 'full_name': 'Lê Văn Mẫu', 'birth_year': 2014,
      'current_belt': 'Trắng', 'target_belt': 'Vàng',
    };
    final hidden = BeltExamEntry.fromJson(row);
    expect(hidden.resultKnown, isFalse);
    expect(hidden.result, ExamResult.pending);
    expect(hidden.toJson().containsKey('result'), isFalse, reason: 'a save must not overwrite the stored result');
    final shown = BeltExamEntry.fromJson({...row, 'result': 'passed'});
    expect(shown.resultKnown, isTrue);
    expect(shown.toJson()['result'], 'passed');
    // the office grading sets it
    expect(hidden.copyWith(result: ExamResult.failed).toJson()['result'], 'failed');
  });

  test('a line of the audit log reads what the server keeps', () {
    final e = AuditEntry.fromJson({'id': 7, 'at': '2026-12-29T02:00:00Z', 'actor_login': 'ketoan@karatelamdong.test', 'action': 'Xóa câu lạc bộ', 'target': 'CLB Mẫu', 'detail': null});
    expect((e.id, e.actor, e.action, e.target, e.detail), (7, 'ketoan@karatelamdong.test', 'Xóa câu lạc bộ', 'CLB Mẫu', null));
    expect(e.at.isAtSameMomentAs(DateTime.utc(2026, 12, 29, 2)), isTrue);
  });
}
