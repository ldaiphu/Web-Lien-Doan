import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Đăng ký theo bảng": every profile of the club in one list, each with the individual categories
/// that fit its gender and age (one group up included). Ticks across people and categories are
/// saved together, one registration each, with the profile's details and portrait. Team categories
/// stay with the form, which builds the teams.
Future<void> showRegistrationGrid(BuildContext context, Tournament tournament, String clubId) =>
    showDialog(context: context, builder: (_) => RegistrationGridDialog(tournament: tournament, clubId: clubId));

class RegistrationGridDialog extends StatefulWidget {
  final Tournament tournament;
  final String clubId;

  const RegistrationGridDialog({super.key, required this.tournament, required this.clubId});

  @override
  State<RegistrationGridDialog> createState() => _RegistrationGridDialogState();
}

/// One person of the list: a profile of the club or one lent to it for this tournament.
class _Person {
  final Athlete athlete;

  /// Club that lent the athlete for this tournament.
  final String? lentBy;

  /// Club the athlete is lent to for this tournament: the home club cannot enter them.
  final String? lentTo;

  const _Person(this.athlete, {this.lentBy, this.lentTo});

  String get id => athlete.id!;
}

class _RegistrationGridDialogState extends State<RegistrationGridDialog> {
  final _search = TextEditingController();
  String? _only; // one category: the "column" view
  final _ticks = <String, Set<String>>{}; // athlete id → categories to enter
  bool _saving = false;
  String? _error;

  Tournament get _t => widget.tournament;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int get _count => _ticks.values.fold(0, (n, s) => n + s.length);

  /// Students first, then the club's officials, each by name.
  List<_Person> _people(AppState state) {
    final lentOut = {
      for (final l in state.athleteLoans)
        if (l.isApproved && l.tournamentId == _t.id && l.fromClubId == widget.clubId) l.athleteId: l.toClubName,
    };
    final own = [
      for (final a in state.athletes)
        if (a.clubId == widget.clubId && a.id != null) _Person(a, lentTo: lentOut[a.id]),
    ];
    final borrowed = [
      for (final l in state.borrowedAthletes(_t.id, widget.clubId)) _Person(l.athlete, lentBy: l.fromClubName),
    ];
    int rank(_Person p) => p.athlete.position.isStaffOfClub ? 1 : 0;
    return [...own, ...borrowed]
      ..sort((a, b) => rank(a) != rank(b) ? rank(a).compareTo(rank(b)) : compareVi(a.athlete.fullName, b.athlete.fullName));
  }

  /// Categories [a] is already entered in (by profile, or by the same name and birth year).
  Set<String> _entered(AppState state, Athlete a) {
    final name = a.fullName.trim().toLowerCase();
    return {
      for (final r in state.registrations)
        if (r.tournamentId == _t.id &&
            r.clubId == widget.clubId &&
            !r.isCoach &&
            (r.athleteId == a.id || (r.birthYear == a.birthYear && r.fullName.trim().toLowerCase() == name)))
          r.category,
    };
  }

  /// Individual categories open to [a]: gender (when the profile says it) and age.
  List<String> _fitting(Athlete a) => [
        for (final c in _t.categories)
          if (!_t.isTeam(c) && (_only == null || c == _only) && _t.fitsGender(c, a.gender) && _t.fitsAge(c, a.birthYear)) c,
      ];

  void _tick(String id, String c, bool on) => setState(() {
        final s = _ticks.putIfAbsent(id, () => <String>{});
        on ? s.add(c) : s.remove(c);
        if (s.isEmpty) _ticks.remove(id);
        _error = null;
      });

  Future<void> _save() async {
    final state = AppScope.read(context);
    final people = {for (final p in _people(state)) p.id: p.athlete};
    final items = <(Registration, PickedImage?)>[
      for (final MapEntry(key: id, value: cats) in _ticks.entries)
        if (people[id] case final a?)
          for (final c in _t.categories)
            if (cats.contains(c))
              (
                Registration(
                  tournamentId: _t.id,
                  clubId: widget.clubId,
                  athleteId: a.id,
                  fullName: a.fullName,
                  birthYear: a.birthYear,
                  gender: a.gender!,
                  category: c,
                  portraitPath: a.portraitPath,
                ),
                null,
              ),
    ];
    if (items.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await state.saveRegistrations(items);
      if (!mounted) return;
      final who = _ticks.length;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã đăng ký ${items.length} lượt cho $who vận động viên.')),
      );
    } catch (e) {
      // the entries saved before the failing one stay (the list reloads): drop them from the ticks
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = AppException.from(e).message;
        for (final a in people.values) {
          final done = _entered(state, a);
          _ticks[a.id]?.removeAll(done);
        }
        _ticks.removeWhere((_, s) => s.isEmpty);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final query = foldVietnamese(_search.text.trim().toLowerCase());
    final everyone = _people(state);
    final found = [
      for (final p in everyone)
        if (query.isEmpty || foldVietnamese(p.athlete.fullName.toLowerCase()).contains(query))
          if (_only == null || _fitting(p.athlete).isNotEmpty) p,
    ];
    // those who can be entered in something first; the rest below, with the reason
    bool canEnter(_Person p) => p.lentTo == null && p.athlete.gender != null && _fitting(p.athlete).isNotEmpty;
    final ready = found.where(canEnter).toList();
    final blocked = found.where((p) => !canEnter(p)).toList();
    final people = [...ready, ...blocked];
    Widget row(_Person p, {required bool first}) => _PersonRow(
          key: ValueKey('grid-row:${p.id}'),
          person: p,
          tournament: _t,
          first: first,
          fitting: _fitting(p.athlete),
          entered: _entered(state, p.athlete),
          ticked: _ticks[p.id] ?? const {},
          onTick: _saving ? null : (c, on) => _tick(p.id, c, on),
        );
    final singles = [for (final c in _t.categories) if (!_t.isTeam(c)) c];
    // "Chọn tất cả" in the one-category view: everyone listed who can still be entered in it
    final open = _only == null
        ? const <_Person>[]
        : [
            for (final p in people)
              if (p.lentTo == null && p.athlete.gender != null && !_entered(state, p.athlete).contains(_only)) p,
          ];
    final allOn = open.isNotEmpty && open.every((p) => _ticks[p.id]?.contains(_only) ?? false);

    return AppDialog(
      title: 'Đăng ký theo bảng',
      subtitle: _t.name,
      maxWidth: 980,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Mỗi người chỉ hiện các nội dung cá nhân hợp giới tính và lứa tuổi (vượt tối đa 1 nhóm tuổi). '
          'Bấm vào nội dung để chọn, chọn được nhiều người và nhiều nội dung, rồi lưu một lần. '
          'Thông tin và ảnh lấy từ hồ sơ thành viên. Nội dung đồng đội đăng ký ở biểu mẫu để lập đội.',
          style: AppTextStyle.muted,
        ),
        if (_t.isPastDeadline) ...[
          const SizedBox(height: 12),
          const AppNotice('Đã quá hạn đăng ký: các lượt nhập bây giờ là đăng ký muộn.', error: true),
        ],
        const SizedBox(height: 16),
        FormRow(children: [
          AppTextField(
            label: 'Tìm vận động viên',
            controller: _search,
            hint: 'Họ tên, không cần gõ dấu',
            prefixIcon: Icons.search_rounded,
            onChanged: (_) => setState(() {}),
          ),
          AppDropdown<String?>(
            label: 'Xem theo nội dung',
            value: _only,
            hint: 'Tất cả nội dung',
            items: [(null, 'Tất cả nội dung'), for (final c in singles) (c, _t.categoryLabel(c))],
            onChanged: (v) => setState(() => _only = v),
          ),
        ]),
        if (_only != null) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${ready.length} người đăng ký được nội dung này.', style: AppTextStyle.small),
            if (open.isNotEmpty)
              AppOutlineButton(
                key: const ValueKey('grid-all'),
                label: allOn ? 'Bỏ chọn tất cả' : 'Chọn tất cả ${open.length} người',
                icon: allOn ? Icons.remove_done_rounded : Icons.done_all_rounded,
                compact: true,
                onPressed: () => setState(() {
                  for (final p in open) {
                    final s = _ticks.putIfAbsent(p.id, () => <String>{});
                    allOn ? s.remove(_only) : s.add(_only!);
                    if (s.isEmpty) _ticks.remove(p.id);
                  }
                }),
              ),
          ]),
        ],
        const SizedBox(height: 14),
        if (everyone.isEmpty)
          const AppEmptyState(
            icon: Icons.groups_outlined,
            title: 'Chưa có hồ sơ',
            message: 'Thêm hồ sơ ở trang Hồ sơ thành viên để đăng ký theo bảng.',
          )
        else if (people.isEmpty)
          Text('Không có ai hợp tìm kiếm này.', style: AppTextStyle.muted)
        else ...[
          if (ready.isNotEmpty)
            Container(
              decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(12)),
              child: Column(children: [for (final (i, p) in ready.indexed) row(p, first: i == 0)]),
            ),
          if (blocked.isNotEmpty) ...[
            if (ready.isNotEmpty) const SizedBox(height: 18),
            Text('Chưa đăng ký được (${blocked.length})', style: AppTextStyle.label),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(12)),
              child: Column(children: [for (final (i, p) in blocked.indexed) row(p, first: i == 0)]),
            ),
          ],
        ],
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('grid-save'),
          label: _count == 0 ? 'Đăng ký' : 'Đăng ký $_count lượt',
          icon: Icons.how_to_reg_outlined,
          loading: _saving,
          onPressed: _count == 0 ? null : _save,
        ),
      ],
    );
  }
}

/// A person with the categories that fit them: entered ones are green and fixed (removed from the
/// list below the form), the rest tick on and off.
class _PersonRow extends StatelessWidget {
  final _Person person;
  final Tournament tournament;
  final bool first;
  final List<String> fitting;
  final Set<String> entered;
  final Set<String> ticked;
  final void Function(String category, bool on)? onTick;

  const _PersonRow({
    super.key,
    required this.person,
    required this.tournament,
    required this.first,
    required this.fitting,
    required this.entered,
    required this.ticked,
    required this.onTick,
  });

  @override
  Widget build(BuildContext context) {
    final a = person.athlete;
    final t = tournament;
    final details = [
      '${a.birthYear} (${t.ageOf(a.birthYear)} tuổi)',
      ?a.gender,
      if (a.position.isStaffOfClub) a.positionLabel,
      ?a.beltRank,
      if (person.lentBy != null) 'mượn từ ${person.lentBy}',
    ].join(' · ');
    final String? blocked = person.lentTo != null
        ? 'Đã cho ${person.lentTo} mượn trong giải này.'
        : a.gender == null
            ? 'Hồ sơ chưa ghi giới tính: cập nhật hồ sơ để đăng ký.'
            : fitting.isEmpty
                ? 'Không có nội dung cá nhân hợp giới tính và lứa tuổi.'
                : null;

    Widget chip(String c, double maxWidth) {
      final label = '${t.categoryLabel(c)}${t.movesUp(c, a.birthYear) ? ' · vượt tuổi' : ''}';
      if (entered.contains(c)) {
        // already entered: a fixed green pill (removing it is done in the list below the form)
        return Tooltip(
          message: 'Đã đăng ký',
          child: Container(
            key: ValueKey('grid-done:${person.id}:$c'),
            constraints: BoxConstraints(maxWidth: maxWidth),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: UIColor.successSoft,
              border: Border.all(color: UIColor.success),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.check_rounded, size: 16, color: UIColor.success),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTextStyle.label.copyWith(color: UIColor.success)),
              ),
            ]),
          ),
        );
      }
      final on = ticked.contains(c);
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: FilterChip(
          key: ValueKey('grid:${person.id}:$c'),
          label: Text(label, style: AppTextStyle.label, maxLines: 2, overflow: TextOverflow.ellipsis),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          selected: on,
          selectedColor: UIColor.redSoft,
          checkmarkColor: UIColor.red,
          backgroundColor: UIColor.white,
          side: BorderSide(color: on ? UIColor.red : UIColor.fieldLine),
          onSelected: onTick == null ? null : (v) => onTick!(c, v),
        ),
      );
    }

    final name = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(a.fullName, style: AppTextStyle.bodyStrong),
      const SizedBox(height: 2),
      Text(details, style: AppTextStyle.small),
    ]);
    Widget cells(double width) => blocked != null
        ? Text(blocked, style: AppTextStyle.small.copyWith(color: UIColor.textMuted))
        : Wrap(spacing: 8, runSpacing: 8, children: [for (final c in fitting) chip(c, width)]);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: UIColor.line))),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth < 640
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [name, const SizedBox(height: 10), cells(box.maxWidth)])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 230, child: name),
                const SizedBox(width: 16),
                Expanded(child: cells(box.maxWidth - 246)),
              ]),
      ),
    );
  }
}
