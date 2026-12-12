// Renders the frames of the website's guide videos from the real app, driven step by step with demo
// data: no real club, person or account appears. Each video gets a folder with numbered PNG frames,
// steps.json (captions and the boxes to highlight) and cursor.png; build_video.ps1 turns a folder
// into an MP4 (and an editable .pptx) with PowerPoint.
//
//   cd presentation
//   flutter test tool/guide_video/tour_test.dart --dart-define=GUIDE_VIDEO_OUT=<absolute folder>
//
// Without GUIDE_VIDEO_OUT the tests are skipped. The demo portraits and papers are drawn here, so
// their colours are plain values instead of UIColor.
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
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:presentation/app.dart';
import 'package:presentation/screen/athletes/athlete_dialogs.dart';
import 'package:presentation/screen/home/home_page.dart';
import 'package:presentation/screen/shell/app_shell.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/camera_dialog.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

import '../../test/fake_repository.dart';

const _out = String.fromEnvironment('GUIDE_VIDEO_OUT');

/// Desktop frames: 1280 × 720 logical, saved at 1.5× (1920 × 1080).
const _desktop = Size(1280, 720);
const _ratio = 1.5;

/// Phone frames: 390 × 844 logical at 2×, set in a phone outline on a 1920 × 1080 frame.
const _phone = Size(390, 844);
const _video = Size(1920, 1080);

// Demo club and account shown in both videos.
const _club = 'CLB Karate Mẫu';
const _code = 'MAU2026';
const _login = 'hlv.minhtuan';
const _coach = 'Lê Minh Tuấn';

/// Drawn once: demo portraits (by key), a founding decision, the mouse pointer.
late final Map<String, Uint8List> _art;

final _picker = _Picker();

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_out.isEmpty) return;
    await _loadFonts();
    _art = await _drawArt();
    ImagePickerPlatform.instance = _picker;
  });

  const timeout = Timeout(Duration(minutes: 6));

  testWidgets('Bài 1: đăng ký tài khoản câu lạc bộ', (tester) async {
    final repo = _DemoRepository();
    final tour = _Tour(tester, 'bai-1-dang-ky-tai-khoan', repo);
    debugDisableShadows = false; // real shadows instead of the test outlines
    try {
      await tour.card(
        'Hướng dẫn sử dụng website · Bài 1',
        'ĐĂNG KÝ TÀI KHOẢN\nCÂU LẠC BỘ',
        'Dành cho Trưởng CLB, HLV và Trợ giảng',
      );
      await tour.open();

      await tour.shot(
        'Để đăng ký, bạn cần mã câu lạc bộ do liên đoàn cấp. Chưa có mã: bấm “Liên hệ nhận mã đăng ký HLV” để liên hệ liên đoàn.',
        boxes: [tour.rect(find.byType(ContactFederationButton))],
      );
      final signIn = _button(find.text('Đăng nhập · Đăng ký'));
      await tour.shot('Đã có mã: bấm “Đăng nhập · Đăng ký” ở cuối thanh bên trái.', boxes: [tour.rect(signIn)]);
      await tour.tap(signIn);

      final registerTab = find.ancestor(of: _inGate(find.text('Đăng ký tài khoản')), matching: find.byType(InkWell));
      await tour.shot('Bấm thẻ “Đăng ký tài khoản”.', boxes: [tour.rect(registerTab)]);
      await tour.tap(registerTab);

      final kinds = find.ancestor(of: find.text('Có mã CLB / mã giải'), matching: find.byType(Wrap));
      await tour.shot(
        'Giữ lựa chọn “Có mã CLB / mã giải”. Mỗi mã câu lạc bộ tạo được 3 tài khoản: Trưởng CLB, HLV và Trợ giảng.',
        boxes: [tour.rect(kinds)],
      );

      await tour.type('Họ và tên *', _coach);
      const positions = ['Trưởng CLB', 'Huấn luyện viên', 'Trợ giảng'];
      await tour.tap(_dropdown('Chức vụ trong câu lạc bộ *'));
      await tour.shot(
        'Nhập họ và tên, rồi chọn chức vụ của bạn trong câu lạc bộ. Mỗi chức vụ chỉ có một tài khoản.',
        boxes: [tour.union([for (final p in positions) find.text(p).last], pad: 10)],
      );
      await tour.tap(find.text('Huấn luyện viên').last);
      await tour.type('Số điện thoại *', '0123 456 789');
      await tour.shot(
        'Nhập số điện thoại (bắt buộc) để liên đoàn liên lạc khi cần.',
        boxes: [tour.rect(_field('Số điện thoại *'))],
      );

      await tour.type('Tên tài khoản * (dùng để đăng nhập)', _login);
      await tour.shot(
        'Đặt tên tài khoản: chữ không dấu, số, dấu chấm hoặc gạch ngang, ví dụ hlv.minhtuan. Lần sau bạn đăng nhập bằng tên này. Email không bắt buộc.',
        boxes: [tour.union([_field('Tên tài khoản * (dùng để đăng nhập)'), _field('Email liên hệ (không bắt buộc)')])],
      );
      await tour.type('Mật khẩu * (ít nhất 8 ký tự)', FakeRepository.password);
      await tour.type('Nhập lại mật khẩu *', FakeRepository.password);
      await tour.shot(
        'Đặt mật khẩu ít nhất 8 ký tự và nhập lại lần nữa. Hãy ghi nhớ: liên đoàn không xem được mật khẩu, chỉ đặt lại mật khẩu mới khi bạn quên.',
        boxes: [tour.union([_field('Mật khẩu * (ít nhất 8 ký tự)'), _field('Nhập lại mật khẩu *')])],
      );
      await tour.type('Mã câu lạc bộ / mã giải đấu *', _code);
      await tour.shot('Nhập mã câu lạc bộ mà liên đoàn đã cấp.', boxes: [tour.rect(_field('Mã câu lạc bộ / mã giải đấu *'))]);

      // Aside for heads of clubs: the founding decision and their other clubs.
      await tour.tap(_dropdown('Chức vụ trong câu lạc bộ *'));
      await tour.tap(find.text('Trưởng CLB').last);
      _picker.next = _art['decision'];
      final headFields = find.byKey(const ValueKey('head-clubs-sign-up'));
      await tour.tap(find.descendant(of: headFields, matching: _button(find.text('Chọn từ máy'))));
      expect(find.descendant(of: headFields, matching: find.text('Chọn ảnh khác')), findsOneWidget, reason: 'the decision was not picked');
      await tour.reveal(headFields, alignment: 0);
      await tour.shot(
        'Nếu bạn là Trưởng CLB: tải thêm ảnh quyết định thành lập câu lạc bộ. Làm Trưởng CLB của nhiều CLB thì thêm từng CLB ở đây, kèm quyết định; liên đoàn xác thực trước khi dùng.',
        boxes: [tour.rect(headFields)],
      );
      await tour.tap(_dropdown('Chức vụ trong câu lạc bộ *'));
      await tour.tap(find.text('Huấn luyện viên').last);

      final create = _button(_inGate(find.text('Tạo tài khoản')));
      await tour.reveal(create, alignment: 1);
      await tour.shot('Kiểm tra lại thông tin rồi bấm “Tạo tài khoản”.', boxes: [tour.rect(create)]);
      await tour.tap(create);
      await tour.shot(
        'Xong! Thông báo ở cuối trang nhắc tên tài khoản để đăng nhập lần sau.',
        boxes: [tour.rect(find.byType(SnackBar))],
      );
      await tester.pump(const Duration(seconds: 10));
      final account = find.ancestor(of: find.byTooltip('Đăng xuất'), matching: find.byType(Row)).first;
      await tour.shot(
        'Bạn đã vào tài khoản câu lạc bộ: tên và chức vụ hiện ở cuối thanh bên trái, cạnh nút đổi mật khẩu và nút đăng xuất.',
        boxes: [tour.rect(account)],
      );

      await tour.state.signOut();
      await tour.usePhone();
      await tour.shot(
        'Trên điện thoại: bấm biểu tượng đăng nhập ở góc trên bên phải, rồi làm các bước như trên.',
        boxes: [tour.rect(find.byTooltip('Đăng nhập'), pad: 4)],
      );
      await tour.card(
        'Bài tiếp theo',
        'ĐĂNG NHẬP VÀ\nNHẬP HỒ SƠ VÕ SINH',
        'karatelamdong.com',
      );
      tour.finish('Bài 1: Đăng ký tài khoản câu lạc bộ');
    } finally {
      _restoreDebugVars();
    }
  }, skip: true, timeout: timeout); // the club-code sign-up shown here gave way to personal Trưởng CLB codes on 2026-12-13: record it again

  testWidgets('Bài 2: đăng nhập và nhập hồ sơ võ sinh', (tester) async {
    final repo = _DemoRepository(coachAccount: true);
    final tour = _Tour(tester, 'bai-2-ho-so-vo-sinh', repo);
    debugDisableShadows = false; // real shadows instead of the test outlines
    try {
      await tour.card(
        'Hướng dẫn sử dụng website · Bài 2',
        'ĐĂNG NHẬP VÀ\nNHẬP HỒ SƠ VÕ SINH',
        'Thêm, sửa hồ sơ và chụp ảnh chân dung',
      );
      await tour.open();

      final signIn = _button(find.text('Đăng nhập · Đăng ký'));
      await tour.shot('Bấm “Đăng nhập · Đăng ký” ở cuối thanh bên trái.', boxes: [tour.rect(signIn)]);
      await tour.tap(signIn);
      await tour.type('Tên tài khoản hoặc email', _login);
      await tour.type('Mật khẩu', FakeRepository.password);
      final login = _button(_inGate(find.text('Đăng nhập')));
      await tour.shot(
        'Nhập tên tài khoản và mật khẩu đã đăng ký, rồi bấm “Đăng nhập”.',
        boxes: [tour.union([_field('Tên tài khoản hoặc email'), _field('Mật khẩu'), login])],
      );
      final forgot = find.text('Quên mật khẩu?');
      await tour.shot(
        'Quên mật khẩu: bấm “Quên mật khẩu?” để xem cách lấy lại. Tài khoản đăng ký bằng tên tài khoản thì liên hệ liên đoàn để được đặt mật khẩu mới.',
        boxes: [tour.rect(forgot)],
      );
      await tour.tap(login);

      final nav = find.descendant(of: find.byType(Sidebar), matching: find.text('Hồ sơ thành viên'));
      await tour.shot('Đăng nhập xong, vào mục “Hồ sơ thành viên”.', boxes: [tour.rect(find.ancestor(of: nav, matching: find.byType(InkWell)))]);
      await tour.tap(nav);

      final add = _button(find.text('Thêm hồ sơ'));
      await tour.shot(
        'Đây là hồ sơ của câu lạc bộ: Trưởng CLB, HLV, trợ giảng và võ sinh. Bấm “Thêm hồ sơ” để nhập người mới.',
        boxes: [tour.rect(add)],
      );
      await tour.tap(add);

      final portrait = find.widgetWithText(ImagePickField, 'Ảnh chân dung');
      await tour.shot(
        'Ảnh chân dung khung 3 × 4: bấm “Chụp ảnh” để chụp bằng camera, hoặc “Chọn từ máy” để lấy ảnh có sẵn.',
        boxes: [tour.rect(portrait)],
      );

      // The live camera only runs in a browser: its dialog is shown with a demo picture instead.
      final form = tester.element(find.byType(AthleteFormDialog));
      unawaited(showDialog<void>(context: form, builder: (_) => _CameraLookalike(photo: _art['giabao']!, taken: false)));
      await tour.settle();
      await tour.shot(
        'Lần đầu, trình duyệt hỏi quyền dùng camera: chọn “Cho phép”. Đặt khuôn mặt vào khung oval, nhìn thẳng, đủ sáng, rồi bấm “Chụp”.',
        boxes: [tour.rect(_button(find.text('Chụp')))],
      );
      Navigator.of(form).pop();
      unawaited(showDialog<void>(context: form, builder: (_) => _CameraLookalike(photo: _art['giabao']!, taken: true)));
      await tour.settle();
      await tour.shot(
        'Ảnh chưa đẹp thì bấm “Chụp lại”. Ưng ý thì bấm “Dùng ảnh này”.',
        boxes: [tour.rect(_button(find.text('Dùng ảnh này')))],
      );
      Navigator.of(form).pop();
      _picker.next = _art['giabao'];
      await tour.tap(find.descendant(of: portrait, matching: _button(find.text('Chụp ảnh'))));
      expect(find.descendant(of: portrait, matching: find.text('Chụp lại')), findsOneWidget, reason: 'the portrait was not picked');

      await tour.type('Họ và tên *', 'Trần Gia Bảo');
      await tour.type('Năm sinh *', '2016');
      await tour.reveal(portrait, alignment: 0);
      await tour.shot(
        'Ảnh đã vào khung. Nhập họ và tên, năm sinh (bắt buộc). Chức vụ để “Võ sinh”.',
        boxes: [tour.union([_field('Họ và tên *'), _field('Năm sinh *'), _field('Chức vụ *')])],
      );

      await tour.tap(_dropdown('Giới tính'));
      await tour.tap(find.text('Nam').last);
      await tour.tap(_dropdown('Cấp đai hiện tại'));
      await tour.shot(
        'Chọn giới tính và cấp đai hiện tại.',
        boxes: [tour.union([for (final b in kBeltRanks.take(6)) find.text(b).last], pad: 10)],
      );
      await tour.tap(find.text('Đai vàng').last);

      final certificate = find.widgetWithText(ImagePickField, 'Giấy chứng nhận 1');
      await tour.reveal(certificate, alignment: 1);
      await tour.shot(
        'Đã có chứng nhận cấp đai: nhập số, ngày cấp và chụp giấy chứng nhận (tối đa 3 giấy, khung A4 ngang hoặc dọc). Chưa có thì bỏ qua.',
        boxes: [tour.union([_field('Số chứng nhận cấp đai'), _field('Ngày cấp chứng nhận'), certificate])],
      );
      final save = _button(find.text('Lưu hồ sơ'));
      await tour.shot('Bấm “Lưu hồ sơ”.', boxes: [tour.rect(save)]);
      await tour.tap(save);

      final card = find.ancestor(of: find.text('Trần Gia Bảo'), matching: find.byType(AthleteProfileCard));
      expect(tour.state.visibleAthletes.where((a) => a.fullName == 'Trần Gia Bảo').single.portraitPath, isNotNull);
      await tour.reveal(card);
      await tour.shot('Hồ sơ mới đã có trong danh sách, kèm ảnh chân dung và cấp đai.', boxes: [tour.rect(card)]);

      await tour.tap(find.descendant(of: card, matching: find.byTooltip('Thao tác')));
      final edit = find.ancestor(of: find.text('Chỉnh sửa'), matching: find.byType(PopupMenuItem<String>));
      await tour.shot(
        'Cần sửa: bấm nút ba chấm trên thẻ, rồi chọn “Chỉnh sửa”. (Chọn “Xem hồ sơ” để xem đầy đủ.)',
        boxes: [tour.rect(edit)],
      );
      await tour.tap(edit);
      await tour.tap(_dropdown('Cấp đai hiện tại'));
      await tour.tap(find.text('Đai cam').last);
      final saveChanges = _button(find.text('Lưu thay đổi'));
      await tour.reveal(_field('Cấp đai hiện tại'));
      await tour.shot(
        'Sửa thông tin cần thay đổi, ví dụ cấp đai mới, rồi bấm “Lưu thay đổi”.',
        boxes: [tour.rect(_field('Cấp đai hiện tại')), tour.rect(saveChanges)],
      );
      await tour.tap(saveChanges);

      final search = find.byWidgetPredicate((w) => w is AppTextField && w.hint == 'Tìm theo tên, năm sinh, số điện thoại…');
      await tour.tap(search);
      await tester.enterText(find.descendant(of: search, matching: find.byType(EditableText)), 'bảo');
      await tour.settle();
      final filters = find.ancestor(of: search, matching: find.byType(Wrap)).first;
      await tour.shot(
        'Tìm nhanh theo tên, năm sinh, số điện thoại; lọc theo chức vụ, cấp đai; xem dạng thẻ hoặc bảng.',
        boxes: [tour.rect(filters)],
      );
      await tester.enterText(find.descendant(of: search, matching: find.byType(EditableText)), '');
      FocusManager.instance.primaryFocus?.unfocus();

      await tour.usePhone();
      await tour.tap(_button(find.text('Thêm hồ sơ')));
      final phonePortrait = find.widgetWithText(ImagePickField, 'Ảnh chân dung');
      await tour.shot(
        'Trên điện thoại cũng làm như vậy. Chụp cho võ sinh thì bấm “Camera sau” trong khung chụp để dùng camera sau của máy.',
        boxes: [tour.rect(find.descendant(of: phonePortrait, matching: _button(find.text('Chụp ảnh'))), pad: 4)],
      );
      await tour.card(
        'Lưu ý',
        'ĐỂ YÊN 30 PHÚT,\nTRANG TỰ ĐĂNG XUẤT',
        'Để bảo vệ dữ liệu. Đăng nhập lại bằng tên tài khoản và mật khẩu.',
      );
      tour.finish('Bài 2: Đăng nhập và nhập hồ sơ võ sinh');
    } finally {
      _restoreDebugVars();
    }
  }, skip: _out.isEmpty, timeout: timeout);
}

/// flutter_test expects these back at their test values when a test ends.
void _restoreDebugVars() {
  debugNetworkImageHttpClientProvider = null;
  debugDisableShadows = true;
}

// ------------------------------------------------------------------ finders

Finder _field(String label) => find.widgetWithText(AppField, label);

Finder _dropdown(String label) =>
    find.descendant(of: _field(label), matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField));

/// The button (filled, outlined or text) around [label].
Finder _button(Finder label) => find.ancestor(of: label, matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

Finder _inGate(Finder f) => find.descendant(of: find.byType(AccessGate), matching: f);

// ------------------------------------------------------------------ recorder

class _Tour {
  _Tour(this.tester, this.name, this.repo);

  final WidgetTester tester;
  final String name;
  final _DemoRepository repo;
  final _shotKey = GlobalKey();
  final _steps = <Map<String, Object?>>[];
  late final Directory _dir = Directory('$_out/$name')..createSync(recursive: true);
  late AppState state;
  Size _logical = _desktop;

  bool get _onPhone => _logical == _phone;

  Future<void> _resize(Size logical, double ratio) async {
    _logical = logical;
    tester.view.devicePixelRatio = ratio;
    tester.view.physicalSize = logical * ratio;
    addTearDown(tester.view.reset);
    await tester.pump();
  }

  /// Title card (black, like the home page band).
  Future<void> card(String kicker, String title, String subtitle) async {
    final onPhone = _onPhone;
    await _resize(_desktop, _ratio);
    await tester.pumpWidget(RepaintBoundary(
      key: _shotKey,
      child: MaterialApp(debugShowCheckedModeBanner: false, home: _TitleCard(kicker: kicker, title: title, subtitle: subtitle)),
    ));
    await settle();
    _steps.add({'image': await _save(), 'kind': 'card'});
    if (onPhone) _logical = _phone;
  }

  Future<void> open() async {
    await _resize(_desktop, _ratio);
    debugNetworkImageHttpClientProvider = () => _DemoHttp(repo.files);
    state = AppState(repo);
    await tester.pumpWidget(RepaintBoundary(key: _shotKey, child: LienDoanApp(state: state)));
    await state.init();
    await settle();
  }

  Future<void> usePhone() async {
    await _resize(_phone, 2);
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

  Rect rect(Finder f, {double pad = 6}) => tester.getRect(f.first).inflate(pad);

  Rect union(List<Finder> fs, {double pad = 6}) =>
      fs.map((f) => tester.getRect(f.first)).reduce((a, b) => a.expandToInclude(b)).inflate(pad);

  /// Scrolls [f] into view: 0 = top of its scroll area, 0.5 = middle, 1 = bottom.
  Future<void> reveal(Finder f, {double alignment = 0.5}) async {
    final context = tester.element(f.first);
    if (Scrollable.maybeOf(context) != null) await Scrollable.ensureVisible(context, alignment: alignment);
    await settle();
  }

  /// Scrolls [f] to the middle only when part of it is hidden, by the screen edge or by the area
  /// it scrolls in (so the sidebar stays put).
  Future<void> _show(Finder f) async {
    final r = tester.getRect(f.first);
    var view = Offset.zero & _logical;
    final scrollable = Scrollable.maybeOf(tester.element(f.first));
    if (scrollable != null) {
      final box = scrollable.context.findRenderObject()! as RenderBox;
      view = view.intersect(box.localToGlobal(Offset.zero) & box.size);
    }
    if (r.top < view.top || r.bottom > view.bottom || r.left < view.left || r.right > view.right) await reveal(f);
  }

  Future<void> tap(Finder f) async {
    await settle(); // a closing dialog would still catch the tap
    await _show(f);
    await tester.tap(f.first, warnIfMissed: false);
    await settle();
  }

  Future<void> type(String label, String text) async {
    final input = find.descendant(of: _field(label), matching: find.byType(EditableText));
    await _show(input);
    await tester.enterText(input.first, text);
    await settle();
  }

  /// Saves the current screen with its caption and the boxes to highlight.
  Future<void> shot(String caption, {List<Rect> boxes = const []}) async {
    await settle();
    final screen = Offset.zero & _logical;
    final visible = [for (final b in boxes) b.intersect(screen)];
    if (!_onPhone) {
      _steps.add({
        'image': await _save(),
        'kind': 'screen',
        'caption': caption,
        'boxes': [for (final b in visible) _fraction(b, _logical)],
      });
      return;
    }
    // Phone: the screen sits in a phone outline on the right of a 1920 × 1080 frame.
    final height = 920.0, width = height * _phone.width / _phone.height;
    final glass = Rect.fromLTWH(_video.width - 230 - width, (_video.height - height) / 2, width, height);
    final k = width / _phone.width;
    final image = await _grab(2);
    final bytes = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        Offset.zero & _video,
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(_video.width, _video.height), [UIColor.sidebar, UIColor.boardBlack]),
      );
      final body = RRect.fromRectAndRadius(glass.inflate(16), const Radius.circular(58));
      canvas.drawRRect(body.shift(const Offset(0, 18)), Paint()..color = UIColor.cameraDim..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30));
      canvas.drawRRect(body, Paint()..color = UIColor.boardBlack);
      canvas.drawRRect(body, Paint()..color = UIColor.homeLine..style = PaintingStyle.stroke..strokeWidth = 2);
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(glass, const Radius.circular(42)));
      canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        glass,
        Paint()..filterQuality = FilterQuality.high,
      );
      canvas.restore();
      final framed = await recorder.endRecording().toImage(_video.width.round(), _video.height.round());
      return _encode(framed);
    });
    image.dispose();
    final file = _nextName();
    File('${_dir.path}/$file').writeAsBytesSync(bytes!);
    _steps.add({
      'image': file,
      'kind': 'phone',
      'caption': caption,
      'boxes': [
        for (final b in visible)
          _fraction(Rect.fromLTWH(glass.left + b.left * k, glass.top + b.top * k, b.width * k, b.height * k), _video),
      ],
    });
  }

  void finish(String title) {
    File('${_dir.path}/cursor.png').writeAsBytesSync(_art['cursor']!);
    File('${_dir.path}/steps.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert({'title': title, 'steps': _steps}));
  }

  String _nextName() => '${(_steps.length + 1).toString().padLeft(2, '0')}.png';

  Future<ui.Image> _grab(double ratio) async {
    final boundary = _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await tester.runAsync(() => boundary.toImage(pixelRatio: ratio)))!;
  }

  Future<String> _save() async {
    final image = await _grab(_ratio);
    final bytes = await tester.runAsync(() => _encode(image));
    final file = _nextName();
    File('${_dir.path}/$file').writeAsBytesSync(bytes!);
    return file;
  }
}

List<double> _fraction(Rect r, Size size) => [
      for (final v in [r.left / size.width, r.top / size.height, r.width / size.width, r.height / size.height])
        (v * 10000).roundToDouble() / 10000,
    ];

Future<Uint8List> _encode(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

// ------------------------------------------------------------------ demo data

class _DemoRepository extends FakeRepository {
  _DemoRepository({bool coachAccount = false}) {
    clubList
      ..clear()
      ..add(Club(id: 'c1', name: _club, accessCode: _code, codeExpiresAt: DateTime(2099)));
    contactList
      ..clear()
      ..add(const ClubContact(id: 'c1', name: _club, area: 'Đà Lạt', athletes: 7));
    athleteList
      ..clear()
      ..addAll([
        _member('bao', 'Trần Quốc Bảo', 1982, 'Nam', 'Huyền đai Tam đẳng', MemberPosition.clubHead),
        _member('tuan', _coach, 1994, 'Nam', 'Huyền đai Nhất đẳng', MemberPosition.coach),
        _member('ha', 'Nguyễn Thu Hà', 2003, 'Nữ', 'Đai nâu cấp 1', MemberPosition.assistant),
        _member('huy', 'Nguyễn Gia Huy', 2012, 'Nam', 'Đai xanh dương', MemberPosition.student),
        _member('anh', 'Phạm Ngọc Anh', 2013, 'Nữ', 'Đai xanh lá', MemberPosition.student),
        _member('minh', 'Võ Đức Minh', 2014, 'Nam', 'Đai cam', MemberPosition.student),
        _member('ngoc', 'Hoàng Bảo Ngọc', 2015, 'Nữ', 'Đai vàng', MemberPosition.student),
      ]);
    if (coachAccount) {
      users[loginToEmail(_login)] = (null, 'c1', _coach);
      positions[loginToEmail(_login)] = MemberPosition.coach;
    }
  }

  /// Storage path → picture, served by [_DemoHttp].
  final files = <String, Uint8List>{};

  Athlete _member(String key, String name, int year, String gender, String belt, MemberPosition position) {
    final path = 'c1/$key.png';
    files[path] = _art[key]!;
    return Athlete(
      id: 'm-$key',
      clubId: 'c1',
      fullName: name,
      birthYear: year,
      gender: gender,
      beltRank: belt,
      position: position,
      portraitPath: path,
    );
  }

  /// Keeps every field (through JSON, like the server), the portrait included.
  @override
  Future<Athlete> saveAthlete(Athlete athlete) async {
    final saved = Athlete.fromJson({...athlete.toJson(), 'id': athlete.id ?? 'm-new-${athleteList.length}'});
    athleteList
      ..removeWhere((a) => a.id == saved.id)
      ..add(saved);
    return saved;
  }

  @override
  Future<String> uploadImage({required String clubId, required Uint8List bytes, required String mimeType}) async {
    final path = '$clubId/upload-${files.length}.png';
    files[path] = bytes;
    return path;
  }

  @override
  Future<Map<String, String>> imageUrls(Iterable<String> paths) async => {
        for (final p in paths)
          if (files.containsKey(p)) p: 'https://demo.invalid/$p',
      };
}

/// Image picker that returns [next] for both the camera and the file chooser.
class _Picker extends ImagePickerPlatform {
  Uint8List? next;

  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async {
    final bytes = next;
    return bytes == null ? null : XFile.fromData(bytes, mimeType: 'image/png', name: 'anh.png');
  }
}

/// Serves the demo pictures to Image.network.
class _DemoHttp implements HttpClient {
  _DemoHttp(this.files);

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

// ------------------------------------------------------------------ cards and camera

class _TitleCard extends StatelessWidget {
  const _TitleCard({required this.kicker, required this.title, required this.subtitle});

  final String kicker;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Material(
        color: UIColor.boardBlack,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(84, 56, 84, 52),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const FederationLogo(size: 64),
              const SizedBox(width: 16),
              Text('LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG', style: AppTextStyle.display(24, UIColor.white)),
            ]),
            const Spacer(),
            Text(kicker.toUpperCase(), style: AppTextStyle.eyebrow.copyWith(fontSize: 16, color: UIColor.boardGold)),
            const SizedBox(height: 14),
            Text(title, style: AppTextStyle.display(62, UIColor.white, height: 1.15)),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              color: UIColor.homeRed,
              child: Text(subtitle, style: AppTextStyle.h2.copyWith(fontSize: 21, color: UIColor.white)),
            ),
            const Spacer(),
            Text('karatelamdong.com', style: AppTextStyle.brand.copyWith(fontSize: 15, color: UIColor.sidebarMuted)),
          ]),
        ),
      );
}

/// What the in-page camera shows (it only runs in a browser): live view with the oval, or the shot.
class _CameraLookalike extends StatelessWidget {
  const _CameraLookalike({required this.photo, required this.taken});

  final Uint8List photo;
  final bool taken;

  @override
  Widget build(BuildContext context) {
    const guide = CameraGuide.portrait;
    return AppDialog(
      title: guide.title,
      subtitle: guide.hint,
      maxWidth: 520,
      body: Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 302,
            height: 403,
            child: Stack(fit: StackFit.expand, children: [
              Image.memory(photo, fit: BoxFit.cover),
              if (!taken) CustomPaint(painter: _OvalGuide()),
            ]),
          ),
        ),
      ),
      actions: taken
          ? [
              AppOutlineButton(label: 'Chụp lại', icon: Icons.refresh_rounded, onPressed: () {}),
              AppButton(label: 'Dùng ảnh này', icon: Icons.check_rounded, onPressed: () {}),
            ]
          : [AppButton(label: 'Chụp', icon: Icons.camera_alt_rounded, onPressed: () {})],
    );
  }
}

/// The portrait guide of the camera dialog: dimmed outside an oval, shoulder line, corner marks.
class _OvalGuide extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final face = Rect.fromCenter(center: Offset(size.width / 2, size.height * 0.42), width: size.width * 0.56, height: size.height * 0.52);
    final window = Path()..addOval(face);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addPath(window, Offset.zero),
      Paint()..color = UIColor.cameraDim,
    );
    final line = Paint()
      ..color = UIColor.cameraGuide
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawPath(window, line);
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.08, size.height)
        ..quadraticBezierTo(size.width * 0.12, size.height * 0.74, size.width / 2, size.height * 0.72)
        ..quadraticBezierTo(size.width * 0.88, size.height * 0.74, size.width * 0.92, size.height),
      Paint()
        ..color = UIColor.cameraGuideSoft
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final corner = Paint()
      ..color = UIColor.cameraGuide
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final r = Rect.fromLTRB(14, 14, size.width - 14, size.height - 14);
    for (final (p, dx, dy) in [(r.topLeft, 1.0, 1.0), (r.topRight, -1.0, 1.0), (r.bottomLeft, 1.0, -1.0), (r.bottomRight, -1.0, -1.0)]) {
      canvas.drawLine(p, p.translate(22 * dx, 0), corner);
      canvas.drawLine(p, p.translate(0, 22 * dy), corner);
    }
  }

  @override
  bool shouldRepaint(_OvalGuide old) => false;
}

// ------------------------------------------------------------------ fonts and drawings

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

typedef _Look = ({Color skin, Color hair, int style, Color bg});

/// Cartoon portraits in a white karate gi. Style 0: short hair, 1: long hair, 2: bun.
const _looks = <String, _Look>{
  'bao': (skin: Color(0xFFE3B48E), hair: Color(0xFF2A211D), style: 0, bg: Color(0xFFD9E4EC)),
  'tuan': (skin: Color(0xFFD9A47C), hair: Color(0xFF1E1A18), style: 0, bg: Color(0xFFE7E1D3)),
  'ha': (skin: Color(0xFFF0C7A6), hair: Color(0xFF3A2A22), style: 1, bg: Color(0xFFE9DCE4)),
  'huy': (skin: Color(0xFFE8BC97), hair: Color(0xFF2D2420), style: 0, bg: Color(0xFFDDE9DF)),
  'anh': (skin: Color(0xFFF2CDB0), hair: Color(0xFF2B1F1B), style: 2, bg: Color(0xFFE4E0F0)),
  'minh': (skin: Color(0xFFDDAA83), hair: Color(0xFF231C19), style: 0, bg: Color(0xFFF0E3D4)),
  'ngoc': (skin: Color(0xFFF1C9AA), hair: Color(0xFF34251F), style: 1, bg: Color(0xFFDCE8EE)),
  'giabao': (skin: Color(0xFFEBC09C), hair: Color(0xFF2A201C), style: 0, bg: Color(0xFFE2E6EA)),
};

Future<Map<String, Uint8List>> _drawArt() async => {
      for (final MapEntry(:key, :value) in _looks.entries) key: await _png(const Size(300, 400), (c, s) => _portrait(c, s, value)),
      'decision': await _png(const Size(420, 594), _decision),
      'cursor': await _png(const Size(64, 64), _cursor),
    };

Future<Uint8List> _png(Size size, void Function(Canvas canvas, Size size) draw) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder), size);
  final image = await recorder.endRecording().toImage(size.width.round(), size.height.round());
  return _encode(image);
}

void _portrait(Canvas c, Size s, _Look look) {
  final w = s.width, h = s.height, cx = w / 2;
  final shade = Color.lerp(look.skin, const Color(0xFF6B3B22), 0.22)!;
  c.drawRect(
    Offset.zero & s,
    Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [look.bg, Color.lerp(look.bg, const Color(0xFF8A96A0), 0.25)!]),
  );
  final head = Rect.fromCenter(center: Offset(cx, h * 0.4), width: w * 0.4, height: h * 0.37);
  if (look.style == 1) {
    // long hair falls behind the shoulders
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(head.left - w * 0.05, head.top, head.right + w * 0.05, h * 0.78), Radius.circular(w * 0.18)),
      Paint()..color = look.hair,
    );
  }
  c.drawRect(Rect.fromLTWH(cx - w * 0.075, h * 0.52, w * 0.15, h * 0.2), Paint()..color = shade);
  // white gi with crossed lapels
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
  // ears, face
  for (final side in [-1.0, 1.0]) {
    c.drawOval(Rect.fromCenter(center: Offset(cx + side * w * 0.2, h * 0.42), width: w * 0.07, height: h * 0.075), Paint()..color = shade);
  }
  c.drawOval(head, Paint()..color = look.skin);
  // hair on top, with a side fringe
  final hair = Path()
    ..moveTo(head.left - w * 0.01, head.center.dy - h * 0.005)
    ..arcTo(head.inflate(w * 0.012), math.pi, math.pi, false)
    ..quadraticBezierTo(head.right - w * 0.02, head.top + h * 0.1, cx + w * 0.04, head.top + h * 0.085)
    ..quadraticBezierTo(cx - w * 0.1, head.top + h * 0.075, head.left - w * 0.01, head.center.dy - h * 0.005)
    ..close();
  c.drawPath(hair, Paint()..color = look.hair);
  if (look.style == 2) c.drawCircle(Offset(cx, head.top - h * 0.015), w * 0.075, Paint()..color = look.hair);
  // eyes, brows, smile, cheeks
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

/// A founding decision on A4: text lines only, a title bar and a red seal.
void _decision(Canvas c, Size s) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFFFFFFF));
  final grey = Paint()..color = const Color(0xFFC9CDD1);
  void line(double x, double y, double width, {double height = 6}) =>
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, width, height), const Radius.circular(3)), grey);
  line(w * 0.08, h * 0.06, w * 0.3);
  line(w * 0.12, h * 0.085, w * 0.22);
  line(w * 0.56, h * 0.06, w * 0.36);
  line(w * 0.6, h * 0.085, w * 0.28);
  c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.3, h * 0.16, w * 0.4, 12), const Radius.circular(4)),
    Paint()..color = const Color(0xFF5C6670),
  );
  line(w * 0.22, h * 0.2, w * 0.56);
  for (var i = 0; i < 14; i++) {
    line(w * 0.1, h * 0.27 + i * h * 0.03, w * (i % 4 == 3 ? 0.55 : 0.8));
  }
  line(w * 0.58, h * 0.74, w * 0.3);
  final seal = Paint()
    ..color = const Color(0xCCD0342C)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4;
  c.drawCircle(Offset(w * 0.68, h * 0.83), w * 0.1, seal);
  c.drawCircle(Offset(w * 0.68, h * 0.83), w * 0.07, seal..strokeWidth = 2);
  line(w * 0.6, h * 0.93, w * 0.24);
}

/// Mouse pointer: white arrow with a dark outline and a soft shadow.
void _cursor(Canvas c, Size s) {
  final arrow = Path()
    ..moveTo(0, 0)
    ..lineTo(0, 40)
    ..lineTo(10, 30.5)
    ..lineTo(17.5, 47)
    ..lineTo(25, 43.5)
    ..lineTo(17.5, 27.5)
    ..lineTo(31, 27.5)
    ..close();
  final placed = arrow.shift(const Offset(8, 6));
  c.drawPath(placed.shift(const Offset(2, 3)), Paint()
    ..color = const Color(0x66000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
  c.drawPath(placed, Paint()..color = const Color(0xFFFFFFFF));
  c.drawPath(
    placed,
    Paint()
      ..color = const Color(0xFF111111)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeJoin = StrokeJoin.round,
  );
}
