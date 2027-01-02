// Shared parts of the picture guides (tool/*_guide/*_test.dart): a driver that takes the real app
// at phone size on demo data, and the pages it composes. Every step is a 1920 × 1080 PNG: the
// instructions on the left, the site on a phone on the right with the places to tap circled. One
// folder per part, and a PDF of every page (A4 landscape).
//
// The drawings (portraits, the "BẢN MẪU" stamp) use plain colours, not UIColor: they stand for
// photos people send, not for the site.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart' hide PickedFile;
// ignore: depend_on_referenced_packages
import 'package:pdf/pdf.dart' as pdf;
// ignore: depend_on_referenced_packages
import 'package:pdf/widgets.dart' as pw;
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import '../../test/fake_repository.dart';

/// Screens are taken at 390 × 844 (a phone) at 2×; pages are 1920 × 1080.
const guidePhone = Size(390, 844);

/// Picture guides for tablets: an upright tablet (768 × 1024, the tablet layout of the site) at 1.5×.
const guideTablet = Size(768, 1024);
const guidePageSize = Size(1920, 1080);
const guideSite = 'karatelamdong.com';

/// The desktop layout of the guide videos: the site at 1280 × 720, taken at 1.2× (1536 × 864).
const guideDesktop = Size(1280, 720);
const _desktopRatio = 1.2;

/// How the site is shown: on a phone next to the text (picture guides and phone videos), or as a
/// desktop browser with the text below it (desktop videos).
enum GuideLayout { phone, desktop }

/// The heading of every video page.
const guideVideoHeading = 'VIDEO HƯỚNG DẪN SỬ DỤNG WEBSITE';

/// Which layout a guide renders for its video, from `--dart-define=GUIDE_VIDEO=phone|desktop`;
/// null renders the picture guide.
GuideLayout? guideVideoLayout() => switch (const String.fromEnvironment('GUIDE_VIDEO')) {
      'phone' => GuideLayout.phone,
      'desktop' => GuideLayout.desktop,
      _ => null,
    };

/// One lesson of the guide videos: its place in the series (it orders the folders and is never
/// shown), its name, what it is about, and its slides (the PNG and what the voice says).
class _Lesson {
  _Lesson(this.number, this.name, this.about);
  final int number;
  final String name, about;
  final slides = <(String title, Uint8List png, String say)>[];
}

/// [text] as the voice should read it: no bold marks, no signs a voice reads badly, abbreviations
/// in full words.
String guideSpeech(String text) => composeVi(text)
    .replaceAll('**', '')
    .replaceAll(guideSite, 'karate lâm đồng chấm com')
    .replaceAll(RegExp(r'\bCLB\b'), 'câu lạc bộ')
    .replaceAll(RegExp(r'\bHLV\b'), 'huấn luyện viên')
    .replaceAll(RegExp(r'\bCCCD\b'), 'căn cước công dân')
    .replaceAll(RegExp(r'\bA6\b'), 'A 6')
    .replaceAll(RegExp(r'\bQR\b'), 'Q R')
    .replaceAll(' n lượt', ' số lượt')
    .replaceAll('×', ' nhân ')
    .replaceAll('…', '.')
    .replaceAll('·', ',')
    .replaceAll(RegExp(r'[“”"]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// What a guide is called and how it is split.
class GuideBook {
  const GuideBook({
    required this.heading,
    required this.coverTitle,
    required this.coverAudience,
    required this.parts,
    required this.fileName,
    required this.pdfTitle,
    required this.coverNote,
    this.partFiles,
  });

  /// Small capitals at the top of every step page, e.g. "HƯỚNG DẪN DÀNH CHO TRƯỞNG CLB".
  final String heading;

  /// The cover's two big lines.
  final String coverTitle, coverAudience;

  /// (name in capitals, what the part is about), at most 4.
  final List<(String, String)> parts;

  /// The PDF's file name without ".pdf", and its title.
  final String fileName, pdfTitle;

  /// The cover's last line: the data is made up.
  final String coverNote;

  /// When set, each part is a guide of its own: one PDF per part, (file name without ".pdf", the PDF's
  /// title), the part numbers left out, and no cover or combined PDF.
  final List<(String, String)>? partFiles;

  bool get separate => partFiles != null;
}

class _Page {
  _Page(this.part, this.png);
  final int part;
  final Uint8List png;
}

/// Drives the app and collects the pages.
class Guide<R extends FakeRepository> {
  Guide(this.tester, this.repo, this.book, {required this.files, required this.login, GuideLayout? layout, this.tablet = false})
      : video = layout != null,
        layout = layout ?? GuideLayout.phone;

  final WidgetTester tester;
  final R repo;
  final GuideBook book;

  /// The site's layout; [video] collects lessons for the guide videos instead of guide pages.
  final GuideLayout layout;
  final bool video;
  bool get phone => layout == GuideLayout.phone;

  /// A picture guide shot on an upright tablet instead of a phone.
  final bool tablet;

  /// The site's size in logical pixels, and the scale it is taken at.
  Size get view => tablet ? guideTablet : (phone ? guidePhone : guideDesktop);
  double get _ratio => tablet ? 1.5 : (phone ? 2 : _desktopRatio);

  /// The list of pages: the drawer on phones, the sidebar on desktops.
  Finder get nav => phone ? find.byType(Drawer) : guidePanel('Sidebar');

  /// The sign-in button of a visitor: the icon at the top right on phones, the sidebar button on desktops.
  Finder get signInButton => phone ? find.byTooltip('Đăng nhập') : find.text('Đăng nhập · Đăng ký');

  /// The video lessons, in the order they are shot.
  final _lessons = <_Lesson>[];

  /// Starts video lesson [number]; the following shots belong to it. Ignored by the picture guide.
  void lesson(int number, String name, String about) => _lessons.add(_Lesson(number, name, about));

  /// Storage path → picture, served to Image.network.
  final Map<String, Uint8List> files;

  /// The account the guide follows; [asStaff] signs it in again.
  String login;

  final _shotKey = GlobalKey();
  late AppState state;
  final _pages = <_Page>[];

  /// Step titles per part, for the part's cover.
  final _titles = <int, List<String>>{};
  int _part = 0;

  void part(int i) => _part = i;

  /// Opens the site; [location] opens a stand-alone page such as a judge's link.
  Future<void> open({Uri? location}) async {
    tester.view.devicePixelRatio = _ratio;
    tester.view.physicalSize = view * _ratio;
    addTearDown(tester.view.reset);
    debugNetworkImageHttpClientProvider = () => GuideHttp(files);
    state = AppState(repo);
    await tester.pumpWidget(RepaintBoundary(key: _shotKey, child: LienDoanApp(state: state, location: location)));
    await state.init();
    await settle();
  }

  /// Lets animations finish and every visible picture load (pictures decode outside fake time).
  Future<void> settle() async {
    for (var round = 0; round < 2; round++) {
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate().toList()) {
          final provider = (e.widget as Image).image;
          await precacheImage(provider, e, onError: (_, _) {}).timeout(const Duration(seconds: 4), onTimeout: () {});
        }
      });
    }
    await tester.pump(const Duration(milliseconds: 60));
  }

  Rect rect(Finder f, {double pad = 6}) {
    expect(f, findsWidgets);
    return tester.getRect(f.first).inflate(pad);
  }

  /// The part of [f] its scrolling parent shows: an inset never paints over a dialog's buttons.
  Rect _visible(Finder f) {
    final r = rect(f, pad: 0);
    final scroll = find.ancestor(of: f, matching: find.byType(Scrollable));
    return scroll.evaluate().isEmpty ? r : r.intersect(rect(scroll.first, pad: 0));
  }

  Rect union(List<Finder> fs, {double pad = 6}) => fs.map((f) => rect(f, pad: 0)).reduce((a, b) => a.expandToInclude(b)).inflate(pad);

  /// Scrolls [f] into view: 0 = top of its scroll area, 0.5 = middle, 1 = bottom.
  Future<void> reveal(Finder f, {double alignment = 0.5}) async {
    expect(f, findsWidgets);
    final context = tester.element(f.first);
    if (Scrollable.maybeOf(context) != null) await Scrollable.ensureVisible(context, alignment: alignment);
    await settle();
  }

  Future<void> _show(Finder f) async {
    final r = tester.getRect(f.first);
    var view = Offset.zero & this.view;
    final scrollable = Scrollable.maybeOf(tester.element(f.first));
    if (scrollable != null) {
      final box = scrollable.context.findRenderObject()! as RenderBox;
      view = view.intersect(box.localToGlobal(Offset.zero) & box.size);
    }
    if (r.top < view.top || r.bottom > view.bottom || r.left < view.left || r.right > view.right) await reveal(f);
  }

  Future<void> tap(Finder f) async {
    await settle();
    expect(f, findsWidgets);
    await _show(f);
    await tester.tap(f.first, warnIfMissed: false);
    await settle();
  }

  Future<void> type(String label, String text) =>
      enter(find.descendant(of: guideField(label), matching: find.byType(EditableText)), text);

  Future<void> typeKey(String key, String text) =>
      enter(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)), text);

  /// Types [text] into [input].
  Future<void> enter(Finder input, String text) async {
    expect(input, findsWidgets);
    await _show(input);
    await tester.enterText(input.first, text);
    await settle();
  }

  /// Picks [value] in the dropdown [label].
  Future<void> pick(String label, String value) async {
    final dropdown = find.descendant(of: guideField(label), matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField));
    await tap(dropdown);
    await tap(find.text(value).last);
  }

  /// Picks [value] in the first dropdown inside [area].
  Future<void> pickIn(Finder area, String value) async {
    await tap(find.descendant(of: area, matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField)));
    await tap(find.text(value).last);
  }

  /// Opens the list of pages on phones; desktops always show it.
  Future<void> openDrawer() async {
    if (!phone) return;
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await settle();
  }

  /// Closes dialogs, menus and the drawer.
  Future<void> closeDialogs() async {
    await settle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
    while (nav.canPop()) {
      nav.pop();
      await settle();
    }
  }

  /// Signs [account] in and shows the site as it sees it; the guide follows it from then on.
  Future<void> signInAs(String account) async {
    login = account;
    await state.signIn(account, FakeRepository.password);
    await settle();
  }

  /// Runs [work] as the federation's master, then signs [login] in again.
  Future<void> asStaff(Future<void> Function() work) async {
    await repo.signIn(FakeRepository.masterEmail, FakeRepository.password);
    try {
      await work();
    } finally {
      await repo.signIn(login, FakeRepository.password);
    }
    await state.refresh();
    await settle();
  }

  /// One page: [title] and [text] on the left, the phone on the right with [boxes] circled.
  /// [insets] paint a picture (PNG) over a widget the test cannot show, such as a PDF preview.
  /// In a video, [say] replaces what the voice reads (by default the title and [text]).
  Future<void> shot(
    String title,
    String text, {
    List<Rect> boxes = const [],
    List<(Finder, Uint8List)> insets = const [],
    String? say,
  }) async {
    await settle();
    final boundary = _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final screen = (await tester.runAsync(() => boundary.toImage(pixelRatio: _ratio)))!;
    final over = [for (final (f, png) in insets) (_visible(f), png)];
    if (video) {
      expect(_lessons, isNotEmpty, reason: 'a video shot before any g.lesson(…)');
      final lesson = _lessons.last;
      final label = lesson.name.toUpperCase();
      final step = lesson.slides.length + 1;
      final png = (await tester.runAsync(() async {
        final pictures = [for (final (r, bytes) in over) (r, await decodeGuidePng(bytes))];
        return phone
            ? _stepPage(guideVideoHeading, label, step, title, text, screen, boxes, pictures)
            : _desktopPage(label, step, title, text, screen, boxes, pictures);
      }))!;
      screen.dispose();
      lesson.slides.add((title, png, guideSpeech(say ?? '$title. $text')));
      return;
    }
    final steps = _titles.putIfAbsent(_part, () => []);
    steps.add(title);
    final label = book.separate ? book.parts[_part].$1 : 'PHẦN ${_part + 1}  ·  ${book.parts[_part].$1}';
    final png = (await tester.runAsync(() async {
      final pictures = [for (final (r, bytes) in over) (r, await decodeGuidePng(bytes))];
      return _stepPage(book.heading, label, steps.length, title, text, screen, boxes, pictures, device: view);
    }))!;
    screen.dispose();
    _pages.add(_Page(_part, png));
  }

  /// The screen, or its [part], without a guide page around it (for the introduction of new features).
  Future<Uint8List> picture([Rect? part]) async {
    await settle();
    final layer = _shotKey.currentContext!.findRenderObject()!.debugLayer! as OffsetLayer;
    return (await tester.runAsync(() async => _encode(await layer.toImage(part ?? Offset.zero & view, pixelRatio: _ratio))))!;
  }

  /// Writes one folder per video lesson into [out]: `00.png` (the lesson's first page), one PNG per
  /// step and `lesson.json` with what the voice reads on each, for tool/guide_video/build_lesson.ps1.
  Future<void> saveVideo(String out) async {
    expect(video, isTrue);
    for (final lesson in _lessons) {
      final dir = Directory('$out/${lesson.number.toString().padLeft(2, '0')} - ${guideAscii(lesson.name)}');
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      dir.createSync(recursive: true);
      final titles = [for (final s in lesson.slides) s.$1];
      final intro = (await tester.runAsync(
        () => _introPage(guideVideoHeading, null, null, lesson.name.toUpperCase(), lesson.about, titles),
      ))!;
      File('${dir.path}/00.png').writeAsBytesSync(intro);
      final slides = <Map<String, String>>[
        {'png': '00.png', 'say': guideSpeech('${lesson.name}. ${lesson.about}')},
      ];
      for (final (i, (_, png, say)) in lesson.slides.indexed) {
        final name = '${(i + 1).toString().padLeft(2, '0')}.png';
        File('${dir.path}/$name').writeAsBytesSync(png);
        slides.add({'png': name, 'say': say});
      }
      final spec = {
        'number': lesson.number,
        'title': lesson.name,
        'layout': layout.name,
        'slides': slides,
      };
      File('${dir.path}/lesson.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(spec));
    }
  }

  /// The first page of [pdfBytes] as a PNG, drawn by Windows' own PDF renderer.
  Future<Uint8List> pdfPage(Uint8List pdfBytes) async {
    final png = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('guide-');
      try {
        final pdfFile = File('${dir.path}/page.pdf')..writeAsBytesSync(pdfBytes);
        final pngFile = File('${dir.path}/page.png');
        final script = File('tool/guide_kit/render_pdf_page.ps1').absolute.path;
        final run = await Process.run('powershell', [
          '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, '-Pdf', pdfFile.path, '-Png', pngFile.path, '-Width', '1240',
        ]);
        if (run.exitCode != 0 || !pngFile.existsSync()) throw StateError('The PDF page was not drawn: ${run.stderr}');
        return pngFile.readAsBytesSync();
      } finally {
        dir.deleteSync(recursive: true);
      }
    });
    return png!;
  }

  /// Writes the cover, one folder per part (its cover and its steps) and the PDF into [out]; for a
  /// [GuideBook.separate] book, one folder and one PDF per part.
  Future<void> save(String out) async {
    if (book.separate) return _saveParts(out);
    final root = Directory(out)..createSync(recursive: true);
    final all = <Uint8List>[(await tester.runAsync(() => _coverPage(book)))!];
    File('${root.path}/00 - Bia.png').writeAsBytesSync(all.first);
    for (var p = 0; p < book.parts.length; p++) {
      final dir = Directory('${root.path}/Phan ${p + 1} - ${guideAscii(book.parts[p].$1)}')..createSync(recursive: true);
      final cover = (await tester.runAsync(
        () => _introPage(book.heading, 'PHẦN', p + 1, book.parts[p].$1, book.parts[p].$2, _titles[p] ?? const []),
      ))!;
      File('${dir.path}/00 - Gioi thieu.png').writeAsBytesSync(cover);
      all.add(cover);
      var n = 0;
      for (final page in _pages.where((x) => x.part == p)) {
        n++;
        final name = '${n.toString().padLeft(2, '0')} - ${guideAscii(_titles[p]![n - 1])}.png';
        File('${dir.path}/$name').writeAsBytesSync(page.png);
        all.add(page.png);
      }
    }
    final doc = pw.Document(title: book.pdfTitle);
    for (final png in all) {
      doc.addPage(pw.Page(
        pageFormat: pdf.PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(14),
        build: (_) => pw.Center(child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain)),
      ));
    }
    final bytes = (await tester.runAsync(doc.save))!;
    File('${root.path}/${book.fileName}.pdf').writeAsBytesSync(bytes);
  }

  /// Each part as its own guide: its first page, its steps, and its PDF.
  Future<void> _saveParts(String out) async {
    for (var p = 0; p < book.parts.length; p++) {
      final steps = [for (final page in _pages) if (page.part == p) page.png];
      if (steps.isEmpty) continue;
      final (name, pdfTitle) = book.partFiles![p];
      final dir = Directory('$out/$name');
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      dir.createSync(recursive: true);
      final titles = _titles[p] ?? const <String>[];
      final intro = (await tester.runAsync(() => _introPage(book.heading, null, null, book.parts[p].$1, book.parts[p].$2, titles)))!;
      File('${dir.path}/00 - Gioi thieu.png').writeAsBytesSync(intro);
      for (final (i, png) in steps.indexed) {
        File('${dir.path}/${(i + 1).toString().padLeft(2, '0')} - ${guideAscii(titles[i])}.png').writeAsBytesSync(png);
      }
      final doc = pw.Document(title: pdfTitle);
      for (final png in [intro, ...steps]) {
        doc.addPage(pw.Page(
          pageFormat: pdf.PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(14),
          build: (_) => pw.Center(child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain)),
        ));
      }
      File('$out/$name.pdf').writeAsBytesSync((await tester.runAsync(doc.save))!);
    }
  }
}

/// The field labelled [label].
Finder guideField(String label) => find.widgetWithText(AppField, label);

/// The button holding [label].
Finder guideButton(Finder label) => find.ancestor(of: label, matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

/// Widgets of a (private) type, by its name.
Finder guidePanel(String type) => find.byWidgetPredicate((w) => w.runtimeType.toString() == type);

/// A file name without accents or characters Windows refuses.
String guideAscii(String s) {
  var t = composeVi(s).toLowerCase();
  const from = 'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ';
  const to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final b = StringBuffer();
  for (final ch in t.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  t = b.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  return t.isEmpty ? 'trang' : t[0].toUpperCase() + t.substring(1);
}

// ------------------------------------------------------------------ pages

TextStyle guideStyle(double size, {FontWeight weight = FontWeight.w400, Color color = UIColor.ink, double height = 1.45}) =>
    AppTextStyle.body.copyWith(fontSize: size, fontWeight: weight, color: color, height: height);

/// Lays out [text], where **…** is bold, in [width].
TextPainter _rich(String text, double width, {double size = 32, Color color = UIColor.textBody, Color strong = UIColor.ink}) {
  final parts = text.split('**');
  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(children: [
      for (var i = 0; i < parts.length; i++)
        TextSpan(
          text: parts[i],
          style: i.isOdd ? guideStyle(size, weight: FontWeight.w700, color: strong) : guideStyle(size, color: color),
        ),
    ]),
  )..layout(maxWidth: width);
  return painter;
}

TextPainter guideLine(String text, TextStyle style, {double width = 2000}) =>
    TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: text, style: style))..layout(maxWidth: width);

/// The heading, the part's (or lesson's) pill [label] and the footer, shared by the step pages.
void _frame(Canvas c, String heading, String label) {
  c.drawRect(Offset.zero & guidePageSize, Paint()..color = UIColor.white);
  guideLine(heading, guideStyle(22, weight: FontWeight.w700, color: UIColor.redText).copyWith(letterSpacing: 3))
      .paint(c, const Offset(110, 78));
  final pill = guideLine(label, guideStyle(22, weight: FontWeight.w700, color: UIColor.white));
  final box = Rect.fromLTWH(110, 124, pill.width + 40, pill.height + 18);
  c.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(10)), Paint()..color = UIColor.boardBlack);
  pill.paint(c, Offset(box.left + 20, box.top + 9));
  guideLine(guideSite, guideStyle(22, weight: FontWeight.w700, color: UIColor.redText)).paint(c, const Offset(110, 1004));
  guideLine('Liên đoàn Karate tỉnh Lâm Đồng  ·  ảnh chụp với dữ liệu mẫu', guideStyle(22, color: UIColor.textMuted))
      .paint(c, Offset(110 + guideLine(guideSite, guideStyle(22, weight: FontWeight.w700)).width + 20, 1004));
}

Future<Uint8List> _stepPage(
  String heading,
  String label,
  int step,
  String title,
  String text,
  ui.Image screen,
  List<Rect> boxes,
  List<(Rect, ui.Image)> insets, {
  Size device = guidePhone,
}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  _frame(c, heading, label);

  // the phone (or tablet), on a soft panel at the right
  final pad = device.width > 500;
  final panel = pad ? const Rect.fromLTWH(1000, 0, 920, 1080) : const Rect.fromLTWH(1160, 0, 760, 1080);
  c.drawRect(panel, Paint()..color = UIColor.page);
  final height = pad ? 960.0 : 940.0;
  final width = height * device.width / device.height;
  final glass = Rect.fromLTWH(panel.center.dx - width / 2, (guidePageSize.height - height) / 2, width, height);
  final body = RRect.fromRectAndRadius(glass.inflate(pad ? 22 : 14), Radius.circular(pad ? 40 : 54));
  c.drawRRect(body.shift(const Offset(0, 16)), Paint()
    ..color = UIColor.shadow
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28));
  c.drawRRect(body, Paint()..color = UIColor.boardBlack);
  c.save();
  c.clipRRect(RRect.fromRectAndRadius(glass, Radius.circular(pad ? 16 : 40)));
  c.drawImageRect(screen, Offset.zero & Size(screen.width.toDouble(), screen.height.toDouble()), glass,
      Paint()..filterQuality = FilterQuality.high);
  final k = width / device.width;
  // a picture over its widget: as wide as the widget, from the top of the page
  for (final (r, picture) in insets) {
    final at = Rect.fromLTWH(glass.left + r.left * k, glass.top + r.top * k, r.width * k, r.height * k);
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(at.deflate(1), const Radius.circular(8)));
    c.drawRect(at, Paint()..color = UIColor.white);
    final scale = at.width / picture.width;
    c.drawImageRect(
      picture,
      Rect.fromLTWH(0, 0, picture.width.toDouble(), math.min(picture.height.toDouble(), at.height / scale)),
      Rect.fromLTWH(at.left, at.top, at.width, math.min(at.height, picture.height * scale)),
      Paint()..filterQuality = FilterQuality.high,
    );
    c.restore();
    picture.dispose();
  }
  c.restore();
  for (final b in boxes) {
    final r = Rect.fromLTRB(
      glass.left + math.max(b.left, 2) * k,
      glass.top + math.max(b.top, 2) * k,
      glass.left + math.min(b.right, device.width - 2) * k,
      glass.top + math.min(b.bottom, device.height - 2) * k,
    );
    if (r.width <= 0 || r.height <= 0) continue;
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(12));
    c.drawRRect(rr, Paint()
      ..color = UIColor.red.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawRRect(rr, Paint()
      ..color = UIColor.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5);
  }

  // the step number, the title and the text
  const left = 110.0;
  final textWidth = pad ? 820.0 : 960.0;
  c.drawCircle(const Offset(left + 52, 300), 52, Paint()..color = UIColor.red);
  final number = guideLine('$step', AppTextStyle.display(56, UIColor.white));
  number.paint(c, Offset(left + 52 - number.width / 2, 300 - number.height / 2));
  final head = guideLine(title, guideStyle(50, weight: FontWeight.w700, height: 1.25), width: textWidth);
  head.paint(c, const Offset(left, 390));
  final bodyText = _rich(text, textWidth, size: 31);
  bodyText.paint(c, Offset(left, 390 + head.height + 30));

  final image = await rec.endRecording().toImage(guidePageSize.width.round(), guidePageSize.height.round());
  return _encode(image);
}

/// One step of a desktop video: the site (1536 × 864) on a dark page with [boxes] circled, the step
/// number to its left, the title and [text] below it.
Future<Uint8List> _desktopPage(
  String label,
  int step,
  String title,
  String text,
  ui.Image screen,
  List<Rect> boxes,
  List<(Rect, ui.Image)> insets,
) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Offset.zero & guidePageSize, Paint()..color = UIColor.boardBlack);
  const k = _desktopRatio;
  final glass = Rect.fromLTWH(192, 24, guideDesktop.width * k, guideDesktop.height * k);
  final frame = RRect.fromRectAndRadius(glass, const Radius.circular(12));
  c.drawRRect(frame.shift(const Offset(0, 10)), Paint()
    ..color = UIColor.shadow
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22));
  c.save();
  c.clipRRect(frame);
  c.drawImageRect(screen, Offset.zero & Size(screen.width.toDouble(), screen.height.toDouble()), glass,
      Paint()..filterQuality = FilterQuality.high);
  for (final (r, picture) in insets) {
    final at = Rect.fromLTWH(glass.left + r.left * k, glass.top + r.top * k, r.width * k, r.height * k);
    c.save();
    c.clipRect(at.deflate(1));
    c.drawRect(at, Paint()..color = UIColor.white);
    final scale = at.width / picture.width;
    c.drawImageRect(
      picture,
      Rect.fromLTWH(0, 0, picture.width.toDouble(), math.min(picture.height.toDouble(), at.height / scale)),
      Rect.fromLTWH(at.left, at.top, at.width, math.min(at.height, picture.height * scale)),
      Paint()..filterQuality = FilterQuality.high,
    );
    c.restore();
    picture.dispose();
  }
  c.restore();
  for (final b in boxes) {
    final r = Rect.fromLTRB(
      glass.left + math.max(b.left, 2) * k,
      glass.top + math.max(b.top, 2) * k,
      glass.left + math.min(b.right, guideDesktop.width - 2) * k,
      glass.top + math.min(b.bottom, guideDesktop.height - 2) * k,
    );
    if (r.width <= 0 || r.height <= 0) continue;
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(10));
    c.drawRRect(rr, Paint()
      ..color = UIColor.red.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    c.drawRRect(rr, Paint()
      ..color = UIColor.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4);
  }

  // the step number in the left margin, the lesson and the site below it
  c.drawCircle(const Offset(96, 96), 46, Paint()..color = UIColor.red);
  final number = guideLine('$step', AppTextStyle.display(48, UIColor.white));
  number.paint(c, Offset(96 - number.width / 2, 96 - number.height / 2));
  final word = guideLine('BƯỚC', guideStyle(20, weight: FontWeight.w700, color: UIColor.boardGold).copyWith(letterSpacing: 2));
  word.paint(c, Offset(96 - word.width / 2, 156));
  final site = guideLine(guideSite, guideStyle(15, weight: FontWeight.w700, color: UIColor.sidebarText), width: 176);
  site.paint(c, Offset(96 - site.width / 2, 860));

  // the title and the text under the site, smaller until they fit
  final width = glass.width;
  final room = guidePageSize.height - glass.bottom - 28;
  var size = 25.0;
  late TextPainter head, body;
  do {
    head = guideLine(title, guideStyle(size + 7, weight: FontWeight.w700, color: UIColor.white, height: 1.2), width: width);
    body = _rich(text, width, size: size, color: UIColor.sidebarText, strong: UIColor.white);
    size -= 1;
  } while (head.height + 6 + body.height > room && size > 16);
  final top = glass.bottom + 16;
  head.paint(c, Offset(glass.left, top));
  body.paint(c, Offset(glass.left, top + head.height + 6));

  final image = await rec.endRecording().toImage(guidePageSize.width.round(), guidePageSize.height.round());
  return _encode(image);
}

/// The first page of a part ([word] "PHẦN" and its [number]) or of a video lesson (neither: lessons
/// are not numbered): its name, what it is about and its steps.
Future<Uint8List> _introPage(String heading, String? word, int? number, String title, String aboutText, List<String> steps) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Offset.zero & guidePageSize, Paint()..color = UIColor.white);
  c.drawRect(const Rect.fromLTWH(0, 0, 720, 1080), Paint()..color = UIColor.boardBlack);
  guideLine(heading, guideStyle(22, weight: FontWeight.w700, color: UIColor.boardGold).copyWith(letterSpacing: 3), width: 560)
      .paint(c, const Offset(90, 96));
  if (word != null && number != null) {
    guideLine(word, AppTextStyle.display(60, UIColor.white)).paint(c, const Offset(90, 250));
    guideLine('$number'.padLeft(2, '0'), AppTextStyle.display(260, UIColor.red)).paint(c, const Offset(80, 310));
  } else {
    c.drawRect(const Rect.fromLTWH(90, 250, 120, 12), Paint()..color = UIColor.red);
  }
  final numbered = number != null;
  // long lesson names get smaller rather than run past the footer
  var nameSize = numbered ? 64.0 : 84.0;
  // 1.3: the marks of a second line stay clear of the first
  TextPainter nameAt(double size) => guideLine(title, AppTextStyle.display(size, UIColor.white).copyWith(height: 1.3), width: 560);
  var name = nameAt(nameSize);
  while (name.height > (numbered ? 280 : 640) && nameSize > 36) {
    nameSize -= 4;
    name = nameAt(nameSize);
  }
  name.paint(c, Offset(90, numbered ? 680 : 310));
  guideLine(guideSite, guideStyle(22, weight: FontWeight.w700, color: UIColor.boardGold)).paint(c, const Offset(90, 1004));

  const x = 820.0, w = 1000.0;
  final about = _rich(aboutText, w, size: 34, color: UIColor.ink);
  about.paint(c, const Offset(x, 110));
  var y = 110 + about.height + 50;
  guideLine('CÁC BƯỚC', guideStyle(22, weight: FontWeight.w700, color: UIColor.redText).copyWith(letterSpacing: 3)).paint(c, Offset(x, y));
  y += 48;
  // more than 10 steps go in two columns, so the list ends above the page's foot
  final columns = steps.length > 10 ? 2 : 1;
  final perColumn = (steps.length / columns).ceil();
  final columnWidth = w / columns;
  final size = columns == 2 ? 23.0 : (steps.length > 9 ? 25.0 : 28.0);
  final top = y;
  for (final (i, s) in steps.indexed) {
    if (i == perColumn) y = top;
    final cx = x + (i ~/ perColumn) * columnWidth;
    c.drawCircle(Offset(cx + 20, y + size * 0.75), 20, Paint()..color = UIColor.red);
    final n = guideLine('${i + 1}', guideStyle(20, weight: FontWeight.w700, color: UIColor.white));
    n.paint(c, Offset(cx + 20 - n.width / 2, y + size * 0.75 - n.height / 2));
    final line = guideLine(s, guideStyle(size, weight: FontWeight.w600), width: columnWidth - 80);
    line.paint(c, Offset(cx + 60, y));
    y += math.max(line.height, 44) + 14;
  }
  final image = await rec.endRecording().toImage(guidePageSize.width.round(), guidePageSize.height.round());
  return _encode(image);
}

/// The guide's cover: its title, and the parts two by two.
Future<Uint8List> _coverPage(GuideBook book) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Offset.zero & guidePageSize, Paint()..color = UIColor.boardBlack);
  guideLine('LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG', guideStyle(26, weight: FontWeight.w700, color: UIColor.boardGold).copyWith(letterSpacing: 4))
      .paint(c, const Offset(110, 110));
  guideLine(book.coverTitle, AppTextStyle.display(92, UIColor.white)).paint(c, const Offset(110, 180));
  guideLine(book.coverAudience, AppTextStyle.display(92, UIColor.red)).paint(c, const Offset(110, 300));
  guideLine(guideSite, guideStyle(36, weight: FontWeight.w700, color: UIColor.white)).paint(c, const Offset(110, 440));
  for (final (i, (name, about)) in book.parts.indexed) {
    final x = i.isEven ? 110.0 : 960.0;
    final top = i < 2 ? 570.0 : 760.0;
    guideLine('${i + 1}'.padLeft(2, '0'), AppTextStyle.display(64, UIColor.red)).paint(c, Offset(x, top - 8));
    guideLine(name, guideStyle(30, weight: FontWeight.w700, color: UIColor.white)).paint(c, Offset(x + 110, top));
    _rich(about, 700, size: 22, color: UIColor.sidebarText, strong: UIColor.white).paint(c, Offset(x + 110, top + 50));
  }
  guideLine(book.coverNote, guideStyle(22, color: UIColor.sidebarText)).paint(c, const Offset(110, 1000));
  final image = await rec.endRecording().toImage(guidePageSize.width.round(), guidePageSize.height.round());
  return _encode(image);
}

Future<Uint8List> _encode(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

Future<ui.Image> decodeGuidePng(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  return (await codec.getNextFrame()).image;
}

// ------------------------------------------------------------------ test doubles

/// Image picker that returns [next] for both the camera and the file chooser.
class GuidePicker extends ImagePickerPlatform {
  Uint8List? next;

  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async {
    final bytes = next;
    return bytes == null ? null : XFile.fromData(bytes, mimeType: 'image/png', name: 'anh.png');
  }
}

/// The live site's public look (federation_info on 2026-12-22): the slogan, the page colours and
/// the pictures. The guides show the site as visitors see it; the office details stay made up.
const guideLiveLook = <String, dynamic>{
  'slogan': {
    'font': 'anton',
    'size': 55,
    'align': 'center',
    'line1': 'ĐOÀN KẾT - HỘI NHẬP',
    'line2': 'PHÁT TRIỂN BỀN VỮNG',
    'effect': 'none',
    'position': 'left',
    'uppercase': true,
  },
  'hero_paths': ['hero/5dd830cf958d81c78fee954eaf504d54.jpg'],
  'hero_autoplay': true,
  'logo_path': 'brand/25ee661f6f7a70547925163ca2b6b254.png',
  'board_bg_path': 'board/4f43516ab94c55888a93ae01891ba5bb.png',
  'home_band_color': '#FFFFFF',
  'home_bg_color': '#E7F1EE',
  'overview_bg_color': '#E9EDF3',
  'exams_bg_color': '#E9EDF3',
  'athletes_bg_color': '#F7F8F6',
  'admin_bg_color': '#F6EED6',
};

/// Public storage of the live site, where [guideLiveLook]'s pictures are.
const _livePublicMedia = 'https://wigcgsiyotfsrdvewlaw.supabase.co/storage/v1/object/public/public-media';

/// Gives [repo] the live look and downloads its pictures into [files]. Nothing is kept on disk.
Future<void> useLiveLook(WidgetTester tester, FakeRepository repo, Map<String, Uint8List> files) async {
  final demo = repo.federation;
  repo.federation = FederationInfo.fromJson({
    ...guideLiveLook,
    'address': demo.address,
    'phone': demo.phone,
    'working_hours': demo.workingHours,
  });
  final paths = [
    ...(guideLiveLook['hero_paths'] as List).cast<String>(),
    guideLiveLook['logo_path'] as String,
    guideLiveLook['board_bg_path'] as String,
  ];
  await tester.runAsync(() => HttpOverrides.runWithHttpOverrides(() async {
        final client = HttpClient();
        try {
          for (final path in paths) {
            final response = await (await client.getUrl(Uri.parse('$_livePublicMedia/$path'))).close();
            if (response.statusCode != 200) throw StateError('$path: HTTP ${response.statusCode}');
            final bytes = <int>[];
            await response.forEach(bytes.addAll);
            files[path] = Uint8List.fromList(bytes);
          }
        } finally {
          client.close();
        }
      }, _RealHttp()));
}

/// The network as it is: flutter_test answers every request with 400 otherwise.
class _RealHttp extends HttpOverrides {}

/// Serves the demo pictures to Image.network.
class GuideHttp implements HttpClient {
  GuideHttp(this.files);

  final Map<String, Uint8List> files;

  @override
  bool autoUncompress = false;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _DemoRequest(files[url.path.substring(1)]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DemoRequest implements HttpClientRequest {
  _DemoRequest(this.bytes);

  final Uint8List? bytes;

  @override
  Future<HttpClientResponse> close() async => _DemoResponse(bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DemoResponse extends Stream<List<int>> implements HttpClientResponse {
  _DemoResponse(this.bytes);

  final Uint8List? bytes;

  @override
  int get statusCode => bytes == null ? HttpStatus.notFound : HttpStatus.ok;

  @override
  int get contentLength => bytes?.length ?? 0;

  @override
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      Stream<List<int>>.fromIterable([?bytes]).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ------------------------------------------------------------------ drawings

/// Loads the app's fonts, so the screens show real text instead of the test font.
Future<void> loadGuideFonts() async {
  final manifest = (json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>).cast<Map<String, dynamic>>();
  for (final entry in manifest) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

Future<Uint8List> guidePng(Size size, void Function(Canvas canvas, Size size) draw) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder), size);
  final image = await recorder.endRecording().toImage(size.width.round(), size.height.round());
  return _encode(image);
}

/// "BẢN MẪU" across a made-up paper.
void stampSample(Canvas c, Size s) {
  final p = guideLine('BẢN MẪU', AppTextStyle.display(s.width * 0.16, const Color(0x55D0342C)));
  c.save();
  c.translate(s.width / 2, s.height / 2);
  c.rotate(-0.35);
  p.paint(c, Offset(-p.width / 2, -p.height / 2));
  c.restore();
}

void greyLine(Canvas c, double x, double y, double width, {double height = 8}) => c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, width, height), const Radius.circular(4)), Paint()..color = const Color(0xFFC9CDD1));

/// How a cartoon portrait looks. Style 0: short hair, 1: long hair, 2: bun.
typedef GuideLook = ({Color skin, Color hair, int style, Color bg});

/// A cartoon portrait (300 × 400) in a white karate gi.
Future<Uint8List> drawPortrait(GuideLook look) => guidePng(const Size(300, 400), (c, s) => _portrait(c, s, look));

void _portrait(Canvas c, Size s, GuideLook look) {
  final w = s.width, h = s.height, cx = w / 2;
  final shade = Color.lerp(look.skin, const Color(0xFF6B3B22), 0.22)!;
  c.drawRect(
    Offset.zero & s,
    Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [look.bg, Color.lerp(look.bg, const Color(0xFF8A96A0), 0.25)!]),
  );
  final head = Rect.fromCenter(center: Offset(cx, h * 0.4), width: w * 0.4, height: h * 0.37);
  if (look.style == 1) {
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(head.left - w * 0.05, head.top, head.right + w * 0.05, h * 0.78), Radius.circular(w * 0.18)),
      Paint()..color = look.hair,
    );
  }
  c.drawRect(Rect.fromLTWH(cx - w * 0.075, h * 0.52, w * 0.15, h * 0.2), Paint()..color = shade);
  final gi = Path()
    ..moveTo(w * 0.03, h)
    ..quadraticBezierTo(w * 0.06, h * 0.73, cx, h * 0.69)
    ..quadraticBezierTo(w * 0.94, h * 0.73, w * 0.97, h)
    ..close();
  c.drawPath(gi, Paint()..color = const Color(0xFFF7F7F4));
  c.drawPath(
    Path()
      ..moveTo(cx - w * 0.11, h * 0.695)
      ..lineTo(cx + w * 0.02, h * 0.86)
      ..lineTo(cx + w * 0.11, h * 0.695)
      ..close(),
    Paint()..color = shade,
  );
  final lapel = Paint()
    ..color = const Color(0xFFD5D6D0)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.03;
  c.drawLine(Offset(cx - w * 0.13, h * 0.69), Offset(cx + w * 0.06, h), lapel);
  c.drawLine(Offset(cx + w * 0.13, h * 0.69), Offset(cx + w * 0.02, h * 0.87), lapel);
  for (final side in [-1.0, 1.0]) {
    c.drawOval(Rect.fromCenter(center: Offset(cx + side * w * 0.2, h * 0.42), width: w * 0.07, height: h * 0.075), Paint()..color = shade);
  }
  c.drawOval(head, Paint()..color = look.skin);
  final hair = Path()
    ..moveTo(head.left - w * 0.01, head.center.dy - h * 0.005)
    ..arcTo(head.inflate(w * 0.012), math.pi, math.pi, false)
    ..quadraticBezierTo(head.right - w * 0.02, head.top + h * 0.1, cx + w * 0.04, head.top + h * 0.085)
    ..quadraticBezierTo(cx - w * 0.1, head.top + h * 0.075, head.left - w * 0.01, head.center.dy - h * 0.005)
    ..close();
  c.drawPath(hair, Paint()..color = look.hair);
  if (look.style == 2) c.drawCircle(Offset(cx, head.top - h * 0.015), w * 0.075, Paint()..color = look.hair);
  final ink = Paint()..color = const Color(0xFF2B2522);
  for (final side in [-1.0, 1.0]) {
    final eye = Offset(cx + side * w * 0.075, h * 0.425);
    c.drawCircle(eye, w * 0.016, ink);
    c.drawLine(
      eye.translate(-w * 0.035, -h * 0.035),
      eye.translate(w * 0.035, -h * 0.04),
      Paint()
        ..color = look.hair
        ..strokeWidth = w * 0.014
        ..strokeCap = StrokeCap.round,
    );
    c.drawCircle(eye.translate(side * w * 0.03, h * 0.05), w * 0.03, Paint()..color = const Color(0x33E2574C));
  }
  c.drawArc(
    Rect.fromCenter(center: Offset(cx, h * 0.47), width: w * 0.12, height: h * 0.06),
    0.15 * math.pi,
    0.7 * math.pi,
    false,
    Paint()
      ..color = const Color(0xFF8C3B32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.014
      ..strokeCap = StrokeCap.round,
  );
}
