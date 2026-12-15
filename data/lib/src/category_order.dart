import 'models.dart';

/// Kata (quyền), then kumite (đối kháng), then anything else.
enum CategoryDiscipline {
  kata('Kata'),
  kumite('Kumite'),
  other('Nội dung khác');

  final String label;

  const CategoryDiscipline(this.label);

  /// From the category's name: "kata" or "quyền", "kumite" or "đối kháng".
  static CategoryDiscipline of(String category) {
    final words = ' ${categoryWords(category).join(' ')} ';
    if (words.contains(' kata ') || words.contains(' quyen ')) return kata;
    if (words.contains(' kumite ') || words.contains(' doi khang ')) return kumite;
    return other;
  }
}

/// Where a category sits in the tournament's list: kata before kumite, individual before team, the
/// youngest age group first, men before women (open to both last), the lightest weight first ("trên
/// 45kg" after "45kg", no weight last), then by name.
class CategorySortKey implements Comparable<CategorySortKey> {
  final String name;
  final CategoryDiscipline discipline;
  final bool team;

  /// Youngest first: a group "đến 10" starts before "11–15"; no age group sorts after every group.
  final int ageFrom;
  final int ageTo;

  /// 0 men, 1 women, 2 open to both.
  final int gender;

  /// Weight limit in kg (null: none in the name), and whether it is the open class above it.
  final double? weight;
  final bool aboveWeight;
  final String folded;

  CategorySortKey._(this.name, this.discipline, this.team, this.ageFrom, this.ageTo, this.gender, this.weight,
      this.aboveWeight, this.folded);

  factory CategorySortKey.of(
    String category, {
    AgeGroup? age,
    CategoryKind kind = CategoryKind.individual,
    String? gender,
  }) {
    final words = categoryWords(category);
    final men = words.contains('nam'), women = words.contains('nu');
    // "đồng đội nam nữ" is open to both
    final g = gender ?? (men == women ? null : (men ? kGenderMale : kGenderFemale));
    final (weight, above) = categoryWeight(category);
    const none = 1000;
    return CategorySortKey._(
      category,
      CategoryDiscipline.of(category),
      kind.isTeam,
      age == null ? none : (age.minAge ?? -1),
      age == null ? none : (age.maxAge ?? none - 1),
      g == kGenderMale ? 0 : (g == kGenderFemale ? 1 : 2),
      weight,
      above,
      words.join(' '),
    );
  }

  @override
  int compareTo(CategorySortKey o) {
    int c;
    if ((c = discipline.index.compareTo(o.discipline.index)) != 0) return c;
    if ((c = (team ? 1 : 0).compareTo(o.team ? 1 : 0)) != 0) return c;
    if ((c = ageFrom.compareTo(o.ageFrom)) != 0) return c;
    if ((c = ageTo.compareTo(o.ageTo)) != 0) return c;
    if ((c = gender.compareTo(o.gender)) != 0) return c;
    if ((c = (weight ?? double.infinity).compareTo(o.weight ?? double.infinity)) != 0) return c;
    if ((c = (aboveWeight ? 1 : 0).compareTo(o.aboveWeight ? 1 : 0)) != 0) return c;
    if ((c = compareNatural(folded, o.folded)) != 0) return c;
    return name.compareTo(o.name);
  }
}

/// [categories] in the order of [CategorySortKey]; each category keeps its own settings.
List<String> sortCategories(
  Iterable<String> categories, {
  Map<String, AgeGroup> ages = const {},
  Map<String, CategoryKind> kinds = const {},
  Map<String, String> genders = const {},
}) {
  final keys = {
    for (final c in categories)
      c: CategorySortKey.of(c, age: ages[c], kind: kinds[c] ?? CategoryKind.individual, gender: genders[c]),
  };
  return keys.keys.toList()..sort((a, b) => keys[a]!.compareTo(keys[b]!));
}

/// The weight in a category's name, in kg: "45kg", "-45 kg", "dưới 45kg" → (45, false); "trên 45kg",
/// "+45kg" → (45, true), the open class above 45. The last one counts ("trên 15 tuổi trên 60kg").
(double?, bool) categoryWeight(String category) {
  final text = categoryWords(category).join(' ');
  final matches = RegExp(r'(tren |\+ )?(\d+(?:[.,]\d+)?) ?kg\b').allMatches(text).toList();
  if (matches.isEmpty) return (null, false);
  final m = matches.last;
  return (double.tryParse(m.group(2)!.replaceAll(',', '.')), m.group(1) != null);
}

/// Lower-case words without Vietnamese diacritics (precomposed or typed as combining marks); "+"
/// stays a word of its own, numbers stay whole ("11-15" → "11", "15"; "45,5kg" → "45,5kg").
List<String> categoryWords(String s) {
  final buf = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = _viAccented.indexOf(ch);
    final c = i >= 0 ? _viPlain[i] : ch;
    if (RegExp(r'[a-z0-9+,.]').hasMatch(c)) {
      buf.write(c == '+' ? ' + ' : c);
    } else if (RegExp(r'[̀-ͯ]').hasMatch(c)) {
      // a combining mark: its letter is already written
    } else {
      buf.write(' ');
    }
  }
  return [
    for (final w in buf.toString().split(' '))
      // a comma or dot only belongs inside a number ("45,5")
      if (w.replaceAll(RegExp(r'^[,.]+|[,.]+$'), '') case final t when t.isNotEmpty) t,
  ];
}

/// Compares text with the numbers in it by value: "35kg" before "100kg".
int compareNatural(String a, String b) {
  final re = RegExp(r'\d+|\D+');
  final pa = re.allMatches(a).map((m) => m.group(0)!).toList();
  final pb = re.allMatches(b).map((m) => m.group(0)!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final na = int.tryParse(pa[i]), nb = int.tryParse(pb[i]);
    final c = na != null && nb != null ? na.compareTo(nb) : pa[i].compareTo(pb[i]);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

const _viAccented = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
const _viPlain = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
