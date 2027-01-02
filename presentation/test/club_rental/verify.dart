// "Xác thực": the unit behind certificates and cards, the certificates it issued, and the look-up by
// code that anyone can use (the same pages the QR codes open).
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/screen/verify/certificate_page.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:presentation/widgets/qr_scan_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

import 'store.dart';

/// The code in what was typed or scanned: the code itself, or the link a QR code holds.
String codeOf(String text) {
  final t = text.trim();
  final parts = Uri.tryParse(t)?.pathSegments.where((p) => p.isNotEmpty).toList() ?? const [];
  return (t.contains('/') && parts.isNotEmpty ? parts.last : t).toUpperCase();
}

/// The page a QR code opens, over the app.
Future<void> showVerifyPage(BuildContext context, String code, {required bool card}) => showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Column(children: [
          Container(
            color: UIColor.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              Expanded(child: Text('Trang mở ra khi quét mã QR', style: AppTextStyle.bodyStrong)),
              AppOutlineButton(
                key: const ValueKey('verify-close'),
                label: 'Đóng',
                icon: Icons.close_rounded,
                compact: true,
                onPressed: () => Navigator.pop(context),
              ),
            ]),
          ),
          Expanded(child: card ? CardCheckPage(code: code) : CertificatePage(code: code)),
        ]),
      ),
    );

/// Look-up of a certificate or a card, by code or by scanning its QR code. No account needed.
class VerifyLookup extends StatefulWidget {
  const VerifyLookup({super.key});

  @override
  State<VerifyLookup> createState() => _VerifyLookupState();
}

class _VerifyLookupState extends State<VerifyLookup> {
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _find(String text) async {
    final code = codeOf(text);
    if (_busy) return;
    if (code.isEmpty) return setState(() => _error = 'Nhập mã in dưới mã QR, hoặc bấm "Quét mã QR".');
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = AppScope.read(context).repo;
    bool? card;
    try {
      if (await repo.verifyCertificate(code) != null) {
        card = false;
      } else if (await repo.verifyCard(code) != null) {
        card = true;
      }
      if (!mounted) return;
      if (card == null) _error = 'Không có giấy chứng nhận hoặc thẻ nào mang mã "$code".';
    } catch (e) {
      _error = AppException.from(e).message;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (card != null) await showVerifyPage(context, code, card: card);
  }

  Future<void> _scan() async {
    final text = await QrScanDialog.scan(context, 'Quét mã QR', 'Đưa mã QR trên giấy chứng nhận hoặc thẻ vào giữa khung.');
    if (!mounted || text == null) return;
    _code.text = codeOf(text);
    await _find(text);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
          SizedBox(
            width: isPhone(context) ? double.infinity : 340,
            child: AppTextField(
              key: const ValueKey('verify-code'),
              label: 'Mã trên giấy chứng nhận hoặc thẻ',
              controller: _code,
              hint: 'Ví dụ: $kSampleCertificate',
              maxLength: 200,
              onSubmitted: _find,
            ),
          ),
          AppButton(key: const ValueKey('verify-find'), label: 'Kiểm tra', icon: Icons.search_rounded, onPressed: _busy ? null : () => _find(_code.text)),
          AppOutlineButton(label: 'Quét mã QR', icon: Icons.qr_code_scanner_rounded, onPressed: _busy ? null : _scan),
        ]),
        if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, key: const ValueKey('verify-error'), error: true)],
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Mã mẫu để thử:', style: AppTextStyle.small),
          for (final (label, code) in kSampleCodes)
            AppOutlineButton(
              key: ValueKey('sample:$code'),
              label: label,
              compact: true,
              onPressed: _busy
                  ? null
                  : () {
                      _code.text = code;
                      _find(code);
                    },
            ),
        ]),
      ]);
}

class VerifyPage extends StatelessWidget {
  final RentalStore store;

  const VerifyPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final unit = store.unit;
    final issued = [for (final c in state.certificates) if (c.clubId == state.activeClubId) c]
      ..sort((a, b) => (b.issuedOn ?? DateTime(0)).compareTo(a.issuedOn ?? DateTime(0)));
    return PageBody(children: [
      const AppPageHeader(
        eyebrow: kProductName,
        title: 'Xác thực giấy chứng nhận & thẻ',
        subtitle: 'Mỗi giấy chứng nhận, thẻ thi đấu có một mã QR riêng. Ai quét cũng xem được giấy có thật không và đơn vị nào xác thực.',
      ),
      const SizedBox(height: 20),
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const AppSectionHeader(title: 'Kiểm tra một mã'),
          const SizedBox(height: 12),
          const VerifyLookup(),
        ]),
      ),
      const SizedBox(height: 18),
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(
            title: 'Đơn vị xác thực',
            note: 'Tên và thông tin liên hệ này hiện trên mọi trang xác nhận giấy chứng nhận và thẻ của đơn vị.',
            trailing: state.canEdit
                ? AppOutlineButton(
                    key: const ValueKey('unit-edit'),
                    label: 'Sửa thông tin',
                    icon: Icons.edit_outlined,
                    compact: true,
                    onPressed: () => showDialog<void>(context: context, builder: (_) => _UnitDialog(store: store)),
                  )
                : null,
          ),
          const SizedBox(height: 12),
          Text(unit.name, style: AppTextStyle.h2),
          const SizedBox(height: 6),
          Text(
            [
              '${unit.title}: ${unit.representative}',
              if (unit.phone.isNotEmpty) 'Điện thoại: ${unit.phone}',
              if (unit.address.isNotEmpty) 'Địa chỉ: ${unit.address}',
            ].join('\n'),
            style: AppTextStyle.body,
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: AppPill(unit.checked ? 'Đã kiểm tra đơn vị' : 'Đang chờ $kProductName kiểm tra đơn vị', red: !unit.checked),
          ),
        ]),
      ),
      const SizedBox(height: 18),
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(
            title: 'Giấy chứng nhận đã cấp (${issued.length})',
            note: 'Cấp xong, tải mã QR rồi đặt lên giấy chứng nhận. Giấy đã thu hồi thì trang xác nhận báo ngay.',
            trailing: state.canEdit
                ? AppButton(
                    key: const ValueKey('cert-issue'),
                    label: 'Cấp giấy chứng nhận',
                    icon: Icons.add_rounded,
                    onPressed: () => showDialog<void>(context: context, builder: (_) => const _IssueDialog()),
                  )
                : null,
          ),
          const SizedBox(height: 8),
          if (issued.isEmpty)
            Text('Chưa cấp giấy chứng nhận nào.', style: AppTextStyle.body)
          else
            PagedItems<Certificate>(
              id: 'unit-certificates',
              unit: 'giấy',
              searchHint: 'Tìm theo tên hoặc mã',
              items: issued,
              searchOf: (c) => '${c.fullName} ${c.code} ${c.detail}',
              builder: (shown) => Column(children: [for (final c in shown) _IssuedRow(c)]),
            ),
        ]),
      ),
    ]);
  }
}

class _IssuedRow extends StatelessWidget {
  final Certificate c;

  const _IssuedRow(this.c);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Container(
      key: ValueKey('cert:${c.code}'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.lineSoft))),
      child: Wrap(spacing: 14, runSpacing: 8, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(c.fullName, style: AppTextStyle.bodyStrong),
              AppPill(c.revoked ? 'Đã thu hồi' : 'Hợp lệ', red: c.revoked),
            ]),
            const SizedBox(height: 3),
            Text('${c.detail} · ${c.eventName}', style: AppTextStyle.body),
            Text('Ngày cấp ${formatDate(c.issuedOn)} · Mã ${c.code}', style: AppTextStyle.small),
          ]),
        ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppOutlineButton(
            label: 'Mã QR',
            icon: Icons.qr_code_2_rounded,
            compact: true,
            onPressed: () => showCertificateQr(context, c),
          ),
          AppOutlineButton(
            label: 'Trang xác nhận',
            icon: Icons.verified_outlined,
            compact: true,
            onPressed: () => showVerifyPage(context, c.code, card: false),
          ),
          if (!c.revoked && state.canEdit)
            AppOutlineButton(
              key: ValueKey('revoke:${c.code}'),
              label: 'Thu hồi',
              icon: Icons.block_rounded,
              compact: true,
              onPressed: () async {
                final ok = await confirmDialog(
                  context,
                  title: 'Thu hồi giấy chứng nhận',
                  message: 'Thu hồi giấy của ${c.fullName} (mã ${c.code})? Ai quét mã QR sẽ thấy giấy đã bị thu hồi. Không hoàn tác được.',
                  confirmLabel: 'Thu hồi',
                );
                if (!ok || !context.mounted) return;
                await runWithFeedback(context, () => (state as RentalState).revokeCertificate(c.code), success: 'Đã thu hồi giấy chứng nhận.');
              },
            ),
        ]),
      ]),
    );
  }
}

Future<void> showCertificateQr(BuildContext context, Certificate c) {
  final link = certificateLink(c.code);
  return showDialog<void>(
    context: context,
    builder: (context) => AppDialog(
      title: 'Mã QR giấy chứng nhận',
      subtitle: '${c.fullName} · ${c.detail}',
      maxWidth: 460,
      body: Column(children: [
        Container(
          width: 220,
          height: 220,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: UIColor.certQrBg, border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
          child: Image.memory(
            qrPng(link, scale: 6),
            key: const ValueKey('cert-qr'),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
            semanticLabel: 'Mã QR xác nhận giấy chứng nhận',
          ),
        ),
        const SizedBox(height: 10),
        Text('Mã ${c.code}', style: AppTextStyle.bodyStrong),
        const SizedBox(height: 4),
        SelectableText(link, style: AppTextStyle.small, textAlign: TextAlign.center),
      ]),
      actions: [
        AppOutlineButton(
          label: 'Sao chép link',
          icon: Icons.link_rounded,
          onPressed: () {
            Clipboard.setData(ClipboardData(text: link));
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép link xác nhận.')));
          },
        ),
        AppButton(
          label: 'Tải mã QR',
          icon: Icons.download_rounded,
          onPressed: () => downloadBytes(qrPng(link, scale: 16), '${exportFileName(['Ma QR', c.fullName, c.code])}.png', 'image/png'),
        ),
      ],
    ),
  );
}

class _UnitDialog extends StatefulWidget {
  final RentalStore store;

  const _UnitDialog({required this.store});

  @override
  State<_UnitDialog> createState() => _UnitDialogState();
}

class _UnitDialogState extends State<_UnitDialog> {
  late final _old = widget.store.unit;
  late final _name = TextEditingController(text: _old.name);
  late final _person = TextEditingController(text: _old.representative);
  late final _title = TextEditingController(text: _old.title);
  late final _phone = TextEditingController(text: _old.phone);
  late final _address = TextEditingController(text: _old.address);
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _person, _title, _phone, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim(), person = _person.text.trim(), title = _title.text.trim();
    if (name.isEmpty || person.isEmpty || title.isEmpty) {
      return setState(() => _error = 'Nhập tên đơn vị, người đại diện và chức vụ.');
    }
    widget.store.saveUnit(VerifyingUnit(
      name: name,
      representative: person,
      title: title,
      phone: _phone.text.trim(),
      address: _address.text.trim(),
      // who stands behind the certificates changed: it is looked at again
      checked: _old.checked && name == _old.name && person == _old.representative,
    ));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Đơn vị xác thực',
        subtitle: 'Đổi tên đơn vị hoặc người đại diện thì $kProductName kiểm tra lại.',
        maxWidth: 560,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(key: const ValueKey('unit-name'), label: 'Tên đơn vị *', controller: _name, maxLength: 120),
          const SizedBox(height: 12),
          AppTextField(label: 'Người đại diện *', controller: _person, maxLength: 80),
          const SizedBox(height: 12),
          AppTextField(label: 'Chức vụ *', controller: _title, maxLength: 80),
          const SizedBox(height: 12),
          AppTextField(label: 'Điện thoại', controller: _phone, maxLength: 40, keyboardType: TextInputType.phone),
          const SizedBox(height: 12),
          AppTextField(label: 'Địa chỉ', controller: _address, maxLength: 160),
          const SizedBox(height: 10),
          Text('Các thông tin này ai quét mã QR cũng xem được.', style: AppTextStyle.small),
          if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
        ]),
        actions: [AppButton(key: const ValueKey('unit-save'), label: 'Lưu', onPressed: _save)],
      );
}

class _IssueDialog extends StatefulWidget {
  const _IssueDialog();

  @override
  State<_IssueDialog> createState() => _IssueDialogState();
}

class _IssueDialogState extends State<_IssueDialog> {
  String? _member;
  bool _belt = true;
  String? _rank;
  final _detail = TextEditingController();
  final _event = TextEditingController();
  final _date = TextEditingController(text: formatDate(DateTime.now()));
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _detail.dispose();
    _event.dispose();
    _date.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.read(context) as RentalState;
    final member = state.athletes.where((a) => a.id == _member).firstOrNull;
    final detail = _belt ? _rank : _detail.text.trim();
    final day = parseDate(_date.text);
    final problem = member == null
        ? 'Chọn người được cấp.'
        : detail == null || detail.isEmpty
            ? (_belt ? 'Chọn cấp đai.' : 'Nhập nội dung chứng nhận.')
            : _event.text.trim().isEmpty
                ? 'Nhập tên kỳ thi hoặc sự kiện.'
                : day == null
                    ? 'Nhập ngày cấp theo dạng ngày/tháng/năm.'
                    : null;
    if (problem != null) return setState(() => _error = problem);
    setState(() => _busy = true);
    try {
      final c = await state.issueCertificate(member!, belt: _belt, detail: _belt ? 'Đạt $detail' : detail!, event: _event.text.trim(), day: day!);
      if (!mounted) return;
      final root = Navigator.of(context).context;
      Navigator.pop(context);
      await showCertificateQr(root, c);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = AppException.from(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = [...AppScope.of(context).visibleAthletes]..sort((a, b) => compareVi(a.fullName, b.fullName));
    return AppDialog(
      title: 'Cấp giấy chứng nhận',
      subtitle: 'Web tạo mã QR riêng cho tờ giấy này. Con dấu và chữ ký vẫn làm trên bản giấy.',
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppDropdown<String>(
          key: const ValueKey('issue-member'),
          label: 'Người được cấp *',
          value: _member,
          hint: 'Chọn từ hồ sơ thành viên',
          items: [for (final a in members) (a.id!, '${a.fullName} (${a.birthYear})')],
          onChanged: (v) => setState(() => _member = v),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (belt, label) in const [(true, 'Cấp đai'), (false, 'Nội dung khác')])
            ChoiceChip(
              key: ValueKey('issue-belt:$belt'),
              label: Text(label),
              selected: _belt == belt,
              onSelected: (_) => setState(() => _belt = belt),
            ),
        ]),
        const SizedBox(height: 12),
        if (_belt)
          AppDropdown<String>(
            key: const ValueKey('issue-rank'),
            label: 'Cấp đai được công nhận *',
            value: _rank,
            hint: 'Chọn cấp đai',
            items: [for (final b in kBeltRanks) (b, b)],
            onChanged: (v) => setState(() => _rank = v),
          )
        else
          AppTextField(label: 'Nội dung chứng nhận *', controller: _detail, hint: 'VD: Hoàn thành khóa huấn luyện hè', maxLength: 120),
        const SizedBox(height: 12),
        AppTextField(key: const ValueKey('issue-event'), label: 'Kỳ thi hoặc sự kiện *', controller: _event, hint: 'VD: Kỳ thi thăng đai quý I', maxLength: 120),
        const SizedBox(height: 12),
        DateField(label: 'Ngày cấp', controller: _date, required: true),
        if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
      ]),
      actions: [AppButton(key: const ValueKey('issue-save'), label: 'Cấp & tạo mã QR', onPressed: _busy ? null : _save)],
    );
  }
}
