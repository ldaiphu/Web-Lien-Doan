import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Thêm đơn vị tham gia giải": for a unit that sent its list straight to the organisers of
/// [tournament] instead of using the site. It becomes a guest unit of that tournament (SQL
/// create_tournament_unit) and is picked in the club bar, so its people can be entered at once.
Future<void> showAddTournamentUnitDialog(BuildContext context, Tournament tournament) =>
    showDialog(context: context, builder: (_) => _TournamentUnitDialog(tournament: tournament));

class _TournamentUnitDialog extends StatefulWidget {
  final Tournament tournament;

  const _TournamentUnitDialog({required this.tournament});

  @override
  State<_TournamentUnitDialog> createState() => _TournamentUnitDialogState();
}

class _TournamentUnitDialogState extends State<_TournamentUnitDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Federation clubs and units of this tournament whose name holds what is typed, compared as the
  /// server does (accents, case, spaces and punctuation aside); the same name first.
  List<Club> _matches(AppState state) {
    final key = nameKey(_name.text);
    if (key.length < 3) return const [];
    final found = [
      for (final c in state.clubs)
        if ((!c.guest || c.guestTournamentId == widget.tournament.id) && nameKey(c.name).contains(key)) c,
    ];
    int rank(Club c) => nameKey(c.name) == key ? 0 : 1;
    found.sort((a, b) => rank(a) != rank(b) ? rank(a).compareTo(rank(b)) : compareVi(a.name, b.name));
    return found.take(5).toList();
  }

  void _pick(Club c) {
    final messenger = ScaffoldMessenger.of(context);
    AppScope.read(context).selectAdminClub(c.id);
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text('Đã chọn ${c.name} ở thanh "đang xem": nhập vận động viên và cán bộ ở form bên dưới.')));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).createTournamentUnit(widget.tournament.id!, name),
      success: 'Đã thêm đơn vị $name và chọn sẵn ở thanh "đang xem": nhập vận động viên và cán bộ ở form bên dưới.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final matches = _matches(state);
    final key = nameKey(_name.text);
    final same = matches.where((c) => nameKey(c.name) == key).firstOrNull;
    return AppDialog(
      title: 'Thêm đơn vị tham gia giải',
      subtitle: widget.tournament.name,
      maxWidth: 560,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            'Dùng cho đơn vị gửi danh sách thẳng cho ban tổ chức, không đăng ký trên web. Đơn vị chỉ thuộc giải này: '
            'không có tài khoản và không hiện trong danh bạ câu lạc bộ. Thêm xong, đơn vị được chọn sẵn ở thanh '
            '"đang xem" để bạn nhập vận động viên và cán bộ.',
            style: AppTextStyle.muted,
          ),
          const SizedBox(height: 14),
          AppTextField(
            key: const ValueKey('tournament-unit-name'),
            label: 'Tên đơn vị *',
            hint: 'VD: CLB Karate Phường 1',
            controller: _name,
            maxLength: 120,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (same == null && !_saving) _save();
            },
            validator: (v) => (v?.trim().length ?? 0) < 2 ? 'Tên đơn vị cần 2–120 ký tự.' : null,
          ),
          if (matches.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              same != null ? 'Đơn vị này đã có: hãy chọn thay vì thêm mới.' : 'Có phải một đơn vị đã có?',
              style: AppTextStyle.label.copyWith(color: same != null ? UIColor.red : null),
            ),
            const SizedBox(height: 4),
            for (final c in matches)
              Padding(
                key: ValueKey('tournament-unit-match:${c.id}'),
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Icon(c.guest ? Icons.groups_outlined : Icons.verified_outlined, size: 18, color: UIColor.iconMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name, style: AppTextStyle.bodyStrong),
                      Text(c.guest ? 'Đơn vị đã có trong giải này' : 'Câu lạc bộ của liên đoàn', style: AppTextStyle.small),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  AppOutlineButton(
                    key: ValueKey('tournament-unit-pick:${c.id}'),
                    label: 'Chọn',
                    compact: true,
                    onPressed: () => _pick(c),
                  ),
                ]),
              ),
          ],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('tournament-unit-save'),
          label: 'Thêm đơn vị',
          icon: Icons.add_business_outlined,
          loading: _saving,
          onPressed: same == null ? _save : null,
        ),
      ],
    );
  }
}
