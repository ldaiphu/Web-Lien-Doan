import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/admin_list.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/club_progress.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/head_message.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Tiến độ CLB" in "CLB & tài khoản": which clubs still have to sign up, send their papers or enter
/// their võ sinh, each with a message to its Trưởng CLB.
class ClubProgressSection extends StatefulWidget {
  const ClubProgressSection({super.key});

  @override
  State<ClubProgressSection> createState() => _ClubProgressSectionState();
}

class _ClubProgressSectionState extends State<ClubProgressSection> {
  final _search = TextEditingController();
  ClubStage? _stage;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = clubProgress(state);
    final q = foldVietnamese(_search.text.trim());
    final shown = [
      for (final p in all)
        if ((_stage == null || p.stage == _stage) &&
            (q.isEmpty || [p.clubName, p.headName, p.phone].nonNulls.any((s) => foldVietnamese(s).contains(q))))
          p,
    ];
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Tiến độ CLB',
          note: '${all.where((p) => p.stage == ClubStage.done).length}/${all.length} đã nhập võ sinh. Nơi còn chậm nhất đứng trước; '
              'người chưa có câu lạc bộ được xác thực hiện theo tên Trưởng CLB.',
          trailing: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: AppOutlineButton(
              key: const ValueKey('progress-export'),
              label: 'Xuất danh sách',
              icon: Icons.download_outlined,
              // the file holds what the filter and the search show
              onPressed: () =>
                  showExportPreview(context, table: clubProgressExport(shown, stage: _stage), fileName: clubProgressFileName(_stage)),
            ),
          ),
        ),
        const SizedBox(height: 14),
        AdminListTools<ClubStage?>(
          search: _search,
          hint: 'Tìm câu lạc bộ, Trưởng CLB, số điện thoại',
          filters: [
            (null, 'Tất cả', all.length),
            for (final s in ClubStage.values) (s, s.label, all.where((p) => p.stage == s).length),
          ],
          selected: _stage,
          onFilter: (s) => setState(() => _stage = s),
          onSearch: () => setState(() {}),
        ),
        const SizedBox(height: 4),
        if (shown.isEmpty)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text('Không có câu lạc bộ phù hợp.', style: AppTextStyle.muted))
        else
          Builder(
            // another filter or search starts on the first page
            key: ValueKey('progress|${_stage?.name}|$q'),
            builder: (list) => PagedItems<ClubProgress>(
              id: 'progress',
              unit: 'dòng',
              items: shown,
              perPage: 10,
              // the next page starts at its top, not where the page numbers were
              onPage: (_) => Scrollable.ensureVisible(list),
              builder: (rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final p in rows) _row(state, p)]),
            ),
          ),
      ]),
    );
  }

  Widget _row(AppState state, ClubProgress p) => AdminListRow(
        key: ValueKey('progress-row:${p.id}'),
        info: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(p.title, style: AppTextStyle.bodyStrong),
            AppPill(p.stage.label, red: p.stage != ClubStage.done),
          ]),
          Text(
            [
              if (p.clubName != null && p.headName != null) 'Trưởng CLB / phụ trách: ${p.headName}',
              ?p.phone,
              if (p.clubName != null) '${p.students} võ sinh',
            ].join(' · '),
            style: AppTextStyle.small,
          ),
        ]),
        actions: p.message == null || !state.canReviewHeadClubs
            ? const SizedBox()
            : AppOutlineButton(
                key: ValueKey('progress-message:${p.id}'),
                label: 'Nhắn Zalo',
                icon: Icons.chat_outlined,
                compact: true,
                onPressed: () => showMessageDialog(context, name: p.headName ?? p.title, phone: p.phone, text: p.message!),
              ),
      );
}
