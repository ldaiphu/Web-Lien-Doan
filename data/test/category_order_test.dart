import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sortCategories', () {
    const under10 = AgeGroup('Đến 10 tuổi', maxAge: 10);
    const mid = AgeGroup('11-15', minAge: 11, maxAge: 15);
    const over15 = AgeGroup('trên 15', minAge: 15);

    test('kata before kumite, individual before team, youngest group first, men before women, light to heavy', () {
      // typed in as a tournament's admin did, in no particular order
      final names = [
        'Kumite cá nhân nam đến 10 tuổi 30kg',
        'Kumite cá nhân nam đến 10 35kg',
        'Kumite cá nhân nam đến 10 trên 45kg',
        'Kumite cá nhân nam đến 10 45kg',
        'Kata cá nhân nam từ 11-15 tuổi',
        'Kata đồng đội nam 11-15 tuổi',
        'Kumite cá nhân nam lứa 11-15 tuổi 45kg',
        'Kumite cá nhân nam lứa 11-15 tuổi 35kg',
        'Kumite cá nhân nam lứa 11-15 tuổi trên 50kg',
        'Kata cá nhân nữ lứa 11-15 tuổi',
        'Kumite đồng đội nữ 11-15 tuổi',
        'Kumite đồng đội nam trên 15 tuổi',
        'Kumite cá nhân nam trên 15 tuổi 40kg',
        'Kumite cá nhân nam trên 15 tuổi trên 60kg',
        'Kumite cá nhân nữ đến 10 tuổi 30kg',
        'Kumite cá nhân nữ đến 10 tuổi 25kg',
        'Kata cá nhân nam lứa tuổi trên 15',
        'Kata cá nhân nữ lứa tuổi trên 15',
      ];
      AgeGroup ageOf(String c) => c.contains('đến 10') ? under10 : (c.contains('11-15') ? mid : over15);
      final sorted = sortCategories(
        names,
        ages: {for (final c in names) c: ageOf(c)},
        kinds: {for (final c in names) if (c.contains('đồng đội')) c: CategoryKind.team4},
        genders: {for (final c in names) c: c.contains(' nữ ') ? kGenderFemale : kGenderMale},
      );
      expect(sorted, [
        'Kata cá nhân nam từ 11-15 tuổi',
        'Kata cá nhân nữ lứa 11-15 tuổi',
        'Kata cá nhân nam lứa tuổi trên 15',
        'Kata cá nhân nữ lứa tuổi trên 15',
        'Kata đồng đội nam 11-15 tuổi',
        'Kumite cá nhân nam đến 10 tuổi 30kg',
        'Kumite cá nhân nam đến 10 35kg',
        'Kumite cá nhân nam đến 10 45kg',
        'Kumite cá nhân nam đến 10 trên 45kg',
        'Kumite cá nhân nữ đến 10 tuổi 25kg',
        'Kumite cá nhân nữ đến 10 tuổi 30kg',
        'Kumite cá nhân nam lứa 11-15 tuổi 35kg',
        'Kumite cá nhân nam lứa 11-15 tuổi 45kg',
        'Kumite cá nhân nam lứa 11-15 tuổi trên 50kg',
        'Kumite cá nhân nam trên 15 tuổi 40kg',
        'Kumite cá nhân nam trên 15 tuổi trên 60kg',
        'Kumite đồng đội nữ 11-15 tuổi',
        'Kumite đồng đội nam trên 15 tuổi',
      ]);
    });

    test('without settings it reads the name: quyền / đối kháng, nam / nữ, weights, numbers by value', () {
      expect(
        sortCategories([
          'Đối kháng nữ +60kg',
          'Đối kháng nam -100kg',
          'Đối kháng nam -55kg',
          'Đối kháng nữ -50kg',
          'Biểu diễn',
          'Quyền nữ',
          'Quyền nam',
          'Đồng đội nam nữ',
        ]),
        [
          'Quyền nam',
          'Quyền nữ',
          'Đối kháng nam -55kg',
          'Đối kháng nam -100kg',
          'Đối kháng nữ -50kg',
          'Đối kháng nữ +60kg',
          'Biểu diễn',
          'Đồng đội nam nữ',
        ],
      );
    });

    test('names typed with combining marks read like precomposed ones', () {
      // "nữ" and "trên" typed as base letters plus combining marks
      const female = 'Kumite cá nhân nữ trền 50kg';
      expect(categoryWords(female), ['kumite', 'ca', 'nhan', 'nu', 'tren', '50kg']);
      expect(categoryWeight(female), (50.0, true));
      expect(sortCategories([female, 'Kumite cá nhân nam 50kg']), ['Kumite cá nhân nam 50kg', female]);
    });

    test('weights', () {
      expect(categoryWeight('Kumite nam 45kg'), (45.0, false));
      expect(categoryWeight('Kumite nam -45 kg'), (45.0, false));
      expect(categoryWeight('Kumite nam dưới 45,5kg'), (45.5, false));
      expect(categoryWeight('Kumite nam +60kg'), (60.0, true));
      expect(categoryWeight('Kumite nam trên 15 tuổi trên 60kg'), (60.0, true));
      expect(categoryWeight('Kumite nam trên 15 tuổi 60kg'), (60.0, false));
      expect(categoryWeight('Kata cá nhân nam'), (null, false));
    });

    test('a tournament read from the database lists its categories in order, and saves them so', () {
      final t = Tournament.fromJson({
        'id': 't1',
        'name': 'Giải mẫu',
        'start_date': '2026-12-20',
        'days': 1,
        'categories': ['Kumite cá nhân nữ 40kg', 'Kumite cá nhân nam 45kg', 'Kata đồng đội nam', 'Kata cá nhân nữ'],
        'category_kinds': {'Kata đồng đội nam': 'team4'},
        'category_genders': {'Kumite cá nhân nữ 40kg': 'Nữ', 'Kumite cá nhân nam 45kg': 'Nam'},
      });
      expect(t.categories, ['Kata cá nhân nữ', 'Kata đồng đội nam', 'Kumite cá nhân nam 45kg', 'Kumite cá nhân nữ 40kg']);
      final unsorted = Tournament(
        name: 'Giải mẫu',
        startDate: DateTime(2026, 12, 20),
        days: 1,
        categories: ['Kumite cá nhân nam', 'Kata cá nhân nam'],
      );
      expect(unsorted.toJson()['categories'], ['Kata cá nhân nam', 'Kumite cá nhân nam']);
      expect(t.inCategoryOrder(['Kumite cá nhân nữ 40kg', 'Kata cá nhân nữ']), ['Kata cá nhân nữ', 'Kumite cá nhân nữ 40kg']);
    });
  });
}
