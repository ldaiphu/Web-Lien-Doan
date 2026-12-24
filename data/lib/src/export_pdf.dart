/// PDF version of an [ExportTable]: the same administrative layout as the Word file
/// (issuer and national motto, title, bordered table, signature boxes), A4 landscape.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'export.dart';
import 'vi_text.dart';

/// TrueType fonts for PDF exports (they must cover Vietnamese).
class ExportFonts {
  final ByteData regular;
  final ByteData bold;

  const ExportFonts({required this.regular, required this.bold});
}

extension ExportTablePdf on ExportTable {
  Future<Uint8List> toPdf(ExportFonts fonts) async {
    final base = pw.Font.ttf(fonts.regular);
    final bold = pw.Font.ttf(fonts.bold);
    final doc = pw.Document(
      title: title,
      creator: kFederationName,
      theme: pw.ThemeData.withFont(base: base, bold: bold, italic: base, boldItalic: bold),
    );
    // a book: each part from a new page
    for (final part in parts.isEmpty ? [this] : parts) {
      part._addPages(doc);
    }
    return doc.save();
  }

  void _addPages(pw.Document doc) {
    final columns = printedColumns;
    const headerFill = PdfColor.fromInt(0xFFE8EEEB);

    pw.Widget text(String v, {bool b = false, double size = 10, bool center = false, bool right = false, bool underline = false}) {
      final t = pw.Text(
        composeVi(v),
        textAlign: center ? pw.TextAlign.center : (right ? pw.TextAlign.right : pw.TextAlign.left),
        style: pw.TextStyle(
          fontSize: size,
          fontWeight: b ? pw.FontWeight.bold : pw.FontWeight.normal,
          decoration: underline ? pw.TextDecoration.underline : null,
        ),
      );
      return center || right ? pw.SizedBox(width: double.infinity, child: t) : t;
    }

    // With merged columns the table draws no lines between rows: each cell draws the line above
    // itself, and cells covered by a merged run leave it out (pdf tables have no row spans).
    final merged = mergeColumns.isNotEmpty;
    const line = pw.BorderSide(width: 0.5);
    pw.Widget cell(pw.Widget child, {bool lineAbove = true}) {
      final padded = pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3), child: child);
      if (!merged) return padded;
      return pw.Container(
        alignment: pw.Alignment.centerLeft,
        decoration: lineAbove ? const pw.BoxDecoration(border: pw.Border(top: line)) : null,
        child: padded,
      );
    }

    // Heading rows ("1. Kata cá nhân nam") span the table, which a pdf table cannot do: the table is
    // cut into one table per run of ordinary rows, with each heading drawn as a box between them.
    pw.Table tableOf(List<int> rowIndexes, {required bool header, required bool withTotal}) => pw.Table(
      border: merged
          ? const pw.TableBorder(left: line, right: line, top: line, bottom: line, verticalInside: line)
          : pw.TableBorder.all(width: 0.5),
      defaultVerticalAlignment: merged ? pw.TableCellVerticalAlignment.full : pw.TableCellVerticalAlignment.middle,
      columnWidths: {for (var i = 0; i < columns.length; i++) i: pw.FlexColumnWidth(columns[i].width)},
      children: [
        if (header)
          pw.TableRow(
            repeat: true,
            decoration: const pw.BoxDecoration(color: headerFill),
            children: [for (final c in columns) cell(text(c.title, b: true, center: true))],
          ),
        for (final r in rowIndexes)
          pw.TableRow(children: [
            for (var i = 0; i < columns.length; i++)
              if (i == this.columns.length)
                cell(pw.Center(
                  child: qrAt(r) == null
                      ? pw.SizedBox()
                      : pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qrAt(r)!, width: 48, height: 48, drawText: false),
                ))
              else if (spanAt(r, i) == 0)
                cell(pw.SizedBox(), lineAbove: false)
              else
                cell(text(columns[i].text(i < rows[r].length ? rows[r][i] : null), center: columns[i].center, right: columns[i].money)),
          ]),
        if (totalRow case final total? when withTotal)
          pw.TableRow(children: [
            for (var i = 0; i < columns.length; i++)
              cell(text(columns[i].text(i < total.length ? total[i] : null),
                  b: true, center: columns[i].center, right: columns[i].money)),
          ]),
      ],
    );

    // The table, cut at the heading rows. A heading box draws its sides and the line over it, so it
    // keeps that line at the top of a page; the table below it draws the line under it.
    final tables = <pw.Widget>[];
    var run = <int>[];
    var first = true;
    void flush({bool end = false}) {
      if (run.isEmpty && !first && !end) return;
      tables.add(tableOf(run, header: first, withTotal: end));
      first = false;
      run = [];
    }

    for (var r = 0; r < rows.length; r++) {
      if (headingAt(r) case final h?) {
        flush();
        tables.add(pw.Container(
          decoration: const pw.BoxDecoration(border: pw.Border(left: line, right: line, top: line)),
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: pw.SizedBox(
            width: double.infinity,
            child: pw.Text(composeVi(h), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, fontStyle: pw.FontStyle.italic)),
          ),
        ));
      } else {
        run.add(r);
      }
    }
    flush(end: true);

    // Running text: justified), the first line indented, the lead in bold.
    pw.Widget para(ExportParagraph p) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: pw.SizedBox(
            width: double.infinity,
            child: pw.RichText(
              textAlign: p.center ? pw.TextAlign.center : pw.TextAlign.justify,
              text: pw.TextSpan(
                style: pw.TextStyle(fontSize: 12, fontWeight: p.bold ? pw.FontWeight.bold : pw.FontWeight.normal),
                children: [
                  if (!p.center) pw.WidgetSpan(child: pw.SizedBox(width: 28)),
                  if (p.lead case final lead? when lead.isNotEmpty)
                    pw.TextSpan(text: composeVi('$lead '), style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.TextSpan(text: composeVi(p.text)),
                ],
              ),
            ),
          ),
        );

    doc.addPage(pw.MultiPage(
      pageFormat: portrait ? PdfPageFormat.a4 : PdfPageFormat.a4.landscape,
      margin: portrait
          ? const pw.EdgeInsets.fromLTRB(80, 50, 50, 50)
          : const pw.EdgeInsets.symmetric(horizontal: 45, vertical: 40),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: text('Trang ${ctx.pageNumber}/${ctx.pagesCount}', size: 8),
      ),
      build: (ctx) => [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            flex: portrait ? 2 : 1,
            child: pw.Column(children: [
              for (var i = 0; i < issuer.length; i++) text(issuer[i], b: i == issuer.length - 1, size: 11, center: true),
              if (issuerNote case final note? when note.isNotEmpty) ...[pw.SizedBox(height: 6), text(note, size: 11, center: true)],
            ]),
          ),
          pw.Expanded(
            flex: portrait ? 3 : 1,
            child: pw.Column(children: [
              text('CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM', b: true, size: 11, center: true),
              text('Độc lập – Tự do – Hạnh phúc', b: true, size: 12, center: true, underline: true),
              if (headerDate) ...[pw.SizedBox(height: 6), text(placeDate, size: 11, center: true)],
            ]),
          ),
        ]),
        pw.SizedBox(height: 14),
        text(title.toUpperCase(), b: true, size: 15, center: true),
        if (subtitle != null && subtitle!.isNotEmpty) ...[pw.SizedBox(height: 2), text(subtitle!, b: headerDate, size: 12, center: true)],
        pw.SizedBox(height: 10),
        for (final p in preamble) para(p),
        if (preamble.isNotEmpty) pw.SizedBox(height: 4),
        ...tables,
        if (totalLine.isNotEmpty) ...[pw.SizedBox(height: 4), text(totalLine, size: 10)],
        if (closing.isNotEmpty) pw.SizedBox(height: 6),
        for (final p in closing) para(p),
        if (signers.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            if (recipients.isNotEmpty)
              pw.Expanded(
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  text('Nơi nhận:', b: true, size: 10),
                  for (final r in recipients) text(r, size: 9),
                ]),
              ),
            for (var i = 0; i < signers.length; i++)
              pw.Expanded(
                child: pw.Column(children: [
                  if (!headerDate) text(i == signers.length - 1 ? placeDate : '', size: 11, center: true),
                  text(signers[i].toUpperCase(), b: true, size: 11, center: true),
                  text(signNote, size: 10, center: true),
                  if (signerImage(i) case final png?) ...[
                    pw.SizedBox(height: 6),
                    pw.SizedBox(
                      width: ExportTable.signatureSize(png).$1 * PdfPageFormat.mm,
                      height: ExportTable.signatureSize(png).$2 * PdfPageFormat.mm,
                      child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain),
                    ),
                    pw.SizedBox(height: 4),
                  ] else
                    pw.SizedBox(height: 60),
                  if (signerName(i).isNotEmpty) text(signerName(i), b: true, size: 12, center: true),
                ]),
              ),
          ]),
        ],
      ],
    ));
  }
}
