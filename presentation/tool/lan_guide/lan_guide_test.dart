// Renders the guide "Nối mạng LAN cho SET": how to wire the tournament's server and the mat
// laptops (router + switch, cables) so that every copy of SET (sportdata Event Technology) shares
// one MySQL database. One 1920 × 1080 PNG per page and a PDF of all pages (A4 landscape).
//
//   cd presentation
//   flutter test tool/lan_guide/lan_guide_test.dart --dart-define=LAN_GUIDE_OUT=<absolute folder>
//
// Without LAN_GUIDE_OUT the test is skipped. Sources: the SET user manual (docs/SET_Software-en.pdf,
// chapters 1–4 and appendix B), the button texts of SET 13 (languages/english.properties in SET.jar)
// and sportdata's knowledge base. The SET and Windows windows here are drawings, not screenshots.
// Windows and terminal colours are plain values: they imitate other programs, not the site.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:pdf/pdf.dart' as pdf;
// ignore: depend_on_referenced_packages
import 'package:pdf/widgets.dart' as pw;
import 'package:ui_kit/ui_kit.dart';

const _out = String.fromEnvironment('LAN_GUIDE_OUT');

/// Pages are laid out at 1600 × 900 and saved at 1.2× (1920 × 1080).
const _page = Size(1600, 900);
const _ratio = 1.2;

// The address plan used on every page.
const _router = '192.168.1.1';
const _server = '192.168.1.10';
const _mask = '255.255.255.0';
const _db = 'giaidau2027';
const _dbUser = 'setuser';
String _mat(int n) => '192.168.1.${20 + n}';

// Colours of the imitated programs.
const _winBlue = Color(0xFF0067C0);
const _winBar = Color(0xFFF3F3F3);
const _termBg = Color(0xFF0C0C0C);
const _termText = Color(0xFFCCCCCC);
const _termOk = Color(0xFF16C60C);
const _termCmd = Color(0xFFF9F1A5);
const _psBg = Color(0xFF012456);

void main() {
  testWidgets('Nối mạng LAN cho SET', (tester) async {
    await _loadFonts();
    debugDisableShadows = false;
    tester.view.devicePixelRatio = _ratio;
    tester.view.physicalSize = _page * _ratio;
    addTearDown(tester.view.reset);

    final dir = Directory(_out)..createSync(recursive: true);
    final pages = _pages();
    final pngs = <Uint8List>[];
    for (var i = 0; i < pages.length; i++) {
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
          key: key,
          child: _Slide(page: i + 1, total: pages.length, spec: pages[i]),
        ),
      ));
      await tester.pump();
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = (await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: _ratio);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return data!.buffer.asUint8List();
      }))!;
      pngs.add(bytes);
      final name = '${(i + 1).toString().padLeft(2, '0')} - ${pages[i].file}.png';
      File('${dir.path}/$name').writeAsBytesSync(bytes);
    }

    final doc = pw.Document(title: 'Nối mạng LAN cho SET');
    for (final png in pngs) {
      doc.addPage(pw.Page(
        pageFormat: pdf.PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(18),
        build: (_) => pw.Center(child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain)),
      ));
    }
    final bytes = (await tester.runAsync(doc.save))!;
    File('${dir.path}/Huong dan noi mang LAN cho SET.pdf').writeAsBytesSync(bytes);
    debugDisableShadows = true;
  }, skip: _out.isEmpty, timeout: const Timeout(Duration(minutes: 5)));
}

Future<void> _loadFonts() async {
  final manifest = (json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>).cast<Map<String, dynamic>>();
  for (final entry in manifest) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

// ------------------------------------------------------------------ text

TextStyle _t(double size, {FontWeight weight = FontWeight.w400, Color color = UIColor.ink, double height = 1.4}) =>
    AppTextStyle.body.copyWith(fontSize: size, fontWeight: weight, color: color, height: height);

/// Text where **…** is bold.
Widget _rich(String text, {double size = 21, Color color = UIColor.textBody, Color strong = UIColor.ink}) {
  final parts = text.split('**');
  return Text.rich(TextSpan(children: [
    for (var i = 0; i < parts.length; i++)
      TextSpan(
        text: parts[i],
        style: i.isOdd ? _t(size, weight: FontWeight.w700, color: strong) : _t(size, color: color),
      ),
  ]));
}

// ------------------------------------------------------------------ page frame

class _Spec {
  final String file;
  final String kicker;
  final String title;
  final IconData icon;
  final String? step;
  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;

  const _Spec({
    required this.file,
    required this.kicker,
    required this.title,
    required this.icon,
    this.step,
    required this.left,
    required this.right,
    this.leftFlex = 5,
    this.rightFlex = 6,
  });
}

class _Slide extends StatelessWidget {
  final int page;
  final int total;
  final _Spec spec;

  const _Slide({required this.page, required this.total, required this.spec});

  @override
  Widget build(BuildContext context) => Material(
        color: UIColor.page,
        child: SizedBox.fromSize(
          size: _page,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              color: UIColor.sidebar,
              padding: const EdgeInsets.fromLTRB(48, 26, 48, 26),
              child: Row(children: [
                Container(
                  width: 78,
                  height: 78,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: UIColor.red, shape: BoxShape.circle),
                  child: spec.step == null
                      ? Icon(spec.icon, color: UIColor.white, size: 40)
                      : Text(spec.step!, style: _t(36, weight: FontWeight.w800, color: UIColor.white, height: 1)),
                ),
                const SizedBox(width: 26),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(spec.kicker.toUpperCase(),
                        style: _t(17, weight: FontWeight.w700, color: UIColor.brandRing, height: 1.2).copyWith(letterSpacing: 1.6)),
                    const SizedBox(height: 6),
                    Text(spec.title, style: _t(38, weight: FontWeight.w800, color: UIColor.white, height: 1.15)),
                  ]),
                ),
                Icon(spec.icon, color: UIColor.sidebarLabel, size: 54),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(48, 34, 48, 14),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: spec.leftFlex, child: spec.left),
                  if (spec.rightFlex > 0) ...[
                    const SizedBox(width: 40),
                    Expanded(flex: spec.rightFlex, child: spec.right),
                  ],
                ]),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(48, 10, 48, 14),
              child: Row(children: [
                Expanded(
                  child: Text('Hướng dẫn nối mạng LAN cho phần mềm SET (sportdata) · máy chủ và máy ở thảm',
                      style: _t(15, color: UIColor.textMuted)),
                ),
                Text('Trang $page/$total', style: _t(15, weight: FontWeight.w700, color: UIColor.textMuted)),
              ]),
            ),
          ]),
        ),
      );
}

// ------------------------------------------------------------------ building blocks

/// Numbered instructions; **…** is bold.
class _Steps extends StatelessWidget {
  final List<String> items;
  final double size;

  const _Steps(this.items, {this.size = 21});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 36,
                height: 36,
                margin: const EdgeInsets.only(right: 16, top: 1),
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: UIColor.ink, shape: BoxShape.circle),
                child: Text('${i + 1}', style: _t(18, weight: FontWeight.w800, color: UIColor.white, height: 1)),
              ),
              Expanded(child: _rich(items[i], size: size)),
            ]),
          ),
      ]);
}

/// Bullets with a tick or another icon.
class _Checks extends StatelessWidget {
  final List<String> items;
  final IconData icon;
  final Color color;
  static const size = 20.0;

  const _Checks(this.items, {this.icon = Icons.check_circle_rounded, this.color = UIColor.success});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 11),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(right: 12, top: 2), child: Icon(icon, color: color, size: size + 6)),
              Expanded(child: _rich(item, size: size)),
            ]),
          ),
      ]);
}

class _Note extends StatelessWidget {
  final String text;
  final bool warning;
  final double size;

  const _Note(this.text, {this.warning = false, this.size = 18});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        decoration: BoxDecoration(
          color: warning ? UIColor.redSoft : UIColor.successSoft,
          border: Border.all(color: warning ? UIColor.redLine : UIColor.pillText.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(warning ? Icons.warning_amber_rounded : Icons.lightbulb_outline_rounded,
              color: warning ? UIColor.redText : UIColor.success, size: size + 8),
          const SizedBox(width: 12),
          Expanded(child: _rich(text, size: size, color: warning ? UIColor.redText : UIColor.success, strong: warning ? UIColor.redDark : UIColor.success)),
        ]),
      );
}

/// Caption under a drawn window.
Widget _drawn([String text = 'Ảnh minh họa, giao diện thật có thể khác một chút.']) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(text, textAlign: TextAlign.center, style: _t(15, color: UIColor.textMuted).copyWith(fontStyle: FontStyle.italic)),
    );

/// A Windows-like window.
class _Window extends StatelessWidget {
  final String title;
  final Widget child;
  final IconData icon;

  const _Window({required this.title, required this.child, this.icon = Icons.settings_ethernet_rounded});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: UIColor.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: UIColor.fieldLine),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 10))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            color: _winBar,
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(children: [
              Icon(icon, size: 20, color: _winBlue),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: _t(16, color: UIColor.ink), overflow: TextOverflow.ellipsis)),
              const Icon(Icons.close_rounded, size: 20, color: UIColor.textMuted),
            ]),
          ),
          Padding(padding: const EdgeInsets.all(20), child: child),
        ]),
      );
}

class _Radio extends StatelessWidget {
  final String label;
  final bool on;
  final bool mark;

  const _Radio(this.label, {this.on = false, this.mark = false});

  @override
  Widget build(BuildContext context) => _Marked(
        mark: mark,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                size: 22, color: on ? _winBlue : UIColor.iconMuted),
            const SizedBox(width: 10),
            Flexible(child: Text(label, style: _t(17, color: UIColor.ink, weight: on ? FontWeight.w600 : FontWeight.w400))),
          ]),
        ),
      );
}

class _Tick extends StatelessWidget {
  final String label;
  final bool on;
  final bool mark;

  const _Tick(this.label, {this.on = true, this.mark = false});

  @override
  Widget build(BuildContext context) => _Marked(
        mark: mark,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Icon(on ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 22, color: on ? _winBlue : UIColor.iconMuted),
            const SizedBox(width: 10),
            Flexible(child: Text(label, style: _t(17, color: UIColor.ink))),
          ]),
        ),
      );
}

class _Field extends StatelessWidget {
  final String label;
  final String value;
  final double labelWidth;
  final bool mark;

  const _Field(this.label, this.value, {this.labelWidth = 170, this.mark = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          SizedBox(width: labelWidth, child: Text(label, style: _t(17, color: UIColor.ink))),
          Expanded(
            child: _Marked(
              mark: mark,
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(border: Border.all(color: UIColor.fieldLine), borderRadius: BorderRadius.circular(5)),
                child: Text(value, style: _t(18, weight: FontWeight.w600, color: UIColor.ink)),
              ),
            ),
          ),
        ]),
      );
}

class _Btn extends StatelessWidget {
  final String label;
  final bool mark;
  final bool primary;
  final String? badge;

  const _Btn(this.label, {this.mark = false, this.primary = false, this.badge});

  @override
  Widget build(BuildContext context) => _Marked(
        mark: mark,
        badge: badge,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: primary ? _winBlue : _winBar,
            border: Border.all(color: primary ? _winBlue : UIColor.fieldLine),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(label, style: _t(16, weight: FontWeight.w600, color: primary ? UIColor.white : UIColor.ink)),
        ),
      );
}

/// A red frame (and an optional numbered badge) around what to click or fill in.
class _Marked extends StatelessWidget {
  final Widget child;
  final bool mark;
  final String? badge;

  const _Marked({required this.child, this.mark = false, this.badge});

  @override
  Widget build(BuildContext context) {
    if (!mark) return child;
    return Stack(clipBehavior: Clip.none, children: [
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(border: Border.all(color: UIColor.red, width: 3), borderRadius: BorderRadius.circular(8)),
        child: child,
      ),
      if (badge != null)
        Positioned(
          right: -12,
          top: -14,
          child: Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: UIColor.red, shape: BoxShape.circle),
            child: Text(badge!, style: _t(15, weight: FontWeight.w800, color: UIColor.white, height: 1)),
          ),
        ),
    ]);
  }
}

/// A console window: Command Prompt (black) or PowerShell (blue).
class _Console extends StatelessWidget {
  final String title;
  final List<(String, Color)> lines;
  final bool powershell;

  const _Console({required this.title, required this.lines, this.powershell = false});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: powershell ? _psBg : _termBg,
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 10))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Container(
            color: _winBar,
            padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
            child: Row(children: [
              Icon(Icons.terminal_rounded, size: 20, color: powershell ? _winBlue : UIColor.ink),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: _t(16, color: UIColor.ink))),
              const Icon(Icons.close_rounded, size: 20, color: UIColor.textMuted),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Each line stays on one line (shrunk to fit), so a command is never split.
              for (final (text, color) in lines)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(text, maxLines: 1, softWrap: false, style: _t(17, color: color, height: 1.45)),
                ),
            ]),
          ),
        ]),
      );
}

// ------------------------------------------------------------------ network drawing

class _Box {
  final Rect rect;
  final IconData icon;
  final String title;
  final String? line1;
  final String? line2;
  final Color color;
  final bool small;

  const _Box(this.rect, this.icon, this.title, {this.line1, this.line2, this.color = UIColor.ink, this.small = false});
}

class _Diagram extends StatelessWidget {
  final double width;
  final double height;
  const _Diagram({this.width = 820, this.height = 600});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) => _draw(c.maxWidth < width ? c.maxWidth : width, height));

  Widget _draw(double w, double h) {
    final router = _Box(Rect.fromCenter(center: Offset(w * 0.5, 60), width: 250, height: 116), Icons.router_rounded, 'Router của giải',
        line1: _router, line2: 'không cần Internet', color: UIColor.attendExcused);
    final tablet = _Box(Rect.fromCenter(center: Offset(w * 0.88, 60), width: 170, height: 116), Icons.tablet_android_rounded,
        'Máy tính bảng', line1: 'chấm Kata', line2: 'Wi-Fi', color: UIColor.warning, small: true);
    final sw = _Box(Rect.fromCenter(center: Offset(w * 0.5, 214), width: 280, height: 94), Icons.hub_rounded, 'Switch (bộ chia mạng)',
        line1: 'cắm dây LAN', color: UIColor.iconFg);
    final row = h * 0.62;
    final xs = [for (var i = 0; i < 5; i++) w * (0.1 + 0.2 * i)];
    final devices = [
      _Box(Rect.fromCenter(center: Offset(xs[0], row), width: 152, height: 140), Icons.dns_rounded, 'MÁY CHỦ',
          line1: _server, line2: 'MySQL + SET', color: UIColor.red),
      for (var m = 1; m <= 4; m++)
        _Box(Rect.fromCenter(center: Offset(xs[m], row), width: 152, height: 140), Icons.laptop_windows_rounded, 'Thảm $m',
            line1: _mat(m), line2: 'SET', color: UIColor.ink),
    ];
    final screens = [
      for (var m = 1; m <= 4; m++)
          _Box(Rect.fromCenter(center: Offset(xs[m], h - 44), width: 140, height: 76), Icons.tv_rounded, 'Màn hình phụ',
              line1: 'cắm HDMI', color: UIColor.textMuted, small: true),
    ];
    return SizedBox(
      width: w,
      height: h,
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _Wires(router: router, tablet: tablet, sw: sw, devices: devices, screens: screens))),
        for (final b in [router, tablet, sw, ...devices, ...screens])
          Positioned.fromRect(rect: b.rect, child: _DeviceCard(b)),
      ]),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  final _Box box;

  const _DeviceCard(this.box);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: UIColor.white,
          border: Border.all(color: box.color, width: box.small ? 1.5 : 2.5),
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 10, offset: Offset(0, 4))],
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(box.icon, color: box.color, size: box.small ? 24 : 34),
          Text(box.title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _t(box.small ? 14 : 17, weight: FontWeight.w800, color: box.color, height: 1.25)),
          if (box.line1 != null)
            Text(box.line1!, maxLines: 1, style: _t(box.small ? 13 : 16, weight: FontWeight.w700, color: UIColor.ink, height: 1.25)),
          if (box.line2 != null) Text(box.line2!, maxLines: 1, style: _t(13, color: UIColor.textMuted, height: 1.25)),
        ]),
      );
}

/// One mat: the laptop on a cable to the switch, its second screen on HDMI, the Kata judges' tablets on Wi-Fi.
class _MatDiagram extends StatelessWidget {
  const _MatDiagram();

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        const h = 450.0;
        final router = _Box(Rect.fromCenter(center: Offset(w * 0.14, 62), width: 200, height: 116), Icons.router_rounded, 'Router',
            line1: _router, line2: 'phát Wi-Fi', color: UIColor.attendExcused);
        final sw = _Box(Rect.fromCenter(center: Offset(w * 0.14, 228), width: 200, height: 94), Icons.hub_rounded, 'Switch',
            line1: 'dây về máy chủ', color: UIColor.iconFg);
        final laptop = _Box(Rect.fromCenter(center: Offset(w * 0.5, 228), width: 200, height: 140), Icons.laptop_windows_rounded,
            'Laptop Thảm 1', line1: _mat(1), line2: 'SET + bảng điểm');
        final screen = _Box(Rect.fromCenter(center: Offset(w * 0.86, 228), width: 200, height: 116), Icons.tv_rounded, 'Màn hình phụ',
            line1: 'Extend, Full Screen', color: UIColor.textMuted);
        final tablets = [
          for (var i = 0; i < 5; i++)
            _Box(Rect.fromCenter(center: Offset(w * (0.3 + 0.14 * i), h - 50), width: 112, height: 96), Icons.tablet_android_rounded,
                'Giám định ${i + 1}', line1: 'Wi-Fi', color: UIColor.warning, small: true),
        ];
        return SizedBox(
          width: w,
          height: h,
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _MatWires(router: router, sw: sw, laptop: laptop, screen: screen, tablets: tablets))),
            for (final b in [router, sw, laptop, screen, ...tablets]) Positioned.fromRect(rect: b.rect, child: _DeviceCard(b)),
          ]),
        );
      });
}

class _MatWires extends CustomPainter {
  final _Box router;
  final _Box sw;
  final _Box laptop;
  final _Box screen;
  final List<_Box> tablets;

  _MatWires({required this.router, required this.sw, required this.laptop, required this.screen, required this.tablets});

  @override
  void paint(Canvas canvas, Size size) {
    final cable = Paint()
      ..color = UIColor.attendExcused
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final hdmi = Paint()
      ..color = UIColor.iconMuted
      ..strokeWidth = 4;
    final wifi = Paint()
      ..color = UIColor.warning
      ..strokeWidth = 3;
    canvas.drawLine(router.rect.bottomCenter, sw.rect.topCenter, cable);
    canvas.drawLine(sw.rect.centerRight, laptop.rect.centerLeft, cable);
    canvas.drawLine(laptop.rect.centerRight, screen.rect.centerLeft, hdmi);
    // Wi-Fi: a dashed run from the router down the left, then along the tablets.
    final busY = tablets.first.rect.top - 26;
    final points = [router.rect.centerRight, Offset(w0(router), router.rect.center.dy), Offset(w0(router), busY), Offset(tablets.last.rect.center.dx, busY)];
    for (var i = 0; i + 1 < points.length; i++) {
      _dash(canvas, points[i], points[i + 1], wifi);
    }
    for (final t in tablets) {
      _dash(canvas, Offset(t.rect.center.dx, busY), t.rect.topCenter, wifi);
    }
    void label(String text, Color color, Offset at) {
      final p = TextPainter(text: TextSpan(text: text, style: _t(15, weight: FontWeight.w700, color: color)), textDirection: TextDirection.ltr)
        ..layout();
      p.paint(canvas, at - Offset(p.width / 2, p.height));
    }

    label('dây LAN', UIColor.attendExcused, Offset((w0(router) + laptop.rect.left) / 2 + 2, sw.rect.center.dy + 30));
    label('HDMI', UIColor.textMuted, Offset((laptop.rect.right + screen.rect.left) / 2, laptop.rect.center.dy - 6));
    label('Wi-Fi', UIColor.warning, Offset((w0(router) + tablets.last.rect.center.dx) / 2, busY - 4));
  }

  double w0(_Box router) => router.rect.right + 16;

  static void _dash(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 10.0;
    final len = (b - a).distance;
    for (var t = 0.0; t < len; t += dash * 2) {
      canvas.drawLine(Offset.lerp(a, b, t / len)!, Offset.lerp(a, b, ((t + dash) / len).clamp(0, 1))!, paint);
    }
  }

  @override
  bool shouldRepaint(_MatWires old) => false;
}

class _Wires extends CustomPainter {
  final _Box router;
  final _Box tablet;
  final _Box sw;
  final List<_Box> devices;
  final List<_Box> screens;

  _Wires({required this.router, required this.tablet, required this.sw, required this.devices, required this.screens});

  @override
  void paint(Canvas canvas, Size size) {
    final cable = Paint()
      ..color = UIColor.attendExcused
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final hdmi = Paint()
      ..color = UIColor.iconMuted
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    canvas.drawLine(router.rect.bottomCenter, sw.rect.topCenter, cable);
    final busY = (sw.rect.bottom + devices.first.rect.top) / 2;
    canvas.drawLine(sw.rect.bottomCenter, Offset(sw.rect.center.dx, busY), cable);
    canvas.drawLine(Offset(devices.first.rect.center.dx, busY), Offset(devices.last.rect.center.dx, busY), cable);
    for (final d in devices) {
      canvas.drawLine(Offset(d.rect.center.dx, busY), d.rect.topCenter, cable);
    }
    for (final s in screens) {
      final d = devices.firstWhere((d) => (d.rect.center.dx - s.rect.center.dx).abs() < 1);
      canvas.drawLine(d.rect.bottomCenter, s.rect.topCenter, hdmi);
    }
    // Wi-Fi: dashed line from the router to the tablet.
    final wifi = Paint()
      ..color = UIColor.warning
      ..strokeWidth = 3;
    final a = router.rect.centerRight, b = tablet.rect.centerLeft;
    const dash = 10.0;
    final len = (b - a).distance;
    for (var t = 0.0; t < len; t += dash * 2) {
      canvas.drawLine(Offset.lerp(a, b, t / len)!, Offset.lerp(a, b, ((t + dash) / len).clamp(0, 1))!, wifi);
    }
    final label = TextPainter(
      text: TextSpan(text: 'Wi-Fi', style: _t(14, weight: FontWeight.w700, color: UIColor.warning)),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset((a.dx + b.dx) / 2 - label.width / 2, a.dy - 24));
    final lan = TextPainter(
      text: TextSpan(text: 'dây LAN', style: _t(14, weight: FontWeight.w700, color: UIColor.attendExcused)),
      textDirection: TextDirection.ltr,
    )..layout();
    lan.paint(canvas, Offset(router.rect.center.dx + 10, (router.rect.bottom + sw.rect.top) / 2 - lan.height / 2));
  }

  @override
  bool shouldRepaint(_Wires old) => false;
}

// ------------------------------------------------------------------ table

class _Table extends StatelessWidget {
  final List<String> head;
  final List<List<String>> rows;
  final List<int> flex;
  final double size;

  const _Table({required this.head, required this.rows, required this.flex, this.size = 18});

  @override
  Widget build(BuildContext context) {
    Widget row(List<String> cells, {bool header = false, bool odd = false}) => Container(
          color: header ? UIColor.ink : (odd ? UIColor.surfaceSoft : UIColor.white),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < cells.length; i++)
              Expanded(
                flex: flex[i],
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: header
                      ? Text(cells[i], style: _t(size - 1, weight: FontWeight.w700, color: UIColor.white))
                      : _rich(cells[i], size: size),
                ),
              ),
          ]),
        );
    return Container(
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        row(head, header: true),
        for (var i = 0; i < rows.length; i++) row(rows[i], odd: i.isOdd),
      ]),
    );
  }
}

// ------------------------------------------------------------------ SET window

Widget _setWindow({required bool server}) => _Window(
      title: 'SET – Database Connection Settings',
      icon: Icons.storage_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const _Radio('Use integrated database'),
        const _Radio('Use local / network database', on: true, mark: true),
        const _Radio('Use SET-Online database'),
        const SizedBox(height: 10),
        _Field('Database', _db, labelWidth: 150, mark: server),
        _Field('Server', server ? 'localhost' : _server, labelWidth: 150, mark: !server),
        const _Field('Port', '3306', labelWidth: 150),
        _Field('DB-Username', server ? 'root' : _dbUser, labelWidth: 150, mark: !server),
        const _Field('DB-Password', '••••••••', labelWidth: 150),
        const SizedBox(height: 14),
        Wrap(spacing: 12, runSpacing: 14, children: [
          if (server) const _Btn('Import Database-Backup from SQL file', mark: true, badge: 'A'),
          if (server) const _Btn('Create DB User for remote access', mark: true, badge: 'B'),
          _Btn('Test connection', mark: true, badge: server ? 'C' : '1'),
          _Btn('Connect', primary: true, mark: true, badge: server ? 'D' : '2'),
        ]),
      ]),
    );

// ------------------------------------------------------------------ pages

List<_Spec> _pages() => [
      // 1 — cover and overview
      _Spec(
        file: 'Tong quan',
        kicker: 'Hướng dẫn kỹ thuật cho ban tổ chức',
        title: 'Nối mạng LAN cho SET: máy chủ và máy ở thảm',
        icon: Icons.lan_rounded,
        leftFlex: 4,
        rightFlex: 6,
        left: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _rich('Mọi máy chạy SET đọc và ghi **một cơ sở dữ liệu chung (MySQL)** đặt trên **máy chủ**. '
              'Thảm nào nhập kết quả thì máy chủ và các thảm khác thấy ngay.', size: 22),
          const SizedBox(height: 22),
          const _Checks([
            'Mạng riêng của giải: **router + switch + dây LAN**, không cần Internet.',
            'Máy chủ: **IP cố định**, cài **MySQL**, mở cổng **3306**.',
            'Máy ở thảm: mở SET, nhập **IP máy chủ**.',
            'Màn hình phụ cắm **HDMI** vào laptop ở thảm, không đi qua mạng.',
            'Máy tính bảng chấm Kata nối **Wi-Fi** của router.',
          ]),
          const SizedBox(height: 10),
          const _Note('Cần giấy phép **SET Network**. Bản Demo hoặc giấy phép Local chỉ chạy CSDL tích hợp trên một máy, không nối mạng được.',
              warning: true),
        ]),
        right: const _Diagram(width: 860, height: 640),
      ),

      // 2 — address plan
      _Spec(
        file: 'Bang dia chi IP',
        kicker: 'Trước khi bắt đầu',
        title: 'Bảng địa chỉ IP dùng trong hướng dẫn này',
        icon: Icons.pin_rounded,
        leftFlex: 6,
        rightFlex: 5,
        left: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Table(
            head: const ['Thiết bị', 'Địa chỉ IP', 'Ghi chú'],
            flex: const [4, 4, 6],
            rows: [
              ['**Router**', _router, 'Cổng mặc định (gateway) của cả mạng'],
              ['**Máy chủ**', '**$_server**', 'IP cố định, chạy MySQL + SET'],
              for (var m = 1; m <= 4; m++) ['**Thảm $m**', _mat(m), 'Laptop của thảm $m'],
              ['Máy tính bảng', 'Tự động', 'Nối Wi-Fi của router'],
              ['Subnet mask', _mask, 'Giống nhau trên mọi máy'],
            ],
          ),
        ]),
        right: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _rich('**Router của bạn dùng dải khác?**', size: 22),
          const SizedBox(height: 10),
          const _Steps([
            'Cắm dây máy chủ vào switch, mở **Command Prompt** (Windows + R, gõ **cmd**).',
            'Gõ **ipconfig**, xem dòng **Default Gateway**, VD 192.168.**0**.1.',
            'Giữ 3 số đầu của gateway, chỉ đổi số cuối: máy chủ **…10**, thảm **…21, …22, …23, …24**.',
          ], size: 20),
          const SizedBox(height: 8),
          const _Note('Trước khi đặt, gõ **ping 192.168.1.10**: nếu có máy trả lời thì số đó đã có người dùng, chọn số khác (VD …11).'),
          const SizedBox(height: 14),
          const _Note('In trang này, dán ở bàn kỹ thuật và ghi tên từng laptop theo thảm.'),
        ]),
      ),

      // 3 — equipment
      _Spec(
        file: 'Chuan bi thiet bi',
        kicker: 'Trước khi bắt đầu',
        title: 'Chuẩn bị thiết bị và phần mềm',
        icon: Icons.inventory_2_rounded,
        left: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _rich('**Thiết bị mạng**', size: 23),
          const SizedBox(height: 12),
          const _Checks([
            '**1 router** (Wi-Fi càng tốt, cho máy tính bảng chấm Kata).',
            '**1 switch** gigabit, đủ cổng cho máy chủ + mỗi thảm 1 máy, còn dư 2 cổng.',
            '**Dây LAN** Cat5e/Cat6 đủ dài từ bàn kỹ thuật tới từng thảm, thêm 2 dây dự phòng.',
            '**Ổ điện** riêng cho router, switch và máy chủ; nên có **UPS** cho máy chủ.',
            'Laptop không có cổng LAN: chuẩn bị **bộ chuyển USB sang LAN**.',
          ]),
        ]),
        right: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _rich('**Phần mềm**', size: 23),
          const SizedBox(height: 12),
          const _Checks([
            'Mọi máy cài **cùng một phiên bản SET** (VD 13.0.0.2), mở bằng **Start-SET.exe**.',
            'Máy chủ: bộ cài **MySQL Server** (bản 5 trở lên), lấy ở mục Downloads của SET hoặc mysql.com.',
            'Giấy phép **SET Network** đã nhập trên các máy.',
            'File **set-mysql-empty.sql** (thư mục **database** trong thư mục cài SET) hoặc file backup giải.',
            'Mật khẩu **root** của MySQL và mật khẩu **$_dbUser**: ghi ra giấy, giữ ở bàn kỹ thuật.',
          ]),
          const SizedBox(height: 6),
          const _Note('Lắp và thử toàn bộ **từ hôm trước ngày thi đấu**, không để tới sáng ngày khai mạc.', warning: true),
        ]),
      ),

      // 4 — cables
      _Spec(
        file: 'Buoc 1 - Cam day',
        step: '1',
        kicker: 'Bước 1',
        title: 'Cắm dây: router > switch > từng máy',
        icon: Icons.cable_rounded,
        leftFlex: 4,
        rightFlex: 6,
        left: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Steps([
            'Cắm 1 dây từ cổng **LAN** (cổng vàng, không phải cổng WAN/Internet) của **router** sang **switch**.',
            'Cắm dây từ **switch** tới **máy chủ** và tới **laptop của từng thảm**.',
            'Bật router, switch, rồi mới bật các máy.',
            'Đèn cổng trên switch và cạnh cổng LAN của laptop phải **sáng / nhấp nháy**.',
            'Trên laptop đã cắm dây: **tắt Wi-Fi** để máy chỉ dùng mạng dây.',
          ]),
          const _Note('Đi dây sát mép thảm, dán băng keo cố định để VĐV, trọng tài không vấp.'),
        ]),
        right: const _Diagram(width: 860, height: 620),
      ),

      // 5 — static IP on the server
      _Spec(
        file: 'Buoc 2 - IP may chu',
        step: '2',
        kicker: 'Bước 2 · trên máy chủ',
        title: 'Đặt IP cố định cho máy chủ',
        icon: Icons.dns_rounded,
        left: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Steps([
            'Nhấn **Windows + R**, gõ **ncpa.cpl**, nhấn Enter.',
            'Chuột phải **Ethernet** (mạng dây) > **Properties**.',
            'Bấm đúp **Internet Protocol Version 4 (TCP/IPv4)**.',
            'Chọn **Use the following IP address** và điền như hình bên.',
            'Bấm **OK**, rồi **Close**.',
          ]),
          _Note('Windows tiếng Việt: **Thuộc tính** = Properties, **Sử dụng địa chỉ IP sau** = Use the following IP address.'),
        ]),
        right: Column(children: [
          _Window(
            title: 'Internet Protocol Version 4 (TCP/IPv4) Properties',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              const _Radio('Obtain an IP address automatically'),
              const _Radio('Use the following IP address:', on: true, mark: true),
              const SizedBox(height: 6),
              const _Field('IP address:', _server, labelWidth: 230, mark: true),
              const _Field('Subnet mask:', _mask, labelWidth: 230),
              const _Field('Default gateway:', _router, labelWidth: 230),
              const SizedBox(height: 10),
              const _Radio('Use the following DNS server addresses:', on: true),
              const _Field('Preferred DNS server:', _router, labelWidth: 230),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: const [
                _Btn('OK', primary: true, mark: true),
                SizedBox(width: 12),
                _Btn('Cancel'),
              ]),
            ]),
          ),
          _drawn(),
        ]),
      ),

      // 6 — mat laptops
      _Spec(
        file: 'Buoc 3 - IP may tham',
        step: '3',
        kicker: 'Bước 3 · trên từng laptop ở thảm',
        title: 'Đặt IP cho máy ở thảm và chọn mạng Private',
        icon: Icons.laptop_windows_rounded,
        left: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Steps([
            'Làm như bước 2 nhưng điền IP theo thảm: Thảm 1 **${_mat(1)}**, Thảm 2 **${_mat(2)}**, Thảm 3 **${_mat(3)}**…',
            'Subnet mask **$_mask**, Default gateway **$_router**.',
            'Mở **Settings > Network & internet > Ethernet**.',
            'Ở **Network profile type** chọn **Private network** (làm trên cả máy chủ).',
          ]),
          const _Note('Có thể để IP **tự động** (Obtain automatically) nếu router cấp IP. Đặt cố định giúp biết ngay máy nào là thảm nào khi xử lý sự cố.'),
        ]),
        right: Column(children: [
          _Window(
            title: 'Settings > Network & internet > Ethernet',
            icon: Icons.settings_rounded,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text('Network profile type', style: _t(19, weight: FontWeight.w700)),
              const SizedBox(height: 8),
              const _Radio('Public network (Recommended)'),
              const _Radio('Private network', on: true, mark: true),
              const SizedBox(height: 18),
              Text('IP assignment', style: _t(19, weight: FontWeight.w700)),
              const SizedBox(height: 8),
              _Field('IPv4 address:', _mat(1), labelWidth: 200, mark: true),
              const _Field('Subnet mask:', _mask, labelWidth: 200),
              const _Field('Gateway:', _router, labelWidth: 200),
            ]),
          ),
          _drawn('Ảnh minh họa (Windows 11). Windows 10: Network & Internet > Ethernet > bấm vào tên mạng.'),
        ]),
      ),

      // 7 — MySQL
      _Spec(
        file: 'Buoc 4 - Cai MySQL',
        step: '4',
        kicker: 'Bước 4 · chỉ trên máy chủ',
        title: 'Cài MySQL Server trên máy chủ',
        icon: Icons.storage_rounded,
        left: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Steps([
            'Chạy bộ cài **MySQL Server**, chọn cài **Server only**.',
            'Trang **Type and Networking**: bật **TCP/IP**, **Port 3306**, tick **Open Windows Firewall ports for network access**.',
            'Trang **Accounts and Roles**: đặt **mật khẩu root**, ghi ra giấy.',
            'Trang **Windows Service**: tick **Configure MySQL Server as a Windows Service** và **Start the MySQL Server at System Startup**.',
            'Bấm **Execute** > **Finish**.',
          ], size: 20),
          _Note('MySQL chạy ngầm như một dịch vụ Windows, tự bật mỗi khi mở máy chủ. Không cần mở cửa sổ nào của MySQL khi thi đấu.'),
        ]),
        right: Column(children: [
          _Window(
            title: 'MySQL Installer – Type and Networking',
            icon: Icons.storage_rounded,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              const _Field('Config Type:', 'Development Computer', labelWidth: 190),
              const SizedBox(height: 8),
              Text('Connectivity', style: _t(18, weight: FontWeight.w700)),
              const _Tick('TCP/IP', mark: true),
              const _Field('Port:', '3306', labelWidth: 190, mark: true),
              const _Tick('Open Windows Firewall ports for network access', mark: true),
              const _Tick('Named Pipe', on: false),
              const _Tick('Shared Memory', on: false),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: const [
                _Btn('< Back'),
                SizedBox(width: 12),
                _Btn('Next >', primary: true),
              ]),
            ]),
          ),
          _drawn('Ảnh minh họa theo bộ cài MySQL 8. Bộ cài bản cũ (MySQL 5) có các mục tương tự: Enable TCP/IP Networking, Port 3306, Install As Windows Service.'),
        ]),
      ),

      // 8 — firewall
      _Spec(
        file: 'Buoc 5 - Mo cong 3306',
        step: '5',
        kicker: 'Bước 5 · chỉ trên máy chủ',
        title: 'Mở cổng 3306 trên tường lửa máy chủ',
        icon: Icons.security_rounded,
        left: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _rich('Nếu ở bước 4 đã tick **Open Windows Firewall ports…** thì kiểm tra lại cho chắc:', size: 21),
          const SizedBox(height: 14),
          const _Steps([
            'Chuột phải nút **Start** > **Terminal (Admin)** hoặc **Windows PowerShell (Admin)**.',
            'Gõ lệnh như hình bên (một dòng), nhấn Enter.',
            'Thấy **Enabled : True** và **Action : Allow** là xong.',
          ]),
          _rich('**Cách bằng chuột:** Windows + R > **wf.msc** > **Inbound Rules** > **New Rule…** > **Port** > **TCP**, **3306** > **Allow the connection** > tick cả 3 ô > đặt tên **SET MySQL 3306**.',
              size: 19),
        ]),
        right: Column(children: [
          const _Console(
            title: 'Administrator: Windows PowerShell',
            powershell: true,
            lines: [
              ('PS C:\\> New-NetFirewallRule -DisplayName "SET MySQL 3306" -Direction Inbound -Protocol TCP -LocalPort 3306 -Action Allow', _termCmd),
              ('', _termText),
              ('DisplayName   : SET MySQL 3306', UIColor.white),
              ('Enabled       : True', _termOk),
              ('Direction     : Inbound', UIColor.white),
              ('Action        : Allow', _termOk),
            ],
          ),
          const SizedBox(height: 18),
          const _Note('Đừng tắt hẳn tường lửa máy chủ: chỉ mở đúng cổng 3306 là đủ cho SET.'),
          _drawn(),
        ]),
      ),

      // 9 — database on the server
      _Spec(
        file: 'Buoc 6 - Tao CSDL tren may chu',
        step: '6',
        kicker: 'Bước 6 · SET trên máy chủ',
        title: 'Tạo cơ sở dữ liệu của giải trong SET',
        icon: Icons.add_box_rounded,
        left: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Steps([
            'Mở **Start-SET.exe**. Ở cửa sổ **Database Connection Settings** chọn **Use local / network database**.',
            'Điền **Database** là tên mới (VD **$_db**), **Server localhost**, **Port 3306**, **DB-Username root**, mật khẩu root.',
            '**(A)** Bấm **Import Database-Backup from SQL file**, chọn **database\\set-mysql-empty.sql** (hoặc file backup giải).',
            '**(B)** Bấm **Create DB User for remote access**: tạo tài khoản **$_dbUser** và mật khẩu cho các thảm.',
            '**(C)** **Test connection**, **(D)** **Connect**, rồi đăng nhập SET.',
          ], size: 19),
          _Note('Lần đầu đăng nhập bằng **administrator / set** (mặc định trong sổ tay SET), rồi đổi mật khẩu ngay ở **Settings > User / Password**.',
              warning: true, size: 17),
        ]),
        right: Column(children: [_setWindow(server: true), _drawn()]),
      ),

      // 10 — check from the mats
      _Spec(
        file: 'Buoc 7 - Kiem tra ket noi',
        step: '7',
        kicker: 'Bước 7 · trên từng laptop ở thảm',
        title: 'Kiểm tra máy thảm thấy máy chủ',
        icon: Icons.network_check_rounded,
        left: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Steps([
            'Mở **Command Prompt**, gõ **ping $_server**.',
            'Phải thấy **Reply from $_server** và **time<1ms** (hoặc 1–2 ms). Thấy **Request timed out** là chưa thông mạng.',
            'Mở **PowerShell**, gõ **Test-NetConnection $_server -Port 3306**.',
            'Phải thấy **TcpTestSucceeded : True**. Nếu False: xem trang **Xử lý sự cố**.',
          ]),
          _Note('Ping được nhưng cổng 3306 báo False: thường do **tường lửa máy chủ** (bước 5) hoặc **MySQL chưa chạy**.'),
        ]),
        right: Column(children: const [
          _Console(title: 'Command Prompt', lines: [
            ('C:\\> ping $_server', _termCmd),
            ('Reply from $_server: bytes=32 time<1ms TTL=128', _termOk),
            ('Reply from $_server: bytes=32 time<1ms TTL=128', _termOk),
            ('Reply from $_server: bytes=32 time<1ms TTL=128', _termOk),
            ('Reply from $_server: bytes=32 time<1ms TTL=128', _termOk),
          ]),
          SizedBox(height: 22),
          _Console(title: 'Windows PowerShell', powershell: true, lines: [
            ('PS C:\\> Test-NetConnection $_server -Port 3306', _termCmd),
            ('ComputerName     : $_server', UIColor.white),
            ('RemotePort       : 3306', UIColor.white),
            ('TcpTestSucceeded : True', _termOk),
          ]),
        ]),
      ),

      // 11 — SET on the mats
      _Spec(
        file: 'Buoc 8 - Ket noi SET o tham',
        step: '8',
        kicker: 'Bước 8 · SET trên từng laptop ở thảm',
        title: 'Nối SET ở thảm vào máy chủ',
        icon: Icons.sports_martial_arts_rounded,
        left: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Steps([
            'Mở **Start-SET.exe**, chọn **Use local / network database**.',
            'Điền **Database $_db** (đúng tên ở bước 6), **Server $_server** (IP máy chủ), **Port 3306**.',
            '**DB-Username $_dbUser** và mật khẩu đã tạo ở bước 6.',
            '**(1)** **Test connection**, **(2)** **Connect**, đăng nhập bằng tài khoản SET của thảm.',
            'Chọn **TATAMI Mode** và đúng số thảm, mở bảng thi đấu của thảm đó.',
          ], size: 20),
          _Note('Kết quả nhập ở thảm được ghi thẳng vào máy chủ. Máy khác bấm **Refresh** để thấy ngay.'),
        ]),
        right: Column(children: [_setWindow(server: false), _drawn()]),
      ),

      // 12 — second screens and tablets
      _Spec(
        file: 'Buoc 9 - Man hinh phu va may tinh bang',
        step: '9',
        kicker: 'Bước 9 · tại từng thảm',
        title: 'Màn hình phụ và máy tính bảng chấm Kata',
        icon: Icons.tv_rounded,
        left: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _rich('**Màn hình phụ (bảng điểm cho khán giả)**', size: 22),
          const SizedBox(height: 10),
          const _Steps([
            'Cắm TV / máy chiếu vào laptop của thảm bằng **HDMI**.',
            'Nhấn **Windows + P**, chọn **Extend** (Mở rộng).',
            'Kéo cửa sổ bảng điểm sang màn hình phụ, chọn **Full Screen Mode**.',
          ], size: 20),
          _rich('**Máy tính bảng chấm Kata**', size: 22),
          const SizedBox(height: 10),
          const _Steps([
            'Nối máy tính bảng vào **Wi-Fi của router giải** (đặt mật khẩu Wi-Fi, không phát cho khán giả).',
            'Trên laptop của thảm, mở thêm cổng **8080** trong tường lửa (lệnh bên dưới), rồi gán máy tính bảng trong bảng điểm của SET.',
          ], size: 20),
        ]),
        right: Column(children: [
          const _MatDiagram(),
          const SizedBox(height: 16),
          const _Console(
            title: 'Administrator: Windows PowerShell (laptop ở thảm)',
            powershell: true,
            lines: [
              ('PS C:\\> New-NetFirewallRule -DisplayName "SET Scoring 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow', _termCmd),
            ],
          ),
          _drawn('Cổng 8080 cho máy tính bảng theo hướng dẫn của sportdata về ứng dụng chấm điểm.'),
        ]),
      ),

      // 13 — troubleshooting
      _Spec(
        file: 'Xu ly su co',
        kicker: 'Khi có lỗi',
        title: 'Xử lý sự cố thường gặp',
        icon: Icons.build_circle_rounded,
        leftFlex: 1,
        rightFlex: 0,
        left: const _Table(
          head: ['Hiện tượng', 'Nguyên nhân thường gặp', 'Cách xử lý'],
          flex: [4, 5, 7],
          size: 17,
          rows: [
            ['**ping** báo **Request timed out**', 'Dây lỏng, cắm nhầm cổng WAN, sai IP / subnet', 'Xem đèn cổng; cắm cổng LAN của router; kiểm tra IP cùng dải **192.168.1.x**, mask **$_mask**'],
            ['**ping** được nhưng **3306: False**', 'Tường lửa máy chủ chặn, MySQL chưa chạy', 'Làm lại bước 5; Windows + R > **services.msc** > dịch vụ **MySQL** phải **Running**'],
            ['SET báo **Access denied**', 'Sai DB-Username / mật khẩu, chưa tạo user cho máy khác', 'Trên máy chủ bấm lại **Create DB User for remote access**; gõ đúng **$_dbUser**'],
            ['SET báo **Unknown database**', 'Sai tên Database', 'Gõ đúng tên ở bước 6 (VD **$_db**), không dấu, không khoảng trắng'],
            ['SET chạy **Demo**, không có mục mạng', 'Thiếu giấy phép SET Network', 'Nhập giấy phép SET Network trên máy'],
            ['Chậm, lúc được lúc không', 'Laptop đang dùng Wi-Fi, mạng chập chờn', 'Cắm dây, **tắt Wi-Fi**; ping phải không quá 1–2 ms'],
            ['Vẫn không vào được', 'Antivirus / tường lửa trên laptop thảm', 'Theo khuyến nghị của sportdata: tạm tắt tường lửa và antivirus **trên laptop ở thảm** trong giờ thi đấu'],
            ['Máy chủ đổi IP sau khi khởi động lại', 'Chưa đặt IP cố định', 'Làm lại bước 2'],
          ],
        ),
        right: const SizedBox.shrink(),
      ),

      // 14 — checklist
      _Spec(
        file: 'Checklist truoc gio thi dau',
        kicker: 'Mỗi sáng ngày thi đấu',
        title: 'Danh sách kiểm tra trước giờ thi đấu',
        icon: Icons.fact_check_rounded,
        left: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _rich('**Máy chủ**', size: 23),
          const SizedBox(height: 12),
          const _Checks([
            'Router, switch, máy chủ đã bật; đèn mạng sáng.',
            'Máy chủ đúng IP **$_server** (gõ **ipconfig**).',
            'Dịch vụ **MySQL** đang **Running**.',
            'SET trên máy chủ mở được CSDL **$_db**.',
            'Đã **sao lưu CSDL** (Backup) trước khi bắt đầu.',
          ], icon: Icons.check_box_outline_blank_rounded, color: UIColor.ink),
        ]),
        right: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _rich('**Từng thảm**', size: 23),
          const SizedBox(height: 12),
          const _Checks([
            'Dây LAN cắm chắc, **Wi-Fi tắt**.',
            '**ping $_server** trả lời **time<1ms**.',
            'SET vào được CSDL, đúng **TATAMI Mode** và số thảm.',
            'Màn hình phụ hiện bảng điểm (**Windows + P > Extend**).',
            'Máy tính bảng chấm Kata đã nối Wi-Fi và gán vào thảm.',
            'Nhập thử 1 kết quả, máy chủ bấm **Refresh** thấy ngay, rồi xóa kết quả thử.',
          ], icon: Icons.check_box_outline_blank_rounded, color: UIColor.ink),
          const SizedBox(height: 4),
          const _Note('Giữ sẵn ở bàn kỹ thuật: dây LAN dự phòng, 1 laptop dự phòng đã cài SET, giấy ghi IP và mật khẩu.'),
        ]),
      ),
    ];
