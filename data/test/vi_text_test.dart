import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Vietnamese typed with combining marks becomes precomposed letters', () {
    // fully decomposed (NFD): base vowel + shape mark + tone mark
    expect(composeVi('Phu\u031Bo\u031Bng'), 'Phương');
    expect(composeVi('Nguye\u0302\u0303n Va\u0306n Mo\u0323\u0302t'), 'Nguyễn Văn Một');
    expect(composeVi('Đi\u0300nh Thi\u0323 U\u031B\u0300'), 'Đình Thị Ừ');
    // Unikey "Unicode tổ hợp": precomposed â/ơ/ư + a combining tone
    expect(composeVi('Tâ\u0301n Đa\u0323t Hiê\u0301u'), 'Tấn Đạt Hiếu');
    expect(composeVi('KATA CA\u0301 NHÂ\u0302N NƯ\u0303'), 'KATA CÁ NHÂ\u0302N NỮ');
    expect(composeVi('Kata ca\u0301 nhân nư\u0303'), 'Kata cá nhân nữ');
    // already precomposed, or nothing to compose
    expect(composeVi('Hà Phương Thảo'), 'Hà Phương Thảo');
    expect(composeVi('TRANG TÂM PHÚC'), 'TRANG TÂM PHÚC');
    // what it cannot compose stays as typed
    expect(composeVi('x\u0301'), 'x\u0301');
    expect(composeVi('a\u0301\u0300'), 'a\u0301\u0300');
  });
}
