import 'dart:async';
import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart' show clubHeadName, tournamentUnitOrder;
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/signature_pad.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Cân ký" on the site, unit by unit in the order of "Tên các đơn vị tham gia": the thư ký giải
/// types each Kumite weight entry's actual weight (the verdict follows from the class and the
/// tournament's tolerance, and can be changed by hand) or marks Đạt, Vượt cân or Thiếu cân; moves
/// an entry off the weight to the next class, or cancels it when the organisers allow no change of
/// class. When a unit is done its trưởng đoàn signs on the screen ("Đơn vị xác nhận"); the signature
/// goes on that unit's weigh-in sheet, and its results are locked until the confirmation is taken back.
Future<void> showWeighInDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, builder: (_) => _WeighInDialog(tournament: t));

/// The tolerances offered at the scales, in kg.
const kWeighTolerances = [0.0, 0.1, 0.2, 0.3, 0.5, 1.0];

/// The tolerances of [t] in words, for those who only view the weigh-in.
String weighToleranceText(Tournament t) {
  String kg(double v) => v == 0 ? 'không có' : '${formatKg(v)} kg';
  final female = t.weighToleranceFemale;
  if (female == null) return t.weighTolerance == 0 ? 'Không có dung sai.' : 'Dung sai (thừa hoặc thiếu): ${formatKg(t.weighTolerance)} kg.';
  return 'Dung sai (thừa hoặc thiếu): nam ${kg(t.weighTolerance)}, nữ ${kg(female)}.';
}

class _WeighInDialog extends StatefulWidget {
  final Tournament tournament;

  const _WeighInDialog({required this.tournament});

  @override
  State<_WeighInDialog> createState() => _WeighInDialogState();
}

class _WeighInDialogState extends State<_WeighInDialog> {
  final _search = TextEditingController();
  final _kg = <String, TextEditingController>{};

  /// null: everyone; 'pending', 'ok', 'wrong'.
  String? _show;
  String? _error;
  bool _loading = true;

  /// The weights last put in the boxes: a box still showing one follows the scales' tablets.
  final _shown = <String, String>{};
  Timer? _sync;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    _sync = Timer.periodic(const Duration(seconds: 15), (_) => _follow(state));
    state.loadWeighIns(widget.tournament.id!).then((_) {
      if (mounted) setState(() => _loading = false);
    }, onError: (Object e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = AppException.from(e).message;
        });
      }
    });
  }

  Future<void> _follow(AppState state) async {
    try {
      await state.syncWeighIns(widget.tournament.id!);
    } catch (_) {
      return; // the next turn asks again
    }
    if (!mounted) return;
    for (final r in state.registrations) {
      final box = _kg[r.id];
      if (box == null || box.text != (_shown[r.id] ?? '')) continue;
      box.text = _shown[r.id!] = _kgText(state, r);
    }
  }

  String _kgText(AppState state, Registration r) => switch (state.weighInOf(r)?.weightKg) { final w? => formatKg(w), null => '' };

  @override
  void dispose() {
    _sync?.cancel();
    _search.dispose();
    for (final c in _kg.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _kgOf(AppState state, Registration r) =>
      _kg.putIfAbsent(r.id!, () => TextEditingController(text: _shown[r.id!] = _kgText(state, r)));

  Future<void> _save(Future<void> Function() action) async {
    setState(() => _error = null);
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  /// A verdict picked by hand keeps the weight typed in; picking the same one again clears both.
  Future<void> _mark(AppState state, Registration r, WeighResult result) {
    final now = state.weighInOf(r);
    if (now?.result == result) {
      _kg[r.id]?.clear();
      _shown[r.id!] = '';
      return _save(() => state.setWeighIn(r, null));
    }
    return _save(() => state.setWeighIn(r, result, weightKg: now?.weightKg));
  }

  /// The weight typed in: the verdict follows from the class and the tolerance; an empty box keeps
  /// the verdict without a weight.
  Future<void> _weigh(AppState state, Tournament t, Registration r) async {
    final text = _kg[r.id]?.text ?? '';
    final now = state.weighInOf(r);
    if (text.trim().isEmpty) {
      if (now?.weightKg == null) return;
      return _save(() => state.setWeighIn(r, now!.result));
    }
    final kg = parseKg(text);
    if (kg == null) {
      setState(() => _error = 'Số ký của ${r.fullName} không hợp lệ: nhập từ 10 đến 250, ví dụ 40,3.');
      return;
    }
    if (now?.weightKg == kg) return;
    _kg[r.id]!.text = _shown[r.id!] = formatKg(kg);
    return _save(() => state.setWeighIn(r, verdictFromWeight(t, r.category, kg, gender: r.gender), weightKg: kg));
  }

  Future<void> _move(AppState state, Registration r, String target) async {
    final t = widget.tournament;
    final ok = await confirmDialog(
      context,
      title: 'Chuyển hạng cân',
      message: 'Chuyển ${r.fullName} (${state.unitName(t.id, r.clubId)}) từ "${t.categoryLabel(r.category)}" '
          'sang "${t.categoryLabel(target)}"? Thẻ đã in của VĐV cần in lại; nếu danh sách đã nhập vào SET, sửa thêm trong SET.',
      confirmLabel: 'Chuyển',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => state.moveRegistrations([r], target), success: 'Đã chuyển ${r.fullName} sang hạng mới.');
  }

  Future<void> _cancel(AppState state, Registration r) async {
    final t = widget.tournament;
    final ok = await confirmDialog(
      context,
      title: 'Hủy nội dung của VĐV',
      message: 'Hủy đăng ký "${t.categoryLabel(r.category)}" của ${r.fullName} (${state.unitName(t.id, r.clubId)})? '
          'Dùng khi điều lệ không cho đôn hoặc hạ hạng cân. Các nội dung khác của VĐV vẫn giữ.',
      confirmLabel: 'Hủy nội dung',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => state.cancelRegistrations([r]), success: 'Đã hủy nội dung của ${r.fullName}.');
  }

  Future<void> _unconfirm(AppState state, Tournament t, String club) async {
    final ok = await confirmDialog(
      context,
      title: 'Bỏ xác nhận của đơn vị',
      message: 'Bỏ chữ ký xác nhận của ${state.unitName(t.id, club)} để sửa kết quả cân? Sau khi sửa, trưởng đoàn cần ký xác nhận lại.',
      confirmLabel: 'Bỏ xác nhận',
    );
    if (!ok || !mounted) return;
    await _save(() => state.unconfirmWeighIn(t, club));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tournamentById(widget.tournament.id) ?? widget.tournament;
    final canEdit = state.canManageTournament(t.id);
    final entries = [
      for (final r in state.registrations)
        if (r.tournamentId == t.id && !r.isCoach && isWeightCategory(t, r.category)) r,
    ];
    WeighResult? resultOf(Registration r) => state.weighInOf(r)?.result;
    bool fits(Registration r, String? show) => switch (show) {
          'pending' => resultOf(r) == null,
          'ok' => resultOf(r) == WeighResult.ok,
          'wrong' => resultOf(r) == WeighResult.over || resultOf(r) == WeighResult.under,
          _ => true,
        };
    int count(String? show) => entries.where((r) => fits(r, show)).length;
    final shown = entries.where((r) => fits(r, _show) && searchMatches(r.fullName, _search.text)).toList();
    final phone = isPhone(context);

    Widget filter(String? value, String label) => Padding(
          padding: const EdgeInsets.only(right: 6, bottom: 6),
          child: ChoiceChip(
            key: ValueKey('weigh-filter:${value ?? 'all'}'),
            label: Text('$label (${count(value)})'),
            selected: _show == value,
            onSelected: (_) => setState(() => _show = value),
          ),
        );

    // unit by unit, numbered as in "Tên các đơn vị tham gia"; units the list misses come last
    final order = tournamentUnitOrder(state, t);
    final present = {for (final r in entries) r.clubId};
    final units = [
      ...order,
      ...([for (final u in present) if (!order.contains(u)) u]..sort((a, b) => compareVi(state.unitName(t.id, a), state.unitName(t.id, b)))),
    ];
    final categoryOrder = t.inCategoryOrder(t.categories);
    final groups = <Widget>[];
    for (final (i, u) in units.indexed) {
      final all = [for (final r in entries) if (r.clubId == u) r];
      if (all.isEmpty) continue;
      final inUnit = [for (final r in shown) if (r.clubId == u) r]..sort((a, b) {
          final c = categoryOrder.indexOf(a.category).compareTo(categoryOrder.indexOf(b.category));
          return c != 0 ? c : compareVi(a.fullName, b.fullName);
        });
      if (inUnit.isEmpty) continue;
      final confirmed = state.weighConfirmationOf(t.id, u);
      groups.add(_UnitHeader(
        key: ValueKey('weigh-unit:$u'),
        clubId: u,
        number: i + 1,
        name: state.unitName(t.id, u),
        athletes: all.length,
        weighed: all.where((r) => resultOf(r) != null).length,
        confirmed: confirmed,
        canEdit: canEdit,
        onConfirm: () => showDialog<void>(
          context: context,
          builder: (_) => WeighConfirmDialog(
            tournament: t,
            unitName: state.unitName(t.id, u),
            entries: all,
            weighInOf: state.weighInOf,
            signer: weighSignerName(state, t, u),
            onSave: (name, png, _) => state.confirmWeighIn(t, u, name, png),
          ),
        ),
        onUnconfirm: () => _unconfirm(state, t, u),
      ));
      for (final r in inUnit) {
        final result = resultOf(r);
        groups.add(_EntryRow(
          key: ValueKey('weigh-row:${r.id}'),
          entry: r,
          category: '${t.categoryLabel(r.category)} · ${weightLimitLabel(r.category)}',
          kg: _kgOf(state, r),
          result: result,
          target: result == null ? null : weighInTarget(t, r.category, result),
          targetLabel: (c) => t.categoryLabel(c),
          canEdit: canEdit && confirmed == null,
          phone: phone,
          onMark: (x) => _mark(state, r, x),
          onWeigh: () => _weigh(state, t, r),
          onMove: (target) => _move(state, r, target),
          onCancel: () => _cancel(state, r),
        ));
      }
    }

    return AppDialog(
      key: const ValueKey('weigh-in-dialog'),
      title: 'Cân ký',
      subtitle: '${t.name} · Kumite cá nhân theo hạng cân, từng đơn vị',
      maxWidth: 900,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          canEdit
              ? 'Gõ số ký thực tế (ví dụ 40,3) rồi Enter: web tự chọn Đạt, Vượt cân hoặc Thiếu cân theo hạng cân và dung sai; '
                  'bấm nút để đổi tay, bấm lại để bỏ. VĐV sai cân: chuyển sang hạng đúng, hoặc hủy nội dung nếu điều lệ '
                  'không cho đôn hay hạ hạng. Cân xong một đơn vị, bấm "Đơn vị xác nhận" để trưởng đoàn ký trên màn hình.'
              : 'Kết quả cân ký do người quản lý giải nhập.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 10),
        if (canEdit) ...[
          // the regulation may give women their own tolerance ("0,2 kg với nam, 0,5 kg với nữ")
          Wrap(key: const ValueKey('weigh-tolerance'), spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(width: 190, child: Text('Dung sai (thừa hoặc thiếu), nam:', style: AppTextStyle.label)),
            for (final kg in kWeighTolerances)
              ChoiceChip(
                key: ValueKey('weigh-tolerance:$kg'),
                label: Text(kg == 0 ? 'Không' : '${formatKg(kg)} kg'),
                selected: (t.weighTolerance - kg).abs() < 1e-6,
                onSelected: (_) => _save(() => state.setWeighTolerance(t, kg)),
              ),
          ]),
          const SizedBox(height: 6),
          Wrap(key: const ValueKey('weigh-tolerance-female'), spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(width: 190, child: Text('Nữ:', style: AppTextStyle.label)),
            ChoiceChip(
              key: const ValueKey('weigh-tolerance-female:same'),
              label: const Text('Như nam'),
              selected: t.weighToleranceFemale == null,
              onSelected: (_) => _save(() => state.setWeighTolerance(t, null, female: true)),
            ),
            for (final kg in kWeighTolerances)
              ChoiceChip(
                key: ValueKey('weigh-tolerance-female:$kg'),
                label: Text(kg == 0 ? 'Không' : '${formatKg(kg)} kg'),
                selected: t.weighToleranceFemale != null && (t.weighToleranceFemale! - kg).abs() < 1e-6,
                onSelected: (_) => _save(() => state.setWeighTolerance(t, kg, female: true)),
              ),
          ]),
        ] else
          Text(weighToleranceText(t), style: AppTextStyle.small),
        const SizedBox(height: 10),
        SizedBox(
          width: phone ? double.infinity : 280,
          child: AppTextField(
            controller: _search,
            hint: 'Tìm theo tên',
            prefixIcon: Icons.search_rounded,
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(children: [
          filter(null, 'Tất cả'),
          filter('pending', 'Chưa cân'),
          filter('ok', 'Đạt'),
          filter('wrong', 'Sai cân'),
        ]),
        if (_error != null) ...[const SizedBox(height: 8), AppNotice(_error!, error: true)],
        if (_loading)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (entries.isEmpty)
          const AppEmptyState(
            icon: Icons.monitor_weight_outlined,
            title: 'Chưa có VĐV',
            message: 'Giải chưa có VĐV đăng ký nội dung Kumite cá nhân theo hạng cân.',
          )
        else if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text('Không có VĐV phù hợp.', style: AppTextStyle.muted, textAlign: TextAlign.center),
          )
        else
          ...groups,
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}

/// A class's limit as the sheets print it: "Đến 40 kg", "Trên 45 kg".
String weightLimitLabel(String category) {
  final (weight, above) = categoryWeight(category);
  if (weight == null) return '';
  return '${above ? 'Trên' : 'Đến'} ${formatKg(weight)} kg';
}

String _time(DateTime? at) {
  if (at == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(at.hour)}:${two(at.minute)} ${two(at.day)}/${two(at.month)}';
}

class _UnitHeader extends StatelessWidget {
  final String clubId;
  final int number;
  final String name;
  final int athletes;
  final int weighed;
  final WeighInConfirmation? confirmed;
  final bool canEdit;
  final VoidCallback onConfirm;
  final VoidCallback onUnconfirm;

  const _UnitHeader({
    super.key,
    required this.clubId,
    required this.number,
    required this.name,
    required this.athletes,
    required this.weighed,
    required this.confirmed,
    required this.canEdit,
    required this.onConfirm,
    required this.onUnconfirm,
  });

  @override
  Widget build(BuildContext context) {
    final c = confirmed;
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('$number. $name ($athletes VĐV · đã cân $weighed)', style: AppTextStyle.h3),
        if (c != null) ...[
          AppPill('Đã xác nhận · ${c.signerName}${c.signerRole == null ? '' : ' (${c.signerRole!.toLowerCase()}, đã quét thẻ)'}${c.confirmedAt == null ? '' : ' · ${_time(c.confirmedAt)}'}'),
          if (canEdit)
            AppOutlineButton(
              key: ValueKey('weigh-unconfirm:$clubId'),
              label: 'Bỏ xác nhận để sửa',
              icon: Icons.lock_open_rounded,
              compact: true,
              onPressed: onUnconfirm,
            ),
        ] else if (canEdit)
          AppButton(
            key: ValueKey('weigh-confirm:$clubId'),
            label: 'Đơn vị xác nhận',
            icon: Icons.draw_rounded,
            onPressed: onConfirm,
          ),
      ]),
    );
  }
}

/// The name filled in for a unit's weigh-in confirmation, still editable: who signed it before,
/// else the unit's "Trưởng đoàn" entry of the tournament, else its other officials (HLV, then
/// săn sóc viên), else a federation club's Trưởng CLB; empty when none is known.
String weighSignerName(AppState state, Tournament t, String clubId) {
  final before = state.weighConfirmationOf(t.id, clubId)?.signerName.trim() ?? '';
  if (before.isNotEmpty) return before;
  final officials = [for (final r in state.registrations) if (r.tournamentId == t.id && r.clubId == clubId && r.isCoach) r];
  for (final role in kCoachRoles) {
    final r = officials.where((r) => r.category == role && r.fullName.trim().isNotEmpty).firstOrNull;
    if (r != null) return r.fullName.trim();
  }
  return state.isGuestClub(clubId) ? '' : clubHeadName(state, clubId);
}

/// The unit's trưởng đoàn checks its results and signs on the screen.
class WeighConfirmDialog extends StatefulWidget {
  final Tournament tournament;
  final String unitName;
  final List<Registration> entries;
  final WeighIn? Function(Registration r) weighInOf;

  /// The name filled in, still editable.
  final String signer;
  final Future<void> Function(String signer, Uint8List signature, String? card) onSave;

  /// Scans a card and says whether it is the unit's trưởng đoàn's or HLV's (null: cancelled); left out
  /// where the thư ký giải confirms.
  final Future<SignerCheck?> Function()? onScan;

  const WeighConfirmDialog({
    super.key,
    required this.tournament,
    required this.unitName,
    required this.entries,
    required this.weighInOf,
    required this.signer,
    required this.onSave,
    this.onScan,
  });

  @override
  State<WeighConfirmDialog> createState() => _WeighConfirmDialogState();
}

class _WeighConfirmDialogState extends State<WeighConfirmDialog> {
  final _name = TextEditingController();
  final _pad = SignaturePadController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name.text = widget.signer;
  }

  @override
  void dispose() {
    _name.dispose();
    _pad.dispose();
    super.dispose();
  }

  SignerCheck? _check;

  Future<void> _scan() async {
    final check = await widget.onScan!();
    if (check == null || !mounted) return;
    setState(() {
      // another person signs: a signature already drawn is not theirs
      if (check.official?.name != _check?.official?.name) _pad.clear();
      _check = check;
      _error = null;
      if (check.official case final o?) _name.text = o.name;
    });
  }

  Future<void> _confirm() async {
    final name = _name.text.trim();
    if (_check != null && _check!.official == null) {
      return setState(() => _error = 'Thẻ vừa quét không đúng người. Quét thẻ trưởng đoàn hoặc huấn luyện viên của đơn vị.');
    }
    if (name.length < 2) return setState(() => _error = 'Nhập họ tên trưởng đoàn ký xác nhận.');
    final png = await _pad.toPng();
    if (png == null) return setState(() => _error = 'Trưởng đoàn chưa ký vào ô bên dưới.');
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(name, png, _check?.official == null ? null : _check!.code);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = AppException.from(e).message;
        });
      }
    }
  }

  /// Whether the person signing is the unit's trưởng đoàn or HLV, by their card.
  Widget _signerCard() {
    final o = _check?.official;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (o != null)
        Container(
          key: const ValueKey('weigh-signer-ok'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: UIColor.successSoft,
            border: Border.all(color: UIColor.success),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(children: [
            StorageImage(path: o.portraitPath, width: 66, height: 88, radius: 8, placeholder: 'Chưa có ảnh'),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Đúng ${o.role.toLowerCase()} của đơn vị', style: AppTextStyle.h3.copyWith(color: UIColor.success)),
                Text(o.name, style: AppTextStyle.h2),
                Text('So ảnh với người đang ký.', style: AppTextStyle.small),
              ]),
            ),
          ]),
        )
      else if (_check != null)
        AppNotice(_check!.problem!, key: const ValueKey('weigh-signer-wrong'), error: true)
      else
        Text('Quét mã QR trên thẻ để kiểm tra người ký là trưởng đoàn hoặc huấn luyện viên của đơn vị. '
            'Không có thẻ: kiểm tra giấy tờ rồi gõ họ tên, danh sách sẽ ghi "chưa quét thẻ".', style: AppTextStyle.small),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        AppButton(
          key: const ValueKey('weigh-signer-scan'),
          label: _check == null ? 'Quét thẻ người ký' : 'Quét thẻ khác',
          icon: Icons.qr_code_scanner_rounded,
          onPressed: _saving ? null : _scan,
        ),
        if (_check != null && o == null)
          AppOutlineButton(
            key: const ValueKey('weigh-signer-no-card'),
            label: 'Người ký không có thẻ',
            onPressed: () => setState(() {
              _check = null;
              _error = null;
            }),
          ),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tournament;
    final rows = [...widget.entries]..sort((a, b) => compareVi(a.fullName, b.fullName));
    final counts = <WeighResult?, int>{};
    for (final r in rows) {
      final v = widget.weighInOf(r)?.result;
      counts[v] = (counts[v] ?? 0) + 1;
    }
    return AppDialog(
      key: const ValueKey('weigh-confirm-dialog'),
      title: 'Đơn vị xác nhận kết quả cân',
      subtitle: '${widget.unitName} · ${t.name}',
      maxWidth: 620,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          '${rows.length} VĐV: ${[for (final v in WeighResult.values) '${counts[v] ?? 0} ${v.label.toLowerCase()}'].join(', ')}'
          '${(counts[null] ?? 0) > 0 ? ', ${counts[null]} chưa cân' : ''}.',
          style: AppTextStyle.bodyStrong,
        ),
        if ((counts[null] ?? 0) > 0) ...[
          const SizedBox(height: 6),
          AppNotice('Còn ${counts[null]} VĐV chưa cân. Nếu VĐV vắng mặt, trưởng đoàn vẫn ký để xác nhận kết quả của những người đã cân.',
              error: true),
        ],
        const SizedBox(height: 8),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(child: Text('${r.fullName} · ${weightLimitLabel(r.category)}', style: AppTextStyle.body)),
              Text(
                [
                  if (widget.weighInOf(r)?.weightKg case final kg?) '${formatKg(kg)} kg',
                  widget.weighInOf(r)?.result.label ?? 'Chưa cân',
                ].join(' · '),
                style: AppTextStyle.label,
              ),
            ]),
          ),
        const SizedBox(height: 12),
        if (widget.onScan != null) ...[
          _signerCard(),
          const SizedBox(height: 10),
        ],
        AppTextField(
          key: const ValueKey('weigh-signer'),
          label: widget.onScan == null ? 'Họ tên trưởng đoàn' : 'Họ tên người ký',
          controller: _name,
          enabled: _check?.official == null,
        ),
        const SizedBox(height: 10),
        Text('${widget.onScan == null ? 'Chữ ký của trưởng đoàn' : 'Chữ ký'} (ký bằng ngón tay, bút cảm ứng hoặc chuột)', style: AppTextStyle.label),
        const SizedBox(height: 6),
        SignaturePad(key: const ValueKey('weigh-signature'), controller: _pad),
        Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
          TextButton.icon(
            key: const ValueKey('weigh-signature-full'),
            onPressed: () => showFullScreenSignature(context, _pad, signer: _name.text.trim()),
            icon: const Icon(Icons.fullscreen_rounded, size: 20),
            label: const Text('Ký toàn màn hình'),
          ),
          TextButton.icon(
            key: const ValueKey('weigh-signature-clear'),
            onPressed: _pad.clear,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Ký lại'),
          ),
        ]),
        Text(
          'Chữ ký được in vào danh sách cân ký của đơn vị (Word, PDF). Đơn vị không ký trên web thì in danh sách ra để ký tay.',
          style: AppTextStyle.small,
        ),
        if (_error != null) ...[const SizedBox(height: 8), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('weigh-confirm-save'),
          label: 'Xác nhận',
          icon: Icons.check_rounded,
          loading: _saving,
          onPressed: _saving ? null : _confirm,
        ),
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  final Registration entry;

  /// The category and its class limit.
  final String category;
  final TextEditingController kg;
  final WeighResult? result;

  /// The class an entry off the weight moves to (null: none, or not off the weight).
  final String? target;
  final String Function(String category) targetLabel;
  final bool canEdit;
  final bool phone;
  final ValueChanged<WeighResult> onMark;
  final VoidCallback onWeigh;
  final ValueChanged<String> onMove;
  final VoidCallback onCancel;

  const _EntryRow({
    super.key,
    required this.entry,
    required this.category,
    required this.kg,
    required this.result,
    required this.target,
    required this.targetLabel,
    required this.canEdit,
    required this.phone,
    required this.onMark,
    required this.onWeigh,
    required this.onMove,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final wrong = result == WeighResult.over || result == WeighResult.under;
    Widget pick(WeighResult r) {
      final on = result == r;
      final color = r == WeighResult.ok ? UIColor.success : UIColor.red;
      return Padding(
        padding: const EdgeInsets.only(right: 6, bottom: 4),
        child: InkWell(
          key: ValueKey('weigh:${entry.id}:${r.value}'),
          borderRadius: BorderRadius.circular(8),
          onTap: canEdit ? () => onMark(r) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: on ? color : UIColor.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: on ? color : UIColor.line),
            ),
            child: Text(r.label, style: AppTextStyle.label.copyWith(color: on ? UIColor.white : UIColor.textLabel)),
          ),
        ),
      );
    }

    final who = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(entry.fullName, style: AppTextStyle.bodyStrong),
      Text('${entry.birthYear} · $category', style: AppTextStyle.small),
    ]);
    final weight = SizedBox(
      width: 96,
      child: Focus(
        onFocusChange: (has) {
          if (!has) onWeigh();
        },
        child: AppTextField(
          key: ValueKey('weigh-kg:${entry.id}'),
          controller: kg,
          hint: 'Số ký',
          enabled: canEdit,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: (_) => onWeigh(),
        ),
      ),
    );
    final picks = Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
      Padding(padding: const EdgeInsets.only(right: 8, bottom: 4), child: weight),
      for (final r in WeighResult.values) pick(r),
    ]);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: wrong ? UIColor.redSoft : UIColor.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: wrong ? UIColor.redLine : UIColor.lineSoft),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (phone) ...[who, const SizedBox(height: 6), picks] else Row(children: [Expanded(child: who), picks]),
        if (wrong && canEdit) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (target case final to?)
              AppOutlineButton(
                key: ValueKey('weigh-move:${entry.id}'),
                label: '${result == WeighResult.over ? 'Nâng' : 'Hạ'} sang ${targetLabel(to)}',
                icon: result == WeighResult.over ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                compact: true,
                onPressed: () => onMove(to),
              )
            else
              Text(
                result == WeighResult.over ? 'Không có hạng cân nặng hơn.' : 'Không có hạng cân nhẹ hơn.',
                style: AppTextStyle.small,
              ),
            AppOutlineButton(
              key: ValueKey('weigh-cancel:${entry.id}'),
              label: 'Hủy nội dung',
              icon: Icons.block_rounded,
              compact: true,
              onPressed: onCancel,
            ),
          ]),
        ],
      ]),
    );
  }
}

/// "Gộp / hủy nội dung thiếu VĐV": a category short of the organisers' rule (athletes or teams from
/// different units, set here) merges into another of the same discipline and gender where every
/// athlete fits the age group, or is cancelled; team categories, and teams short of members, are
/// cancelled.
Future<void> showThinCategoriesDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, builder: (_) => _ThinDialog(tournament: t));

class _ThinDialog extends StatefulWidget {
  final Tournament tournament;

  const _ThinDialog({required this.tournament});

  @override
  State<_ThinDialog> createState() => _ThinDialogState();
}

class _ThinDialogState extends State<_ThinDialog> {
  /// The merge target picked per category.
  final _target = <String, String>{};

  Future<void> _setRule(AppState state, Tournament t, int entries, int units) =>
      runWithFeedback(context, () => state.setCategoryMinimums(t, entries, units), success: 'Đã lưu quy định của BTC.');

  Future<void> _merge(AppState state, Tournament t, ThinCategory c, String target) async {
    final names = [for (final r in c.entries) r.fullName].join(', ');
    final ok = await confirmDialog(
      context,
      title: 'Gộp nội dung',
      message: 'Chuyển $names từ "${t.categoryLabel(c.category)}" sang "${t.categoryLabel(target)}"? '
          'Nội dung cũ vẫn giữ trong giải, để trống. Thẻ đã in cần in lại.',
      confirmLabel: 'Gộp',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => state.moveRegistrations(c.entries, target), success: 'Đã gộp vào "${t.categoryLabel(target)}".');
  }

  Future<void> _cancel(AppState state, Tournament t, ThinCategory c) async {
    final what = c.teamNo == null ? 'nội dung "${t.categoryLabel(c.category)}"' : 'Đội ${c.teamNo} của ${state.unitName(t.id, c.entries.first.clubId)} ở "${t.categoryLabel(c.category)}"';
    final ok = await confirmDialog(
      context,
      title: c.teamNo == null ? 'Hủy nội dung' : 'Hủy đội',
      message: 'Hủy $what (${c.entries.length} người)? Đăng ký của các VĐV này ở nội dung đó bị xóa; các nội dung khác vẫn giữ.',
      confirmLabel: c.teamNo == null ? 'Hủy nội dung' : 'Hủy đội',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => state.cancelRegistrations(c.entries), success: 'Đã hủy.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tournamentById(widget.tournament.id) ?? widget.tournament;
    final canEdit = state.canManageTournament(t.id);
    final thin = thinCategories(t, state.registrations);

    Widget item(ThinCategory c) {
      final id = c.teamNo == null ? c.category : '${c.category}:${c.entries.first.clubId}:${c.teamNo}';
      final options = c.team ? const <MergeOption>[] : mergeOptions(t, c.category, state.registrations);
      final allowed = [for (final o in options) if (o.allowed) o];
      final picked = allowed.any((o) => o.category == _target[c.category]) ? _target[c.category] : allowed.firstOrNull?.category;
      final people = [
        for (final r in c.entries) '${r.fullName} (${r.birthYear}) · ${state.unitName(t.id, r.clubId)}',
      ];
      return Container(
        key: ValueKey('thin:$id'),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: UIColor.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: UIColor.lineSoft),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t.categoryLabel(c.category), style: AppTextStyle.bodyStrong),
          Text('${c.reason}: ${people.join('; ')}', style: AppTextStyle.small),
          if (canEdit) ...[
            const SizedBox(height: 8),
            if (!c.team) ...[
              if (allowed.isEmpty)
                Text('Không có nội dung cùng môn, cùng giới tính hợp lứa tuổi của VĐV để gộp.', style: AppTextStyle.small)
              else
                AppDropdown<String>(
                  key: ValueKey('thin-target:${c.category}'),
                  label: 'Gộp vào',
                  value: picked,
                  items: [
                    for (final o in allowed) (o.category, '${t.categoryLabel(o.category)}${o.sameAge ? '' : ' (lứa tuổi khác)'}'),
                  ],
                  onChanged: (v) => setState(() => _target[c.category] = v!),
                ),
              const SizedBox(height: 8),
            ],
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (!c.team && picked != null)
                AppButton(
                  key: ValueKey('thin-merge:${c.category}'),
                  label: 'Gộp nội dung',
                  icon: Icons.merge_rounded,
                  onPressed: () => _merge(state, t, c, picked),
                ),
              AppOutlineButton(
                key: ValueKey('thin-cancel:$id'),
                label: c.teamNo == null ? 'Hủy nội dung' : 'Hủy đội',
                icon: Icons.block_rounded,
                compact: true,
                onPressed: () => _cancel(state, t, c),
              ),
            ]),
          ],
        ]),
      );
    }

    return AppDialog(
      key: const ValueKey('thin-dialog'),
      title: 'Gộp / hủy nội dung thiếu VĐV',
      subtitle: t.name,
      maxWidth: 760,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(
          key: const ValueKey('thin-rule'),
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: canEdit
              ? [
                  Text('Quy định của BTC: mỗi nội dung cần ít nhất', style: AppTextStyle.body),
                  SizedBox(
                    width: 84,
                    child: AppDropdown<int>(
                      key: const ValueKey('thin-min-entries'),
                      value: t.minCategoryEntries,
                      items: [for (var i = 1; i <= 8; i++) (i, '$i')],
                      onChanged: (v) => _setRule(state, t, v!, t.minCategoryUnits),
                    ),
                  ),
                  Text('VĐV (đội) từ', style: AppTextStyle.body),
                  SizedBox(
                    width: 84,
                    child: AppDropdown<int>(
                      key: const ValueKey('thin-min-units'),
                      value: t.minCategoryUnits,
                      items: [for (var i = 1; i <= 8; i++) (i, '$i')],
                      onChanged: (v) => _setRule(state, t, t.minCategoryEntries, v!),
                    ),
                  ),
                  Text('đơn vị khác nhau.', style: AppTextStyle.body),
                ]
              : [Text('Quy định của BTC: mỗi nội dung cần ít nhất ${categoryRule(t)} (đồng đội: ${categoryRule(t, team: true)}).', style: AppTextStyle.body)],
        ),
        const SizedBox(height: 6),
        Text(
          'Nội dung cá nhân chưa đủ thì gộp vào nội dung cùng môn, cùng giới tính mà VĐV hợp lứa tuổi '
          '(cùng lứa tuổi xếp trước, hạng cân gần nhất trước), hoặc hủy. Nội dung đồng đội chưa đủ thì hủy; '
          'đội thiếu người (Kata 3, Kumite nam 3, Kumite nữ 2) thì hủy đội.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 12),
        if (thin.isEmpty)
          const AppNotice('Không có nội dung nào thiếu VĐV.')
        else
          for (final c in thin) item(c),
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}
