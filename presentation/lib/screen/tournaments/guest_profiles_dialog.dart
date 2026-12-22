import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/athlete_dialogs.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Member profiles of a unit outside the federation, kept by whoever manages its tournament
/// (masters, the thư ký giải, edit grantees) for units that have no account of their own.
/// They are deleted with the unit 7 days after the tournament (SQL purge_finished_tournament_accounts).
Future<void> showGuestProfilesDialog(BuildContext context, String clubId) => showDialog(
      context: context,
      builder: (_) => _GuestProfilesDialog(clubId: clubId),
    );

class _GuestProfilesDialog extends StatelessWidget {
  final String clubId;

  const _GuestProfilesDialog({required this.clubId});

  Future<void> _delete(BuildContext context, Athlete a) async {
    final ok = await confirmDialog(
      context,
      title: 'Xác nhận xóa',
      message: 'Xóa hồ sơ của ${a.fullName}? Các lượt đăng ký giải đã lưu vẫn được giữ.',
    );
    if (!ok || !context.mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteAthlete(a), success: 'Đã xóa hồ sơ.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final people = state.athletes.where((a) => a.clubId == clubId).toList()..sort((a, b) => compareMembers(a, b, compareVi));
    final canEdit = state.canEditAthletesOf(clubId);
    return AppDialog(
      key: const ValueKey('guest-profiles-dialog'),
      title: 'Hồ sơ thành viên – ${state.clubName(clubId)}',
      subtitle: 'Đơn vị ngoài liên đoàn · hồ sơ được xóa 7 ngày sau khi giải kết thúc.',
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Nhập trước vận động viên và cán bộ của đơn vị, rồi chọn "Chọn hồ sơ có sẵn" khi đăng ký '
          'hoặc dùng "Đăng ký theo bảng".',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 14),
        if (people.isEmpty)
          const AppEmptyState(icon: Icons.people_outline_rounded, title: 'Chưa có hồ sơ', message: 'Bấm "Thêm hồ sơ" để nhập người đầu tiên.')
        else
          for (final a in people)
            Container(
              key: ValueKey('guest-profile:${a.id}'),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: UIColor.lineSoft))),
              child: Row(children: [
                StorageImage(path: a.portraitPath, width: 36, height: 48, radius: 4),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.fullName, style: AppTextStyle.bodyStrong),
                    const SizedBox(height: 2),
                    Text(
                      [a.positionLabel, '${a.birthYear}', ?a.gender, ?a.beltRank].join(' · '),
                      style: AppTextStyle.small,
                    ),
                  ]),
                ),
                if (canEdit) ...[
                  AppIconButton(
                    icon: Icons.edit_outlined,
                    tooltip: 'Chỉnh sửa',
                    onPressed: () => showAthleteForm(context, athlete: a),
                  ),
                  AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa', onPressed: () => _delete(context, a)),
                ],
              ]),
            ),
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        if (canEdit)
          AppButton(
            key: const ValueKey('guest-profile-add'),
            label: 'Thêm hồ sơ',
            icon: Icons.add_rounded,
            onPressed: () => showAthleteForm(context, clubId: clubId),
          ),
      ],
    );
  }
}
