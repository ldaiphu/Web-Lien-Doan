import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

// A made-up regulation written the way federations write theirs, with a line broken by the page.
const _regulation = '''
ĐIỀU LỆ
Giải Karate mở rộng (giải mẫu)
II. THỜI GIAN VÀ ĐỊA ĐIỂM THI ĐẤU
1. Khai mạc và thi đấu: 7h30 ngày 10/01/2027.
III. LỆ PHÍ
- Lệ phí thi đấu cá nhân: 250.000 VNĐ
IV. NỘI DUNG THI ĐẤU
1. Nhóm 1: đến 10 tuổi
- Kumite cá nhân nam: đến 30kg, 35kg, trên 35kg.
- Kumite cá nhân nữ: đến 25kg, trên 25kg.
2. Nhóm 2: 11-15 tuổi
- Kata cá nhân nam, nữ.
- Kata đồng đội nam, nữ.
- Kumite cá nhân nam: đến 35kg, 40kg, 45kg, trên
45kg.
- Kumite đồng đội nam, nữ.
3. Nhóm 3: Trên 15 tuổi
- Kata cá nhân nam, nữ.
- Kumite cá nhân nữ: đến 45kg, trên 45kg.
* Lưu ý:
- Độ tuổi chỉ tính theo năm.
- Mỗi hạng cân cho thừa hoặc thiếu tối đa 0,2kg đối với vận động viên nam.
V. LUẬT THI ĐẤU
Thi đấu theo Luật Kata và Kumite của WKF.
''';

void main() {
  test('reads the categories of a regulation, with ages, genders, kinds and weights', () {
    final found = readRegulationCategories(_regulation);
    expect(found.map((c) => c.name), [
      'Kumite cá nhân nam đến 10 tuổi 30kg',
      'Kumite cá nhân nam đến 10 tuổi 35kg',
      'Kumite cá nhân nam đến 10 tuổi trên 35kg',
      'Kumite cá nhân nữ đến 10 tuổi 25kg',
      'Kumite cá nhân nữ đến 10 tuổi trên 25kg',
      'Kata cá nhân nam 11-15 tuổi',
      'Kata cá nhân nữ 11-15 tuổi',
      'Kata đồng đội nam 11-15 tuổi',
      'Kata đồng đội nữ 11-15 tuổi',
      'Kumite cá nhân nam 11-15 tuổi 35kg',
      'Kumite cá nhân nam 11-15 tuổi 40kg',
      'Kumite cá nhân nam 11-15 tuổi 45kg',
      'Kumite cá nhân nam 11-15 tuổi trên 45kg',
      'Kumite đồng đội nam 11-15 tuổi',
      'Kumite đồng đội nữ 11-15 tuổi',
      'Kata cá nhân nam trên 15 tuổi',
      'Kata cá nhân nữ trên 15 tuổi',
      'Kumite cá nhân nữ trên 15 tuổi 45kg',
      'Kumite cá nhân nữ trên 15 tuổi trên 45kg',
    ]);
    ImportedCategory named(String n) => found.firstWhere((c) => c.name == n);
    final small = named('Kumite cá nhân nam đến 10 tuổi 30kg');
    expect((small.age?.minAge, small.age?.maxAge, small.gender, small.kind), (null, 10, kGenderMale, CategoryKind.individual));
    final mid = named('Kata cá nhân nữ 11-15 tuổi');
    expect((mid.age?.minAge, mid.age?.maxAge, mid.gender), (11, 15, kGenderFemale));
    expect(named('Kata cá nhân nam trên 15 tuổi').age?.minAge, 16);
    // WKF teams: kata 3 + 1, kumite men 5 + 2, kumite women 3 + 1
    expect(named('Kata đồng đội nam 11-15 tuổi').kind, CategoryKind.team4);
    expect(named('Kumite đồng đội nam 11-15 tuổi').kind, CategoryKind.team7);
    expect(named('Kumite đồng đội nữ 11-15 tuổi').kind, CategoryKind.team4);
    expect(named('Kumite cá nhân nam 11-15 tuổi trên 45kg').source, contains('trên 45kg'));
  });

  test('other ways of writing: quyền / đối kháng, ages on the line, typed with combining marks', () {
    const text = 'Quyền cá nhân nữ từ 12 đến 14 tuổi\n'
        '+ Đối kháng nam lứa tuổi dưới 12 tuổi: -30kg; -35kg; +35kg\n'
        'Kata đồng đội: nam, nữ\n';
    final found = readRegulationCategories(text);
    expect(found.map((c) => c.name), [
      'Quyền cá nhân nữ 12-14 tuổi',
      'Đối kháng cá nhân nam dưới 12 tuổi 30kg',
      'Đối kháng cá nhân nam dưới 12 tuổi 35kg',
      'Đối kháng cá nhân nam dưới 12 tuổi trên 35kg',
      'Kata đồng đội nam',
      'Kata đồng đội nữ',
    ]);
    expect(found[1].age?.maxAge, 11);
    expect(found.last.age, isNull);
    // "nữ" typed as n + u + combining horn and tilde reads like the precomposed letter
    final decomposed = readRegulationCategories('Kata cá nhân nu\u031B\u0303 11-15 tuổi');
    expect(decomposed.single.gender, kGenderFemale);
  });

  test('a category already in the tournament is recognised whatever its name says', () {
    final c = readRegulationCategories('Nhóm 3: Trên 15 tuổi\n- Kumite cá nhân nam: đến 60kg, trên 60kg.\n');
    final under = c.first, over = c.last;
    const above15 = AgeGroup('trên 15', minAge: 15);
    expect(under.sameAs('Kumite cá nhân nam trên 15 tuổi 60kg nhóm 1', age: above15, gender: kGenderMale), isTrue);
    expect(over.sameAs('Kumite cá nhân nam trên 15 tuổi trên 60kg', age: above15, gender: kGenderMale), isTrue);
    expect(under.sameAs('Kumite cá nhân nam trên 15 tuổi trên 60kg', age: above15, gender: kGenderMale), isFalse);
    expect(under.sameAs('Kumite cá nhân nữ trên 15 tuổi 60kg', age: above15, gender: kGenderFemale), isFalse);
    expect(under.sameAs('Kumite cá nhân nam 11-15 tuổi 60kg', age: const AgeGroup('11-15', minAge: 11, maxAge: 15)), isFalse);
    expect(under.sameAs('Kumite đồng đội nam trên 15 tuổi', age: above15, kind: CategoryKind.team7), isFalse);
  });

  test('reads the text of a Word file', () {
    String run(String t) => '<w:r><w:t xml:space="preserve">$t</w:t></w:r>';
    final xml = '<?xml version="1.0"?><w:document><w:body>'
        '<w:p>${run('IV. NỘI DUNG ')}${run('THI ĐẤU')}</w:p>'
        '<w:p>${run('1. Nhóm 1: đến 10 tuổi')}</w:p>'
        '<w:p>${run('- Kumite cá nhân nam: đến 30kg, trên 30kg &amp; hơn')}</w:p>'
        '</w:body></w:document>';
    final zip = Archive()..addFile(ArchiveFile.bytes('word/document.xml', utf8.encode(xml)));
    final text = docxText(Uint8List.fromList(ZipEncoder().encode(zip)));
    expect(text, 'IV. NỘI DUNG THI ĐẤU\n1. Nhóm 1: đến 10 tuổi\n- Kumite cá nhân nam: đến 30kg, trên 30kg & hơn\n');
    expect(readRegulationCategories(text!).map((c) => c.name), [
      'Kumite cá nhân nam đến 10 tuổi 30kg',
      'Kumite cá nhân nam đến 10 tuổi trên 30kg',
    ]);
    expect(docxText(Uint8List.fromList([1, 2, 3])), isNull);
  });
}
