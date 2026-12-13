import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/utils/format.dart';

void main() {
  test('parseDate accepts dd/mm/yyyy and ISO, rejects impossible dates', () {
    expect(parseDate('05/03/2027'), DateTime(2027, 3, 5));
    expect(parseDate('5/3/2027'), DateTime(2027, 3, 5));
    expect(parseDate('2027-03-05'), DateTime(2027, 3, 5));
    expect(parseDate('31/02/2027'), isNull);
    expect(parseDate('abc'), isNull);
    expect(parseDate(''), isNull);
  });

  test('formatDateRange shows a range for multi-day tournaments', () {
    expect(formatDateRange(DateTime(2027, 3, 12), 1), '12/03/2027 · 1 ngày');
    expect(formatDateRange(DateTime(2027, 3, 30), 3), '30/03/2027 – 01/04/2027 · 3 ngày');
  });

  test('search ignores Vietnamese diacritics and case', () {
    expect(foldVietnamese('Lâm Đồng'), 'lam dong');
    expect(searchMatches('Trần Thị Bình', 'binh'), isTrue);
    expect(searchMatches('Trần Thị Bình', 'BÌNH'), isTrue);
    expect(searchMatches('Trần Thị Bình', 'an'), isTrue); // "Trần" contains "an"
    expect(searchMatches('Trần Thị Bình', 'cuong'), isFalse);
  });

  test('usernameFrom suggests a login from a name', () {
    expect(usernameFrom('Lê Thị Mới'), 'le.thi.moi');
    expect(usernameFrom('  Đặng   Văn-Hùng 2 '), 'dang.van.hung.2');
    expect(usernameFrom('Lê Thị Mới'), 'le.thi.moi'); // combining marks, not NFC
    expect(usernameFrom('Tôn Nữ Hoàng Phương Thảo Nguyên Khánh'), 'ton.nu.hoang.phuong.thao.nguyen');
    expect(usernameFrom('An'), ''); // too short
    expect(usernameFrom(''), '');
  });

  test('coachTitle adds the HLV prefix once, formatBytes is human readable', () {
    expect(coachTitle('Nguyễn An'), 'HLV Nguyễn An');
    expect(coachTitle(' HLV Lê Bình '), 'HLV Lê Bình');
    expect(formatBytes(2048), '2 KB');
    expect(formatBytes(1536 * 1024), '1,5 MB');
  });
}
