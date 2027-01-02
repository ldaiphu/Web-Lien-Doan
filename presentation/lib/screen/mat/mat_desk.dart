import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/bracket_board.dart';
import 'package:presentation/screen/scoreboard/scoreboard_control.dart' show openScoreboard;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart' show FederationLogo;
import 'package:ui_kit/ui_kit.dart';

/// What a "Thư ký sàn" account sees, in place of the whole site: the categories "Lịch thi đấu"
/// puts on its mat, in their order, each with its control bracket and its next bout.
class MatDesk extends StatelessWidget {
  const MatDesk({super.key});

  Future<void> _reload(AppState state) async {
    final id = state.session.matTournamentId;
    if (id == null) return;
    await state.loadSchedule(id).catchError((_) => null);
    await state.loadBrackets(id).catchError((_) => <TournamentBracket>[]);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tournamentById(state.session.matTournamentId);
    final categories = state.matCategories;
    final phone = isPhone(context);
    return Scaffold(
      key: const ValueKey('mat-desk'),
      backgroundColor: UIColor.page,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(phone ? 14 : 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 16, runSpacing: 12, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                const FederationLogo(size: 44),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('THƯ KÝ SÀN', style: AppTextStyle.eyebrow),
                    Text('Thảm ${state.session.mat ?? ''}', key: const ValueKey('mat-desk-title'), style: AppTextStyle.h1.copyWith(fontSize: phone ? 24 : 30)),
                    if (t != null) Text(t.name, style: AppTextStyle.body),
                  ]),
                ),
              ]),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (t != null)
                  AppButton(
                    key: const ValueKey('mat-desk-scoreboard'),
                    label: 'Mở bảng điểm',
                    icon: Icons.scoreboard_outlined,
                    onPressed: () => openScoreboard(t.id),
                  ),
                AppOutlineButton(
                  key: const ValueKey('mat-desk-reload'),
                  label: 'Làm mới',
                  icon: Icons.refresh_rounded,
                  onPressed: () => _reload(state),
                ),
                AppOutlineButton(
                  key: const ValueKey('mat-desk-sign-out'),
                  label: 'Đăng xuất',
                  icon: Icons.logout_rounded,
                  onPressed: state.signOut,
                ),
              ]),
            ]),
            const SizedBox(height: 18),
            if (t == null || categories.isEmpty)
              AppPanel(
                child: Text(
                  'Lịch thi đấu chưa xếp nội dung nào cho thảm này. Nhờ thư ký giải kiểm tra và lưu lịch, rồi bấm "Làm mới".',
                  key: const ValueKey('mat-desk-empty'),
                  style: AppTextStyle.body,
                ),
              )
            else
              for (final (i, c) in categories.indexed) ...[
                _CategoryRow(key: ValueKey('mat-desk:$c'), tournament: t, category: c, n: i + 1),
                const SizedBox(height: 10),
              ],
          ]),
        ),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  final Tournament tournament;
  final String category;
  final int n;

  const _CategoryRow({super.key, required this.tournament, required this.category, required this.n});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = tournament;
    final b = state.bracketOf(t.id, category);
    final play = b?.play;
    final next = play?.readyBouts.firstOrNull;
    final status = play == null
        ? 'Chưa bốc thăm'
        : play.finalDecided
            ? 'Đã xong · ${play.boutsDone}/${play.bouts.length} trận'
            : '${play.boutsDone}/${play.bouts.length} trận${next == null ? '' : ' · kế tiếp: Trận ${next.number}'}';
    return AppPanel(
      child: Wrap(spacing: 12, runSpacing: 10, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('$n. ${t.categoryLabel(category)}', style: AppTextStyle.h3),
            Text(status, style: AppTextStyle.small.copyWith(color: play?.finalDecided ?? false ? UIColor.success : UIColor.textBody)),
          ]),
        ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppOutlineButton(
            key: ValueKey('mat-desk-board:$category'),
            label: 'Sơ đồ điều khiển',
            icon: Icons.account_tree_outlined,
            onPressed: b == null ? null : () => showBracketBoard(context, t, category),
          ),
          if (b != null && next != null)
            AppButton(
              key: ValueKey('mat-desk-next:$category'),
              label: 'Trận kế tiếp: Trận ${next.number}',
              icon: Icons.skip_next_rounded,
              onPressed: () => openScoreboard(t.id, b.id, next.key),
            ),
        ]),
      ]),
    );
  }
}
