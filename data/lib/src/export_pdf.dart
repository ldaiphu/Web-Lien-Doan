/// PDF version of an [ExportTable]: the same administrative layout as the Word file
/// (issuer and national motto, title, bordered table, signature boxes), A4 landscape.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'export.dart';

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
    final columns = printedColumns;
    const headerFill = PdfColor.fromInt(0xFFE8EEEB);

    pw.Widget text(String v, {bool b = false, double size = 10, bool center = false, bool right = false, bool underline = false}) {
      final t = pw.Text(
        v,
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

    final table = pw.Table(
      border: merged
          ? const pw.TableBorder(left: line, right: line, top: line, bottom: line, verticalInside: line)
          : pw.TableBorder.all(width: 0.5),
      defaultVerticalAlignment: merged ? pw.TableCellVerticalAlignment.full : pw.TableCellVerticalAlignment.middle,
      columnWidths: {for (var i = 0; i < columns.length; i++) i: pw.FlexColumnWidth(columns[i].width)},
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: headerFill),
          children: [for (final c in columns) cell(text(c.title, b: true, center: true))],
        ),
        for (final (r, row) in rows.indexed)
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
                cell(text(columns[i].text(i < row.length ? row[i] : null), center: columns[i].center, right: columns[i].money)),
          ]),
        if (totalRow case final total?)
          pw.TableRow(children: [
            for (var i = 0; i < columns.length; i++)
              cell(text(columns[i].text(i < total.length ? total[i] : null),
                  b: true, center: columns[i].center, right: columns[i].money)),
          ]),
      ],
    );

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.symmetric(horizontal: 45, vertical: 40),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: text('Trang ${ctx.pageNumber}/${ctx.pagesCount}', size: 8),
      ),
      build: (ctx) => [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(children: [
              for (var i = 0; i < issuer.length; i++) text(issuer[i], b: i == issuer.length - 1, size: 11, center: true),
            ]),
          ),
          pw.Expanded(
            child: pw.Column(children: [
              text('CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM', b: true, size: 11, center: true),
              text('Độc lập – Tự do – Hạnh phúc', b: true, size: 12, center: true, underline: true),
            ]),
          ),
        ]),
        pw.SizedBox(height: 14),
        text(title.toUpperCase(), b: true, size: 15, center: true),
        if (subtitle != null && subtitle!.isNotEmpty) ...[pw.SizedBox(height: 2), text(subtitle!, size: 11, center: true)],
        pw.SizedBox(height: 10),
        table,
        pw.SizedBox(height: 4),
        text(totalLine, size: 10),
        if (signers.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            for (var i = 0; i < signers.length; i++)
              pw.Expanded(
                child: pw.Column(children: [
                  text(i == signers.length - 1 ? 'Lâm Đồng, ngày ..... tháng ..... năm ${createdAt.year}' : '', size: 11, center: true),
                  text(signers[i].toUpperCase(), b: true, size: 11, center: true),
                  text('(Ký, ghi rõ họ tên)', size: 10, center: true),
                  pw.SizedBox(height: 50),
                ]),
              ),
          ]),
        ],
      ],
    ));
    return doc.save();
  }
}
