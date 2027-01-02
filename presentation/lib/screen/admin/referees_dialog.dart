import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Danh sách trọng tài": the federation's referees. Masters and the office change it; whoever runs
/// a tournament reads it.
Future<void> showRefereesDialog(BuildContext context) => showDialog(context: context, builder: (_) => const _RefereesDialog());

/// The referees of [t]: picked from the federation's list or typed by hand, each with a task and a mat.
Future<void> showTournamentRefereesDialog(BuildContext context, Tournament t) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => _TournamentRefereesDialog(tournament: t));

String _about(RefereeLevel level, String licence, String unit) => [
      if (level != RefereeLevel.none) level.label,
      if (licence.isNotEmpty) licence,
      if (unit.isNotEmpty) unit,
    ].join(' · ');

class _RefereesDialog extends StatelessWidget {
  const _RefereesDialog();

  Future<void> _edit(BuildContext context, [Referee? r]) async {
    final state = AppScope.read(context);
    final saved = await showDialog<Referee>(context: context, builder: (_) => _RefereeForm(referee: r));
    if (saved == null || !context.mounted) return;
    await runWithFeedback(context, () => state.saveReferee(saved), success: 'Đã lưu trọng tài ${saved.fullName}.');
  }

  Future<void> _delete(BuildContext context, Referee r) async {
    final state = AppScope.read(context);
    final ok = await confirmDialog(context,
        title: 'Xóa khỏi danh sách trọng tài?',
        message: 'Xóa ${r.fullName} khỏi danh sách chung. Các giải đã phân công vẫn giữ tên người này.');
    if (ok && context.mounted) await runWithFeedback(context, () => state.deleteReferee(r), success: 'Đã xóa ${r.fullName}.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final manage = state.canManageReferees;
    final list = state.referees;
    return AppDialog(
      key: const ValueKey('referees-dialog'),
      title: 'Danh sách trọng tài',
      subtitle: 'Trọng tài của Liên đoàn, dùng chung cho mọi giải. Khách và câu lạc bộ không xem được.',
      maxWidth: 760,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (list.isEmpty)
          AppEmptyState(
            icon: Icons.sports_rounded,
            title: 'Chưa có trọng tài',
            message: manage ? 'Bấm "Thêm trọng tài" để nhập người đầu tiên.' : 'Văn phòng Liên đoàn chưa nhập danh sách.',
          )
        else
          PagedItems<Referee>(
            id: 'referees',
            searchHint: 'Tìm theo tên, đơn vị, cấp bậc',
            unit: 'trọng tài',
            items: list,
            perPage: 10,
            searchOf: (r) => '${r.fullName} ${r.unit} ${r.level.label} ${r.licence} ${r.phone}',
            builder: (shown) => Column(children: [
              for (final r in shown)
                Container(
                  key: ValueKey('referee:${r.id}'),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: UIColor.line))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r.fullName}${r.birthYear == null ? '' : ' (${r.birthYear})'}', style: AppTextStyle.bodyStrong),
                        Text(
                          [
                            if (_about(r.level, r.licence, r.unit).isNotEmpty) _about(r.level, r.licence, r.unit),
                            if (r.phone.isNotEmpty) r.phone,
                          ].join(' · '),
                          style: AppTextStyle.small,
                        ),
                      ]),
                    ),
                    if (manage) ...[
                      AppIconButton(
                        key: ValueKey('referee-edit:${r.id}'),
                        icon: Icons.edit_outlined,
                        tooltip: 'Sửa',
                        onPressed: () => _edit(context, r),
                      ),
                      AppIconButton(
                        key: ValueKey('referee-delete:${r.id}'),
                        icon: Icons.delete_outline_rounded,
                        tooltip: 'Xóa',
                        onPressed: () => _delete(context, r),
                      ),
                    ],
                  ]),
                ),
            ]),
          ),
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppOutlineButton(
          key: const ValueKey('referees-export'),
          label: 'Xuất danh sách',
          icon: Icons.download_rounded,
          onPressed: list.isEmpty
              ? null
              : () => showExportPreview(context, table: refereesExport(state), fileName: exportFileName(['danh sach trong tai'])),
        ),
        if (manage)
          AppButton(
            key: const ValueKey('referee-add'),
            label: 'Thêm trọng tài',
            icon: Icons.person_add_alt_rounded,
            onPressed: () => _edit(context),
          ),
      ],
    );
  }
}

class _RolePicker extends StatelessWidget {
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  const _RolePicker({this.label = 'Nhiệm vụ', required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => AppDropdown<String>(
        key: const ValueKey('tref-new-role'),
        label: label,
        value: value,
        items: [for (final r in TournamentReferee.roles) (r, r)],
        onChanged: (v) => onChanged(v ?? value),
      );
}

/// Types in one referee. With [guest], someone only for one tournament: no birth year or phone.
class _RefereeForm extends StatefulWidget {
  final Referee? referee;
  final bool guest;

  const _RefereeForm({this.referee, this.guest = false});

  @override
  State<_RefereeForm> createState() => _RefereeFormState();
}

class _RefereeFormState extends State<_RefereeForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.referee?.fullName);
  late final _year = TextEditingController(text: widget.referee?.birthYear?.toString());
  late final _unit = TextEditingController(text: widget.referee?.unit);
  late final _licences = licenceGrades(widget.referee?.licence ?? '');
  late final _phone = TextEditingController(text: widget.referee?.phone);
  late var _level = widget.referee?.level ?? (widget.guest ? RefereeLevel.none : RefereeLevel.provincial);
  String _role = TournamentReferee.judge;

  @override
  void dispose() {
    for (final c in [_name, _year, _unit, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The same name already on the federation's list (another person, or typed twice).
  Referee? get _twin {
    if (widget.guest || _name.text.trim().length < 2) return null;
    final key = nameKey(_name.text);
    return AppScope.read(context).referees.where((r) => r.id != widget.referee?.id && nameKey(r.fullName) == key).firstOrNull;
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final r = Referee(
      id: widget.referee?.id,
      fullName: _name.text.trim(),
      birthYear: int.tryParse(_year.text.trim()),
      unit: _unit.text.trim(),
      level: _level,
      licence: licenceText(_licences),
      phone: _phone.text.trim(),
    );
    Navigator.of(context).pop(widget.guest ? TournamentReferee.of(r).copyWith(role: _role) : r);
  }

  @override
  Widget build(BuildContext context) {
    final twin = _twin;
    return AppDialog(
      key: const ValueKey('referee-form'),
      title: widget.guest ? 'Thêm người ngoài danh sách' : (widget.referee == null ? 'Thêm trọng tài' : 'Sửa trọng tài'),
      subtitle: widget.guest ? 'Chỉ có trong giải này, không thêm vào danh sách chung.' : null,
      maxWidth: 480,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            key: const ValueKey('referee-name'),
            label: 'Họ và tên *',
            controller: _name,
            maxLength: 80,
            onChanged: (_) => setState(() {}),
            validator: (v) => (v ?? '').trim().length < 2 ? 'Nhập họ và tên.' : null,
          ),
          if (twin != null) ...[
            const SizedBox(height: 8),
            AppNotice('Danh sách đã có ${twin.fullName}${twin.unit.isEmpty ? '' : ' (${twin.unit})'}. Chỉ lưu nếu đây là người khác trùng tên.'),
          ],
          const SizedBox(height: 10),
          if (widget.guest) ...[
            _RolePicker(value: _role, onChanged: (v) => setState(() => _role = v)),
            const SizedBox(height: 10),
          ],
          AppDropdown<RefereeLevel>(
            key: const ValueKey('referee-level'),
            label: 'Cấp bậc',
            value: _level,
            items: [for (final l in RefereeLevel.values) (l, l.label)],
            onChanged: (v) => setState(() => _level = v ?? _level),
          ),
          const SizedBox(height: 10),
          Text('Bằng cấp', style: AppTextStyle.label),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, k) in kRefereeLicences.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: AppDropdown<String>(
                  key: ValueKey('referee-licence:$k'),
                  label: k,
                  value: _licences[k] ?? '',
                  items: [('', '—'), for (final g in kLicenceGrades) (g, g)],
                  onChanged: (v) => setState(() => (v ?? '').isEmpty ? _licences.remove(k) : _licences[k] = v!),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          AppTextField(key: const ValueKey('referee-unit'), label: 'Đơn vị', hint: 'CLB hoặc nơi công tác', controller: _unit, maxLength: 120),
          if (!widget.guest) ...[
            const SizedBox(height: 10),
            AppTextField(
              key: const ValueKey('referee-year'),
              label: 'Năm sinh',
              controller: _year,
              keyboardType: TextInputType.number,
              maxLength: 4,
              validator: (v) {
                final text = (v ?? '').trim();
                final y = int.tryParse(text);
                return text.isEmpty || (y != null && y >= 1920 && y <= 2020) ? null : 'Năm sinh không hợp lệ.';
              },
            ),
            const SizedBox(height: 10),
            AppTextField(
              key: const ValueKey('referee-phone'),
              label: 'Số điện thoại',
              controller: _phone,
              keyboardType: TextInputType.phone,
              maxLength: 20,
            ),
          ],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(key: const ValueKey('referee-save'), label: widget.guest ? 'Thêm' : 'Lưu', onPressed: _save),
      ],
    );
  }
}

class _TournamentRefereesDialog extends StatefulWidget {
  final Tournament tournament;

  const _TournamentRefereesDialog({required this.tournament});

  @override
  State<_TournamentRefereesDialog> createState() => _TournamentRefereesDialogState();
}

class _TournamentRefereesDialogState extends State<_TournamentRefereesDialog> {
  late List<TournamentReferee> _people = [...AppScope.read(context).refereesOf(widget.tournament.id)]..sort(TournamentReferee.compare);
  bool _dirty = false;
  bool _busy = false;

  int get _room => TournamentReferee.maxPeople - _people.length;

  void _change(VoidCallback change) => setState(() {
        change();
        _dirty = true;
      });

  Future<void> _pick() async {
    final picked = await showDialog<List<TournamentReferee>>(
      context: context,
      builder: (_) => _PickDialog(taken: _people, room: _room),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    _change(() => _people = [..._people, ...picked]);
  }

  /// Shares everyone out over the mats; the number starts from the tournament's schedule.
  Future<void> _spread() async {
    final state = AppScope.read(context);
    final id = widget.tournament.id!;
    if (!state.scheduleLoaded(id)) {
      setState(() => _busy = true);
      try {
        await state.loadSchedule(id);
      } catch (_) {
        // the number of mats is then picked by hand
      }
      if (!mounted) return;
      setState(() => _busy = false);
    }
    final used = [for (final p in _people) p.mat ?? 0].fold(0, (a, b) => a > b ? a : b);
    final choice = await showDialog<(int, bool)>(
      context: context,
      builder: (_) => _SpreadDialog(mats: state.scheduleOf(id)?.settings.mats ?? (used > 0 ? used : 2), people: _people),
    );
    if (choice == null || !mounted) return;
    _change(() => _people = spreadReferees(_people, choice.$1, byRank: choice.$2));
  }

  Future<void> _addGuest() async {
    final p = await showDialog<TournamentReferee>(context: context, builder: (_) => const _RefereeForm(guest: true));
    if (p == null || !mounted) return;
    _change(() => _people = [..._people, p]);
  }

  Future<void> _save() async {
    final state = AppScope.read(context);
    setState(() => _busy = true);
    final sorted = [..._people]..sort(TournamentReferee.compare);
    final ok = await runWithFeedback(context, () => state.saveTournamentReferees(widget.tournament.id!, sorted),
        success: 'Đã lưu ${sorted.length} người của giải.');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _people = sorted;
        _dirty = false;
      }
    });
  }

  Future<void> _close() async {
    if (_dirty) {
      final ok = await confirmDialog(context,
          title: 'Bỏ các thay đổi?', message: 'Danh sách trọng tài vừa sửa chưa được lưu sẽ mất.', confirmLabel: 'Bỏ thay đổi');
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  Widget _row(int i, TournamentReferee p) {
    final about = _about(p.level, p.licence, p.unit);
    final who = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${i + 1}. ${p.name}', style: AppTextStyle.bodyStrong),
      if (about.isNotEmpty) Text(about, style: AppTextStyle.small),
    ]);
    final role = AppDropdown<String>(
      key: ValueKey('tref-role:$i:${p.name}'),
      value: p.role,
      items: [for (final r in {...TournamentReferee.roles, p.role}) (r, r)],
      onChanged: (v) => _change(() {
        final next = p.copyWith(role: v);
        _people[i] = next.wholeTournament ? next.copyWith(mat: () => null) : next;
      }),
    );
    final Widget mat = p.wholeTournament ? Center(child: Text('Toàn giải', style: AppTextStyle.muted)) : AppDropdown<int>(
      key: ValueKey('tref-mat:$i:${p.name}'),
      value: p.mat ?? 0,
      items: [(0, 'Chưa xếp'), for (var m = 1; m <= 12; m++) (m, 'Sàn $m')],
      onChanged: (v) => _change(() => _people[i] = p.copyWith(mat: () => v == 0 ? null : v)),
    );
    final remove = AppIconButton(
      key: ValueKey('tref-remove:$i'),
      icon: Icons.delete_outline_rounded,
      tooltip: 'Bỏ khỏi giải',
      onPressed: () => _change(() => _people.removeAt(i)),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: UIColor.line))),
      child: isPhone(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Expanded(child: who), remove]),
              const SizedBox(height: 6),
              Row(children: [Expanded(flex: 3, child: role), const SizedBox(width: 8), Expanded(flex: 2, child: mat)]),
            ])
          : Row(children: [
              Expanded(child: who),
              const SizedBox(width: 10),
              SizedBox(width: 190, child: role),
              const SizedBox(width: 8),
              SizedBox(width: 130, child: mat),
              remove,
            ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = widget.tournament;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AppDialog(
        key: const ValueKey('tournament-referees-dialog'),
        title: 'Trọng tài, thư ký và tổ bảng điểm',
        subtitle: t.name,
        maxWidth: 820,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Chọn trọng tài, ghi nhiệm vụ và sàn. Báo cáo gửi Liên đoàn lấy số lượng và tên tổng trọng tài từ đây.', style: AppTextStyle.muted),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            AppOutlineButton(
              key: const ValueKey('tref-pick'),
              label: 'Chọn từ danh sách',
              icon: Icons.playlist_add_check_rounded,
              compact: true,
              onPressed: _busy || _room <= 0 ? null : _pick,
            ),
            AppOutlineButton(
              key: const ValueKey('tref-guest'),
              label: 'Thêm người ngoài danh sách',
              icon: Icons.person_add_alt_rounded,
              compact: true,
              onPressed: _busy || _room <= 0 ? null : _addGuest,
            ),
            if (_people.isNotEmpty)
              AppOutlineButton(
                key: const ValueKey('tref-spread'),
                label: 'Tự chia đều các sàn',
                icon: Icons.grid_view_rounded,
                compact: true,
                onPressed: _busy ? null : _spread,
              ),
          ]),
          const SizedBox(height: 8),
          if (refereeMatLines(_people) case final lines when lines.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(key: const ValueKey('tref-mats'), spacing: 6, runSpacing: 6, children: [for (final l in lines) AppPill(l)]),
            ),
          if (_people.isNotEmpty && !_people.any((p) => p.role == TournamentReferee.chief))
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: AppNotice('Chưa chọn tổng trọng tài: đổi nhiệm vụ của một người thành "Tổng trọng tài".', key: ValueKey('tref-no-chief')),
            ),
          if (_people.isEmpty)
            const AppEmptyState(
              icon: Icons.sports_rounded,
              title: 'Chưa có trọng tài',
              message: 'Chọn từ danh sách của Liên đoàn, hoặc thêm người ngoài danh sách.',
            )
          else
            for (final (i, p) in _people.indexed) _row(i, p),
          if (_people.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(refereeReportText(_people), key: const ValueKey('tref-summary'), style: AppTextStyle.small),
          ],
        ]),
        actions: [
          AppOutlineButton(label: 'Đóng', onPressed: _busy ? null : _close),
          AppOutlineButton(
            key: const ValueKey('tref-export'),
            label: _people.any((p) => p.mat != null) ? 'Xuất danh sách, mỗi sàn 1 bản' : 'Xuất danh sách',
            icon: Icons.download_rounded,
            onPressed: _people.isEmpty
                ? null
                : () => showExportPreview(
                      context,
                      table: tournamentRefereesExport(state, t, [..._people]..sort(TournamentReferee.compare)),
                      fileName: exportFileName(['trong tai', t.name]),
                    ),
          ),
          AppButton(key: const ValueKey('tref-save'), label: 'Lưu', loading: _busy, onPressed: _busy || !_dirty ? null : _save),
        ],
      ),
    );
  }
}

/// Asks for the number of mats, naming those still without a head or a deputy, and whether
/// ranks count; pops `(mats, byRank)`.
class _SpreadDialog extends StatefulWidget {
  final int mats;
  final List<TournamentReferee> people;

  const _SpreadDialog({required this.mats, required this.people});

  @override
  State<_SpreadDialog> createState() => _SpreadDialogState();
}

class _SpreadDialogState extends State<_SpreadDialog> {
  late int _mats = widget.mats.clamp(1, 12);

  /// Off: the federation's own tournaments (province and below) take referees of any rank.
  bool _byRank = false;

  /// Mats that would still have nobody in [role].
  List<int> _without(String role) {
    final held = {for (final p in spreadReferees(widget.people, _mats)) if (p.role == role) p.mat};
    return [for (var m = 1; m <= _mats; m++) if (!held.contains(m)) m];
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        key: const ValueKey('tref-spread-dialog'),
        title: 'Tự chia đều các sàn',
        maxWidth: 480,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            'Trưởng sàn và phó sàn do bạn xếp tay trước, web giữ nguyên và chỉ chia những người còn lại. '
            'Số trọng tài mỗi sàn chênh nhau nhiều nhất 1, người cùng đơn vị được rải ra '
            'các sàn. Thư ký sàn và tổ bảng điểm chia riêng. Tổng trọng tài và phó tổng phụ trách toàn giải, không về sàn nào.',
            style: AppTextStyle.muted,
          ),
          const SizedBox(height: 12),
          AppDropdown<int>(
            key: const ValueKey('tref-spread-mats'),
            label: 'Số sàn',
            value: _mats,
            items: [for (var m = 1; m <= 12; m++) (m, '$m sàn')],
            onChanged: (v) => setState(() => _mats = v ?? _mats),
          ),
          CheckboxListTile(
            key: const ValueKey('tref-spread-rank'),
            value: _byRank,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text('Rải đều cả theo cấp bậc và bằng cấp', style: AppTextStyle.body),
            subtitle: Text('Giải cấp tỉnh trở xuống không cần chọn.', style: AppTextStyle.small),
            onChanged: (v) => setState(() => _byRank = v ?? false),
          ),
          for (final role in [TournamentReferee.matChief, TournamentReferee.matDeputy])
            if (_without(role) case final mats when mats.isNotEmpty) ...[
              const SizedBox(height: 8),
              AppNotice('Chưa có ${role.toLowerCase()}: sàn ${mats.join(', ')}. Bạn có thể bấm "Hủy" để xếp trước, hoặc chia rồi chọn sau.'),
            ],
        ]),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(key: const ValueKey('tref-spread-apply'), label: 'Chia', onPressed: () => Navigator.of(context).pop((_mats, _byRank))),
        ],
      );
}

/// Ticks referees of the federation's list who are not in the tournament yet.
class _PickDialog extends StatefulWidget {
  final List<TournamentReferee> taken;
  final int room;

  const _PickDialog({required this.taken, required this.room});

  @override
  State<_PickDialog> createState() => _PickDialogState();
}

class _PickDialogState extends State<_PickDialog> {
  final _picked = <String>{};
  String _role = TournamentReferee.judge;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = AppScope.of(context).referees;
    final free = [for (final r in all) if (!widget.taken.any((p) => p.isPerson(r))) r];
    final shown = [for (final r in free) if (searchMatches('${r.fullName} ${r.unit} ${r.level.label} ${r.licence}', _search.text)) r];
    return AppDialog(
      key: const ValueKey('tref-pick-dialog'),
      title: 'Chọn trọng tài',
      subtitle: 'Người đã có trong giải không hiện lại.',
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (free.isEmpty)
          AppEmptyState(
            icon: Icons.sports_rounded,
            title: all.isEmpty ? 'Danh sách chung chưa có ai' : 'Đã chọn hết',
            message: all.isEmpty
                ? 'Văn phòng hoặc admin Liên đoàn nhập ở nút "Danh sách trọng tài" trên mục Giải đấu.'
                : 'Mọi trọng tài trong danh sách đã có trong giải.',
          )
        else ...[
          _RolePicker(label: 'Nhiệm vụ của những người được tick', value: _role, onChanged: (v) => setState(() => _role = v)),
          const SizedBox(height: 10),
          AppTextField(
            key: const ValueKey('tref-pick-search'),
            controller: _search,
            hint: 'Tìm theo tên, đơn vị, cấp bậc',
            prefixIcon: Icons.search_rounded,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 6),
          if (shown.isEmpty) Text('Không có trọng tài phù hợp.', style: AppTextStyle.muted),
          for (final r in shown)
            CheckboxListTile(
              key: ValueKey('tref-pick:${r.id}'),
              value: _picked.contains(r.id),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(r.fullName, style: AppTextStyle.bodyStrong),
              subtitle: Text(_about(r.level, r.licence, r.unit), style: AppTextStyle.small),
              onChanged: !_picked.contains(r.id) && _picked.length >= widget.room
                  ? null
                  : (v) => setState(() => v == true ? _picked.add(r.id!) : _picked.remove(r.id)),
            ),
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('tref-pick-add'),
          label: _picked.isEmpty ? 'Thêm' : 'Thêm ${_picked.length} người',
          onPressed: _picked.isEmpty ? null : () => Navigator.of(context).pop([
                    for (final r in free)
                      if (_picked.contains(r.id)) TournamentReferee.of(r).copyWith(role: _role),
                  ]),
        ),
      ],
    );
  }
}
