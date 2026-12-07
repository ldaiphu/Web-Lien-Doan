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
      expect(const Athlete(clubId: 'c', fullName: 'x', birthYear: 2000, certificatePath: 'c/x.jpg').isCertified, isTrue);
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
    final entry = BeltExamEntry(examId: 'e1', clubId: 'c1', fullName: ' An ', birthYear: 2010, targetBelt: 'Đai tím', currentBelt: ' ');
    expect(entry.toJson()['full_name'], 'An');
    expect(entry.toJson()['current_belt'], isNull);
    expect(entry.copyWith(result: ExamResult.passed).toJson()['result'], 'passed');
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
}
