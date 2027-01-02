import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Gắn số seed cho SET": masters give a category's strongest entries a seed (1 = top seed), which
/// the athlete file for Sportdata SET carries in its "Seeding" column, so SET's draw keeps them
/// apart. One number per entry in a category; a team's members share the team's seed.
Future<void> showEntrySeedsDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, builder: (_) => _EntrySeedsDialog(tournament: t));

class _EntrySeedsDialog extends StatefulWidget {
  final Tournament tournament;

  const _EntrySeedsDialog({required this.tournament});

  @override
  State<_EntrySeedsDialog> createState() => _EntrySeedsDialogState();
}

class _EntrySeedsDialogState extends State<_EntrySeedsDialog> {
  String? _category;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    AppScope.read(context).loadEntrySeeds(widget.tournament.id!).then((_) {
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

  Future<void> _set(AppState state, Tournament t, SeedEntry entry, int? seed) async {
    setState(() => _error = null);
    try {
      await state.setEntrySeed(t, entry, seed);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  Future<void> _clear(AppState state, Tournament t, String category, int n) async {
    final ok = await confirmDialog(
      context,
      title: 'Bỏ hết seed',
      message: 'Bỏ số seed của $n lượt trong "${t.categoryLabel(category)}"?',
      confirmLabel: 'Bỏ hết seed',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => state.clearEntrySeeds(t, category), success: 'Đã bỏ seed của nội dung.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tournamentById(widget.tournament.id) ?? widget.tournament;
    final canEdit = state.canSetSeeds;
    final categories = seedableCategories(t, state.registrations);
    final category = categories.contains(_category) ? _category! : (categories.isEmpty ? null : categories.first);
    int? seedOf(SeedEntry e) => state.seedOf(e.members.first);
    int seededIn(String c) => seedEntries(t, c, state.registrations).where((e) => seedOf(e) != null).length;

    final entries = category == null ? <SeedEntry>[] : seedEntries(t, category, state.registrations);
    String unit(SeedEntry e) => state.unitName(t.id, e.clubId);
    String name(SeedEntry e) => e.team
        ? '${unit(e)} · Đội ${e.teamNo}'
        : '${e.members.first.fullName} (${e.members.first.birthYear})';
    entries.sort((a, b) {
      final sa = seedOf(a) ?? 1000, sb = seedOf(b) ?? 1000;
      if (sa != sb) return sa.compareTo(sb);
      final u = compareVi(unit(a), unit(b));
      return u != 0 ? u : compareVi(name(a), name(b));
    });
    final seeded = entries.where((e) => seedOf(e) != null).length;

    return AppDialog(
      key: const ValueKey('seeds-dialog'),
      title: 'Số seed cho SET',
      subtitle: t.name,
      maxWidth: 720,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          canEdit
              ? 'Số seed (1 là hạt giống số 1) được ghi vào cột "Seeding" của file Vận động viên cho SET, để khi bốc thăm '
                  'các VĐV hoặc đội hạt giống không gặp nhau sớm. Mỗi số chỉ dùng một lần trong một nội dung: chọn số đã có '
                  'thì lượt kia mất số đó. Nhập lại file vào SET sau khi gắn seed (SET chỉ thêm lượt mới, lượt đã có cần sửa seed trong SET).'
              : 'Số seed do ban tổ chức gắn; file Vận động viên cho SET mang theo số này.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 12),
        if (_error != null) ...[AppNotice(_error!, error: true), const SizedBox(height: 8)],
        if (_loading)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (category == null)
          const AppEmptyState(icon: Icons.format_list_numbered_rounded, title: 'Chưa có lượt đăng ký', message: 'Giải chưa có VĐV đăng ký nội dung nào.')
        else ...[
          AppDropdown<String>(
            key: const ValueKey('seeds-category'),
            label: 'Nội dung thi đấu',
            value: category,
            items: [
              for (final c in categories)
                (c, '${t.categoryLabel(c)}${seededIn(c) > 0 ? ' · ${seededIn(c)} seed' : ''}'),
            ],
            onChanged: (v) => setState(() => _category = v),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(
              '${entries.length} ${t.isTeam(category) ? 'đội' : 'VĐV'}, $seeded có seed',
              key: const ValueKey('seeds-count'),
              style: AppTextStyle.label,
            ),
            if (canEdit && seeded > 0)
              AppOutlineButton(
                key: const ValueKey('seeds-clear'),
                label: 'Bỏ hết seed',
                icon: Icons.clear_all_rounded,
                compact: true,
                onPressed: () => _clear(state, t, category, seeded),
              ),
          ]),
          const SizedBox(height: 6),
          for (final e in entries)
            Container(
              key: ValueKey('seed-row:${e.key}'),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: UIColor.line))),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name(e), style: AppTextStyle.bodyStrong),
                    Text(
                      e.team ? e.members.map((r) => r.fullName).join(', ') : unit(e),
                      style: AppTextStyle.small,
                    ),
                  ]),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 96,
                  child: canEdit
                      ? AppDropdown<int>(
                          key: ValueKey('seed:${e.key}'),
                          value: seedOf(e) ?? 0,
                          items: [(0, '—'), for (var i = 1; i <= kMaxSeed; i++) (i, '$i')],
                          onChanged: (v) => _set(state, t, e, v == null || v == 0 ? null : v),
                        )
                      : Text(seedOf(e) == null ? '—' : 'Seed ${seedOf(e)}', style: AppTextStyle.body, textAlign: TextAlign.right),
                ),
              ]),
            ),
        ],
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}
