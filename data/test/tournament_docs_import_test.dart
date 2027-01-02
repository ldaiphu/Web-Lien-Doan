import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

/// A made-up regulation in the layout organisers use, as a scanner's text layer gives it ("S6:" for
/// "Số:", "Đông" for "Đồng"); its last page (the deadline) is a picture without text.
const _regulation = '''UBND XÃ MẪU
TRUNG TÂM DV TỔNG HỢP
S6: 07/DL-TTDVTH
CỘNG HOÀ XÃ HỘI CHỦ NGHĨA VIỆT NAM
Mẫu, ngày 30 tháng 11 năm 2026
ĐIỀU LỆ
Giải Karate xã Mẫu mở rộng
Tranh Cup Mẫu Lâm Đông lần thứ II năm 2026
Thực hiện Kể hoạch số: 48 /KHLT ngày 30 tháng 11 năm 2026 của Trung tâm Dịch vụ tổng hợp.
II. THỜI GIAN ĐĂNG KÝ VÀ ĐỊA ĐIỂM THI ĐẦU
1. Họp chuyên môn và cân VĐV: Vào lúc 6h00 ngày 20/12/2026 tại Nhà văn hóa Mẫu.
2. Khai mạc và Thi đấu: Lúc 7h30 ngày 20/12/2026 tại Trung tâm Dịch vụ tổng hợp xã Mẫu.
3. Tổng kết và trao giải: Lúc 17h00 ngày 20/12/2026 tại Trung tâm Dịch
vụ tổng hợp xã Mẫu.
III. ĐÔI TƯỢNG VÀ ĐIỀU KIỆN THAM DỰ
4. Lệ phí vận động viên:
- Lệ phí thi đấu cá nhân: 250.000 VNĐ
- Lệ phí thi đấu đồng đội: 700,000 VNĐ
- Vận động viên tham gia nội dung cá nhân thứ 2 đóng thêm: 150.000 VNĐ
IV. NỘI DUNG THI ĐẤU
1. Nhóm 1: đến 10 tuổi
- Kumite cá nhân nam: đến 30kg, 35kg, trên 35kg.
2. Nhóm 2: 11-15 tuổi
- Kata cá nhân nam, nữ.
- Kata đồng đội nam, nữ.
* Lưu ý:
- Mỗi nội dung thi đấu phải có từ 04 VĐV trở lên mới tổ chức thi đấu.
- Đơn vị nào thay đổi danh sách đăng ký sau hạn chót chốt hồ sơ sẽ phải
đóng thêm 500.000 đồng.
V. LUẬT THI ĐẤU
Thi đấu theo Luật mới của Liên đoàn Karate thế giới (WKF).''';

/// A made-up letter of the federation allowing the tournament.
const _letter = '''UBND TỈNH LÂM ĐỒNG
LIÊN ĐOÀN KARATE
Số: 17 /LĐKRT-VP
V/v tổ chức giải Karate xã Mẫu mở
rộng tranh cup Mẫu Lâm Đồng lần
thứ II năm 2026
Lâm Đồng, ngày 03 tháng 12 năm 2026
Kính gửi: Công ty Mẫu''';

void main() {
  test('the regulation and the federation\'s letter fill in the tournament', () {
    final i = readTournamentDocs(regulation: _regulation, decision: _letter);
    expect(i.name, 'Giải Karate xã Mẫu mở rộng tranh cup Mẫu Lâm Đồng lần thứ II năm 2026', reason: 'the letter\'s subject is typed, not scanned');
    expect((i.startDate, i.days, i.location), (DateTime(2026, 12, 20), 1, 'Trung tâm Dịch vụ tổng hợp xã Mẫu'));
    expect((i.decisionNo, i.decisionDate), ('17/LĐKRT-VP', DateTime(2026, 12, 3)));
    expect((i.feeIndividual1, i.feeIndividual2, i.feeTeam, i.feeLate), (250000, 150000, 700000, 500000));
    expect(i.minCategoryEntries, 4);
    expect(i.registrationDeadline, isNull, reason: 'the page that gives it has no text');
    expect(i.categories.map((c) => c.name), [
      'Kumite cá nhân nam đến 10 tuổi 30kg',
      'Kumite cá nhân nam đến 10 tuổi 35kg',
      'Kumite cá nhân nam đến 10 tuổi trên 35kg',
      'Kata cá nhân nam 11-15 tuổi',
      'Kata cá nhân nữ 11-15 tuổi',
      'Kata đồng đội nam 11-15 tuổi',
      'Kata đồng đội nữ 11-15 tuổi',
    ]);
  });

  test('the regulation alone, with a range of days and a deadline', () {
    final i = readTournamentDocs(
      regulation: 'ĐIỀU LỆ Giải Karate các CLB Mẫu năm 2027\n'
          'Thời gian thi đấu: từ ngày 10/4 đến ngày 11/4/2027.\nĐịa điểm: Nhà thi đấu Mẫu.\n'
          'Các đoàn gửi bản đăng ký chính thức trước ngày 01/04/2027.',
    );
    expect((i.name, i.startDate, i.days), ('Giải Karate các CLB Mẫu năm 2027', DateTime(2027, 4, 10), 2));
    expect((i.location, i.registrationDeadline), ('Nhà thi đấu Mẫu', DateTime(2027, 3, 31)), reason: '"trước ngày" means the day before');
    expect(i.decisionNo, isNull);
  });

  test('the weigh-in tolerances, for men and women or for both', () {
    final i = readTournamentDocs(
      regulation: '- Mỗi hạng cân ban tổ chức sẽ cho thừa hoặc thiếu tối đa 0,2kg đối với vận \n'
          'động viên nam và 0,5kg đối với vận động viên nữ.',
    );
    expect((i.weighToleranceMale, i.weighToleranceFemale), (0.2, 0.5));
    final j = readTournamentDocs(regulation: 'Dung sai cân 0,5 kg cho mọi hạng cân.');
    expect((j.weighToleranceMale, j.weighToleranceFemale), (0.5, 0.5));
    expect(readTournamentDocs(regulation: 'Kumite cá nhân nam: đến 30kg, 35kg.').weighToleranceMale, isNull,
        reason: 'weights in the categories are no tolerance');
  });

  test('nothing readable gives nothing', () {
    expect(readTournamentDocs().isEmpty, isTrue);
    expect(readTournamentDocs(regulation: 'Biên bản họp').isEmpty, isTrue);
  });
}
