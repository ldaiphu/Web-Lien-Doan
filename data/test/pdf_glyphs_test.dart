import 'dart:io';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

// Every face a PDF of the site is drawn with must hold every letter it may print: a missing one
// comes out as an empty box (widgets) or nothing at all (the certificate forms, drawn on a canvas).

const _faces = [
  'be_vietnam_pro_regular.ttf',
  'be_vietnam_pro_bold.ttf',
  'decision/tinos_regular.ttf',
  'decision/tinos_bold.ttf',
  'decision/tinos_italic.ttf',
  'decision/tinos_bold_italic.ttf',
];

// Files whose string literals end up in PDFs (exports, decisions, requests, certificate forms).
const _sources = [
  'lib/src/export.dart',
  'lib/src/export_pdf.dart',
  'lib/src/exam_decision.dart',
  'lib/src/exam_request.dart',
  'lib/src/exam_board.dart',
  'lib/src/entry_list.dart',
  'lib/src/form_wording.dart',
  'lib/src/tournament_decision.dart',
  'lib/src/certificate_print.dart',
  'lib/src/models.dart',
  'lib/src/belts.dart',
  '../presentation/lib/utils/exports.dart',
];

const _vietnamese = 'aàáảãạăằắẳẵặâầấẩẫậeèéẻẽẹêềếểễệiìíỉĩịoòóỏõọôồốổỗộơờớởỡợuùúủũụưừứửữựyỳýỷỹỵđ'
    'AÀÁẢÃẠĂẰẮẲẴẶÂẦẤẨẪẬEÈÉẺẼẸÊỀẾỂỄỆIÌÍỈĨỊOÒÓỎÕỌÔỒỐỔỖỘƠỜỚỞỠỢUÙÚỦŨỤƯỪỨỬỮỰYỲÝỶỸỴĐ';

Set<int> _literalRunes() {
  final runes = <int>{};
  final literal = RegExp(r"'((?:[^'\\\n]|\\.)*)'");
  for (final path in _sources) {
    final file = File(path);
    if (!file.existsSync()) continue;
    for (final line in file.readAsLinesSync()) {
      final code = line.trimLeft();
      if (code.startsWith('//')) continue;
      for (final m in literal.allMatches(line)) {
        runes.addAll(m[1]!.runes.where((r) => r > 0x7E));
      }
    }
  }
  return runes;
}

void main() {
  test('the scan of the PDF sources finds their literals', () => expect(_literalRunes(), containsAll([0x2013, 0x1EA0])));

  final wanted = <int>{
    for (var c = 0x20; c <= 0x7E; c++) c,
    ..._vietnamese.runes,
    ..._literalRunes(),
  };

  for (final face in _faces) {
    test('$face holds every letter a PDF prints', () {
      final bytes = File('../ui_kit/assets/fonts/$face').readAsBytesSync();
      final font = TtfParser(ByteData.view(Uint8List.fromList(bytes).buffer));
      final missing = [
        for (final r in wanted)
          if (!font.charToGlyphIndexMap.containsKey(r)) '${String.fromCharCode(r)} U+${r.toRadixString(16).toUpperCase()}',
      ];
      expect(missing, isEmpty);
    });
  }

  test('every Vietnamese letter typed with combining marks prints as one letter', () {
    // Each precomposed letter, rebuilt from its plain vowel and marks in the usual typing orders.
    const tones = {'̀': 'àằầèềìòồờùừỳ', '́': 'áắấéếíóốớúứý', '̉': 'ảẳẩẻểỉỏổởủửỷ', '̃': 'ãẵẫẽễĩõỗỡũữỹ', '̣': 'ạặậẹệịọộợụựỵ'};
    const bases = 'aăâeêioôơuưy';
    for (final MapEntry(key: mark, value: letters) in tones.entries) {
      for (var i = 0; i < bases.length; i++) {
        final base = bases[i], want = letters[i];
        expect(composeVi('$base$mark'), want);
        expect(composeVi('${base.toUpperCase()}$mark'), want.toUpperCase());
      }
    }
    expect(composeVi('Phu\u031Bo\u031Bng'), 'Phương');
    expect(composeVi('Nguye\u0302\u0303n'), 'Nguyễn');
    expect(composeVi('Nguye\u0303\u0302n'), 'Nguyễn');
  });
}
