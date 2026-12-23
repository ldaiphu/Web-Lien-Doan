import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'category_order.dart';
import 'models.dart';
import 'vi_text.dart';

/// One category read from a tournament's regulations ("điều lệ") or made in "Tạo nhanh nội dung", ready to add to the tournament.
class ImportedCategory {
  final String name;
  final CategoryKind kind;

  /// [kGenderMale], [kGenderFemale] or null (open to both).
  final String? gender;
  final AgeGroup? age;

  /// The regulation's line it came from, to show where a category was read.
  final String source;

  const ImportedCategory({required this.name, required this.kind, this.gender, this.age, required this.source});

  CategoryDiscipline get discipline => CategoryDiscipline.of(name);

  /// Same discipline, kind of entry, gender, age group and weight class as [other] (a category already in the
  /// tournament). Names differ freely: "từ 11-15 tuổi" or "nhóm 2" in the name don't count. An age group's
  /// lower bound may differ by one year ("trên 15" typed as 15 or as 16).
  bool sameAs(String other, {AgeGroup? age, CategoryKind kind = CategoryKind.individual, String? gender}) {
    if (CategoryDiscipline.of(other) != discipline || kind.isTeam != this.kind.isTeam) return false;
    final words = categoryWords(other);
    final g = gender ?? _genderOfWords(words);
    if (g != this.gender) return false;
    final a = this.age;
    if ((a == null) != (age == null)) return false;
    if (a != null && age != null) {
      if (a.maxAge != age.maxAge) return false;
      if ((a.minAge == null) != (age.minAge == null)) return false;
      if (a.minAge != null && (a.minAge! - age.minAge!).abs() > 1) return false;
    }
    return categoryWeight(other) == categoryWeight(name);
  }
}

/// Reads the categories of a karate tournament's regulations, written the way federations write them:
///
///     IV. NỘI DUNG THI ĐẤU
///     1. Nhóm 1: đến 10 tuổi
///     - Kumite cá nhân nam: đến 30kg, 35kg, 40kg, trên 40kg.
///     2. Nhóm 2: 11-15 tuổi
///     - Kata cá nhân nam, nữ.
///     - Kumite đồng đội nam, nữ.
///
/// An age line ("Nhóm 2: 11-15 tuổi", "Lứa tuổi trên 15") applies to the lines below it; a category line
/// names kata / quyền or kumite / đối kháng, "cá nhân" or "đồng đội", the genders and the weight classes,
/// and may name its own ages ("Kata cá nhân nam 11-15 tuổi"). A line broken by the page ("…, trên" / "60kg.")
/// is joined again. Only the section "Nội dung thi đấu" is read when there is one.
List<ImportedCategory> readRegulationCategories(String text) {
  final lines = _section(composeVi(text).replaceAll('\r', '').split('\n'));
  final found = <String, ImportedCategory>{};
  AgeGroup? age;
  String? ageWords;

  // join a category line with the lines that only carry the rest of its weights
  final items = <String>[];
  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final f = _fold(line);
    final starts = RegExp(r'^([-–•+*·]|\d+[.)/]|[a-z][.)])').hasMatch(line) || _discipline(f) != null || _ageOf(f) != null;
    if (!starts && items.isNotEmpty && _discipline(_fold(items.last)) != null) {
      items[items.length - 1] = '${items.last} $line';
    } else {
      items.add(line);
    }
  }

  for (final item in items) {
    final f = _fold(item);
    final discipline = _discipline(f);
    final ages = _ageOf(f);
    if (discipline == null) {
      if (ages != null) (age, ageWords) = ages;
      continue;
    }
    final colon = item.indexOf(':');
    final head = colon < 0 ? item : item.substring(0, colon);
    final tail = colon < 0 ? '' : item.substring(colon + 1);
    final fh = _fold(head), ft = _fold(tail);
    var lineAge = age, lineAgeWords = ageWords;
    if (_ageOf(fh) case final own?) (lineAge, lineAgeWords) = own;
    final team = ' ${_words(fh)} '.contains(' dong doi ');
    var genders = _genders(fh);
    final weights = _weights(colon < 0 ? _afterAges(item) : tail);
    if (genders.isEmpty && weights.isEmpty) genders = _genders(ft);
    if (genders.isEmpty) genders = [null];
    final word = _disciplineWord(discipline, head);
    final kindWords = team ? 'đồng đội' : 'cá nhân';
    for (final g in genders) {
      for (final w in weights.isEmpty ? [null] : weights) {
        final name = [
          word,
          kindWords,
          if (g != null) g.toLowerCase(),
          ?lineAgeWords,
          ?w,
        ].join(' ');
        final kind = _teamKind(team, discipline, g);
        found.putIfAbsent(
          name,
          () => ImportedCategory(name: name, kind: kind, gender: g, age: lineAge, source: item.trim()),
        );
      }
    }
  }
  return found.values.toList();
}

/// One age group of "Tạo nhanh nội dung": what is held in it, as ticked and typed.
class QuickCategoryGroup {
  /// "đến 10", "11-15", "trên 15", "dưới 12", "từ 16 trở lên"; empty for every age.
  final String age;

  /// The kinds held, by gender ([kGenderMale] / [kGenderFemale]).
  final Set<(CategoryDiscipline discipline, bool team, String gender)> kinds;

  /// Weight classes of individual Kumite by gender, as typed: "30, 35, 40"; empty for no weight classes.
  final Map<String, String> weights;

  /// Adds the open class above the heaviest one ("trên 40kg").
  final bool openClass;

  const QuickCategoryGroup({this.age = '', this.kinds = const {}, this.weights = const {}, this.openClass = true});

  /// Whether [age] can be read (an empty one can: every age).
  bool get ageValid => age.trim().isEmpty || _quickAge(age) != null;
}

/// The categories of [groups], named like the ones read from regulations ("Kumite cá nhân nam đến 10 tuổi
/// 30kg") and in the tournament's order. A group whose age cannot be read gives none.
List<ImportedCategory> quickCategories(Iterable<QuickCategoryGroup> groups) {
  final found = <String, ImportedCategory>{};
  for (final g in groups) {
    if (!g.ageValid) continue;
    final age = _quickAge(g.age);
    for (final (discipline, team, gender) in g.kinds) {
      final kumite = discipline == CategoryDiscipline.kumite;
      final weights = kumite && !team ? quickWeights(g.weights[gender] ?? '', openClass: g.openClass) : const <String>[];
      for (final w in weights.isEmpty ? [null] : weights) {
        final name = [discipline.label, team ? 'đồng đội' : 'cá nhân', gender.toLowerCase(), ?age?.$2, ?w].join(' ');
        found.putIfAbsent(
          name,
          () => ImportedCategory(name: name, kind: _teamKind(team, discipline, gender), gender: gender, age: age?.$1, source: ''),
        );
      }
    }
  }
  final order = sortCategories(
    found.keys,
    ages: {for (final c in found.values) if (c.age != null) c.name: c.age!},
    kinds: {for (final c in found.values) c.name: c.kind},
    genders: {for (final c in found.values) if (c.gender != null) c.name: c.gender!},
  );
  return [for (final n in order) found[n]!];
}

/// Weight classes typed in kg, separated by commas or spaces: "30, 35 40, trên 40" or "+40"; decimals with
/// a dot. With [openClass], "trên" the heaviest is added unless one is typed.
List<String> quickWeights(String text, {bool openClass = true}) {
  final limits = <double>{};
  final over = <double>{}, under = <double>{};
  for (final m in RegExp(r'(\+|tren |duoi )?\s*(\d+(?:\.\d+)?)').allMatches(_fold(text.replaceAll(',', ' ')))) {
    final n = double.parse(m.group(2)!);
    if (n < 10 || n > 200) continue;
    (switch (m.group(1)?.trim()) { '+' || 'tren' => over, 'duoi' => under, _ => limits }).add(n);
  }
  if (openClass && over.isEmpty && limits.isNotEmpty) over.add(limits.reduce((a, b) => a > b ? a : b));
  String kg(double n) => '${n == n.roundToDouble() ? n.toInt() : n.toString().replaceAll('.', ',')}kg';
  return [
    for (final n in under.toList()..sort()) 'dưới ${kg(n)}',
    for (final n in limits.toList()..sort()) kg(n),
    for (final n in over.toList()..sort()) 'trên ${kg(n)}',
  ];
}

/// An age typed without "tuổi" ("đến 10", "11 - 15", "từ 16 trở lên") as [_ageOf] reads it.
(AgeGroup, String)? _quickAge(String text) {
  var f = _fold(composeVi(text)).replaceAll('tuoi', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (f.isEmpty) return null;
  // "11-15" must not read as a line's numbering
  if (RegExp(r'^\d').hasMatch(f)) f = 'tu $f';
  return _ageOf(f.endsWith('tro len') ? f.replaceFirst(RegExp(r' ?tro len$'), ' tuoi tro len') : '$f tuoi');
}

/// WKF team sizes: 7 for men's Kumite, 4 for the others.
CategoryKind _teamKind(bool team, CategoryDiscipline d, String? gender) => !team
    ? CategoryKind.individual
    : (d == CategoryDiscipline.kumite && gender == kGenderMale ? CategoryKind.team7 : CategoryKind.team4);

/// The text of a Word file (.docx), one paragraph per line; null when it is not one.
String? docxText(Uint8List bytes) {
  try {
    final zip = ZipDecoder().decodeBytes(bytes);
    final doc = zip.findFile('word/document.xml');
    if (doc == null) return null;
    final xml = utf8.decode(doc.content as List<int>, allowMalformed: true);
    final out = StringBuffer();
    for (final para in xml.split(RegExp(r'</w:p>'))) {
      final p = para
          .replaceAll(RegExp(r'<w:tab/>'), ' ')
          .replaceAll(RegExp(r'<w:br[^>]*/>'), '\n')
          .replaceAllMapped(RegExp(r'<w:t(?:\s[^>]*)?>([^<]*)</w:t>'), (m) => '\u0001${m.group(1)}\u0002');
      final text = StringBuffer();
      for (final m in RegExp('\u0001([^\u0002]*)\u0002|(\n)').allMatches(p)) {
        text.write(m.group(1) ?? '\n');
      }
      final line = _unescape(text.toString()).trim();
      if (line.isNotEmpty) out.writeln(line);
    }
    return out.toString();
  } catch (_) {
    return null;
  }
}

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

/// The lines of the section "Nội dung thi đấu" (up to the next heading in roman numerals), or every line.
List<String> _section(List<String> lines) {
  final start = lines.indexWhere((l) {
    final f = _fold(l);
    return l.trim().length <= 60 && f.contains('noi dung thi dau') && !_hasDiscipline(f);
  });
  if (start < 0) return lines;
  var end = lines.length;
  for (var i = start + 1; i < lines.length; i++) {
    if (RegExp(r'^\s*[IVX]{1,5}\s*[.)]\s+\S').hasMatch(lines[i])) {
      end = i;
      break;
    }
  }
  return lines.sublist(start + 1, end);
}

bool _hasDiscipline(String f) => _discipline(f) != null;

CategoryDiscipline? _discipline(String f) {
  final w = ' ${_words(f)} ';
  if (w.contains(' kata ') || w.contains(' quyen ')) return CategoryDiscipline.kata;
  if (w.contains(' kumite ') || w.contains(' doi khang ')) return CategoryDiscipline.kumite;
  return null;
}

/// "Kata" / "Kumite", or "Quyền" / "Đối kháng" when the regulation calls them that.
String _disciplineWord(CategoryDiscipline d, String head) {
  final f = ' ${_words(_fold(head))} ';
  if (d == CategoryDiscipline.kata) return f.contains(' kata ') ? 'Kata' : 'Quyền';
  return f.contains(' kumite ') ? 'Kumite' : 'Đối kháng';
}

List<String?> _genders(String f) {
  final words = _words(f).split(' ');
  final out = <String?>[];
  for (final w in words) {
    if (w == 'nam' && !out.contains(kGenderMale)) out.add(kGenderMale);
    if (w == 'nu' && !out.contains(kGenderFemale)) out.add(kGenderFemale);
  }
  return out;
}

String? _genderOfWords(List<String> words) {
  final men = words.contains('nam'), women = words.contains('nu');
  return men == women ? null : (men ? kGenderMale : kGenderFemale);
}

/// The age group a line names, with the words to put in category names ("đến 10 tuổi", "11-15 tuổi",
/// "trên 15 tuổi"); null when it names none.
(AgeGroup, String)? _ageOf(String f) {
  // "1. Nhóm 1: đến 10 tuổi": the numbering is not an age ("1 đến 10 tuổi")
  final grouped = RegExp(r'\b(nhom|lua tuoi|do tuoi)\b').hasMatch(f);
  final t = ' ${_words(f.replaceAll(RegExp(r'\s*-\s*'), '-'))} '
      .replaceAll(RegExp(r'^ \d+ '), ' ')
      .replaceAll(RegExp(r' nhom [0-9a-z] '), ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  RegExpMatch? m;
  if ((m = RegExp(r'(?:tu )?\b(\d{1,2})(?:-| den | toi )(\d{1,2}) tuoi').firstMatch(t)) != null ||
      (grouped ? (m = RegExp(r'\b(\d{1,2})-(\d{1,2})\b').firstMatch(t)) : null) != null) {
    final a = int.parse(m!.group(1)!), b = int.parse(m.group(2)!);
    if (a < b && b <= 99) return (AgeGroup('$a-$b tuổi', minAge: a, maxAge: b), '$a-$b tuổi');
  }
  if ((m = RegExp(r'\b(den|duoi) (\d{1,2}) tuoi').firstMatch(t)) != null) {
    final n = int.parse(m!.group(2)!);
    final under = m.group(1) == 'duoi';
    final words = under ? 'dưới $n tuổi' : 'đến $n tuổi';
    return (AgeGroup(_cap(words), maxAge: under ? n - 1 : n), words);
  }
  if ((m = RegExp(r'\btren (\d{1,2}) tuoi').firstMatch(t)) != null) {
    final n = int.parse(m!.group(1)!);
    return (AgeGroup('Trên $n tuổi', minAge: n + 1), 'trên $n tuổi');
  }
  if ((m = RegExp(r'\b(?:tu )?(\d{1,2}) tuoi tro len').firstMatch(t)) != null) {
    final n = int.parse(m!.group(1)!);
    return (AgeGroup('Từ $n tuổi trở lên', minAge: n), 'từ $n tuổi trở lên');
  }
  return null;
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// The part of a line after its age words, where weights are written when the line has no colon.
String _afterAges(String line) {
  final i = _fold(line).indexOf('tuoi');
  return i < 0 ? line : line.substring((i + 4).clamp(0, line.length));
}

/// Weight classes as written in names: "30kg", "trên 45kg", "dưới 30kg". A list where only some items
/// say "kg" ("đến 30, 35, 40kg") still counts its bare numbers.
List<String> _weights(String text) {
  final f = _fold(text).replaceAll(RegExp(r'(\d),(\d)'), r'$1.$2');
  if (!RegExp(r'\d\s*kg\b').hasMatch(f)) return const [];
  final out = <String>[];
  for (final part in f.split(RegExp(r'[,;]| va | hoac '))) {
    final m = RegExp(r'(\+|tren |duoi |den |-)?\s*(\d+(?:\.\d+)?)\s*(kg)?').firstMatch(part.trim());
    if (m == null || part.contains('tuoi')) continue;
    final n = m.group(2)!.replaceAll('.', ',');
    final sign = m.group(1)?.trim();
    final w = switch (sign) {
      '+' || 'tren' => 'trên ${n}kg',
      'duoi' => 'dưới ${n}kg',
      _ => '${n}kg',
    };
    if (!out.contains(w)) out.add(w);
  }
  return out;
}

/// Lower case, without diacritics, punctuation as spaces except "-", "+", "," and "."; single spaces.
String _fold(String s) {
  final buf = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = _accented.indexOf(ch);
    final c = i >= 0 ? _plain[i] : ch;
    if (RegExp(r'[a-z0-9+\-,.;]').hasMatch(c)) {
      buf.write(c);
    } else if (RegExp(r'[̀-ͯ]').hasMatch(c)) {
      // a combining mark left over: its letter is already written
    } else {
      buf.write(' ');
    }
  }
  return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

const _accented = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ–—';
const _plain = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd--';

/// [_fold]ed text as plain words: punctuation other than "-" inside numbers becomes a space.
String _words(String f) => f.replaceAll(RegExp(r'[,.;+:]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
