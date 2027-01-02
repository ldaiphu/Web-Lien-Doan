/// Printing certificates onto the forms the federation and the organisers had printed ("phôi"):
/// the site prints only the fill-in text and the QR code, never a frame, a signature or a stamp.
/// Three forms: a tournament's achievement certificate (its layout kept per tournament), and the
/// federation's belt certificate and Thủ khoa certificate of merit (kept once for the federation).
/// How far a computer's printer shifts the page is kept on that computer.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'vi_text.dart';

/// What the site may print on a certificate form.
enum CertificateSlot {
  name('name', 'Họ tên'),
  birthYear('birth_year', 'Năm sinh'),
  birthplace('birthplace', 'Nơi sinh'),
  unit('unit', 'Đơn vị'),
  achievement('achievement', 'Thành tích'),
  category('category', 'Nội dung'),
  examDate('exam_date', 'Ngày thi'),
  venue('venue', 'Nơi thi'),
  belt('belt', 'Cấp đai'),
  honor('honor', 'Danh hiệu'),
  day('day', 'Ngày cấp'),
  month('month', 'Tháng cấp'),
  year('year', 'Năm cấp'),
  decisionNo('decision_no', 'Số quyết định'),
  decisionDate('decision_date', 'Ngày quyết định'),
  number('number', 'Số giấy'),
  qr('qr', 'Mã QR');

  final String value;
  final String label;

  const CertificateSlot(this.value, this.label);

  bool get isText => this != qr;
}

enum CertificateAlign {
  left('left', 'Trái'),
  center('center', 'Giữa'),
  right('right', 'Phải');

  final String value;
  final String label;

  const CertificateAlign(this.value, this.label);

  static CertificateAlign parse(Object? v) => values.firstWhere((a) => a.value == v, orElse: () => left);

  /// Left edge of a run of [width] placed at [x] with this alignment.
  double leftOf(double x, double width) => switch (this) {
        left => x,
        center => x - width / 2,
        right => x - width,
      };
}

/// The forms the site prints on.
enum CertificateFormKind {
  achievement('achievement', 'Giấy chứng nhận thành tích', landscape: true),
  belt('belt', 'Giấy chứng nhận thăng đai', landscape: false),
  beltHonor('belt_honor', 'Giấy khen thủ khoa', landscape: true);

  final String value;
  final String label;

  /// A4 landscape, or portrait.
  final bool landscape;

  const CertificateFormKind(this.value, this.label, {required this.landscape});

  static CertificateFormKind? parse(Object? v) => values.where((k) => k.value == v).firstOrNull;

  /// Where the form picture of a federation form is kept in the documents bucket.
  String get folder => 'certificate-forms/${value.replaceAll('_', '-')}';

  List<CertificateSlot> get slots => [...standardPlaces.keys];

  /// Measured on each form: the text sits on the dotted line (baseline), the QR code in an empty
  /// corner at the bottom left.
  Map<CertificateSlot, CertificatePlace> get standardPlaces => switch (this) {
        // the organisers' form of 2026-12: after "Vận động viên:", "Đơn vị:", "Đã đạt thành tích:",
        // "Nội dung:"
        achievement => const {
            CertificateSlot.name: CertificatePlace(x: 103, y: 106.3, size: 18, width: 175),
            CertificateSlot.unit: CertificatePlace(x: 103, y: 117.5, size: 16, width: 175),
            CertificateSlot.achievement: CertificatePlace(x: 103, y: 128.3, size: 16, width: 175),
            CertificateSlot.category: CertificatePlace(x: 103, y: 139.5, size: 16, width: 175),
            CertificateSlot.qr: CertificatePlace(x: 47, y: 152, size: 22),
          },
        // the federation's "GIẤY CHỨNG NHẬN / CERTIFICATE" of 2026-12 (portrait). Its design is 210 x 300
        // mm and the real forms are A4: the places are those measured on the design, shrunk to fit A4
        // (x 0.99, centred across), as a printer's "fit to page" does. The spare dotted line under
        // "Được mang cấp đai" takes the honour. "Quyết định số: /QĐ-LĐKRT" leaves about 1 mm: the
        // number ends just before "/QĐ" and covers "số:" until the forms leave room for it.
        belt => const {
            CertificateSlot.name: CertificatePlace(x: 85.2, y: 114.4, size: 18, width: 98),
            CertificateSlot.birthYear: CertificatePlace(x: 92.1, y: 125.8, size: 14, width: 32.7, align: CertificateAlign.center),
            CertificateSlot.birthplace: CertificatePlace(x: 127.3, y: 125.8, size: 14, width: 56.4),
            CertificateSlot.unit: CertificatePlace(x: 61.4, y: 137.1, size: 14, width: 121.8),
            CertificateSlot.examDate: CertificatePlace(x: 152.5, y: 159.8, size: 14, width: 30.7),
            CertificateSlot.venue: CertificatePlace(x: 39.2, y: 171.2, size: 14, width: 144.5),
            CertificateSlot.belt: CertificatePlace(x: 103, y: 182.6, size: 14, width: 80.2),
            CertificateSlot.honor: CertificatePlace(x: 22.3, y: 193.9, size: 14, width: 161.4),
            CertificateSlot.day: CertificatePlace(x: 134.3, y: 205.2, size: 13, width: 9.9, align: CertificateAlign.center),
            CertificateSlot.month: CertificatePlace(x: 155.8, y: 205.2, size: 13, width: 9.9, align: CertificateAlign.center),
            CertificateSlot.year: CertificatePlace(x: 177.1, y: 205.2, size: 13, width: 12.9, align: CertificateAlign.center),
            CertificateSlot.decisionNo: CertificatePlace(x: 43.2, y: 254.7, size: 11, width: 12, align: CertificateAlign.right),
            CertificateSlot.decisionDate: CertificatePlace(x: 30.3, y: 259.5, size: 11, width: 39.6),
            CertificateSlot.number: CertificatePlace(x: 55, y: 263.6, size: 11, width: 15.8, align: CertificateAlign.right),
            CertificateSlot.qr: CertificatePlace(x: 21.8, y: 220.8, size: 22),
          },
        // the federation's "GIẤY KHEN" for Thủ khoa of 2026-12 (landscape): designed 297 x 211 mm,
        // shrunk to fit A4 like the belt certificate. "KHOÁ NGÀY:" ends at 133.8 mm and "TẠI:" runs
        // from 156 to 165.5 mm (Times 14 pt with 18 spaces between, as typed on the form): the date
        // fills that gap, the venue follows "TẠI:".
        beltHonor => const {
            CertificateSlot.name: CertificatePlace(x: 121.1, y: 104.1, size: 22, width: 149.3),
            CertificateSlot.birthYear: CertificatePlace(x: 128.1, y: 113.2, size: 14, width: 11.9, align: CertificateAlign.center),
            CertificateSlot.birthplace: CertificatePlace(x: 153, y: 113.2, size: 14, width: 19.9, align: CertificateAlign.center),
            CertificateSlot.unit: CertificatePlace(x: 206.7, y: 113.2, size: 14, width: 65.7),
            CertificateSlot.examDate: CertificatePlace(x: 134.8, y: 127.9, size: 13, width: 19.4),
            CertificateSlot.venue: CertificatePlace(x: 167.5, y: 127.9, size: 13, width: 103.9),
            CertificateSlot.day: CertificatePlace(x: 212.4, y: 136.9, size: 12, width: 3.2, align: CertificateAlign.center),
            CertificateSlot.month: CertificatePlace(x: 227.7, y: 136.9, size: 12, width: 3.2, align: CertificateAlign.center),
            CertificateSlot.year: CertificatePlace(x: 240.1, y: 136.9, size: 12, width: 13.9),
            CertificateSlot.decisionNo: CertificatePlace(x: 61.4, y: 172.9, size: 11, width: 23.9),
            CertificateSlot.decisionDate: CertificatePlace(x: 55.9, y: 178.2, size: 11, width: 29.9),
            CertificateSlot.qr: CertificatePlace(x: 36.5, y: 139.3, size: 22),
          },
      };

  /// Made-up text for the test page and the layout screen.
  CertificatePrintRow get sample => switch (this) {
        achievement => CertificatePrintRow.achievement(
            name: 'Nguyễn Văn Mẫu',
            unit: 'CLB Karate Mẫu',
            achievement: 'Huy chương Vàng',
            category: 'Kumite nam – lứa tuổi 12–14, hạng cân 45 kg',
            qrLink: 'https://sovoduong.pages.dev/xac-nhan/MAU0000',
          ),
        belt || beltHonor => CertificatePrintRow({
            CertificateSlot.name: 'Nguyễn Văn Mẫu',
            CertificateSlot.birthYear: '2012',
            CertificateSlot.birthplace: kCertificatePlaceDefault,
            CertificateSlot.unit: 'CLB Karate Mẫu',
            CertificateSlot.examDate: '15/11/2026',
            CertificateSlot.venue: kCertificatePlaceDefault,
            CertificateSlot.belt: 'Đai xanh lá',
            CertificateSlot.honor: 'Danh hiệu: Thủ khoa',
            CertificateSlot.day: '20',
            CertificateSlot.month: '11',
            CertificateSlot.year: '2026',
            CertificateSlot.decisionNo: '125',
            CertificateSlot.decisionDate: '18/11/2026',
            CertificateSlot.number: '125',
          }, qrLink: 'https://sovoduong.pages.dev/xac-nhan/MAU0000'),
      };
}

/// What the federation's forms print after "Tại (at):" unless told otherwise (the user's choice).
const kCertificatePlaceDefault = '................';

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
      width: read('width', fallback.width, 2, 400),
      align: v['align'] == null ? fallback.align : CertificateAlign.parse(v['align']),
      shown: v['shown'] is bool ? v['shown'] as bool : fallback.shown,
    );
  }

  static double _round(double v) => (v * 10).roundToDouble() / 10;
}

/// One certificate to print: the text of each line, and the address behind the QR code.
class CertificatePrintRow {
  final Map<CertificateSlot, String> values;

  /// Address behind the QR code (null: printed without one).
  final String? qrLink;

  const CertificatePrintRow(this.values, {this.qrLink});

  /// A tournament achievement certificate.
  factory CertificatePrintRow.achievement({
    required String name,
    required String unit,
    required String achievement,
    required String category,
    String? qrLink,
  }) =>
      CertificatePrintRow({
        CertificateSlot.name: name,
        CertificateSlot.unit: unit,
        CertificateSlot.achievement: achievement,
        CertificateSlot.category: category,
      }, qrLink: qrLink);

  String operator [](CertificateSlot slot) => values[slot] ?? '';

  String get name => this[CertificateSlot.name];

  String text(CertificateSlot slot, {bool nameUpper = false}) => switch (slot) {
        CertificateSlot.qr => qrLink ?? '',
        CertificateSlot.name when nameUpper => upperVi(name),
        _ => this[slot],
      };

  CertificatePrintRow withValues(Map<CertificateSlot, String> more) => CertificatePrintRow({...values, ...more}, qrLink: qrLink);
}

/// Capitals with Vietnamese letters ("đ" → "Đ" included).
String upperVi(String s) => s.toUpperCase();

/// Bold faces for the PDF.
class CertificatePrintFonts {
  final ByteData sans;
  final ByteData serif;

  const CertificatePrintFonts({required this.sans, required this.serif});
}

/// Where the lines of a certificate form go, and how they look.
class CertificatePrintLayout {
  final CertificateFormKind kind;

  /// Places moved from the form's standard ones.
  final Map<CertificateSlot, CertificatePlace> places;
  final CertificateFace face;
  final CertificateInk ink;

  /// The name in capitals.
  final bool nameUpper;

  const CertificatePrintLayout({
    this.kind = CertificateFormKind.achievement,
    this.places = const {},
    this.face = CertificateFace.sans,
    this.ink = CertificateInk.black,
    this.nameUpper = true,
  });

  /// The tournament achievement form's standard layout.
  static const standard = CertificatePrintLayout();

  /// Each form's standard layout: the federation's forms are printed in navy Times on the belt
  /// certificate and black on the certificate of merit, so the fill-in text matches.
  static CertificatePrintLayout standardFor(CertificateFormKind kind) => switch (kind) {
        CertificateFormKind.achievement => standard,
        CertificateFormKind.belt =>
          const CertificatePrintLayout(kind: CertificateFormKind.belt, face: CertificateFace.serif, ink: CertificateInk.navy),
        CertificateFormKind.beltHonor => const CertificatePrintLayout(kind: CertificateFormKind.beltHonor, face: CertificateFace.serif),
      };

  bool get landscape => kind.landscape;
  double get pageWidth => landscape ? 297 : 210;
  double get pageHeight => landscape ? 210 : 297;
  List<CertificateSlot> get slots => kind.slots;

  CertificatePlace place(CertificateSlot slot) =>
      places[slot] ?? kind.standardPlaces[slot] ?? const CertificatePlace(x: 20, y: 20, size: 12, shown: false);

  CertificatePrintLayout copyWith({
    Map<CertificateSlot, CertificatePlace>? places,
    CertificateFace? face,
    CertificateInk? ink,
    bool? nameUpper,
  }) =>
      CertificatePrintLayout(
        kind: kind,
        places: places ?? this.places,
        face: face ?? this.face,
        ink: ink ?? this.ink,
        nameUpper: nameUpper ?? this.nameUpper,
      );

  CertificatePrintLayout withPlace(CertificateSlot slot, CertificatePlace p) => copyWith(places: {...places, slot: p});

  factory CertificatePrintLayout.fromJson(Object? v, {CertificateFormKind kind = CertificateFormKind.achievement}) {
    final base = standardFor(kind);
    if (v is! Map || v.isEmpty) return base;
    final saved = v['places'];
    return CertificatePrintLayout(
      kind: kind,
      places: {
        for (final s in kind.slots)
          s: CertificatePlace.fromJson(saved is Map ? saved[s.value] : null, kind.standardPlaces[s]!, qr: s == CertificateSlot.qr),
      },
      face: v['face'] == null ? base.face : CertificateFace.parse(v['face']),
      ink: v['ink'] == null ? base.ink : CertificateInk.parse(v['ink']),
      nameUpper: v['name_upper'] is bool ? v['name_upper'] as bool : base.nameUpper,
    );
  }

  Map<String, dynamic> toJson() => {
        'places': {for (final s in slots) s.value: place(s).toJson()},
        'face': face.value,
        'ink': ink.value,
        'name_upper': nameUpper,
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
    final doc = pw.Document(title: test ? 'Trang thử in ${kind.label.toLowerCase()}' : kind.label, author: 'sovoduong.pages.dev');
    final textFont = PdfTtfFont(doc.document, face == CertificateFace.serif ? fonts.serif : fonts.sans);
    final noteFont = PdfTtfFont(doc.document, fonts.sans);
    final format = landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
    final w = format.width;
    final h = format.height;
    // mm from the top left (moved by the printer offset) → PDF points from the bottom left
    double px(double x) => (x + dx) * _pt;
    double py(double y) => h - (y + dy) * _pt;

    for (final row in test ? [rows.firstOrNull ?? kind.sample] : rows) {
      doc.addPage(pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.zero,
        build: (_) {
          final qr = place(CertificateSlot.qr);
          final link = test ? (row.qrLink ?? kind.sample.qrLink) : row.qrLink;
          return pw.Stack(children: [
            pw.CustomPaint(
              size: PdfPoint(w, h),
              painter: (canvas, _) {
                if (test) _testMarks(canvas, noteFont, w, h, dx, dy, px, py);
                for (final slot in slots.where((s) => s.isText)) {
                  final p = place(slot);
                  if (!p.shown) continue;
                  final text = composeVi(row.text(slot, nameUpper: nameUpper).trim());
                  if (text.isEmpty && !test) continue;
                  var size = p.size;
                  final natural = textFont.stringMetrics(text).advanceWidth * size;
                  final room = p.width * _pt;
                  if (natural > room && natural > 0) size = math.max(size * room / natural, size * 0.6);
                  final width = textFont.stringMetrics(text).advanceWidth * size;
                  final left = p.align.leftOf(px(p.x), width);
                  if (test) {
                    final boxLeft = p.align.leftOf(px(p.x), room);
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
                  const caption = 'Quét để xác nhận';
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
        ..drawString(font, 7.5, composeVi(line), px(18), py(18 + i * 4.2));
    }
  }
}

/// The layout and form picture the federation keeps for one of its own forms.
class CertificateFormSetting {
  final CertificateFormKind kind;
  final CertificatePrintLayout layout;

  /// Picture of the blank form (documents bucket), shown behind the layout and never printed.
  final String? formPath;

  const CertificateFormSetting({required this.kind, required this.layout, this.formPath});

  factory CertificateFormSetting.standard(CertificateFormKind kind) =>
      CertificateFormSetting(kind: kind, layout: CertificatePrintLayout.standardFor(kind));

  factory CertificateFormSetting.fromJson(Map<String, dynamic> j) {
    final kind = CertificateFormKind.parse(j['kind']) ?? CertificateFormKind.belt;
    return CertificateFormSetting(
      kind: kind,
      layout: CertificatePrintLayout.fromJson(j['layout'], kind: kind),
      formPath: j['form_path'] as String?,
    );
  }
}
