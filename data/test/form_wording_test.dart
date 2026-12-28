import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

String _docx(FormSample s) {
  final f = ZipDecoder().decodeBytes(s.toDocx()).findFile('word/document.xml')!;
  return utf8.decode(f.content as List<int>);
}

Future<DecisionFonts> _fonts() async {
  ByteData face(String n) => ByteData.view(Uint8List.fromList(File('../ui_kit/assets/fonts/decision/tinos_$n.ttf').readAsBytesSync()).buffer);
  return DecisionFonts(regular: face('regular'), bold: face('bold'), italic: face('italic'), boldItalic: face('bold_italic'));
}

void main() {
  test('every id is unique and as the database checks it; every original can be kept as it is', () {
    expect({for (final p in FormPassage.values) p.id}, hasLength(FormPassage.values.length));
    for (final p in FormPassage.values) {
      expect(p.id, matches(r'^[a-z]+(_[a-z]+)*\.[a-z0-9_]{1,40}$'));
      expect(p.problemOf(p.original), isNull, reason: p.id);
      expect(p.tidy(p.original), p.original, reason: p.id);
    }
  });

  test('every field is filled in on every form, and every passage of a form prints on it', () async {
    final fonts = await _fonts();
    for (final form in OfficialForm.values) {
      final sample = formSample(form, const FormWording(), at: DateTime(2099, 3, 1));
      expect(_docx(sample), isNot(contains('{')), reason: form.name);
      expect(await sample.toPdf(fonts), isNotEmpty);
      for (final p in [...form.passages, ...form.shared]) {
        if (p == FormPassage.examResultArticle1Plain) continue; // only without certificates
        final marked = formSample(form, FormWording({p: 'CÂU MỚI ${p.original}'}), at: DateTime(2099, 3, 1));
        expect(_docx(marked), contains('CÂU MỚI'), reason: p.id);
      }
    }
  });

  test('checks: unknown fields, braces, signs that do not print, empty text', () {
    const p = FormPassage.examRequestIntro;
    expect(p.problemOf('Kính gửi {câu lạc bộ}'), isNull);
    expect(p.problemOf('Kính gửi {tên}'), contains('{tên}'));
    expect(p.problemOf('Kính gửi {câu lạc bộ'), contains('ngoặc'));
    expect(p.problemOf('Kính gửi 😀'), contains('không in được'));
    expect(p.problemOf('  '), contains('trống'));
    expect(p.missingIn('Kính gửi'), ['câu lạc bộ']);
    expect(p.tidy(' a \n b '), 'a b');
    expect(FormPassage.examBoardRecipients.tidy(' - a \n\n - b '), '- a\n- b');
  });

  test('rows of the database, unknown ids and a line printed per club', () {
    final w = FormWording.fromRows([
      {'id': 'exam_board.recipients', 'text': '- Các CLB;\n- {từng câu lạc bộ}.', 'updated_at': '2099-01-01T00:00:00Z'},
      {'id': 'gone.away', 'text': 'x'},
    ]);
    expect(w.texts, hasLength(1));
    expect(w.changed(FormPassage.examBoardRecipients), isTrue);
    expect(w.linesOf(FormPassage.examBoardRecipients, each: {'từng câu lạc bộ': ['A', 'B']}), ['- Các CLB;', '- A.', '- B.']);
    expect(w.linesOf(FormPassage.examBoardRecipients, each: {'từng câu lạc bộ': []}), ['- Các CLB;']);
    const spaced = FormWording({FormPassage.examResultExecution: 'Ban chấp hành {và các câu lạc bộ} thi hành.'});
    expect(spaced.fill(FormPassage.examResultExecution, {'và các câu lạc bộ': ''}), 'Ban chấp hành thi hành.');
    expect(w.withChanges({FormPassage.examBoardRecipients: null}).texts, isEmpty);
  });
}
