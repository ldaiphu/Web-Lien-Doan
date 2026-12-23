import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Cân ký" on the site: the thư ký giải marks each Kumite weight entry Đạt, Vượt cân or Thiếu
/// cân from the paper sheet the scale team filled in and the units signed, then moves an entry off
/// the weight to the next class, or cancels it when the organisers do not allow a change of class.
Future<void> showWeighInDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, builder: (_) => _WeighInDialog(tournament: t));

class _WeighInDialog extends StatefulWidget {
  final Tournament tournament;

  const _WeighInDialog({required this.tournament});

  @override
  State<_WeighInDialog> createState() => _WeighInDialogState();
}

class _WeighInDialogState extends State<_WeighInDialog> {
  final _search = TextEditingController();

  /// null: everyone; 'pending', 'ok', 'wrong'.
  String? _show;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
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

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _mark(AppState state, Registration r, WeighResult result) async {
    final now = state.weighInOf(r)?.result;
    try {
      await state.setWeighIn(r, now == result ? null : result);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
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

    final groups = <Widget>[];
    for (final c in t.inCategoryOrder(t.categories)) {
      final inCat = shown.where((r) => r.category == c).toList()
        ..sort((a, b) {
          final u = compareVi(state.unitName(t.id, a.clubId), state.unitName(t.id, b.clubId));
          return u != 0 ? u : compareVi(a.fullName, b.fullName);
        });
      if (inCat.isEmpty) continue;
      final (weight, above) = categoryWeight(c);
      final kg = weight == weight!.roundToDouble() ? '${weight.toInt()}' : '$weight'.replaceAll('.', ',');
      groups.add(Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text('${t.categoryLabel(c)} · ${above ? 'Trên' : 'Đến'} $kg kg (${inCat.length})', style: AppTextStyle.label),
      ));
      for (final r in inCat) {
        groups.add(_EntryRow(
          key: ValueKey('weigh-row:${r.id}'),
          entry: r,
          unit: state.unitName(t.id, r.clubId),
          result: resultOf(r),
          target: resultOf(r) == null ? null : weighInTarget(t, r.category, resultOf(r)!),
          targetLabel: (c) => t.categoryLabel(c),
          canEdit: canEdit,
          phone: phone,
          onMark: (x) => _mark(state, r, x),
          onMove: (target) => _move(state, r, target),
          onCancel: () => _cancel(state, r),
        ));
      }
    }

    return AppDialog(
      key: const ValueKey('weigh-in-dialog'),
      title: 'Cân ký',
      subtitle: '${t.name} · Kumite cá nhân theo hạng cân',
      maxWidth: 860,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          canEdit
              ? 'Bấm Đạt, Vượt cân hoặc Thiếu cân theo bảng cân ký đã ghi và có chữ ký của đơn vị; bấm lại để bỏ. '
                  'VĐV sai cân: chuyển sang hạng đúng, hoặc hủy nội dung nếu điều lệ không cho đôn hay hạ hạng.'
              : 'Kết quả cân ký do người quản lý giải đánh dấu.',
          style: AppTextStyle.small,
        ),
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

class _EntryRow extends StatelessWidget {
  final Registration entry;
  final String unit;
  final WeighResult? result;

  /// The class an entry off the weight moves to (null: none, or not off the weight).
  final String? target;
  final String Function(String category) targetLabel;
  final bool canEdit;
  final bool phone;
  final ValueChanged<WeighResult> onMark;
  final ValueChanged<String> onMove;
  final VoidCallback onCancel;

  const _EntryRow({
    super.key,
    required this.entry,
    required this.unit,
    required this.result,
    required this.target,
    required this.targetLabel,
    required this.canEdit,
    required this.phone,
    required this.onMark,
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
      Text('${entry.birthYear} · $unit', style: AppTextStyle.small),
    ]);
    final picks = Wrap(children: [for (final r in WeighResult.values) pick(r)]);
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
