import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

/// A made-up decision in the federation's layout, as pdf.js gives its text (lines broken by the page).
const _decision = '''UBND TỈNH LÂM ĐỒNG
LIÊN ĐOÀN KARATE
Số: 120/QĐ-LĐKRT
CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM
Độc lập – Tự do – Hạnh phúc
 Lâm Đồng, ngày 26 tháng 12 năm 2026
QUYẾT ĐỊNH
Về việc thành lập Ban giám khảo kỳ thi lên đai tại xã Quảng Tín
CHỦ TỊCH LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG
Căn cứ Quyết định số 03/QĐ-LĐKRT ngày 16/01/2026 của Liên đoàn Karate tỉnh 
Lâm Đồng về việc Ban hành Quy chế tổ chức và hoạt động;
Căn cứ Tờ trình số 02/TTr-CLB ngày 25/12/2026 của Câu lạc bộ Karate xã Quảng 
Tín về việc tổ chức kỳ thi lên đai.
Theo đề nghị của Tổng thư ký Liên đoàn Karate tỉnh Lâm Đồng,
QUYẾT ĐỊNH:
Điều 1. Thành lập Ban giám khảo kỳ thi lên đai tại xã Quảng Tín gồm các Ông, Bà có 
tên sau:
1. Ông: Giám Khảo Mẫu Một Chức vụ: Phó Chủ tịch liên đoàn Trưởng ban
2. Bà: Giám Khảo Mẫu Hai Chức vụ: HLV Karate Phó trưởng ban
3. Ông: Giám Khảo Mẫu Ba Chức vụ: HLV Karate Ủy viên
 Điều 2. Thời gian, địa điểm:
1. Thời gian: 08h00 ngày 10/01/2027 (Chủ nhật)
2. Địa điểm: Trường THCS Mẫu – xã Quảng Tín, Lâm Đồng
Điều 3. Ban Giám khảo có trách nhiệm thực hiện nhiệm vụ chấm thi theo Chương 
trình thi lên đai và báo cáo kết quả về Ban chấp hành Liên đoàn.
Điều 4. Quyết định này có hiệu lực kể từ ngày ký.
Nơi nhận:
- Như Điều 3;
- CLB Karate xã Quảng Tín;
- Lưu: LĐ.''';

const _clubs = [('q', 'CLB Karate Quảng Tín'), ('x', 'CLB Karate Xuân Hương'), ('t', 'Võ đường Tân Mẫu')];

void main() {
  test('the federation\'s decision gives the exam\'s details, the club and the board', () {
    final i = readExamDecision(_decision, clubs: _clubs);
    expect((i.decisionNo, i.decisionDate, i.examDate, i.examTime), ('120/QĐ-LĐKRT', DateTime(2026, 12, 26), DateTime(2027, 1, 10), '08:00'));
    expect(i.location, 'Trường THCS Mẫu – xã Quảng Tín, Lâm Đồng', reason: 'not the article heading "Thời gian, địa điểm:"');
    expect(i.commune, 'Xã Quảng Tín');
    expect((i.clubName, i.clubId), ('Câu lạc bộ Karate xã Quảng Tín', 'q'), reason: 'a name broken over two lines, "xã" left out of the club');
    expect((i.requestNo, i.requestDate), ('02/TTr-CLB', DateTime(2026, 12, 25)));
    expect([for (final j in i.judges) (j.salutation, j.name, j.position, j.role)], [
      ('Ông', 'Giám Khảo Mẫu Một', 'Phó Chủ tịch liên đoàn', 'Trưởng ban'),
      ('Bà', 'Giám Khảo Mẫu Hai', 'HLV Karate', 'Phó ban'),
      ('Ông', 'Giám Khảo Mẫu Ba', 'HLV Karate', 'Ủy viên'),
    ]);
    expect(i.isEmpty, isFalse);
  });

  test('other ways of writing the time and place, and towns written without their city', () {
    final i = readExamDecision(
      'Số: 7/QĐ-LĐKRT\nVề việc thành lập Ban giám khảo kỳ thi thăng đai tại phường Xuân Hương\n'
      '1. Thời gian: 7 giờ 30 ngày 5/4/2027.\n2. Địa điểm: Nhà văn hóa Mẫu\nĐiều 3. …\n- CLB Karate Xuân Hương;',
      clubs: _clubs,
    );
    expect((i.examTime, i.examDate, i.location), ('07:30', DateTime(2027, 4, 5), 'Nhà văn hóa Mẫu'));
    expect(i.commune, 'Phường Xuân Hương - Đà Lạt');
    expect(i.clubId, 'x', reason: 'from "Nơi nhận" when no request is quoted');
  });

  test('a scan without text, or another paper, gives nothing', () {
    expect(readExamDecision('').isEmpty, isTrue);
    expect(readExamDecision('Biên bản họp ban chấp hành').isEmpty, isTrue);
  });
}
