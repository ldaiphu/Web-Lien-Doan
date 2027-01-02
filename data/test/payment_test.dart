import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CRC-16/CCITT-FALSE check value', () => expect(crc16('123456789'), '29B1'));

  test('checksum of a published VietQR example', () {
    const s = '00020101021238530010A0000007270123000697041601092576788590208QRIBFTTA5303704540410005802VN62150811Chuyen tien6304';
    expect(crc16(s), 'BBB8');
  });

  test('VietQR payload: fields, amount, note and checksum', () {
    // built field by field after the NAPAS format
    final s = vietQrPayload(bankBin: '970416', accountNo: '257678859', amount: 1000, content: 'Chuyen tien');
    expect(
      s,
      startsWith('00020101021238530010A0000007270123000697041601092576788590208QRIBFTTA5303704540410005802VN62150811CHUYEN TIEN6304'),
    );
    expect(s.substring(s.length - 4), crc16(s.substring(0, s.length - 4)));
  });

  test('transfer notes: no accents or punctuation, at most 25 characters, combining marks too', () {
    expect(transferText('CLB Võ-Đường “Đức Trọng”'), 'CLB VO DUONG DUC TRONG');
    expect(transferText('Bi\u0300nh Thua\u0323\u0302n'), 'BINH THUAN');
    final day = DateTime(2026, 3, 5);
    expect(feeTransferContent(FeeKind.exam, day, 'CLB Karate Quang Trung'), 'THIDAI 0503 QUANG TRUNG');
    final long = feeTransferContent(FeeKind.tournament, day, 'Trung tâm Văn hóa Thể thao Đức Trọng');
    expect(long, startsWith('GIAI 0503 TRUNG TAM'));
    expect(long.length, lessThanOrEqualTo(25));
  });

  test('tuition notes name every month and the student, at most 25 characters', () {
    String note(int from, int count, String name) =>
        tuitionTransferContent([for (var i = 0; i < count; i++) DateTime(2026, from + i)], name);
    expect(note(12, 1, 'Nguyễn Văn An'), 'HP T12 NGUYEN VAN AN');
    expect(note(10, 2, 'Nguyễn Văn An'), 'HP T10 T11 NGUYEN VAN AN');
    expect(note(10, 3, 'Nguyễn Văn An'), 'HP T10 T11 T12 N VAN AN');
    expect(note(11, 4, 'Nguyễn Hoàng Phương Khánh'), 'HP T11 T12 T1 T2 P KHANH');
    expect(note(7, 6, 'Nguyễn Văn An'), 'HP 6T T7 DEN T12 N VAN AN');
    // months owed with a paid one between them
    expect(tuitionTransferContent([DateTime(2026, 9), DateTime(2026, 11)], 'Nguyễn Văn An'), 'HP T9 T11 NGUYEN VAN AN');
    expect(note(12, 1, 'A' * 40).length, 25);
  });

  test('belt exam fee notes name the student, at most 25 characters', () {
    expect(examFeeTransferContent('Nguyễn Văn An'), 'THI DAI NGUYEN VAN AN');
    expect(examFeeTransferContent('Nguyễn Hoàng Phương Khánh'), 'THI DAI N H PHUONG KHANH');
    expect(examFeeTransferContent('A' * 40).length, 25);
  });

  test('a belt exam fee paid with the tuition names both, the months by number from three on', () {
    String note(int months, String name) =>
        examFeeTransferContent(name, tuition: [for (var i = 0; i < months; i++) DateTime(2026, 12 + i)]);
    expect(note(0, 'Nguyễn Văn An'), 'THI DAI NGUYEN VAN AN');
    expect(note(1, 'Nguyễn Văn An'), 'THI DAI HP T12 N VAN AN');
    expect(note(2, 'Nguyễn Văn An'), 'THI DAI HP T12 T1 N V AN');
    expect(note(3, 'Nguyễn Văn An'), 'THI DAI HP 3T N VAN AN');
    expect(note(12, 'Nguyễn Hoàng Phương Khánh'), 'THI DAI HP 12T H P KHANH');
    expect(note(2, 'A' * 40).length, 25);
  });

  test('bank numbers are unique and six digits', () {
    expect({for (final b in kVietQrBanks) b.$1}.length, kVietQrBanks.length);
    expect(kVietQrBanks.every((b) => RegExp(r'^\d{6}$').hasMatch(b.$1)), isTrue);
  });

  group('quarterly report', () {
    FinanceLine l(FinanceKind k, DateTime d, String c, int amount) =>
        FinanceLine(FinanceEntry(kind: k, date: d, category: c, description: c, amount: amount));
    final lines = [
      l(FinanceKind.income, DateTime(2026, 9, 30), 'Tài trợ', 1000),
      l(FinanceKind.expense, DateTime(2026, 9, 30), 'Chi khác', 300),
      l(FinanceKind.income, DateTime(2026, 10, 1), 'Tài trợ', 500),
      l(FinanceKind.income, DateTime(2026, 12, 31), 'Tài trợ', 200),
      l(FinanceKind.income, DateTime(2026, 11, 2), kOpeningCategory, 5000),
      l(FinanceKind.expense, DateTime(2026, 11, 1), 'Khen thưởng', 100),
      l(FinanceKind.income, DateTime(2027), 'Tài trợ', 9999),
    ];

    test('sums, opening and closing balance, quarter bounds', () {
      final r = FinanceReport.compute(const FinanceQuarter(2026, 4), lines);
      expect((r.opening, r.totalIncome, r.totalExpense, r.closing), (5700, 700, 100, 6300));
      expect(r.incomeByCategory.single, (category: 'Tài trợ', count: 2, amount: 700));
      expect(r.quarter.label, 'Quý IV/2026');
      expect(r.quarter.lastDay, DateTime(2026, 12, 31));
      // the next quarter opens with what this one left
      expect(FinanceReport.compute(const FinanceQuarter(2027, 1), lines).opening, r.closing);
    });

    test('quarter of a day', () {
      expect([for (final m in [1, 3, 4, 6, 7, 9, 10, 12]) FinanceQuarter.of(DateTime(2026, m)).quarter], [1, 1, 2, 2, 3, 3, 4, 4]);
    });
  });
}
