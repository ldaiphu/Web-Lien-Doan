import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/brackets_dialog.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Sơ đồ thi đấu" on the tournaments page: the draws of the tournament picked there, for its staff
/// and, once published, for the units with entries in it (the server reads them to nobody else).
class BracketsSection extends StatefulWidget {
  final Tournament? tournament;

  const BracketsSection({super.key, this.tournament});

  @override
  State<BracketsSection> createState() => _BracketsSectionState();
}

class _BracketsSectionState extends State<BracketsSection> {
  final _asked = <String>{};

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = widget.tournament;
    if (t?.id == null || !state.hasBrackets(t!.id)) return const SizedBox.shrink();
    if (!state.brackets.containsKey(t.id) && _asked.add(t.id!)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) state.loadBrackets(t.id!).catchError((_) => const <TournamentBracket>[]);
      });
    }
    final order = bracketCategoryOrder(t, state.scheduleOf(t.id));
    final list = [for (final c in order) ?state.bracketOf(t.id, c)];
    if (list.isEmpty) return const SizedBox.shrink();
    final published = state.bracketsPublished(t.id);
    final phone = isPhone(context);
    return Padding(
      key: const ValueKey('brackets-section'),
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(title: 'Sơ đồ thi đấu', note: '${t.name} · ${list.length} nội dung đã bốc thăm'),
        const SizedBox(height: 14),
        AppPanel(
          padding: EdgeInsets.all(phone ? 14 : 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!published) ...[
              Container(
                key: const ValueKey('brackets-unpublished'),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: UIColor.redSoft, borderRadius: BorderRadius.circular(9)),
                child: Text('Chưa công bố: chỉ ban tổ chức giải thấy các sơ đồ này.', style: AppTextStyle.muted.copyWith(color: UIColor.redText)),
              ),
              const SizedBox(height: 14),
            ],
            Wrap(spacing: 8, runSpacing: 8, children: [
              AppButton(
                key: const ValueKey('brackets-section-print'),
                label: 'Xem / in tất cả (${list.length})',
                icon: Icons.print_outlined,
                onPressed: () => printBrackets(context, t, list, title: 'Sơ đồ thi đấu'),
              ),
              if (state.canManageTournament(t.id))
                AppOutlineButton(
                  key: const ValueKey('brackets-section-edit'),
                  label: 'Bốc thăm & sơ đồ',
                  icon: Icons.account_tree_outlined,
                  onPressed: () => showBracketsDialog(context, t),
                ),
            ]),
            const SizedBox(height: 12),
            for (final b in list)
              InkWell(
                key: ValueKey('brackets-section-row:${b.category}'),
                onTap: () => printBrackets(context, t, [b], title: 'Sơ đồ ${t.categoryLabel(b.category)}'),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Row(children: [
                    const Icon(Icons.account_tree_outlined, size: 18, color: UIColor.textMuted),
                    const SizedBox(width: 10),
                    Expanded(child: Text(t.categoryLabel(b.category), style: AppTextStyle.body)),
                    Text('${b.entrants.length} VĐV', style: AppTextStyle.small),
                    const SizedBox(width: 8),
                    const Icon(Icons.chevron_right_rounded, size: 18, color: UIColor.textMuted),
                  ]),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}
