import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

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
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: UIColor.page,
        body: FutureBuilder<Certificate?>(
          future: _future,
          builder: (context, snap) {
            final loading = snap.connectionState != ConnectionState.done;
            final c = snap.data;
            final failed = snap.hasError;
            final Widget status;
            if (loading) {
              status = const SizedBox(height: 44, child: Center(child: CircularProgressIndicator(color: UIColor.white)));
            } else if (failed) {
              status = _StatusPill(text: 'Không kiểm tra được', ok: false, icon: Icons.wifi_off_rounded);
            } else if (c == null) {
              status = _StatusPill(text: 'Mã không hợp lệ', ok: false, icon: Icons.close_rounded);
            } else if (c.revoked) {
              status = _StatusPill(text: 'Giấy chứng nhận đã bị thu hồi', ok: false, icon: Icons.block_rounded);
            } else {
              status = _StatusPill(text: 'Giấy chứng nhận hợp lệ', ok: true, icon: Icons.check_rounded);
            }
            return Column(children: [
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
                              (c?.issuer ?? kFederationName).toUpperCase(),
                              textAlign: TextAlign.center,
                              style: AppTextStyle.eyebrow.copyWith(color: UIColor.white, fontSize: 13, letterSpacing: 0.6),
                            ),
                            const SizedBox(height: 4),
                            Text('XÁC NHẬN', style: AppTextStyle.banner.copyWith(color: UIColor.white, fontSize: 36)),
                            const SizedBox(height: 12),
                            status,
                          ]),
                        ),
                      ),
                    ),
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: loading
                              ? const SizedBox.shrink()
                              : (c == null
                                  ? _Missing(
                                      code: widget.code,
                                      failed: failed,
                                      onRetry: () => setState(() => _future = _load()),
                                    )
                                  : _Details(c)),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
              Container(
                width: double.infinity,
                color: UIColor.verifyNavy,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                child: Text(
                  'Mã giấy chứng nhận: ${widget.code.toUpperCase()}',
                  textAlign: TextAlign.center,
                  style: AppTextStyle.small.copyWith(color: UIColor.sidebarText),
                ),
              ),
            ]);
          },
        ),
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

class _Details extends StatelessWidget {
  final Certificate c;

  const _Details(this.c);

  @override
  Widget build(BuildContext context) {
    final photo = StorageImage(
      path: c.portraitPath,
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
      Text(c.fullName.toUpperCase(), style: AppTextStyle.h2.copyWith(color: UIColor.verifyNavy, fontSize: 22)),
      const SizedBox(height: 6),
      _line('Giới tính', c.gender),
      _line('Năm sinh', c.birthYear?.toString()),
      _line('Đơn vị', c.clubName),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Section(
        title: 'THÔNG TIN CÁ NHÂN',
        color: UIColor.white,
        child: LayoutBuilder(builder: (context, box) {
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
        }),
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
        check: !c.revoked,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Cơ quan cấp:', style: AppTextStyle.body.copyWith(color: UIColor.textLabel)),
          Text(c.issuer.toUpperCase(), style: AppTextStyle.bodyStrong.copyWith(color: UIColor.ink)),
          _line('Ngày cấp', formatDate(c.issuedOn)),
          _line('Người ký', c.signerName?.toUpperCase()),
          _line('Chức vụ', c.signerTitle),
          _line('Mã chứng nhận', c.code.toUpperCase()),
        ]),
      ),
    ]);
  }
}

class _Missing extends StatelessWidget {
  final String code;
  final bool failed;
  final VoidCallback onRetry;

  const _Missing({required this.code, required this.failed, required this.onRetry});

  @override
  Widget build(BuildContext context) => _Section(
        title: failed ? 'KHÔNG KẾT NỐI ĐƯỢC' : 'KHÔNG TÌM THẤY',
        color: UIColor.white,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            failed
                ? 'Không kiểm tra được mã lúc này. Kiểm tra kết nối mạng rồi thử lại.'
                : 'Không có giấy chứng nhận nào mang mã "${code.toUpperCase()}". '
                    'Giấy chứng nhận có thể là giả, hoặc mã QR bị hỏng. Liên hệ Liên đoàn Karate tỉnh Lâm Đồng để được xác minh.',
            style: AppTextStyle.body,
          ),
          if (failed) ...[
            const SizedBox(height: 12),
            AppOutlineButton(label: 'Thử lại', icon: Icons.refresh_rounded, onPressed: onRetry),
          ],
        ]),
      );
}
