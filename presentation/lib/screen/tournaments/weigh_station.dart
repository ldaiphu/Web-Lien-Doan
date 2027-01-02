import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/screen/admin/weigh_in_dialog.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart' show siteOrigin;
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/qr_scan_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// Address of the weigh-in on a tablet.
String weighStationUrl(String token) => '${siteOrigin()}/can-ky/$token';

// ------------------------------------------------------------------ the thư ký giải's side

/// "Link cho tổ cân": opens, shows (QR code) and closes the link of [t]'s weigh-in tablets.
Future<void> showWeighLinkDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, builder: (_) => _WeighLinkDialog(tournament: t));

class _WeighLinkDialog extends StatefulWidget {
  final Tournament tournament;

  const _WeighLinkDialog({required this.tournament});

  @override
  State<_WeighLinkDialog> createState() => _WeighLinkDialogState();
}

class _WeighLinkDialogState extends State<_WeighLinkDialog> {
  WeighLink? _link;
  int _days = 1;
  bool _busy = true;
  String? _error;

  late final _repo = AppScope.read(context).repo;
  String get _id => widget.tournament.id!;

  @override
  void initState() {
    super.initState();
    _run(() async => _link = await _repo.weighLink(_id));
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      _error = AppException.from(e).message;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _open() async {
    if (_link?.active ?? false) {
      final ok = await confirmDialog(context,
          title: 'Tạo link mới', message: 'Link đang dùng sẽ ngừng ngay, các máy ở bàn cân phải mở link mới.', confirmLabel: 'Tạo link mới');
      if (!ok || !mounted) return;
    }
    await _run(() async => _link = await _repo.openWeighLink(_id, _days));
  }

  @override
  Widget build(BuildContext context) {
    final link = (_link?.active ?? false) ? _link : null;
    final url = link == null ? null : weighStationUrl(link.token);
    return AppDialog(
      key: const ValueKey('weigh-link-dialog'),
      title: 'Link cho tổ cân',
      subtitle: widget.tournament.name,
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Tổ cân mở link trên máy tính bảng, không cần tài khoản: chỉ nhập số ký và lấy chữ ký trưởng đoàn hoặc huấn luyện viên. '
          'Chuyển hạng cân, hủy nội dung và bỏ xác nhận vẫn làm ở "Cân ký trên web".',
          style: AppTextStyle.body,
        ),
        const SizedBox(height: 14),
        if (url != null) ...[
          Center(
            child: Container(
              width: 220,
              height: 220,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: UIColor.certQrBg,
                border: Border.all(color: UIColor.line),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Image.memory(
                qrPng(url, scale: 6),
                key: ValueKey('weigh-link-qr:${link!.token}'),
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
                semanticLabel: 'Mã QR mở màn hình tổ cân',
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text('Dùng đến ${formatDateTime(link.expiresAt)}', style: AppTextStyle.bodyStrong, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text('Ai có link đều nhập được số ký: chỉ đưa cho tổ cân.', style: AppTextStyle.small, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            AppOutlineButton(
              key: const ValueKey('weigh-link-copy'),
              label: 'Sao chép link',
              icon: Icons.link_rounded,
              compact: true,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: url));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép link cho tổ cân.')));
              },
            ),
            AppOutlineButton(
              key: const ValueKey('weigh-link-close'),
              label: 'Đóng link',
              icon: Icons.block_rounded,
              compact: true,
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                        await _repo.closeWeighLink(_id);
                        _link = null;
                      }),
            ),
          ]),
          const Divider(height: 28),
        ],
        Text(link == null ? 'Link dùng trong' : 'Tạo link khác, dùng trong', style: AppTextStyle.label),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (days, label) in const [(1, 'Hết hôm nay'), (2, 'Hết ngày mai'), (3, '3 ngày')])
            ChoiceChip(
              key: ValueKey('weigh-link-days:$days'),
              label: Text(label),
              selected: _days == days,
              onSelected: (_) => setState(() => _days = days),
            ),
        ]),
        if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('weigh-link-open'),
          label: link == null ? 'Tạo link' : 'Tạo link mới',
          icon: Icons.qr_code_2_rounded,
          loading: _busy,
          onPressed: _busy ? null : _open,
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ the scales' side

/// `/can-ky/<token>`: the weigh-in on a tablet. The list of entries by unit, and the athlete at the
/// scales with a large keypad; the verdict shows while typing. The other tablet's results come in every
/// few seconds.
class WeighStationPage extends StatefulWidget {
  final String token;

  const WeighStationPage({super.key, required this.token});

  @override
  State<WeighStationPage> createState() => _WeighStationPageState();
}

class _WeighStationPageState extends State<WeighStationPage> {
  final _search = TextEditingController();
  WeighStation? _data;
  bool _closed = false;
  bool _offline = false;
  bool _saving = false;

  /// 'pending' (not weighed), 'wrong' (off the weight) or 'all'.
  String _show = 'pending';
  String? _picked;
  String _typed = '';
  String? _error;
  String? _saved;
  int _writes = 0;
  Timer? _timer;

  LienDoanRepository get _repo => AppScope.read(context).repo;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _load());
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final writes = _writes;
    try {
      final data = await _repo.weighStation(widget.token);
      // an answer asked for before a save would show the old result again
      if (!mounted || writes != _writes) return;
      setState(() {
        _offline = false;
        _closed = data == null;
        _data = data;
      });
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    }
  }

  Registration? get _entry => _data?.entries.where((r) => r.id == _picked).firstOrNull;

  void _pick(Registration? r) {
    final kg = r == null ? null : _data!.weighInOf(r)?.weightKg;
    setState(() {
      _picked = r?.id;
      _typed = kg == null ? '' : formatKg(kg);
      _error = null;
      _saved = null;
    });
  }

  void _key(String k) => setState(() {
        _error = null;
        if (k == '<') {
          if (_typed.isNotEmpty) _typed = _typed.substring(0, _typed.length - 1);
        } else if (k == ',') {
          if (_typed.isNotEmpty && !_typed.contains(',')) _typed += ',';
        } else if (RegExp(r'^\d{1,3}(,\d{0,2})?$').hasMatch('$_typed$k')) {
          _typed += k;
        }
      });

  String _unit(String club) => _data!.units[club] ?? '';

  /// A card's link (read by a hand-held scanner) or code, else a name.
  bool _matches(Registration r) {
    final text = _search.text.trim();
    if (text.isEmpty) return true;
    return (_data!.cardCodes[r.id] ?? const {}).contains(cardCodeOf(text)) || searchMatches('${r.fullName} ${_unit(r.clubId)}', text);
  }

  bool _fits(Registration r) => switch (_show) {
        'pending' => _data!.weighInOf(r) == null,
        'wrong' => switch (_data!.weighInOf(r)?.result) { WeighResult.over || WeighResult.under => true, _ => false },
        _ => true,
      };

  /// The entries by unit, units by name; within a unit by class, then name.
  List<(String, List<Registration>)> _groups() {
    final data = _data!;
    final order = data.tournament.inCategoryOrder(data.tournament.categories);
    final clubs = {for (final r in data.entries) r.clubId}.toList()..sort((a, b) => compareVi(_unit(a), _unit(b)));
    return [
      for (final c in clubs)
        (
          c,
          [for (final r in data.entries) if (r.clubId == c && _matches(r) && _fits(r)) r]
            ..sort((a, b) {
              final x = order.indexOf(a.category).compareTo(order.indexOf(b.category));
              return x != 0 ? x : compareVi(a.fullName, b.fullName);
            })
        ),
    ];
  }

  Future<void> _write(Registration r, double? kg, WeighResult? result) async {
    // the next one of the list still to weigh, found before this one leaves it
    final list = [for (final (_, rows) in _groups()) ...rows];
    final after = list.skipWhile((x) => x.id != r.id).skip(1).followedBy(list.takeWhile((x) => x.id != r.id));
    final next = result == null ? null : after.where((x) => _data!.weighInOf(x) == null).firstOrNull?.id;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _repo.saveStationWeight(widget.token, r, kg, result);
      _writes++;
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      _pick(_data?.entries.where((x) => x.id == next).firstOrNull);
      setState(() => _saved = result == null ? 'Đã xóa kết quả của ${r.fullName}.' : 'Đã lưu ${r.fullName}: ${formatKg(kg!)} kg · ${result.label}');
      if (_search.text.isNotEmpty) _search.clear();
    } catch (e) {
      if (mounted) setState(() => _error = 'Chưa lưu được. ${AppException.from(e).message}');
    }
    if (mounted) setState(() => _saving = false);
  }

  /// An athlete's card: straight to their entry, the one still to weigh first.
  Future<void> _scanAthlete() async {
    final text = await scanQr(context, title: 'Quét thẻ vận động viên', hint: 'Đưa mã QR trên thẻ vào giữa khung.');
    final data = _data;
    if (text == null || !mounted || data == null) return;
    final code = cardCodeOf(text);
    final held = [for (final r in data.entries) if ((data.cardCodes[r.id] ?? const {}).contains(code)) r];
    final r = held.where((r) => data.weighInOf(r) == null).firstOrNull ?? held.firstOrNull;
    if (r != null) return _pick(r);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Thẻ này không thuộc vận động viên cần cân của giải.')));
  }

  Future<void> _sign(String club) async {
    final data = _data!;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => WeighConfirmDialog(
        tournament: data.tournament,
        unitName: _unit(club),
        entries: [for (final r in data.entries) if (r.clubId == club) r],
        weighInOf: (r) => (_data ?? data).weighInOf(r),
        signer: data.signerOf(club),
        onScan: () async {
          final text = await scanQr(context, title: 'Quét thẻ người ký', hint: 'Thẻ trưởng đoàn hoặc huấn luyện viên của ${_unit(club)}.');
          return text == null ? null : (_data ?? data).checkSigner(text, club);
        },
        onSave: (name, png, card) async {
          await _repo.confirmStationUnit(widget.token, club, name, png, card: card);
          _writes++;
        },
      ),
    );
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final wide = isWide(context);
    final Widget body;
    if (data == null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _closed
              ? const AppEmptyState(
                  key: ValueKey('weigh-station-closed'),
                  icon: Icons.link_off_rounded,
                  title: 'Link cân đã đóng',
                  message: 'Link không đúng, đã đóng hoặc hết hạn. Xin thư ký giải link mới.',
                )
              : _offline
                  ? const AppEmptyState(
                      icon: Icons.wifi_off_rounded,
                      title: 'Không có kết nối',
                      message: 'Kiểm tra Wi-Fi hoặc 4G của máy. Trang tự thử lại sau vài giây.',
                    )
                  : const CircularProgressIndicator(),
        ),
      );
    } else {
      final entry = _entry;
      final list = _list(data);
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _header(data),
        if (_offline)
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: AppNotice('Mất kết nối: số ký gõ lúc này chưa lưu được. Ghi tạm ra giấy, trang tự kết nối lại.',
                key: ValueKey('weigh-station-offline'), error: true),
          ),
        if (_saved != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: AppNotice(_saved!, key: const ValueKey('weigh-station-saved'), onClose: () => setState(() => _saved = null)),
          ),
        Expanded(
          child: wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: list),
                  const VerticalDivider(width: 1, color: UIColor.line),
                  Expanded(
                    child: entry == null
                        ? const Center(
                            child: AppEmptyState(
                              icon: Icons.monitor_weight_outlined,
                              title: 'Chọn vận động viên',
                              message: 'Chạm vào tên ở danh sách bên trái để nhập số ký.',
                            ),
                          )
                        : _scale(data, entry),
                  ),
                ])
              : entry == null
                  ? list
                  : _scale(data, entry),
        ),
      ]);
    }
    return Scaffold(backgroundColor: UIColor.page, body: SafeArea(child: body));
  }

  Widget _header(WeighStation data) => Container(
        color: UIColor.sidebar,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('CÂN KÝ · ${data.tournament.name}', maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTextStyle.h3.copyWith(color: UIColor.onDark)),
              Text('${weighToleranceText(data.tournament)} · dùng đến ${formatDateTime(data.expiresAt)}',
                  style: AppTextStyle.small.copyWith(color: UIColor.onDarkMuted)),
            ]),
          ),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${data.weighed}/${data.entries.length}', key: const ValueKey('weigh-station-count'), style: AppTextStyle.h2.copyWith(color: UIColor.onDark)),
            Text('đã cân', style: AppTextStyle.small.copyWith(color: UIColor.onDarkMuted)),
          ]),
        ]),
      );

  Widget _list(WeighStation data) {
    final searching = _search.text.trim().isNotEmpty;
    final rows = <Widget>[
      for (final (club, entries) in _groups())
        // a unit weighed in full stays until it signs
        if (entries.isNotEmpty || (_show == 'pending' && !data.confirmed.containsKey(club) && searchMatches(_unit(club), _search.text.trim()))) ...[
          _unitRow(data, club),
          for (final r in entries) _entryRow(data, r),
        ],
    ];
    int count(String show) => data.entries.where((r) {
          final v = data.weighInOf(r)?.result;
          return show == 'all' || (show == 'pending' ? v == null : v == WeighResult.over || v == WeighResult.under);
        }).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: AppTextField(
                key: const ValueKey('weigh-station-search'),
                controller: _search,
                hint: 'Tìm tên, đơn vị hoặc mã thẻ',
                prefixIcon: Icons.search_rounded,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            AppButton(key: const ValueKey('weigh-station-scan'), label: 'Quét thẻ', icon: Icons.qr_code_scanner_rounded, onPressed: _scanAthlete),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final (value, label) in const [('pending', 'Chưa cân'), ('wrong', 'Sai cân'), ('all', 'Tất cả')])
              ChoiceChip(
                key: ValueKey('weigh-station-show:$value'),
                label: Text('$label (${count(value)})'),
                selected: _show == value,
                onSelected: (_) => setState(() => _show = value),
              ),
          ]),
        ]),
      ),
      Expanded(
        child: rows.isEmpty
            ? Center(child: Text(searching ? 'Không tìm thấy vận động viên.' : 'Không có vận động viên nào.', style: AppTextStyle.muted))
            : ListView.builder(padding: const EdgeInsets.fromLTRB(14, 0, 14, 20), itemCount: rows.length, itemBuilder: (_, i) => rows[i]),
      ),
    ]);
  }

  Widget _unitRow(WeighStation data, String club) {
    final all = [for (final r in data.entries) if (r.clubId == club) r];
    final done = all.where((r) => data.weighInOf(r) != null).length;
    final signed = data.confirmed[club];
    return Padding(
      key: ValueKey('weigh-station-unit:$club'),
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('${_unit(club)} · đã cân $done/${all.length}', style: AppTextStyle.h3),
        if (signed case (final name, final role)?)
          AppPill('Đã ký · $name · ${role == null ? 'chưa quét thẻ' : '${role.toLowerCase()}, đã quét thẻ'}', red: role == null)
        else if (done > 0)
          done == all.length
              ? AppButton(key: ValueKey('weigh-station-sign:$club'), label: 'Ký xác nhận', icon: Icons.draw_rounded, onPressed: () => _sign(club))
              : AppOutlineButton(
                  key: ValueKey('weigh-station-sign:$club'), label: 'Ký xác nhận', icon: Icons.draw_rounded, compact: true, onPressed: () => _sign(club)),
      ]),
    );
  }

  Color _color(WeighResult r) => r == WeighResult.ok ? UIColor.success : UIColor.red;

  Widget _entryRow(WeighStation data, Registration r) {
    final w = data.weighInOf(r);
    final on = r.id == _picked;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: on ? UIColor.redSoft : UIColor.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: on ? UIColor.red : UIColor.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('weigh-station-entry:${r.id}'),
          onTap: _saving ? null : () => _pick(r),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.fullName, style: AppTextStyle.h3),
                  Text('${r.gender} · ${r.birthYear} · ${weightLimitLabel(r.category)}', style: AppTextStyle.small),
                ]),
              ),
              if (w != null)
                Text('${w.weightKg == null ? '' : '${formatKg(w.weightKg!)} kg · '}${w.result.label}',
                    style: AppTextStyle.bodyStrong.copyWith(color: _color(w.result)))
              else
                const Icon(Icons.chevron_right_rounded, color: UIColor.textFaint),
            ]),
          ),
        ),
      ),
    );
  }

  /// The athlete at the scales.
  Widget _scale(WeighStation data, Registration r) {
    final t = data.tournament;
    final old = data.weighInOf(r);
    final signer = data.confirmed[r.clubId]?.$1;
    final kg = parseKg(_typed);
    final verdict = kg == null ? null : verdictFromWeight(t, r.category, kg, gender: r.gender);
    Widget key(String k) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: SizedBox(
              height: 62,
              child: OutlinedButton(
                key: ValueKey('weigh-key:$k'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: UIColor.white,
                  side: const BorderSide(color: UIColor.line),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _saving ? null : () => _key(k),
                child: k == '<'
                    ? const Icon(Icons.backspace_outlined, color: UIColor.ink, semanticLabel: 'Xóa một số')
                    : Text(k, style: AppTextStyle.h1.copyWith(fontSize: 26)),
              ),
            ),
          ),
        );
    return SingleChildScrollView(
      key: const ValueKey('weigh-station-scale'),
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!isWide(context)) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: AppOutlineButton(
                  key: const ValueKey('weigh-station-back'),
                  label: 'Danh sách',
                  icon: Icons.arrow_back_rounded,
                  compact: true,
                  onPressed: _saving ? null : () => _pick(null),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              StorageImage(path: r.portraitPath, width: 96, height: 128, radius: 10, placeholder: 'Chưa có ảnh'),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.fullName, style: AppTextStyle.h1.copyWith(fontSize: 24)),
                  const SizedBox(height: 4),
                  Text('${r.gender} · ${r.birthYear} · ${_unit(r.clubId)}', style: AppTextStyle.body),
                  Text(t.categoryLabel(r.category), style: AppTextStyle.body),
                  const SizedBox(height: 4),
                  Text('Hạng cân: ${weightLimitLabel(r.category)}', style: AppTextStyle.h2),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            if (signer != null)
              AppNotice('Đơn vị đã ký xác nhận ($signer)${old == null ? '' : ': ${old.weightKg == null ? '' : '${formatKg(old.weightKg!)} kg · '}${old.result.label}'}. Cần sửa: báo thư ký giải.')
            else ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: verdict == null ? UIColor.white : (verdict == WeighResult.ok ? UIColor.successSoft : UIColor.redSoft),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: verdict == null ? UIColor.line : _color(verdict), width: 2),
                ),
                child: Row(children: [
                  Expanded(
                    child: Text(_typed.isEmpty ? '— kg' : '$_typed kg', key: const ValueKey('weigh-station-kg'), style: AppTextStyle.h1.copyWith(fontSize: 36)),
                  ),
                  if (verdict != null)
                    Text(verdict.label, key: const ValueKey('weigh-station-verdict'), style: AppTextStyle.h1.copyWith(fontSize: 22, color: _color(verdict))),
                ]),
              ),
              if (verdict == WeighResult.over || verdict == WeighResult.under) ...[
                const SizedBox(height: 6),
                Text('Cứ lưu số ký: thư ký giải quyết định chuyển hạng hoặc hủy nội dung.', style: AppTextStyle.small),
              ],
              if (_error != null) ...[const SizedBox(height: 8), AppNotice(_error!, key: const ValueKey('weigh-station-error'), error: true)],
              const SizedBox(height: 10),
              for (final line in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9'], [',', '0', '<']]) Row(children: [for (final k in line) key(k)]),
              const SizedBox(height: 10),
              SizedBox(
                height: 56,
                child: AppButton(
                  key: const ValueKey('weigh-station-save'),
                  label: 'Lưu & VĐV tiếp theo',
                  icon: Icons.check_rounded,
                  loading: _saving,
                  onPressed: kg == null || _saving ? null : () => _write(r, kg, verdict),
                ),
              ),
              if (old != null) ...[
                const SizedBox(height: 8),
                AppOutlineButton(
                  key: const ValueKey('weigh-station-clear'),
                  label: 'Xóa kết quả đã lưu',
                  icon: Icons.delete_outline_rounded,
                  compact: true,
                  onPressed: _saving ? null : () => _write(r, null, null),
                ),
              ],
            ],
          ]),
        ),
      ),
    );
  }
}
