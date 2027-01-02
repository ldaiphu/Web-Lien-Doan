import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// The club or organiser that stands behind the certificates and cards, shown on their pages.
class VerifyingUnit {
  final String name;
  final String representative;
  final String title;
  final String phone;
  final String address;

  /// The service provider has looked at who the unit is.
  final bool checked;

  const VerifyingUnit({
    required this.name,
    required this.representative,
    required this.title,
    this.phone = '',
    this.address = '',
    this.checked = false,
  });

  factory VerifyingUnit.fromJson(Map<String, dynamic> j) => VerifyingUnit(
        name: j['name'] as String,
        representative: j['representative'] as String,
        title: j['title'] as String,
        phone: j['phone'] as String? ?? '',
        address: j['address'] as String? ?? '',
        checked: j['checked'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() =>
      {'name': name, 'representative': representative, 'title': title, 'phone': phone, 'address': address, 'checked': checked};
}

/// Gives the pages below the unit to show.
class VerifyingUnitScope extends InheritedWidget {
  final VerifyingUnit unit;

  const VerifyingUnitScope({super.key, required this.unit, required super.child});

  static VerifyingUnit? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<VerifyingUnitScope>()?.unit;

  @override
  bool updateShouldNotify(VerifyingUnitScope old) => old.unit != unit;
}

class _UnitSection extends StatelessWidget {
  const _UnitSection();

  @override
  Widget build(BuildContext context) {
    final u = VerifyingUnitScope.of(context);
    if (u == null) return const SizedBox.shrink();
    return _Section(
      title: 'ĐƠN VỊ XÁC THỰC',
      color: UIColor.white,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(u.name.toUpperCase(), style: AppTextStyle.h3.copyWith(color: UIColor.verifyNavy, letterSpacing: 0.4)),
        const SizedBox(height: 6),
        _line(u.title, u.representative),
        if (u.phone.isNotEmpty) _line('Điện thoại', u.phone),
        if (u.address.isNotEmpty) _line('Địa chỉ', u.address),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(u.checked ? Icons.verified_rounded : Icons.info_outline_rounded, size: 18, color: u.checked ? UIColor.verifyGreen : UIColor.red),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              u.checked ? 'Sổ Võ Đường đã kiểm tra thông tin đơn vị này.' : 'Sổ Võ Đường chưa kiểm tra thông tin đơn vị này.',
              style: AppTextStyle.body.copyWith(color: u.checked ? UIColor.ink : UIColor.redText),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Text('Đơn vị xác thực chịu trách nhiệm về nội dung. Cần đối chiếu thêm, hãy liên hệ đơn vị.', style: AppTextStyle.small),
      ]),
    );
  }
}

/// Public page a certificate's QR code opens (`/xac-nhan/<code>`): whether the
/// certificate is valid, who holds it, for which tournament / exam, and who issued it.
class CertificatePage extends StatefulWidget {
  final String code;

  const CertificatePage({super.key, required this.code});

  @override
  State<CertificatePage> createState() => _CertificatePageState();
}

class _CertificatePageState extends State<CertificatePage> {
  late Future<Certificate?> _future = _load();

  Future<Certificate?> _load() => AppScope.read(context).repo.verifyCertificate(widget.code);

  @override
  void didUpdateWidget(CertificatePage old) {
    super.didUpdateWidget(old);
    if (old.code != widget.code) _future = _load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Certificate?>(
        future: _future,
        builder: (context, snap) {
          final loading = snap.connectionState != ConnectionState.done;
          final c = snap.data;
          final failed = snap.hasError;
          final Widget? status;
          if (loading) {
            status = null;
          } else if (failed) {
            status = const _StatusPill(text: 'Không kiểm tra được', ok: false, icon: Icons.wifi_off_rounded);
          } else if (c == null) {
            status = const _StatusPill(text: 'Mã không hợp lệ', ok: false, icon: Icons.close_rounded);
          } else if (c.revoked) {
            status = const _StatusPill(text: 'Giấy chứng nhận đã bị thu hồi', ok: false, icon: Icons.block_rounded);
          } else if (c.feePending) {
            status = const _StatusPill(text: 'Chưa xác nhận lệ phí thăng đai', ok: false, icon: Icons.hourglass_top_rounded);
          } else {
            status = const _StatusPill(text: 'Giấy chứng nhận hợp lệ', ok: true, icon: Icons.check_rounded);
          }
          return VerifyScaffold(
            issuer: VerifyingUnitScope.of(context)?.name ?? c?.issuer ?? kFederationName,
            status: status,
            footer: 'Mã giấy chứng nhận: ${widget.code.toUpperCase()}',
            body: loading
                ? const SizedBox.shrink()
                : (c == null
                    ? _Missing(
                        code: widget.code,
                        failed: failed,
                        onRetry: () => setState(() => _future = _load()),
                      )
                    : _Details(c)),
          );
        },
      );
}

/// Frame shared by the QR pages: navy header with logo and status, content, footer line.
class VerifyScaffold extends StatelessWidget {
  final String issuer;
  final String heading;

  /// Status pill (null while loading).
  final Widget? status;
  final Widget body;
  final String footer;

  const VerifyScaffold({
    super.key,
    required this.issuer,
    this.heading = 'XÁC NHẬN',
    required this.status,
    required this.body,
    required this.footer,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: UIColor.page,
        body: Column(children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(children: [
                Container(
                  width: double.infinity,
                  color: UIColor.verifyNavy,
                  padding: const EdgeInsets.fromLTRB(16, 26, 16, 22),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(children: [
                        const FederationLogo(size: 56),
                        const SizedBox(height: 10),
                        Text(
                          issuer.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: AppTextStyle.eyebrow.copyWith(color: UIColor.white, fontSize: 13, letterSpacing: 0.6),
                        ),
                        const SizedBox(height: 4),
                        Text(heading, textAlign: TextAlign.center, style: AppTextStyle.banner.copyWith(color: UIColor.white, fontSize: 36)),
                        const SizedBox(height: 12),
                        status ?? const SizedBox(height: 44, child: Center(child: CircularProgressIndicator(color: UIColor.white))),
                      ]),
                    ),
                  ),
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Padding(padding: const EdgeInsets.all(14), child: body),
                  ),
                ),
              ]),
            ),
          ),
          Container(
            width: double.infinity,
            color: UIColor.verifyNavy,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            child: Text(footer, textAlign: TextAlign.center, style: AppTextStyle.small.copyWith(color: UIColor.sidebarText)),
          ),
        ]),
      );
}

class _StatusPill extends StatelessWidget {
  final String text;
  final bool ok;
  final IconData icon;

  const _StatusPill({required this.text, required this.ok, required this.icon});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(color: ok ? UIColor.verifyGreen : UIColor.red, borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: UIColor.white, size: 26),
          const SizedBox(width: 8),
          Flexible(child: Text(text, textAlign: TextAlign.center, style: AppTextStyle.h2.copyWith(color: UIColor.white))),
        ]),
      );
}

class _Section extends StatelessWidget {
  final String title;
  final Color color;
  final Widget child;
  final bool check;

  const _Section({required this.title, required this.color, required this.child, this.check = false});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: UIColor.line),
          boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 12, offset: Offset(0, 3))],
        ),
        child: Stack(children: [
          if (check)
            const Positioned(right: 8, bottom: -6, child: Icon(Icons.check_rounded, size: 130, color: UIColor.verifyCheck)),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppTextStyle.h3.copyWith(color: UIColor.redText, letterSpacing: 0.8)),
              const SizedBox(height: 10),
              child,
            ]),
          ),
        ]),
      );
}

Widget _line(String label, String? value) => Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Text.rich(TextSpan(children: [
        TextSpan(text: '$label: ', style: AppTextStyle.body.copyWith(color: UIColor.textLabel)),
        TextSpan(text: (value == null || value.isEmpty) ? '—' : value, style: AppTextStyle.body.copyWith(color: UIColor.ink)),
      ])),
    );

/// Photo beside name, gender, birth year and club.
class _Person extends StatelessWidget {
  final String? portraitPath;
  final String fullName;
  final String? gender;
  final int? birthYear;
  final String? clubName;

  const _Person({required this.portraitPath, required this.fullName, this.gender, this.birthYear, this.clubName});

  @override
  Widget build(BuildContext context) {
    final photo = StorageImage(
      path: portraitPath,
      width: 120,
      height: 160,
      radius: 10,
      fallback: Container(
        width: 120,
        height: 160,
        decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(10)),
        child: const Icon(Icons.person_rounded, size: 56, color: UIColor.dashed),
      ),
    );
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(fullName.toUpperCase(), style: AppTextStyle.h2.copyWith(color: UIColor.verifyNavy, fontSize: 22)),
      const SizedBox(height: 6),
      _line('Giới tính', gender),
      _line('Năm sinh', birthYear?.toString()),
      _line('Đơn vị', clubName),
    ]);
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 330) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [photo, const SizedBox(height: 12), info]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(12)),
          child: photo,
        ),
        const SizedBox(width: 16),
        Expanded(child: info),
      ]);
    });
  }
}

class _Details extends StatelessWidget {
  final Certificate c;

  const _Details(this.c);

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Section(
        title: 'THÔNG TIN CÁ NHÂN',
        color: UIColor.white,
        child: _Person(
          portraitPath: c.portraitPath,
          fullName: c.fullName,
          gender: c.gender,
          birthYear: c.birthYear,
          clubName: c.clubName,
        ),
      ),
      _Section(
        title: c.forBelt ? 'THÔNG TIN KỲ THI THĂNG ĐAI' : 'THÔNG TIN GIẢI ĐẤU',
        color: UIColor.verifyGreenSoft,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.eventName.toUpperCase(), style: AppTextStyle.h3.copyWith(color: UIColor.verifyNavy, letterSpacing: 0.4)),
          const SizedBox(height: 6),
          _line(c.forBelt ? 'Cấp đai được công nhận' : 'Thành tích', c.detail),
          _line('Chứng chỉ', 'Giấy chứng nhận'),
          _line('Thời gian', formatDate(c.eventDate)),
        ]),
      ),
      _Section(
        title: 'THÔNG TIN GIẤY CHỨNG NHẬN',
        color: UIColor.verifySlateSoft,
        check: !c.revoked && !c.feePending,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Đơn vị cấp:', style: AppTextStyle.body.copyWith(color: UIColor.textLabel)),
          Text(c.issuer.toUpperCase(), style: AppTextStyle.bodyStrong.copyWith(color: UIColor.ink)),
          _line('Ngày cấp', formatDate(c.issuedOn)),
          _line('Người ký', c.signerName?.toUpperCase()),
          _line('Chức vụ', c.signerTitle),
          _line('Mã chứng nhận', c.code.toUpperCase()),
          if (c.feePending) ...[
            const SizedBox(height: 8),
            Text(
              'Giấy chứng nhận có hiệu lực khi ban tổ chức xác nhận câu lạc bộ đã nộp đủ lệ phí thi thăng đai.',
              style: AppTextStyle.body.copyWith(color: UIColor.redText),
            ),
          ],
        ]),
      ),
      const _UnitSection(),
    ]);
  }
}

class _Missing extends StatelessWidget {
  final String code;
  final bool failed;
  final VoidCallback onRetry;
  final bool card;

  const _Missing({required this.code, required this.failed, required this.onRetry, this.card = false});

  @override
  Widget build(BuildContext context) => _Section(
        title: failed ? 'KHÔNG KẾT NỐI ĐƯỢC' : 'KHÔNG TÌM THẤY',
        color: UIColor.white,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            failed
                ? 'Không kiểm tra được mã lúc này. Kiểm tra kết nối mạng rồi thử lại.'
                : card
                    ? 'Không có thẻ nào mang mã "${code.toUpperCase()}". Thẻ có thể là giả, đã bị hủy đăng ký, '
                        'hoặc mã QR bị hỏng. Liên hệ đơn vị ghi trên giấy để được xác minh.'
                    : 'Không có giấy chứng nhận nào mang mã "${code.toUpperCase()}". '
                        'Giấy chứng nhận có thể là giả, hoặc mã QR bị hỏng. Liên hệ đơn vị ghi trên giấy để được xác minh.',
            style: AppTextStyle.body,
          ),
          if (failed) ...[
            const SizedBox(height: 12),
            AppOutlineButton(label: 'Thử lại', icon: Icons.refresh_rounded, onPressed: onRetry),
          ],
        ]),
      );
}

/// Public page a tournament card's QR code opens (`/the/<code>`): who holds the card,
/// for which tournament, and whether it is valid (the club's fees are confirmed).
class CardCheckPage extends StatefulWidget {
  final String code;

  const CardCheckPage({super.key, required this.code});

  @override
  State<CardCheckPage> createState() => _CardCheckPageState();
}

class _CardCheckPageState extends State<CardCheckPage> {
  late Future<CardCheck?> _future = _load();

  Future<CardCheck?> _load() => AppScope.read(context).repo.verifyCard(widget.code);

  @override
  void didUpdateWidget(CardCheckPage old) {
    super.didUpdateWidget(old);
    if (old.code != widget.code) _future = _load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<CardCheck?>(
        future: _future,
        builder: (context, snap) {
          final loading = snap.connectionState != ConnectionState.done;
          final c = snap.data;
          final failed = snap.hasError;
          final Widget? status;
          if (loading) {
            status = null;
          } else if (failed) {
            status = const _StatusPill(text: 'Không kiểm tra được', ok: false, icon: Icons.wifi_off_rounded);
          } else if (c == null) {
            status = const _StatusPill(text: 'Mã thẻ không hợp lệ', ok: false, icon: Icons.close_rounded);
          } else if (!c.feeConfirmed) {
            status = const _StatusPill(text: 'Thẻ chưa hợp lệ: chưa xác nhận lệ phí', ok: false, icon: Icons.hourglass_top_rounded);
          } else {
            status = _StatusPill(text: c.official ? 'Thẻ cán bộ hợp lệ' : 'Thẻ vận động viên hợp lệ', ok: true, icon: Icons.check_rounded);
          }
          return VerifyScaffold(
            issuer: VerifyingUnitScope.of(context)?.name ?? kFederationName,
            heading: 'XÁC NHẬN THẺ',
            status: status,
            footer: 'Mã thẻ: ${widget.code.toUpperCase()}',
            body: loading
                ? const SizedBox.shrink()
                : (c == null
                    ? _Missing(code: widget.code, failed: failed, card: true, onRetry: () => setState(() => _future = _load()))
                    : _CardDetails(c)),
          );
        },
      );
}

class _CardDetails extends StatelessWidget {
  final CardCheck c;

  const _CardDetails(this.c);

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Section(
          title: 'THÔNG TIN CÁ NHÂN',
          color: UIColor.white,
          child: _Person(
            portraitPath: c.portraitPath,
            fullName: c.fullName,
            gender: c.gender,
            birthYear: c.birthYear,
            clubName: c.clubName,
          ),
        ),
        _Section(
          title: 'THÔNG TIN GIẢI ĐẤU',
          color: UIColor.verifyGreenSoft,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((c.tournamentName ?? '—').toUpperCase(), style: AppTextStyle.h3.copyWith(color: UIColor.verifyNavy, letterSpacing: 0.4)),
            const SizedBox(height: 6),
            _line('Thẻ', c.official ? 'Cán bộ đơn vị' : 'Vận động viên'),
            _line(c.official ? 'Chức danh' : 'Nội dung thi đấu', c.categories.join(c.official ? ', ' : '; ')),
            _line('Thời gian', c.startDate == null ? null : formatDateRange(c.startDate!, c.days)),
            _line('Địa điểm', c.location),
          ]),
        ),
        _Section(
          title: 'LỆ PHÍ',
          color: UIColor.verifySlateSoft,
          check: c.feeConfirmed,
          child: Text(
            c.feeConfirmed
                ? 'Đơn vị đã nộp đủ lệ phí thi đấu (đã được ban tổ chức xác nhận). Thẻ có hiệu lực tại giải.'
                : 'Ban tổ chức chưa xác nhận đơn vị nộp đủ lệ phí thi đấu. Thẻ có hiệu lực sau khi ban tổ chức '
                    'hoặc thư ký giải xác nhận.',
            style: AppTextStyle.body.copyWith(color: c.feeConfirmed ? UIColor.ink : UIColor.redText),
          ),
        ),
        const _UnitSection(),
      ]);
}
