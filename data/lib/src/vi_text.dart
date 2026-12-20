// Vietnamese text typed with combining marks ("Unicode tổ hợp" in Unikey, or pasted from Excel /
// Word), turned into precomposed letters. The pdf package draws a combining mark as its own glyph
// without moving it onto the letter, so "Phương" typed as "Phu" + U+031B + "o" + U+031B + "ng" prints
// with the marks beside or between the letters. Flutter's own text is shaped and looks right.

const _plain = 'aăâeêioôơuưyAĂÂEÊIOÔƠUƯY';

// Each row: the vowel without tone, then with grave, acute, hook above, tilde, dot below.
const _toned = [
  'aàáảãạ', 'ăằắẳẵặ', 'âầấẩẫậ', 'eèéẻẽẹ', 'êềếểễệ', 'iìíỉĩị', 'oòóỏõọ', 'ôồốổỗộ', 'ơờớởỡợ', 'uùúủũụ', 'ưừứửữự', 'yỳýỷỹỵ', //
  'AÀÁẢÃẠ', 'ĂẰẮẲẴẶ', 'ÂẦẤẨẪẬ', 'EÈÉẺẼẸ', 'ÊỀẾỂỄỆ', 'IÌÍỈĨỊ', 'OÒÓỎÕỌ', 'ÔỒỐỔỖỘ', 'ƠỜỚỞỠỢ', 'UÙÚỦŨỤ', 'ƯỪỨỬỮỰ', 'YỲÝỶỸỴ',
];

// combining tone marks, in the order of the columns above (1–5)
const _toneMarks = {0x0300: 1, 0x0301: 2, 0x0309: 3, 0x0303: 4, 0x0323: 5};
// combining marks that change the vowel itself: breve, circumflex, horn
const _shapeMarks = {0x0306: 'ă', 0x0302: '^', 0x031B: '+'};

// letter → (row, tone)
final Map<int, (int, int)> _where = {
  for (var r = 0; r < _toned.length; r++)
    for (var t = 0; t < _toned[r].length; t++) _toned[r].codeUnitAt(t): (r, t),
};

// (plain vowel, shape mark) → row of the shaped vowel; 'ă' breve, '^' circumflex, '+' horn
int? _shape(int plain, String mark) {
  final p = String.fromCharCode(plain).toLowerCase();
  final upper = String.fromCharCode(plain) != p;
  final shaped = switch ((p, mark)) {
    ('a', 'ă') => 'ă',
    ('a', '^') => 'â',
    ('e', '^') => 'ê',
    ('o', '^') => 'ô',
    ('o', '+') => 'ơ',
    ('u', '+') => 'ư',
    _ => null,
  };
  if (shaped == null) return null;
  final i = _plain.indexOf(upper ? shaped.toUpperCase() : shaped);
  return i < 0 ? null : i;
}

/// [s] with every Vietnamese vowel followed by combining marks written as one precomposed letter,
/// so PDFs print the marks in place. Anything it cannot compose stays as it was.
String composeVi(String s) {
  if (!s.codeUnits.any((u) => u >= 0x0300 && u <= 0x036F)) return s;
  final out = StringBuffer();
  final units = s.codeUnits;
  var i = 0;
  while (i < units.length) {
    final base = units[i];
    var j = i + 1;
    while (j < units.length && units[j] >= 0x0300 && units[j] <= 0x036F) {
      j++;
    }
    final at = _where[base];
    if (j == i + 1 || at == null) {
      out.writeCharCode(base);
      i++;
      continue;
    }
    var (row, tone) = at;
    var ok = true;
    for (var k = i + 1; k < j && ok; k++) {
      final m = units[k];
      final t = _toneMarks[m];
      final sh = _shapeMarks[m];
      if (t != null && tone == 0) {
        tone = t;
      } else if (sh != null && 'aeiouyAEIOUY'.contains(_toned[row][0])) {
        // only a vowel without breve, circumflex or horn takes one
        final shaped = _shape(_toned[row].codeUnitAt(0), sh);
        if (shaped == null) {
          ok = false;
        } else {
          row = shaped;
        }
      } else {
        ok = false;
      }
    }
    if (ok) {
      out.write(_toned[row][tone]);
    } else {
      out.write(String.fromCharCodes(units.sublist(i, j)));
    }
    i = j;
  }
  return out.toString();
}
