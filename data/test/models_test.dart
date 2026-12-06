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

  test('Tournament serializes date and categories', () {
    final t = Tournament(name: ' Giải A ', startDate: DateTime(2027, 3, 12), days: 3, categories: const ['Kata']);
    expect(t.toJson(), {'name': 'Giải A', 'start_date': '2027-03-12', 'days': 3, 'categories': ['Kata']});
  });

  group('AppException.from', () {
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
  });
}
