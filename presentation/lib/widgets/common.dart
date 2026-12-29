import 'dart:ui' as ui;
import 'dart:ui';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/default_art.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/camera_dialog.dart';
import 'package:presentation/widgets/club_logo.dart';
import 'package:presentation/widgets/color_picker.dart';
import 'package:presentation/widgets/head_clubs.dart';
import 'package:presentation/widgets/privacy_policy.dart';
import 'package:ui_kit/ui_kit.dart';

/// The round federation badge on a hairline white ring. Masters may replace the logo ("Quản trị
/// viên" → "Giao diện"); the bundled one is the fallback. Plain margins around a round emblem in
/// the picture itself are found once per picture and left out, so they never thicken the ring.
class FederationLogo extends StatefulWidget {
  final double size;

  const FederationLogo({super.key, required this.size});

  static const asset = 'assets/images/logo.png';

  /// Width of the white ring: as thin as still shows on a dark background.
  static double ringOf(double size) => (size * 0.008).clamp(0.5, 2.0);

  @override
  State<FederationLogo> createState() => _FederationLogoState();
}

/// Where a round emblem sits in its picture, in parts of the picture's longest side: its centre
/// measured from the picture's centre, and its diameter.
typedef _Emblem = ({double dx, double dy, double size});

class _FederationLogoState extends State<FederationLogo> {
  static const _whole = (dx: 0.0, dy: 0.0, size: 1.0);

  /// Emblems found so far, by address or asset.
  static final _found = <String, _Emblem>{};

  String? _key;
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_measure, onError: (_, _) => _stop());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final url = context.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier?.logoUrl;
    final key = url ?? FederationLogo.asset;
    if (key == _key) return;
    _key = key;
    _stop();
    if (_found.containsKey(key)) return;
    _stream = _provider(context, url).resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  ImageProvider _provider(BuildContext context, String? url) => shownSize(
        context,
        url == null ? const AssetImage(FederationLogo.asset) : NetworkImage(url) as ImageProvider,
        widget.size,
        widget.size,
      );

  void _stop() {
    _stream?.removeListener(_listener);
    _stream = null;
  }

  Future<void> _measure(ImageInfo info, bool _) async {
    final key = _key!;
    _stop();
    try {
      _found[key] = await _emblemOf(info.image);
    } catch (_) {
      _found[key] = _whole;
    } finally {
      info.dispose();
    }
    if (mounted) setState(() {});
  }

  /// Looks at a small copy on white (the badge's own background), so a pale halo or stray
  /// transparent specks around the emblem count as margin.
  static Future<_Emblem> _emblemOf(ui.Image image) async {
    const side = 400;
    final scale = side / (image.width > image.height ? image.width : image.height);
    final w = image.width * scale;
    final h = image.height * scale;
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawColor(UIColor.white, BlendMode.src)
      ..drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH((side - w) / 2, (side - h) / 2, w, h),
        Paint()..filterQuality = FilterQuality.medium,
      );
    final picture = recorder.endRecording();
    final small = await picture.toImage(side, side);
    picture.dispose();
    final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
    small.dispose();
    final box = data == null ? null : findLogoBox(data.buffer.asUint8List(), side, side);
    if (box == null || !box.round) return _whole;
    return (
      dx: (box.left + box.width / 2) / side - 0.5,
      dy: (box.top + box.height / 2) / side - 0.5,
      size: (box.width > box.height ? box.width : box.height) / side,
    );
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final url = context.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier?.logoUrl;
    final ring = FederationLogo.ringOf(widget.size);
    final inner = widget.size - 2 * ring;
    final emblem = _found[url ?? FederationLogo.asset] ?? _whole;
    final fallback = Image.asset(
      FederationLogo.asset,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Logo Liên đoàn Karate tỉnh Lâm Đồng',
    );
    return Container(
      width: widget.size,
      height: widget.size,
      padding: EdgeInsets.all(ring),
      decoration: const BoxDecoration(color: UIColor.white, shape: BoxShape.circle),
      child: ClipOval(
        child: Transform.scale(
          scale: 1 / emblem.size,
          child: Transform.translate(
            offset: Offset(-emblem.dx * inner, -emblem.dy * inner),
            child: url == null
                ? fallback
                : Image(
                    image: _provider(context, url),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                    semanticLabel: 'Logo Liên đoàn Karate tỉnh Lâm Đồng',
                    errorBuilder: (_, _, _) => fallback,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Scrollable page body with responsive padding, the global notice and load errors.
class PageBody extends StatelessWidget {
  final List<Widget> children;

  const PageBody({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pad = contentPadding(context);
    // each page has its own background colour, chosen by masters with the button at the top
    final which = AppState.pageColorOf(state.page);
    final background = which == null ? UIColor.page : state.federationColor(which);
    // SizedBox.expand: the shell gives loose constraints, and a short page must still be coloured to the bottom
    final colors = state.isMaster && which != null;
    return SizedBox.expand(
      child: ColoredBox(
        color: background,
        child: AppBackdrop(
          dark: UIColor.isDark(background),
          child: PageScrollView(
      padding: EdgeInsets.fromLTRB(pad, isWide(context) ? 34 : 20, pad, 60),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (state.canGoBack || colors) ...[
              Row(children: [
                if (state.canGoBack) const PageBackButton(),
                const Spacer(),
                if (colors) FederationColorButton(which: which, label: 'Đổi màu nền'),
              ]),
              const SizedBox(height: 12),
            ],
            if (state.notice != null) ...[
              AppNotice(state.notice!, error: state.noticeIsError, onClose: state.clearNotice),
              const SizedBox(height: 18),
            ],
            if (state.loadError != null) ...[
              AppNotice(state.loadError!, error: true),
              const SizedBox(height: 18),
            ],
            ...children,
          ]),
        ),
      ),
          ),
        ),
      ),
    );
  }
}

/// "Quay lại": the page before this one, as it was left; Trang chủ when the site was opened on
/// this page (a link in a new tab, another site), so the button never leaves the site.
class PageBackButton extends StatelessWidget {
  const PageBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Tooltip(
      message: state.history.hasPrevious ? 'Quay lại trang trước' : 'Về Trang chủ',
      child: AppOutlineButton(
        key: const ValueKey('page-back'),
        label: 'Quay lại',
        icon: Icons.arrow_back_rounded,
        compact: true,
        onPressed: state.goBack,
      ),
    );
  }
}

/// A page's filters and choices come back with it when the browser returns to the page (back
/// button, "Quay lại"): [restoreOnBack] gets what [keepOnBack] gave when the page was left. Keys
/// are shared by every widget of the page, so each names its own ('admin-tab').
mixin KeepOnBack<T extends StatefulWidget> on State<T> {
  late final AppState _keeper;

  Map<String, Object?> keepOnBack();

  void restoreOnBack(Map<String, Object?> kept);

  @override
  void initState() {
    super.initState();
    _keeper = AppScope.read(context);
    final kept = _keeper.history.restored;
    if (kept.isNotEmpty) restoreOnBack(kept);
    _keeper.history.keep(this, keepOnBack);
  }

  @override
  void dispose() {
    _keeper.history.forget(this);
    super.dispose();
  }
}

/// The vertical scroll view of a page. When the browser comes back to the page (back button,
/// "Quay lại"), it scrolls back to where the page was left, once the content is long enough.
class PageScrollView extends StatefulWidget {
  final EdgeInsetsGeometry? padding;
  final Widget child;

  const PageScrollView({super.key, this.padding, required this.child});

  @override
  State<PageScrollView> createState() => _PageScrollViewState();
}

class _PageScrollViewState extends State<PageScrollView> {
  static const _key = 'scroll';

  final _controller = ScrollController();
  late final AppState _state;
  double? _jumped;

  @override
  void initState() {
    super.initState();
    _state = AppScope.read(context);
    final target = _state.history.restored[_key];
    _state.history.keep(this, () => {_key: _controller.hasClients ? _controller.offset : 0.0});
    if (target is num && target > 0) _restore(target.toDouble(), 0);
  }

  /// Content may still be arriving (statistics, pictures): tries again for up to 2 seconds of
  /// frames, and stops as soon as the person scrolls.
  void _restore(double target, int tries) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted || !_controller.hasClients) return;
        final p = _controller.position;
        if (p.pixels != (_jumped ?? 0)) return;
        final reachable = p.maxScrollExtent >= target;
        final to = reachable ? target : p.maxScrollExtent;
        if (to != p.pixels) {
          _controller.jumpTo(to);
          _jumped = to;
        }
        if (!reachable && tries < 120) _restore(target, tries + 1);
      })
      ..scheduleFrame();
  }

  @override
  void dispose() {
    _state.history.forget(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(controller: _controller, padding: widget.padding, child: widget.child);
}

/// Blurred photo with a centered card asking for a code (club or admin).
class GatePanel extends StatelessWidget {
  final Widget child;

  const GatePanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(children: [
          Positioned.fill(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
              child: Image.asset(
                pickArt(kGateArt, context.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier?.federation.gateBackground).asset,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const Positioned.fill(child: ColoredBox(color: UIColor.gateTint)),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 35, horizontal: isPhone(context) ? 12 : 24),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 440),
                padding: const EdgeInsets.all(25),
                decoration: BoxDecoration(
                  color: UIColor.white.withValues(alpha: 0.93),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 42, offset: Offset(0, 14))],
                ),
                child: child,
              ),
            ),
          ),
        ]),
      );
}

/// Sign-in / coach sign-up card shown where data needs an account.
/// Visitors browse public pages freely; this appears only on data pages.
class AccessGate extends StatefulWidget {
  final String message;

  /// Start on the coach sign-up tab.
  final bool register;

  /// Federation login only (no coach sign-up tab).
  final bool staffOnly;

  /// Called after a successful sign-in / sign-up (e.g. to close a dialog).
  final VoidCallback? onDone;

  /// Shows a close button (dialog use).
  final VoidCallback? onClose;

  const AccessGate({
    super.key,
    required this.message,
    this.register = false,
    this.staffOnly = false,
    this.onDone,
    this.onClose,
  });

  @override
  State<AccessGate> createState() => _AccessGateState();
}

class _AccessGateState extends State<AccessGate> {
  late bool _register = widget.register && !widget.staffOnly;
  final _email = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _unit = TextEditingController();

  /// What kind of account a sign-up makes.
  _SignupKind _kind = _SignupKind.head;

  /// A tournament-only account for a unit outside the federation.
  bool get _guest => _kind == _SignupKind.guest;
  String? _tournamentId;
  bool _busy = false;
  String? _error;

  /// A Trưởng CLB first types name and phone (the request of 2026-12-14): the rest of the form shows
  /// once the federation's list says yes. Tournament codes are gone (2026-12-22).
  SignupCode? _checked;

  /// The login the last check suggested, replaced by the next check unless the person changed it.
  String _filledUsername = '';

  /// Step 1 of a Trưởng CLB: name and phone, not checked yet.
  bool get _checkStep => _register && _headByName && _checked == null;

  /// A Trưởng CLB found in the federation's list by name and phone.
  bool get _headByName => _kind == _SignupKind.head;

  @override
  void dispose() {
    for (final c in [_email, _username, _password, _confirm, _name, _phone, _unit]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Checks name and phone against the federation's list of Trưởng CLB, then shows the rest of the
  /// form; a login is suggested from the name.
  Future<void> _check() async {
    final name = _name.text.trim();
    String? problem;
    if (name.length < 2) problem = 'Vui lòng nhập họ và tên Trưởng CLB.';
    if (phoneNumbers(_phone.text).isEmpty) problem ??= 'Vui lòng nhập số điện thoại (8–12 chữ số).';
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final state = AppScope.read(context);
      final info = await state.headSignupMatch(name, _phone.text);
      if (!mounted) return;
      void fill(TextEditingController c, String? value, String previous, void Function(String) remember) {
        final v = value?.trim() ?? '';
        if (v.isEmpty || (c.text.trim().isNotEmpty && c.text != previous)) return;
        c.text = v;
        remember(v);
      }

      setState(() {
        _checked = info;
        // found by name and phone: both stay as typed (the server takes the federation's spelling)
        if (info.head) {
          fill(_username, usernameFrom(info.fullName ?? name), _filledUsername, (v) => _filledUsername = v);
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_checkStep) return _check();
    final email = _email.text.trim(), password = _password.text;
    final username = _username.text.trim().toLowerCase();
    String? problem;
    if ((_register ? username : email).isEmpty || password.isEmpty) {
      problem = _register ? 'Vui lòng nhập tên tài khoản và mật khẩu.' : 'Vui lòng nhập tên tài khoản (hoặc email) và mật khẩu.';
    }
    if (_register) {
      if (_name.text.trim().isEmpty) problem = 'Vui lòng nhập họ và tên.';
      // brief "điều chỉnh lần 5": every account level must leave a phone number
      if (phoneNumbers(_phone.text).isEmpty) problem ??= 'Vui lòng nhập số điện thoại (8–12 chữ số).';
      if (!isValidUsername(username)) {
        problem ??= 'Tên tài khoản gồm 3–32 ký tự: chữ không dấu, số, dấu chấm, gạch ngang (ví dụ: hlv.quangtrung).';
      }
      if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) problem ??= 'Email liên hệ không hợp lệ.';
      if (password.length < 8) problem ??= 'Mật khẩu cần ít nhất 8 ký tự.';
      if (_confirm.text != password) problem ??= 'Mật khẩu nhập lại không khớp.';
      if (_guest) {
        if (_tournamentId == null) problem ??= 'Vui lòng chọn giải đấu đang mở đăng ký.';
        final unit = _unit.text.trim();
        if (unit.length < 2 || unit.length > 120) problem ??= 'Vui lòng nhập tên đơn vị (2–120 ký tự).';
      }
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_register) {
        final club = await state.registerCoach(
          username: username,
          email: email.isEmpty ? null : email,
          password: password,
          fullName: _name.text,
          phone: _phone.text,
          headByName: _headByName,
          tournamentId: _guest ? _tournamentId : null,
          unitName: _guest ? _unit.text : null,
        );
        final done = state.isClubless
            ? 'Đã tạo tài khoản Trưởng CLB. Lần sau đăng nhập bằng tên tài khoản "$username". '
                'Bước tiếp theo: điền hồ sơ Trưởng CLB để liên đoàn xác thực.'
            : 'Đã tạo tài khoản giải đấu cho đơn vị $club. '
                'Lần sau đăng nhập bằng tên tài khoản "$username".';
        messenger.showSnackBar(SnackBar(content: Text(done), duration: const Duration(seconds: 8)));
      } else {
        await state.signIn(email, password);
      }
      widget.onDone?.call();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget tab(bool register, String label) {
      final selected = _register == register;
      return Expanded(
        child: Material(
          color: selected ? UIColor.white : UIColor.transparent,
          borderRadius: BorderRadius.circular(8),
          elevation: selected ? 1 : 0,
          shadowColor: UIColor.shadow,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() {
              _register = register;
              _error = null;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: AppTextStyle.label.copyWith(color: selected ? UIColor.ink : UIColor.textMuted),
              ),
            ),
          ),
        ),
      );
    }

    return GatePanel(
      child: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Text(
                widget.staffOnly
                    ? 'Đăng nhập liên đoàn'
                    : (_register
                        ? (_guest
                            ? 'Đăng ký tài khoản giải đấu'
                            : 'Đăng ký tài khoản Trưởng CLB')
                        : 'Đăng nhập để tiếp tục'),
                style: AppTextStyle.h3.copyWith(fontSize: 17),
              ),
            ),
            if (widget.onClose != null)
              IconButton(
                onPressed: widget.onClose,
                tooltip: 'Đóng',
                icon: const Icon(Icons.close_rounded, size: 18, color: UIColor.textMuted),
                style: IconButton.styleFrom(backgroundColor: UIColor.iconBg, fixedSize: const Size(32, 32)),
              ),
          ]),
          const SizedBox(height: 8),
          Text(
            _register
                ? switch (_kind) {
                    _SignupKind.head => 'Liên đoàn lập sẵn danh sách Trưởng CLB. Bạn nhập đúng họ tên và số điện thoại đã báo cho '
                        'liên đoàn để tạo tài khoản, rồi điền hồ sơ và thêm câu lạc bộ. Tài khoản HLV và trợ giảng do Trưởng CLB tạo.',
                    _SignupKind.guest => 'Đơn vị ngoài liên đoàn tạo tài khoản giải đấu: chỉ dùng để đăng ký thi đấu cho '
                        'giải đã chọn. Thông tin tài khoản tự xóa 7 ngày sau khi giải kết thúc; mã QR của thẻ đã xác nhận vẫn được giữ.',
                  }
                : widget.message,
            style: AppTextStyle.body.copyWith(color: UIColor.textMuted),
          ),
          if (!widget.staffOnly) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(10)),
              child: Row(children: [tab(false, 'Đăng nhập'), tab(true, 'Đăng ký tài khoản')]),
            ),
          ],
          const SizedBox(height: 14),
          if (_register) ...[
            _AccountKindSwitch(
              kind: _kind,
              onChanged: (v) => setState(() {
                if (v != _kind) _checked = null;
                _kind = v;
                _error = null;
              }),
            ),
            const SizedBox(height: 12),
            if (_checkStep) ...[
              Text(
                'Bước 1/2: nhập họ tên và số điện thoại đúng như đã báo cho liên đoàn, rồi bấm "Kiểm tra".',
                style: AppTextStyle.muted,
              ),
              const SizedBox(height: 10),
              AppTextField(
                key: const ValueKey('signup-head-name'),
                label: 'Họ và tên Trưởng CLB *',
                controller: _name,
                maxLength: 120,
                autofillHints: const [AutofillHints.name],
              ),
              const SizedBox(height: 12),
              AppTextField(
                key: const ValueKey('signup-head-phone'),
                label: 'Số điện thoại *',
                controller: _phone,
                keyboardType: TextInputType.phone,
                maxLength: 30,
                autofillHints: const [AutofillHints.telephoneNumber],
                onSubmitted: (_) => _check(),
              ),
            ] else if (_headByName) ...[
              _CheckedHead(
                info: _checked!,
                phone: _phone.text.trim(),
                onChange: _busy
                    ? null
                    : () => setState(() {
                          _checked = null;
                          _error = null;
                        }),
              ),
              const SizedBox(height: 12),
            ] else ...[
              // a unit outside the federation, for one tournament
              _OpenTournamentPicker(value: _tournamentId, onChanged: (v) => setState(() => _tournamentId = v)),
              const SizedBox(height: 12),
              AppTextField(label: 'Tên đơn vị / câu lạc bộ *', controller: _unit, maxLength: 120),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Họ và tên người phụ trách *',
                controller: _name,
                maxLength: 120,
                autofillHints: const [AutofillHints.name],
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Số điện thoại *',
                controller: _phone,
                keyboardType: TextInputType.phone,
                maxLength: 30,
                autofillHints: const [AutofillHints.telephoneNumber],
              ),
              const SizedBox(height: 12),
            ],
          ],
          if (!_checkStep) ...[
            if (_register) ...[
              AppTextField(
                label: 'Tên tài khoản * (dùng để đăng nhập)',
                hint: 'ví dụ: hlv.quangtrung',
                controller: _username,
                maxLength: 32,
                autofillHints: const [AutofillHints.newUsername],
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _username,
                builder: (_, v, _) => _filledUsername.isNotEmpty && v.text == _filledUsername
                    ? Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('Gợi ý từ họ tên; bạn đổi được (chữ không dấu, số, dấu chấm).', style: AppTextStyle.muted),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Email liên hệ (không bắt buộc)',
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
              ),
            ] else
              AppTextField(
                label: 'Tên tài khoản hoặc email',
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.username, AutofillHints.email],
              ),
            const SizedBox(height: 12),
            AppTextField(
              label: _register ? 'Mật khẩu * (ít nhất 8 ký tự)' : 'Mật khẩu',
              controller: _password,
              obscure: true,
              autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
              onSubmitted: _register ? null : (_) => _submit(),
            ),
            if (_register) ...[
              const SizedBox(height: 12),
              AppTextField(
                label: 'Nhập lại mật khẩu *',
                controller: _confirm,
                obscure: true,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: (_) => _submit(),
              ),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: AppTextStyle.muted.copyWith(color: UIColor.redText)),
          ],
          if (_register && !_checkStep) ...[
            const SizedBox(height: 10),
            const PrivacyConsentLine('Khi bấm "Tạo tài khoản", bạn đồng ý với'),
          ],
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            AppButton(
              key: _checkStep ? ValueKey(_headByName ? 'signup-check-head' : 'signup-check-code') : null,
              label: _checkStep ? (_headByName ? 'Kiểm tra' : 'Kiểm tra mã') : (_register ? 'Tạo tài khoản' : 'Đăng nhập'),
              icon: _checkStep
                  ? Icons.arrow_forward_rounded
                  : (_register ? Icons.person_add_alt_1_outlined : Icons.login_rounded),
              loading: _busy,
              onPressed: _submit,
            ),
            if (!_register)
              TextButton(
                onPressed: () => showForgotPasswordDialog(context, _email.text),
                child: Text('Quên mật khẩu?', style: AppTextStyle.label.copyWith(color: UIColor.redText)),
              ),
          ]),
        ]),
      ),
    );
  }
}

/// The kinds of account a sign-up makes.
enum _SignupKind {
  /// A Trưởng CLB in the federation's list, found by name and phone.
  head,


  /// A tournament-only account of a unit outside the federation.
  guest,
}

/// "Trưởng CLB" or "Tài khoản giải đấu" (a unit outside the federation, for one tournament).
class _AccountKindSwitch extends StatelessWidget {
  final _SignupKind kind;
  final ValueChanged<_SignupKind> onChanged;
  const _AccountKindSwitch({required this.kind, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget choice(_SignupKind value, String label) => ChoiceChip(
          key: ValueKey('signup-kind:${value.name}'),
          label: Text(label),
          selected: kind == value,
          onSelected: (_) => onChanged(value),
          labelStyle: AppTextStyle.label.copyWith(color: kind == value ? UIColor.white : UIColor.ink),
          selectedColor: UIColor.red,
          backgroundColor: UIColor.white,
          side: const BorderSide(color: UIColor.fieldLine),
          showCheckmark: false,
        );
    return Wrap(spacing: 8, runSpacing: 8, children: [
      choice(_SignupKind.head, 'Trưởng CLB'),
      choice(_SignupKind.guest, 'Tài khoản giải đấu'),
    ]);
  }
}

/// A Trưởng CLB found in the federation's list: the name as the federation wrote it, the phone, and
/// "Sửa" to go back to step 1.
class _CheckedHead extends StatelessWidget {
  final SignupCode info;
  final String phone;
  final VoidCallback? onChange;
  const _CheckedHead({required this.info, required this.phone, required this.onChange});

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('signup-checked-head'),
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(
          color: UIColor.successSoft,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: UIColor.success.withValues(alpha: 0.35)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.verified_outlined, size: 18, color: UIColor.success),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Có trong danh sách Trưởng CLB của liên đoàn', style: AppTextStyle.label.copyWith(color: UIColor.success)),
              const SizedBox(height: 2),
              Text(info.fullName ?? '—', style: AppTextStyle.bodyStrong),
              Text('Số điện thoại: $phone', style: AppTextStyle.body),
              const SizedBox(height: 4),
              Text('Bước 2/2: đặt tên tài khoản và mật khẩu để đăng nhập.', style: AppTextStyle.muted),
            ]),
          ),
          TextButton(
            key: const ValueKey('signup-change-head'),
            onPressed: onChange,
            child: Text('Sửa', style: AppTextStyle.label.copyWith(color: UIColor.redText)),
          ),
        ]),
      );
}

/// Tournaments open for registration right now, for the tournament account of a unit outside the federation.
class _OpenTournamentPicker extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  const _OpenTournamentPicker({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final open = [for (final t in AppScope.of(context).tournaments) if (t.isOpen && t.id != null) t];
    if (open.isEmpty) {
      return const AppNotice('Hiện chưa có giải đấu nào đang mở đăng ký.');
    }
    return AppDropdown<String?>(
      label: 'Giải đấu tham gia *',
      hint: 'Chọn giải đang mở đăng ký',
      value: open.any((t) => t.id == value) ? value : null,
      items: [for (final t in open) (t.id, t.name)],
      onChanged: onChanged,
    );
  }
}

/// Sign-in / coach sign-up as a popup, from anywhere (sidebar, home page).
Future<void> showAccessDialog(BuildContext context, {bool register = false}) => showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: UIColor.transparent,
        surfaceTintColor: UIColor.transparent,
        elevation: 0,
        insetPadding: EdgeInsets.all(isPhone(ctx) ? 8 : 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: SingleChildScrollView(
            child: AccessGate(
              message: 'Tài khoản câu lạc bộ và cán bộ liên đoàn đăng nhập bằng tên tài khoản (hoặc email đã đăng ký trước đây) và mật khẩu.',
              register: register,
              onDone: () => Navigator.of(ctx).pop(),
              onClose: () => Navigator.of(ctx).pop(),
            ),
          ),
        ),
      ),
    );

/// "Quên mật khẩu". Username accounts get no email, so the dialog first says who resets the
/// password: Zalo admin (masters) for Trưởng CLB, tournament and staff accounts, the Trưởng CLB for
/// its HLV and trợ giảng. Accounts registered with a real email can still ask for a reset link.
Future<void> showForgotPasswordDialog(BuildContext context, String login) => showDialog(
      context: context,
      builder: (ctx) => _ForgotPasswordDialog(login: login.contains('@') ? login.trim() : ''),
    );

class _ForgotPasswordDialog extends StatefulWidget {
  final String login;

  const _ForgotPasswordDialog({required this.login});

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final _email = TextEditingController(text: widget.login);
  // a real email typed at sign-in opens the email part at once
  late bool _byEmail = widget.login.isNotEmpty && !widget.login.endsWith('@$kUsernameDomain');
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Vui lòng nhập email đã dùng để đăng ký.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.read(context).sendPasswordReset(email);
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = AppScope.of(context).federation;
    final zalo = federationZaloUrl(f.zalo);
    final phones = phoneNumbers(f.phone);
    Widget who(IconData icon, String title, String text, {List<Widget> actions = const []}) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(12)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AppIconBadge(icon, red: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppTextStyle.bodyStrong),
                const SizedBox(height: 3),
                Text(text, style: AppTextStyle.body),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ]),
            ),
          ]),
        );
    return AppDialog(
      title: 'Quên mật khẩu',
      maxWidth: 520,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('Tài khoản đăng nhập bằng tên tài khoản không nhận được email. Hãy nhờ người quản lý tài khoản đặt lại mật khẩu:',
            style: AppTextStyle.body),
        const SizedBox(height: 12),
        who(
          Icons.admin_panel_settings_outlined,
          'Trưởng CLB, tài khoản giải đấu, cán bộ liên đoàn',
          zalo != null || phones.isNotEmpty
              ? 'Nhắn quản trị viên liên đoàn, ghi rõ tên tài khoản. Quản trị viên đặt lại và gửi mật khẩu mới cho bạn.'
              : 'Liên hệ quản trị viên liên đoàn (trang Liên hệ), ghi rõ tên tài khoản. Quản trị viên đặt lại và gửi mật khẩu mới cho bạn.',
          actions: [
            if (zalo != null)
              AppButton(key: const ValueKey('forgot-zalo'), label: 'Nhắn Zalo admin', icon: Icons.chat_outlined, onPressed: () => openUrl(zalo)),
            for (final p in phones)
              AppOutlineButton(label: 'Gọi ${formatPhone(p)}', icon: Icons.call_outlined, compact: true, onPressed: () => openUrl(telUrl(p))),
          ],
        ),
        const SizedBox(height: 10),
        who(
          Icons.sports_martial_arts_rounded,
          'HLV và trợ giảng',
          'Nhờ Trưởng CLB của câu lạc bộ đặt lại mật khẩu trong mục “Câu lạc bộ của tôi”.',
        ),
        const SizedBox(height: 14),
        if (!_byEmail)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('forgot-by-email'),
              onPressed: () => setState(() => _byEmail = true),
              child: Text('Tài khoản đăng ký bằng email? Nhận liên kết đặt lại qua email',
                  style: AppTextStyle.label.copyWith(color: UIColor.redText)),
            ),
          )
        else if (_sent)
          AppNotice('Đã gửi thư đặt lại mật khẩu tới ${_email.text.trim()}. Mở thư và bấm vào liên kết để đặt mật khẩu mới.')
        else ...[
          Text('Tài khoản đăng ký bằng email: nhập email, liên đoàn gửi liên kết đặt lại mật khẩu.', style: AppTextStyle.small),
          const SizedBox(height: 8),
          AppTextField(label: 'Email', controller: _email, keyboardType: TextInputType.emailAddress, onSubmitted: (_) => _send()),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: AppTextStyle.muted.copyWith(color: UIColor.redText)),
          ],
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        if (_byEmail && !_sent)
          AppOutlineButton(label: 'Gửi liên kết', icon: Icons.mail_outline_rounded, onPressed: _busy ? null : _send),
      ],
    );
  }
}

/// New password for the signed-in account (also after opening a reset link).
Future<void> showChangePasswordDialog(BuildContext context, {bool fromResetLink = false}) => showDialog(
      context: context,
      barrierDismissible: !fromResetLink,
      builder: (ctx) => _ChangePasswordDialog(fromResetLink: fromResetLink),
    );

class _ChangePasswordDialog extends StatefulWidget {
  final bool fromResetLink;

  const _ChangePasswordDialog({required this.fromResetLink});

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final pw = _password.text;
    final problem = pw.length < 8
        ? 'Mật khẩu cần ít nhất 8 ký tự.'
        : (_confirm.text != pw ? 'Mật khẩu nhập lại không khớp.' : null);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.read(context).changePassword(pw);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Đã đổi mật khẩu.')));
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: widget.fromResetLink ? 'Đặt mật khẩu mới' : 'Đổi mật khẩu',
        maxWidth: 440,
        body: AutofillGroup(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            AppTextField(
              label: 'Mật khẩu mới (ít nhất 8 ký tự)',
              controller: _password,
              obscure: true,
              autofillHints: const [AutofillHints.newPassword],
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: 'Nhập lại mật khẩu mới',
              controller: _confirm,
              obscure: true,
              autofillHints: const [AutofillHints.newPassword],
              onSubmitted: (_) => _save(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: AppTextStyle.muted.copyWith(color: UIColor.redText)),
            ],
          ]),
        ),
        actions: [
          AppOutlineButton(
            label: 'Hủy',
            onPressed: () {
              if (widget.fromResetLink) AppScope.read(context).cancelPasswordRecovery();
              Navigator.of(context).pop();
            },
          ),
          AppButton(label: 'Lưu mật khẩu', icon: Icons.lock_reset_rounded, loading: _busy, onPressed: _save),
        ],
      );
}

/// dd/mm/yyyy text field with a calendar button. Empty is allowed unless [required].
class DateField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool required;
  final DateTime? firstDate;
  final DateTime? lastDate;

  const DateField({
    super.key,
    required this.label,
    required this.controller,
    this.required = false,
    this.firstDate,
    this.lastDate,
  });

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final first = firstDate ?? DateTime(now.year - 80);
    final last = lastDate ?? DateTime(now.year + 5, 12, 31);
    var initial = parseDate(controller.text) ?? now;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final d = await showDatePicker(context: context, firstDate: first, lastDate: last, initialDate: initial);
    if (d != null) controller.text = formatDate(d);
  }

  @override
  Widget build(BuildContext context) => AppField(
        label: label,
        child: TextFormField(
          controller: controller,
          style: AppTextStyle.input,
          keyboardType: TextInputType.datetime,
          validator: (v) {
            final t = v?.trim() ?? '';
            if (t.isEmpty) return required ? 'Vui lòng chọn ngày.' : null;
            return parseDate(t) == null ? 'Ngày không hợp lệ (dd/mm/yyyy).' : null;
          },
          decoration: appInputDecoration(hint: 'dd/mm/yyyy').copyWith(
            suffixIcon: IconButton(
              tooltip: 'Chọn ngày',
              icon: const Icon(Icons.calendar_month_outlined, size: 18, color: UIColor.iconMuted),
              onPressed: () => _pick(context),
            ),
          ),
        ),
      );
}

/// "Còn 5 ngày" / "Hạn chót hôm nay" / "Đã khóa đăng ký" pill for a registration deadline.
class DeadlinePill extends StatelessWidget {
  final DateTime? deadline;

  const DeadlinePill(this.deadline, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = deadline;
    if (d == null) return const AppPill('Đang mở đăng ký');
    final now = DateTime.now();
    if (now.isAfter(d)) return const AppPill('Đã khóa đăng ký', red: true);
    final days = d.toLocal().difference(now).inHours ~/ 24;
    return AppPill(days < 1 ? 'Hạn chót hôm nay' : 'Còn $days ngày đăng ký', red: days < 3);
  }
}

/// Bar shown on club pages: who is signed in for which club (or a club picker for staff).
class ClubBar extends StatelessWidget {
  /// Staff may choose "all clubs" on list pages but must pick one to register.
  final bool allowAllForAdmin;

  /// A button at the end of the staff bar (the tournaments page adds "Thêm đơn vị tham gia giải").
  final Widget? staffAction;

  const ClubBar({super.key, this.allowAllForAdmin = true, this.staffAction});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.isStaff) {
      return AppPanel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Wrap(spacing: 14, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const Icon(Icons.admin_panel_settings_outlined, size: 18, color: UIColor.iconFg),
          Text('${state.sessionLabel.split(':').first} đang xem:', style: AppTextStyle.bodyStrong),
          SizedBox(
            width: isPhone(context) ? double.infinity : 280,
            child: AppDropdown<String?>(
              value: state.adminClubId,
              hint: allowAllForAdmin ? 'Tất cả câu lạc bộ' : 'Chọn câu lạc bộ',
              items: [
                if (allowAllForAdmin) (null, 'Tất cả câu lạc bộ'),
                for (final c in state.pickableClubs(keep: state.adminClubId)) (c.id, c.label),
              ],
              onChanged: state.selectAdminClub,
            ),
          ),
          // the action itself changes things, so the bar is not read-only there
          if (!state.canEdit && staffAction == null) const AppPill('Chỉ xem', red: true),
          ?staffAction,
        ]),
      );
    }
    final club = state.session.club!;
    final coach = club.coachName;
    final head = state.isClubHead;
    return AppPanel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          // the club's own logo when it has one
          ClubLogo(
            name: club.clubName,
            path: state.contactFor(club.clubId)?.logoPath,
            size: 38,
            fallback: AppIconBadge(coach != null ? Icons.sports_martial_arts_rounded : Icons.verified_user_outlined, size: 38),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // a Trưởng CLB switches between their clubs from the club name
              if (head) _HeadClubMenu(current: club) else Text(club.clubName, style: AppTextStyle.clubBarName),
              Text(
                coach != null
                    ? '${club.position?.label ?? (club.fullAccess ? 'HLV' : 'Tài khoản giải đấu')} $coach'
                        // the username, not the technical address behind it
                        '${state.session.email == null ? '' : ' · ${loginName(state.session.email!)}'}'
                    : 'Mã có hiệu lực đến ${formatDateTime(club.expiresAt)}',
                style: AppTextStyle.clubBarSub,
              ),
            ]),
          ),
        ]),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (head)
            AppOutlineButton(
              label: 'Thêm CLB mới',
              icon: Icons.add_business_outlined,
              compact: true,
              onPressed: () => showAddHeadClubDialog(context),
            ),
          AppOutlineButton(
            label: 'Đăng xuất',
            icon: Icons.logout_rounded,
            compact: true,
            onPressed: () {
              final s = AppScope.read(context);
              coach != null ? s.signOut() : s.releaseClub();
            },
          ),
        ]),
      ]),
    );
  }
}

/// The club name of a Trưởng CLB as a dropdown: approved clubs switch at once, clubs waiting
/// for review are listed greyed out, and the last line opens "Câu lạc bộ của tôi".
class _HeadClubMenu extends StatefulWidget {
  final ClubAccess current;

  const _HeadClubMenu({required this.current});

  @override
  State<_HeadClubMenu> createState() => _HeadClubMenuState();
}

class _HeadClubMenuState extends State<_HeadClubMenu> {
  static const _manage = '__manage';
  bool _busy = false;

  Future<void> _select(String value) async {
    if (value == _manage) {
      await showMyClubsDialog(context);
      return;
    }
    if (value == widget.current.clubId) return;
    final state = AppScope.read(context);
    final name = state.headClubs.where((h) => h.clubId == value).firstOrNull?.clubName ?? '';
    setState(() => _busy = true);
    await runWithFeedback(context, () => state.switchHeadClub(value), success: 'Đã chuyển sang $name.');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final others = [for (final h in state.headClubs) if (h.clubId != widget.current.clubId) h];
    return PopupMenuButton<String>(
      tooltip: 'Chọn câu lạc bộ',
      color: UIColor.white,
      surfaceTintColor: UIColor.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: UIColor.line)),
      enabled: !_busy,
      position: PopupMenuPosition.under,
      onSelected: _select,
      itemBuilder: (_) => [
        PopupMenuItem(
          value: widget.current.clubId,
          child: Row(children: [
            const Icon(Icons.check_rounded, size: 18, color: UIColor.success),
            const SizedBox(width: 8),
            Flexible(child: Text(widget.current.clubName, style: AppTextStyle.bodyStrong)),
          ]),
        ),
        for (final h in others)
          PopupMenuItem(
            value: h.clubId ?? h.id,
            enabled: h.approved && h.clubId != null,
            child: Row(children: [
              const SizedBox(width: 26),
              Flexible(
                child: Text(
                  h.approved ? h.clubName : '${h.clubName} · ${h.status.label.toLowerCase()}',
                  style: h.approved ? AppTextStyle.body : AppTextStyle.small,
                ),
              ),
            ]),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: _manage,
          child: Row(children: [
            const Icon(Icons.apartment_outlined, size: 18, color: UIColor.iconFg),
            const SizedBox(width: 8),
            Flexible(child: Text('Câu lạc bộ của tôi…', style: AppTextStyle.body)),
          ]),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
        decoration: BoxDecoration(border: Border.all(color: UIColor.fieldLine), borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(widget.current.clubName, style: AppTextStyle.clubBarName, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 4),
          _busy
              ? const Padding(
                  padding: EdgeInsets.all(4),
                  child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: UIColor.red)),
                )
              : const Icon(Icons.arrow_drop_down_rounded, size: 26, color: UIColor.textMuted),
        ]),
      ),
    );
  }
}

/// Image from the private bucket (signed URL), with a placeholder when missing.
class StorageImage extends StatelessWidget {
  final String? path;
  final double width;
  final double height;
  final BoxFit fit;
  final String placeholder;
  final double radius;

  /// Shown instead of the text placeholder when there is no image (or it fails to load).
  final Widget? fallback;

  const StorageImage({
    super.key,
    required this.path,
    required this.width,
    required this.height,
    this.fit = BoxFit.cover,
    this.placeholder = '—',
    this.radius = 5,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final url = path == null ? null : state.imageUrls[path];
    if (path != null && url == null) state.loadImageUrls([path!]);
    final missing = fallback ?? AppImagePlaceholder(width: width, height: height, text: placeholder);
    if (url == null) return missing;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image(
        image: shownSize(context, NetworkImage(url), width, height),
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => missing,
      ),
    );
  }
}

/// [image] decoded no larger than a [width] × [height] box needs on this screen (twice its longest
/// side, so a picture of another shape still covers the box sharply). Portraits on the live site
/// weighed 0.8 MB on average; decoding each at its own 1400 × 1800 made long lists heavy on phones.
ImageProvider shownSize(BuildContext context, ImageProvider image, double width, double height) {
  if (!width.isFinite || !height.isFinite) return image;
  final side = ((width > height ? width : height) * MediaQuery.devicePixelRatioOf(context) * 2).ceil();
  return ResizeImage(image, width: side, height: side, policy: ResizeImagePolicy.fit);
}

/// Picks an image from the device (max 5 MB, resized to at most [maxWidth] × [maxHeight]), then
/// fitted to [kind] when given (a portrait is kept at 900 × 1200, a background at 2400 px).
Future<PickedImage?> pickImageFile(BuildContext context, {double maxWidth = 1400, double maxHeight = 1800, PictureKind? kind}) async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: maxWidth, maxHeight: maxHeight, imageQuality: 85);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (!context.mounted) return null;
  if (bytes.length > 5 * 1024 * 1024) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ảnh quá lớn (tối đa 5 MB).')));
    return null;
  }
  final picked = PickedImage(bytes, file.mimeType ?? 'image/jpeg');
  return kind == null ? picked : picked.fitted(kind);
}

/// Image chooser with a fixed-ratio preview (3×4 portrait or A4 certificate):
/// pick a file or take a photo with the camera.
class ImagePickField extends StatelessWidget {
  final String label;
  final String frameText;
  final double width;
  final double height;
  final PickedImage? picked;
  final String? existingPath;

  /// Already-saved image that is not in the private bucket (e.g. a public URL).
  final Widget? existingImage;
  final ValueChanged<PickedImage> onPicked;
  final VoidCallback onRemove;
  final String? note;

  /// Framing used by the "Chụp ảnh" button.
  final CameraGuide camera;

  /// How the image fills the frame (documents are shown whole).
  final BoxFit fit;

  const ImagePickField({
    super.key,
    required this.label,
    required this.frameText,
    required this.width,
    required this.height,
    required this.picked,
    required this.existingPath,
    this.existingImage,
    required this.onPicked,
    required this.onRemove,
    this.note,
    this.camera = CameraGuide.portrait,
    this.fit = BoxFit.cover,
  });

  static const _maxBytes = 5 * 1024 * 1024;

  Future<void> _takePhoto(BuildContext context) async {
    final photo = await takePhoto(context, camera);
    if (photo == null || !context.mounted) return;
    if (photo.bytes.length > _maxBytes) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ảnh quá lớn (tối đa 5 MB).')));
      return;
    }
    onPicked(photo);
  }

  Future<void> _pick(BuildContext context) async {
    final img = await pickImageFile(context, kind: pictureKindOf(camera));
    if (img != null) onPicked(img);
  }

  @override
  Widget build(BuildContext context) {
    final Widget preview;
    if (picked != null) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: ColoredBox(
          color: UIColor.iconBg,
          child: Image.memory(picked!.bytes, width: width, height: height, fit: fit),
        ),
      );
    } else if (existingPath != null) {
      preview = StorageImage(path: existingPath, width: width, height: height, placeholder: frameText, fit: fit);
    } else if (existingImage != null) {
      preview = ClipRRect(borderRadius: BorderRadius.circular(5), child: existingImage);
    } else {
      preview = AppImagePlaceholder(width: width, height: height, text: frameText);
    }
    final hasImage = picked != null || existingPath != null || existingImage != null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        // a required picture stands out until it is there
        border: label.contains('*') && !hasImage
            ? Border.all(color: UIColor.deadlineText, width: 1.5)
            : Border.all(color: UIColor.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppFieldLabel(label),
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
          preview,
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            AppOutlineButton(
              label: hasImage ? 'Chụp lại' : 'Chụp ảnh',
              icon: Icons.photo_camera_outlined,
              compact: true,
              onPressed: () => _takePhoto(context),
            ),
            const SizedBox(height: 8),
            AppOutlineButton(
              label: hasImage ? 'Chọn ảnh khác' : 'Chọn từ máy',
              icon: Icons.upload_outlined,
              compact: true,
              onPressed: () => _pick(context),
            ),
            if (hasImage) ...[
              const SizedBox(height: 8),
              AppOutlineButton(label: 'Xóa ảnh', icon: Icons.close_rounded, danger: true, compact: true, onPressed: onRemove),
            ],
          ]),
        ]),
        if (note != null) ...[const SizedBox(height: 8), Text(note!, style: AppTextStyle.small)],
      ]),
    );
  }
}

/// Asks for confirmation; returns true when confirmed.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Xóa',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AppDialog(
      title: title,
      maxWidth: 460,
      body: Text(message, style: AppTextStyle.body),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(ctx).pop(false)),
        AppButton(label: confirmLabel, onPressed: () => Navigator.of(ctx).pop(true)),
      ],
    ),
  );
  return ok ?? false;
}

/// Runs [action], showing its error (if any) in a snackbar. Returns true on success.
Future<bool> runWithFeedback(BuildContext context, Future<void> Function() action, {String? success}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text(AppException.from(e).message),
      backgroundColor: UIColor.redText,
    ));
    return false;
  }
}

/// Two-column form row on wide screens, single column on phones.
class FormRow extends StatelessWidget {
  final List<Widget> children;

  const FormRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 520) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 16), children[i]],
          ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 18), Expanded(child: children[i])],
        ]);
      });
}

/// Master only: replace a federation image (home photo, logo, board background) or go
/// back to the built-in one.
class BackgroundImageButton extends StatefulWidget {
  final FederationImage which;
  final String label;

  const BackgroundImageButton({super.key, required this.which, required this.label});

  @override
  State<BackgroundImageButton> createState() => _BackgroundImageButtonState();
}

class _BackgroundImageButtonState extends State<BackgroundImageButton> {
  bool _busy = false;

  String? _current(FederationInfo f) => switch (widget.which) {
        FederationImage.hero => f.heroPath,
        FederationImage.logo => f.logoPath,
        FederationImage.boardBackground => f.boardBgPath,
      };

  Future<void> _change({required bool reset}) async {
    final state = AppScope.read(context);
    PickedImage? img;
    if (!reset) {
      final logo = widget.which == FederationImage.logo;
      // backgrounds keep up to 3600 px, sharp on large high-density screens (bucket limit 5 MB)
      img = await pickImageFile(context, maxWidth: logo ? 800 : 3600, maxHeight: logo ? 800 : 2400, kind: logo ? PictureKind.logo : PictureKind.background);
      if (img == null || !mounted) return;
    }
    setState(() => _busy = true);
    await runWithFeedback(
      context,
      () => state.saveFederationImage(widget.which, img),
      success: reset ? 'Đã dùng lại ảnh mặc định.' : 'Đã đổi ảnh.',
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final custom = _current(AppScope.of(context).federation) != null;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      AppOutlineButton(
        label: widget.label,
        icon: widget.which == FederationImage.logo ? Icons.verified_outlined : Icons.wallpaper_rounded,
        compact: true,
        loading: _busy,
        onPressed: () => _change(reset: false),
      ),
      if (custom) AppOutlineButton(label: 'Ảnh mặc định', compact: true, onPressed: _busy ? null : () => _change(reset: true)),
    ]);
  }
}
