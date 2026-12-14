/// Printing tournament achievement certificates onto the forms the organisers had printed
/// ("phôi"): the site prints only the fill-in text and the QR code, never a frame, a signature or
/// a stamp. Where each line goes is kept per tournament; how far this computer's printer shifts
/// the page is kept on the computer.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// What the site prints on a certificate form.
enum CertificateSlot {
  name('name', 'Họ tên VĐV'),
  unit('unit', 'Đơn vị'),
  achievement('achievement', 'Thành tích'),
  category('category', 'Nội dung'),
  qr('qr', 'Mã QR');

  final String value;
  final String label;

  const CertificateSlot(this.value, this.label);

  bool get isText => this != qr;
}

enum CertificateAlign {
  left('left', 'Căn trái'),
  center('center', 'Căn giữa');

  final String value;
  final String label;

  const CertificateAlign(this.value, this.label);

  static CertificateAlign parse(Object? v) => values.firstWhere((a) => a.value == v, orElse: () => left);
}

/// Bold face of the printed text.
enum CertificateFace {
  sans('sans', 'Không chân (Be Vietnam Pro)'),
  serif('serif', 'Có chân (giống Times New Roman)');

  final String value;
  final String label;

  const CertificateFace(this.value, this.label);

  static CertificateFace parse(Object? v) => values.firstWhere((f) => f.value == v, orElse: () => sans);
}

/// Colour of the printed text.
enum CertificateInk {
  black('black', 'Đen', 0xFF111111),
  navy('navy', 'Xanh đậm', 0xFF0B2A6B),
  red('red', 'Đỏ đậm', 0xFFA3161B);

  final String value;
  final String label;
  final int argb;

  const CertificateInk(this.value, this.label, this.argb);

  static CertificateInk parse(Object? v) => values.firstWhere((i) => i.value == v, orElse: () => black);

  PdfColor get pdf => PdfColor.fromInt(argb);
}

/// Where one line (or the QR code) goes, in mm from the top left corner of the page.
class CertificatePlace {
  /// Left edge, or the centre for centred text.
  final double x;

  /// The line the text sits on (baseline), or the top edge of the QR code.
  final double y;

  /// Font size in pt, or the side of the QR code in mm.
  final double size;

  /// Longest the text may run, in mm: longer text is printed smaller to fit.
  final double width;
  final CertificateAlign align;
  final bool shown;

  const CertificatePlace({
    required this.x,
    required this.y,
    required this.size,
    this.width = 170,
    this.align = CertificateAlign.left,
    this.shown = true,
  });

  CertificatePlace copyWith({double? x, double? y, double? size, double? width, CertificateAlign? align, bool? shown}) =>
      CertificatePlace(
        x: x ?? this.x,
        y: y ?? this.y,
        size: size ?? this.size,
        width: width ?? this.width,
        align: align ?? this.align,
        shown: shown ?? this.shown,
      );

  Map<String, dynamic> toJson() => {
        'x': _round(x),
        'y': _round(y),
        'size': _round(size),
        'width': _round(width),
        'align': align.value,
        'shown': shown,
      };

  static CertificatePlace fromJson(Object? v, CertificatePlace fallback, {required bool qr}) {
    if (v is! Map) return fallback;
    double read(String key, double fallback, double min, double max) {
      final n = v[key];
      return n is num ? n.toDouble().clamp(min, max) : fallback;
    }

    return CertificatePlace(
      x: read('x', fallback.x, 0, 420),
      y: read('y', fallback.y, 0, 420),
      size: qr ? read('size', fallback.size, 12, 50) : read('size', fallback.size, 6, 48),
      width: read('width', fallback.width, 20, 400),
      align: v['align'] == null ? fallback.align : CertificateAlign.parse(v['align']),
      shown: v['shown'] is bool ? v['shown'] as bool : fallback.shown,
    );
  }

  static double _round(double v) => (v * 10).roundToDouble() / 10;
}

/// One certificate to print.
class CertificatePrintRow {
  final String name;
  final String unit;
  final String achievement;
  final String category;

  /// Address behind the QR code (null: printed without one).
  final String? qrLink;

  const CertificatePrintRow({
    required this.name,
    required this.unit,
    required this.achievement,
    required this.category,
    this.qrLink,
  });

  String text(CertificateSlot slot, {bool nameUpper = false}) => switch (slot) {
        CertificateSlot.name => nameUpper ? upperVi(name) : name,
        CertificateSlot.unit => unit,
        CertificateSlot.achievement => achievement,
        CertificateSlot.category => category,
        CertificateSlot.qr => qrLink ?? '',
      };

  /// Made-up text for the test page and the layout screen.
  static const sample = CertificatePrintRow(
    name: 'Nguyễn Văn Mẫu',
    unit: 'CLB Karate Mẫu',
    achievement: 'Huy chương Vàng',
    category: 'Kumite nam – lứa tuổi 12–14, hạng cân 45 kg',
    qrLink: 'https://karatelamdong.com/xac-nhan/MAU0000',
  );
}

/// Capitals with Vietnamese letters ("đ" → "Đ" included).
String upperVi(String s) => s.toUpperCase();

/// Bold faces for the PDF.
class CertificatePrintFonts {
  final ByteData sans;
  final ByteData serif;

  const CertificatePrintFonts({required this.sans, required this.serif});
}

/// Where the lines of a tournament's certificate form go, and how they look.
class CertificatePrintLayout {
  final Map<CertificateSlot, CertificatePlace> places;
  final CertificateFace face;
  final CertificateInk ink;

  /// The athlete's name in capitals.
  final bool nameUpper;

  /// A4 landscape (the federation's forms) or portrait.
  final bool landscape;

  const CertificatePrintLayout({
    this.places = _standardPlaces,
    this.face = CertificateFace.sans,
    this.ink = CertificateInk.black,
    this.nameUpper = true,
    this.landscape = true,
  });

  /// Measured on the organisers' form of 2026-12: the four lines after "Vận động viên:", "Đơn vị:",
  /// "Đã đạt thành tích:" and "Nội dung:", and the QR code in the empty bottom left corner.
  static const _standardPlaces = {
    CertificateSlot.name: CertificatePlace(x: 103, y: 106.3, size: 18, width: 175),
    CertificateSlot.unit: CertificatePlace(x: 103, y: 117.5, size: 16, width: 175),
    CertificateSlot.achievement: CertificatePlace(x: 103, y: 128.3, size: 16, width: 175),
    CertificateSlot.category: CertificatePlace(x: 103, y: 139.5, size: 16, width: 175),
    CertificateSlot.qr: CertificatePlace(x: 47, y: 152, size: 22),
  };

  static const standard = CertificatePrintLayout();

  double get pageWidth => landscape ? 297 : 210;
  double get pageHeight => landscape ? 210 : 297;

  CertificatePlace place(CertificateSlot slot) => places[slot] ?? _standardPlaces[slot]!;

  CertificatePrintLayout copyWith({
    Map<CertificateSlot, CertificatePlace>? places,
    CertificateFace? face,
    CertificateInk? ink,
    bool? nameUpper,
    bool? landscape,
  }) =>
      CertificatePrintLayout(
        places: places ?? this.places,
        face: face ?? this.face,
        ink: ink ?? this.ink,
        nameUpper: nameUpper ?? this.nameUpper,
        landscape: landscape ?? this.landscape,
      );

  CertificatePrintLayout withPlace(CertificateSlot slot, CertificatePlace p) => copyWith(places: {...places, slot: p});

  factory CertificatePrintLayout.fromJson(Object? v) {
    if (v is! Map || v.isEmpty) return standard;
    final saved = v['places'];
    return CertificatePrintLayout(
      places: {
        for (final s in CertificateSlot.values)
          s: CertificatePlace.fromJson(saved is Map ? saved[s.value] : null, _standardPlaces[s]!, qr: s == CertificateSlot.qr),
      },
      face: CertificateFace.parse(v['face']),
      ink: CertificateInk.parse(v['ink']),
      nameUpper: v['name_upper'] is bool ? v['name_upper'] as bool : true,
      landscape: v['landscape'] is bool ? v['landscape'] as bool : true,
    );
  }

  Map<String, dynamic> toJson() => {
        'places': {for (final s in CertificateSlot.values) s.value: place(s).toJson()},
        'face': face.value,
        'ink': ink.value,
        'name_upper': nameUpper,
        'landscape': landscape,
      };

  static const double _pt = PdfPageFormat.mm;

  /// One page per row, text and QR code only, on blank pages the size of the form. [dx] and [dy]
  /// (mm) move everything to make up for this computer's printer. [test] prints the test page
  /// instead: corner marks 10 mm from each edge, a box around every line, and [rows] as sample.
  Future<Uint8List> toPdf(
    List<CertificatePrintRow> rows,
    CertificatePrintFonts fonts, {
    double dx = 0,
    double dy = 0,
    bool test = false,
  }) async {
    final doc = pw.Document(title: test ? 'Trang thử in giấy chứng nhận' : 'Giấy chứng nhận', author: 'karatelamdong.com');
    final textFont = PdfTtfFont(doc.document, face == CertificateFace.serif ? fonts.serif : fonts.sans);
    final noteFont = PdfTtfFont(doc.document, fonts.sans);
    final format = landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
    final w = format.width;
    final h = format.height;
    // mm from the top left (moved by the printer offset) → PDF points from the bottom left
    double px(double x) => (x + dx) * _pt;
    double py(double y) => h - (y + dy) * _pt;

    for (final row in test ? [rows.firstOrNull ?? CertificatePrintRow.sample] : rows) {
      doc.addPage(pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.zero,
        build: (_) {
          final qr = place(CertificateSlot.qr);
          final link = test ? (row.qrLink ?? CertificatePrintRow.sample.qrLink) : row.qrLink;
          return pw.Stack(children: [
            pw.CustomPaint(
              size: PdfPoint(w, h),
              painter: (canvas, _) {
                if (test) _testMarks(canvas, noteFont, w, h, dx, dy, px, py);
                for (final slot in CertificateSlot.values.where((s) => s.isText)) {
                  final p = place(slot);
                  if (!p.shown) continue;
                  final text = row.text(slot, nameUpper: nameUpper).trim();
                  if (text.isEmpty && !test) continue;
                  var size = p.size;
                  final natural = textFont.stringMetrics(text).advanceWidth * size;
                  final room = p.width * _pt;
                  if (natural > room && natural > 0) size = math.max(size * room / natural, size * 0.6);
                  final width = textFont.stringMetrics(text).advanceWidth * size;
                  final left = p.align == CertificateAlign.center ? px(p.x) - width / 2 : px(p.x);
                  if (test) {
                    final boxLeft = p.align == CertificateAlign.center ? px(p.x) - room / 2 : px(p.x);
                    canvas
                      ..setStrokeColor(PdfColors.grey500)
                      ..setLineWidth(0.4)
                      ..drawRect(boxLeft, py(p.y) - p.size * 0.3, room, p.size * 1.25)
                      ..strokePath();
                    canvas
                      ..setFillColor(PdfColors.grey600)
                      ..drawString(noteFont, 6, slot.label, boxLeft, py(p.y) + p.size * 0.95 + 1.5);
                  }
                  canvas
                    ..setFillColor(ink.pdf)
                    ..drawString(textFont, size, text, left, py(p.y));
                }
                if (qr.shown && link != null) {
                  final caption = 'Quét để xác nhận';
                  const size = 6.5;
                  final cw = noteFont.stringMetrics(caption).advanceWidth * size;
                  canvas
                    ..setFillColor(PdfColors.grey800)
                    ..drawString(noteFont, size, caption, px(qr.x) + (qr.size * _pt - cw) / 2, py(qr.y + qr.size) - 8);
                }
              },
            ),
            if (qr.shown && link != null)
              pw.Positioned(
                left: px(qr.x),
                top: (qr.y + dy) * _pt,
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: link,
                  width: qr.size * _pt,
                  height: qr.size * _pt,
                  drawText: false,
                ),
              ),
          ]);
        },
      ));
    }
    return doc.save();
  }

  /// Corner crosses 10 mm in from each edge, a centre cross, and how to use the page.
  static void _testMarks(
    PdfGraphics canvas,
    PdfFont font,
    double w,
    double h,
    double dx,
    double dy,
    double Function(double) px,
    double Function(double) py,
  ) {
    final wmm = w / _pt;
    final hmm = h / _pt;
    void cross(double x, double y) {
      const arm = 6.0;
      canvas
        ..setStrokeColor(PdfColors.black)
        ..setLineWidth(0.5)
        ..moveTo(px(x - arm), py(y))
        ..lineTo(px(x + arm), py(y))
        ..moveTo(px(x), py(y - arm))
        ..lineTo(px(x), py(y + arm))
        ..strokePath()
        ..drawEllipse(px(x), py(y), 2 * _pt, 2 * _pt)
        ..strokePath();
    }

    for (final (x, y) in [(10.0, 10.0), (wmm - 10, 10.0), (10.0, hmm - 10), (wmm - 10, hmm - 10), (wmm / 2, hmm / 2)]) {
      cross(x, y);
    }
    String mm(double v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1).replaceAll('.', ',')} mm';
    final lines = [
      'TRANG THỬ – in trên giấy trắng, đặt chồng lên phôi rồi soi trước ánh sáng.',
      'Dấu chữ thập cách mép giấy 10 mm. Các khung là chỗ in từng dòng.',
      'Lệch máy in đang dùng: ngang ${mm(dx)}, dọc ${mm(dy)}.',
    ];
    for (final (i, line) in lines.indexed) {
      canvas
        ..setFillColor(PdfColors.grey700)
        ..drawString(font, 7.5, line, px(18), py(18 + i * 4.2));
    }
  }
}
