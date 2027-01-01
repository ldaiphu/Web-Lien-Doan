import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// A plain picture whose colour tells it apart.
Uint8List _jpg(int r, int g, int b, {int width = 300, int height = 400}) =>
    img.encodeJpg(img.Image(width: width, height: height)..clear(img.ColorRgb8(r, g, b)));

const _rel = '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">';

String _anchor(String id, {required int col, required int row, int off = 0, required int toRow, required int toOff, String crop = '', String rot = ''}) =>
    '<xdr:twoCellAnchor><xdr:from><xdr:col>$col</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>$row</xdr:row><xdr:rowOff>$off</xdr:rowOff></xdr:from>'
    '<xdr:to><xdr:col>$col</xdr:col><xdr:colOff>9</xdr:colOff><xdr:row>$toRow</xdr:row><xdr:rowOff>$toOff</xdr:rowOff></xdr:to>'
    '<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="2" name="P"/><xdr:cNvPicPr><a:picLocks/></xdr:cNvPicPr></xdr:nvPicPr>'
    '<xdr:blipFill><a:blip r:embed="$id"/>$crop<a:stretch/></xdr:blipFill><xdr:spPr><a:xfrm$rot><a:off x="0" y="0"/></a:xfrm></xdr:spPr></xdr:pic></xdr:twoCellAnchor>';

/// A sheet with headings in row 1 (photo column C) and one row of 90 points per person. [cells] is extra
/// XML of a row's photo cell.
Uint8List _book(List<(String, int)> people, {String anchors = '', Map<int, String> cells = const {}, Map<String, List<int>> media = const {}, Map<String, String> more = const {}}) {
  String text(String ref, String v) => '<c r="$ref" t="inlineStr"><is><t>$v</t></is></c>';
  final sheet = StringBuffer('<worksheet><sheetFormatPr defaultRowHeight="15"/><sheetData><row r="1">')
    ..write('${text('A1', 'Họ và tên')}${text('B1', 'Năm sinh')}${text('C1', 'Ảnh chân dung')}</row>');
  for (final (i, (name, year)) in people.indexed) {
    final n = i + 2;
    sheet.write('<row r="$n" ht="90" customHeight="1">${text('A$n', name)}<c r="B$n"><v>$year</v></c>${cells[n] ?? ''}</row>');
  }
  sheet.write('</sheetData><drawing r:id="rId1"/></worksheet>');
  final files = <String, List<int>>{
    'xl/workbook.xml': utf8.encode('<workbook><sheets><sheet name="A" sheetId="1" r:id="rId7"/></sheets></workbook>'),
    'xl/_rels/workbook.xml.rels': utf8.encode('$_rel<Relationship Id="rId7" Target="worksheets/sheet1.xml"/></Relationships>'),
    'xl/worksheets/sheet1.xml': utf8.encode('$sheet'),
    'xl/worksheets/_rels/sheet1.xml.rels': utf8.encode('$_rel<Relationship Id="rId1" Target="../drawings/drawing1.xml"/></Relationships>'),
    'xl/drawings/drawing1.xml': utf8.encode('<xdr:wsDr>$anchors</xdr:wsDr>'),
    'xl/drawings/_rels/drawing1.xml.rels': utf8.encode(
        '$_rel${[for (final m in media.keys) '<Relationship Id="$m" Target="../media/$m.jpg"/>'].join()}</Relationships>'),
    for (final e in media.entries) 'xl/media/${e.key}.jpg': e.value,
    for (final e in more.entries) e.key: utf8.encode(e.value),
  };
  final zip = Archive();
  files.forEach((name, bytes) => zip.addFile(ArchiveFile(name, bytes.length, bytes)));
  return Uint8List.fromList(ZipEncoder().encode(zip));
}

void main() {
  const pt = 12700;
  final red = _jpg(200, 0, 0), green = _jpg(0, 200, 0), blue = _jpg(0, 0, 200);

  test('a picture goes to the row holding most of it; one between two rows is told', () {
    final sheet = readMemberSheet(_book(
      [('Lâm Văn Mẫu', 2013), ('Đinh Thị Mẫu', 2011), ('Tạ Văn Mẫu', 2012)],
      media: {'a': red, 'b': green, 'c': blue},
      anchors: _anchor('a', col: 2, row: 1, off: 3 * pt, toRow: 1, toOff: 87 * pt) +
          // starts a little above its row
          _anchor('b', col: 2, row: 1, off: 85 * pt, toRow: 2, toOff: 80 * pt) +
          _anchor('c', col: 2, row: 2, off: 45 * pt, toRow: 3, toOff: 50 * pt),
    ));
    expect(sheet.rows.map((r) => r.fullName), ['Lâm Văn Mẫu', 'Đinh Thị Mẫu', 'Tạ Văn Mẫu']);
    expect(sheet.rows.map((r) => r.picture?.bytes), [red, green, blue]);
    expect(sheet.rows.map((r) => r.notes.length), [0, 0, 1]);
    expect(sheet.rows.last.notes.single, contains('lệch giữa hai dòng'));
    expect(sheet.strayPictures, 0);
  });

  test('two pictures on a row, a picture outside the photo column and one on nobody\'s row are not used', () {
    final sheet = readMemberSheet(_book(
      [('Lâm Văn Mẫu', 2013), ('Đinh Thị Mẫu', 2011)],
      media: {'a': red, 'b': green},
      anchors: _anchor('a', col: 2, row: 1, toRow: 1, toOff: 80 * pt) +
          _anchor('b', col: 2, row: 1, toRow: 1, toOff: 80 * pt) +
          _anchor('a', col: 0, row: 2, toRow: 2, toOff: 80 * pt) +
          _anchor('b', col: 2, row: 9, toRow: 12, toOff: 0),
    ));
    expect(sheet.rows.map((r) => r.picture), [null, null]);
    expect(sheet.rows.first.notes.single, contains('2 ảnh'));
    expect(sheet.rows.last.notes.single, contains('không nằm ở cột'));
    expect(sheet.rows.every((r) => r.ready), isTrue);
    expect(sheet.strayPictures, 1);
  });

  test('the same picture on two people is told', () {
    final sheet = readMemberSheet(_book(
      [('Lâm Văn Mẫu', 2013), ('Đinh Thị Mẫu', 2011)],
      media: {'a': _jpg(5, 5, 5, width: 90, height: 120)},
      anchors: _anchor('a', col: 2, row: 1, toRow: 1, toOff: 80 * pt) + _anchor('a', col: 2, row: 2, toRow: 2, toOff: 80 * pt),
    ));
    expect(sheet.rows.first.notes.single, contains('Ảnh nhỏ'));
    expect(sheet.rows.last.notes.first, contains('giống hệt ảnh ở dòng 2'));
  });

  test('a profile without a portrait gets the one of the file, any other keeps what it has', () {
    final sheet = readMemberSheet(
      _book(
        [('LAM VAN MAU', 2013), ('Đinh Thị Mẫu', 2011), ('Tạ Văn Mẫu', 2012)],
        media: {'a': red, 'b': green, 'c': blue},
        anchors: _anchor('a', col: 2, row: 1, toRow: 1, toOff: 80 * pt) +
            _anchor('b', col: 2, row: 2, toRow: 2, toOff: 80 * pt) +
            _anchor('c', col: 2, row: 3, toRow: 3, toOff: 80 * pt),
      ),
      existing: const [
        Athlete(id: 'x', clubId: 'c', fullName: 'Lâm Văn Mẫu', birthYear: 2013),
        Athlete(id: 'y', clubId: 'c', fullName: 'Đinh Thị Mẫu', birthYear: 2011, portraitPath: 'c/old.jpg'),
        Athlete(id: 'z1', clubId: 'c', fullName: 'Tạ Văn Mẫu', birthYear: 2012),
        Athlete(id: 'z2', clubId: 'c', fullName: 'Tạ Văn Mẫu', birthYear: 2012),
      ],
    );
    expect(sheet.readyCount, 0);
    expect(sheet.rows.map((r) => r.addsPortrait), [true, false, false]);
    expect(sheet.rows.first.portraitFor, 'x');
    expect(sheet.rows[1].notes.single, contains('giữ ảnh đang có'));
    expect(sheet.rows[2].notes.single, contains('2 hồ sơ trùng'));
  });

  test('what was cut off or turned in Excel is cut off and turned', () {
    // left half red, right half blue
    final two = img.Image(width: 800, height: 400)..clear(img.ColorRgb8(0, 0, 220));
    img.fillRect(two, x1: 0, y1: 0, x2: 399, y2: 399, color: img.ColorRgb8(220, 0, 0));
    final sheet = readMemberSheet(_book(
      [('Lâm Văn Mẫu', 2013), ('Đinh Thị Mẫu', 2011)],
      media: {'a': img.encodeJpg(two)},
      anchors: _anchor('a', col: 2, row: 1, toRow: 1, toOff: 80 * pt, crop: '<a:srcRect l="50000"/>') +
          _anchor('a', col: 2, row: 2, toRow: 2, toOff: 80 * pt, rot: ' rot="5400000"'),
    ));
    final cut = img.decodeImage(sheet.rows.first.picture!.bytes!)!;
    expect((cut.width, cut.height), (400, 400));
    expect(cut.getPixel(200, 200).b, greaterThan(180));
    final turned = img.decodeImage(sheet.rows.last.picture!.bytes!)!;
    expect((turned.width, turned.height), (400, 800));
    expect(turned.getPixel(200, 100).r, greaterThan(180), reason: 'clockwise: the left goes to the top');
  });

  test('pictures inside a cell: Excel\'s "Place in cell" and WPS\'s DISPIMG', () {
    final sheet = readMemberSheet(_book(
      [('Lâm Văn Mẫu', 2013), ('Đinh Thị Mẫu', 2011), ('Tạ Văn Mẫu', 2012)],
      media: {'a': red, 'b': green, 'c': blue},
      cells: {
        2: '<c r="C2" t="e" vm="2"><v>#VALUE!</v></c>',
        3: '<c r="C3" t="e" vm="1"><v>#VALUE!</v></c>',
        4: '<c r="C4" t="str"><f>_xlfn.DISPIMG(&quot;ID_9&quot;,1)</f><v>=DISPIMG("ID_9",1)</v></c>',
      },
      more: {
        'xl/metadata.xml': '<metadata><futureMetadata name="XLRICHVALUE" count="2"><bk><extLst><ext><xlrd:rvb i="0"/></ext></extLst></bk>'
            '<bk><extLst><ext><xlrd:rvb i="1"/></ext></extLst></bk></futureMetadata>'
            '<valueMetadata count="2"><bk><rc t="1" v="0"/></bk><bk><rc t="1" v="1"/></bk></valueMetadata></metadata>',
        'xl/richData/rdrichvaluestructure.xml': '<rvStructures><s t="_localImage"><k n="_rvRel:LocalImageIdentifier" t="i"/><k n="CalcOrigin" t="i"/></s></rvStructures>',
        'xl/richData/rdrichvalue.xml': '<rvData><rv s="0"><v>0</v><v>5</v></rv><rv s="0"><v>1</v><v>5</v></rv></rvData>',
        'xl/richData/richValueRel.xml': '<richValueRels><rel r:id="rId1"/><rel r:id="rId2"/></richValueRels>',
        'xl/richData/_rels/richValueRel.xml.rels': '$_rel<Relationship Id="rId1" Target="../media/a.jpg"/><Relationship Id="rId2" Target="../media/b.jpg"/></Relationships>',
        'xl/cellimages.xml': '<etc:cellImages><etc:cellImage><xdr:pic><xdr:nvPicPr><xdr:cNvPr id="2" name="ID_9"/></xdr:nvPicPr><xdr:blipFill><a:blip r:embed="rId1"/></xdr:blipFill></xdr:pic></etc:cellImage></etc:cellImages>',
        'xl/_rels/cellimages.xml.rels': '$_rel<Relationship Id="rId1" Target="media/c.jpg"/></Relationships>',
      },
    ));
    expect(sheet.rows.map((r) => r.picture?.bytes), [green, red, blue]);
  });

  test('a kind of picture the site cannot read gives none, and a heavy one is fitted', () {
    final sheet = readMemberSheet(_book(
      [('Lâm Văn Mẫu', 2013), ('Đinh Thị Mẫu', 2011)],
      media: {'a': List.filled(200, 7), 'b': _jpg(9, 99, 9, width: 1800, height: 2400)},
      anchors: _anchor('a', col: 2, row: 1, toRow: 1, toOff: 80 * pt) + _anchor('b', col: 2, row: 2, toRow: 2, toOff: 80 * pt),
    ));
    expect(sheet.rows.first.picture, isNull);
    expect(sheet.rows.first.notes.single, contains('không đọc được'));
    final fitted = sheet.rows.last.picture!.portrait()!;
    final im = img.decodeImage(fitted.bytes)!;
    expect((im.width, im.height, fitted.mimeType), (1200, 1600, 'image/jpeg'));
  });
}
