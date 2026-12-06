import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/tournaments/athlete_card_dialog.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Tournaments list + athlete registration for the unlocked club.
class TournamentsPage extends StatefulWidget {
  const TournamentsPage({super.key});

  @override
  State<TournamentsPage> createState() => _TournamentsPageState();
}

class _TournamentsPageState extends State<TournamentsPage> {
  final _formKey = GlobalKey<FormState>();
  final _formAnchor = GlobalKey();
  final _name = TextEditingController();
  final _year = TextEditingController();
  String? _tournamentId;
  String? _athleteId;
  String? _gender;
  String? _category;
  PickedImage? _photo;
  String? _existingPhoto;
  String? _editingId;
  bool _saving = false;
  String? _status;
  bool _statusError = false;

  @override
  void dispose() {
    _name.dispose();
    _year.dispose();
    super.dispose();
  }

  void _reset() {
    _formKey.currentState?.reset();
    _name.clear();
    _year.clear();
    setState(() {
      _athleteId = null;
      _gender = null;
      _category = null;
      _photo = null;
      _existingPhoto = null;
      _editingId = null;
    });
  }

  void _pickTournament(String id) {
    setState(() {
      _tournamentId = id;
      _category = null;
    });
    Scrollable.ensureVisible(_formAnchor.currentContext!, duration: const Duration(milliseconds: 300));
  }

  void _useAthlete(String? id) {
    final a = AppScope.read(context).athleteById(id);
    setState(() {
      _athleteId = id;
      if (a != null) {
        _name.text = a.fullName;
        _year.text = '${a.birthYear}';
        _gender = a.gender;
        if (_photo == null) _existingPhoto = a.portraitPath;
      }
    });
  }

  void _edit(Registration r) {
    _name.text = r.fullName;
    _year.text = '${r.birthYear}';
    setState(() {
      _editingId = r.id;
      _tournamentId = r.tournamentId;
      _athleteId = r.athleteId;
      _gender = r.gender;
      _category = r.category;
      _photo = null;
      _existingPhoto = r.portraitPath;
      _status = null;
    });
    Scrollable.ensureVisible(_formAnchor.currentContext!, duration: const Duration(milliseconds: 300));
  }

  Future<void> _submit() async {
    final state = AppScope.read(context);
    final clubId = state.activeClubId;
    if (clubId == null) {
      setState(() {
        _status = 'Quản trị viên cần chọn một câu lạc bộ ở thanh phía trên trước khi đăng ký.';
        _statusError = true;
      });
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _status = null;
    });
    try {
      await state.saveRegistration(
        Registration(
          id: _editingId,
          tournamentId: _tournamentId,
          clubId: clubId,
          athleteId: _athleteId,
          fullName: _name.text,
          birthYear: int.parse(_year.text.trim()),
          gender: _gender!,
          category: _category!,
          portraitPath: _existingPhoto,
        ),
        portrait: _photo,
      );
      final keepTournament = _tournamentId;
      _reset();
      setState(() {
        _tournamentId = keepTournament;
        _status = 'Đã lưu đăng ký vận động viên.';
        _statusError = false;
      });
    } catch (e) {
      setState(() {
        _status = AppException.from(e).message;
        _statusError = true;
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(Registration r) async {
    final ok = await confirmDialog(
      context,
      title: 'Xác nhận xóa',
      message: 'Chỉ xóa lượt đăng ký "${r.category}" của ${r.fullName}. Hồ sơ gốc vẫn được giữ nguyên và có thể đăng ký lại.',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteRegistration(r), success: 'Đã xóa đăng ký.');
    if (_editingId == r.id) _reset();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.restoring) return const Center(child: CircularProgressIndicator());
    if (!state.hasDataAccess) {
      return const PageBody(children: [
        AppPageHeader(eyebrow: 'Liên đoàn Karate Lâm Đồng', title: 'Giải đấu & đăng ký tham gia'),
        SizedBox(height: 24),
        ClubGate(message: 'Nhập mã xác nhận do quản trị viên cung cấp để xem giải đấu và đăng ký hồ sơ thuộc câu lạc bộ bạn.'),
      ]);
    }
    final phone = isPhone(context);
    return PageBody(children: [
      const AppPageHeader(
        eyebrow: 'Liên đoàn Karate Lâm Đồng',
        title: 'Giải đấu & đăng ký tham gia',
        subtitle: 'Chọn giải đấu, nhập thông tin vận động viên và nội dung thi đấu.',
      ),
      const SizedBox(height: 20),
      const ClubBar(),
      const SizedBox(height: 24),
      if (state.tournaments.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.emoji_events_outlined,
            title: 'Chưa có giải đấu',
            message: 'Quản trị viên chưa mở giải đấu nào.',
          ),
        )
      else
        ResponsiveGrid(
          columns: phone ? 1 : (MediaQuery.sizeOf(context).width > 1300 ? 3 : 2),
          children: [for (final t in state.tournaments) _TournamentCard(tournament: t, onRegister: () => _pickTournament(t.id!))],
        ),
      const SizedBox(height: 22),
      AppPanel(
        key: _formAnchor,
        padding: EdgeInsets.all(phone ? 18 : 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_editingId == null ? 'Đăng ký vận động viên' : 'Sửa đăng ký', style: AppTextStyle.h2),
          const SizedBox(height: 6),
          Text(
            'Có thể chọn hồ sơ có sẵn để điền nhanh. Một vận động viên có thể đăng ký nhiều nội dung trong cùng giải.',
            style: AppTextStyle.muted,
          ),
          const SizedBox(height: 20),
          _form(state),
          if (_status != null) ...[const SizedBox(height: 14), AppNotice(_status!, error: _statusError)],
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            AppButton(
              label: _editingId == null ? 'Đăng ký' : 'Lưu thay đổi',
              icon: Icons.how_to_reg_outlined,
              loading: _saving,
              onPressed: _submit,
            ),
            if (_editingId != null) AppOutlineButton(label: 'Hủy sửa', onPressed: _reset),
          ]),
          _RegisteredList(onEdit: _edit, onDelete: _delete),
        ]),
      ),
    ]);
  }

  Widget _form(AppState state) {
    final tournament = state.tournamentById(_tournamentId);
    final clubAthletes = state.activeClubId == null ? <Athlete>[] : state.visibleAthletes;
    return Form(
      key: _formKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppDropdown<String>(
          label: 'Giải đấu *',
          value: _tournamentId,
          hint: 'Chọn giải đấu',
          items: [for (final t in state.tournaments) (t.id!, t.name)],
          validator: (v) => v == null ? 'Vui lòng chọn giải đấu.' : null,
          onChanged: (v) => setState(() {
            _tournamentId = v;
            _category = null;
          }),
        ),
        const SizedBox(height: 16),
        FormRow(children: [
          AppDropdown<String?>(
            label: 'Chọn hồ sơ có sẵn (không bắt buộc)',
            value: _athleteId,
            hint: 'Chọn hồ sơ',
            items: [(null, 'Không chọn'), for (final a in clubAthletes) (a.id, '${a.fullName} · ${a.birthYear}')],
            onChanged: _useAthlete,
          ),
          AppField(
            label: 'Đơn vị (câu lạc bộ) *',
            child: InputDecorator(
              decoration: appInputDecoration(),
              child: Text(
                state.activeClubId == null ? 'Chọn câu lạc bộ ở thanh phía trên' : state.clubName(state.activeClubId),
                style: state.activeClubId == null ? AppTextStyle.hint : AppTextStyle.input,
              ),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        FormRow(children: [
          AppTextField(
            label: 'Họ và tên *',
            controller: _name,
            maxLength: 120,
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null,
          ),
          AppTextField(
            label: 'Năm sinh *',
            controller: _year,
            maxLength: 4,
            keyboardType: TextInputType.number,
            validator: (v) {
              final y = int.tryParse(v?.trim() ?? '');
              return (y == null || y < 1900 || y > DateTime.now().year) ? 'Năm sinh không hợp lệ.' : null;
            },
          ),
        ]),
        const SizedBox(height: 16),
        FormRow(children: [
          AppDropdown<String>(
            label: 'Giới tính *',
            value: _gender,
            hint: 'Chọn giới tính',
            items: [for (final g in kGenders) (g, g)],
            validator: (v) => v == null ? 'Vui lòng chọn giới tính.' : null,
            onChanged: (v) => setState(() => _gender = v),
          ),
          AppDropdown<String>(
            label: 'Nội dung đăng ký thi đấu *',
            value: _category,
            hint: tournament == null ? 'Chọn giải đấu trước' : 'Chọn nội dung thi đấu',
            items: [for (final c in tournament?.categories ?? const <String>[]) (c, c)],
            validator: (v) => v == null ? 'Vui lòng chọn nội dung.' : null,
            onChanged: (v) => setState(() => _category = v),
          ),
        ]),
        const SizedBox(height: 18),
        ImagePickField(
          label: 'Ảnh chân dung khổ 3×4',
          frameText: 'Khung ảnh\n3 × 4',
          width: 120,
          height: 160,
          picked: _photo,
          existingPath: _existingPhoto,
          onPicked: (img) => setState(() => _photo = img),
          onRemove: () => setState(() {
            _photo = null;
            _existingPhoto = null;
          }),
          note: 'Ảnh dùng cho thẻ vận động viên.',
        ),
      ]),
    );
  }
}

class _TournamentCard extends StatelessWidget {
  final Tournament tournament;
  final VoidCallback onRegister;

  const _TournamentCard({required this.tournament, required this.onRegister});

  @override
  Widget build(BuildContext context) => AppPanel(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(formatDateRange(tournament.startDate, tournament.days), style: AppTextStyle.meta),
          const SizedBox(height: 9),
          Text(tournament.name, style: AppTextStyle.h3.copyWith(fontSize: 16)),
          const SizedBox(height: 9),
          Text('${tournament.categories.length} nội dung thi đấu', style: AppTextStyle.muted),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in tournament.categories.take(4)) AppPill(c),
            if (tournament.categories.length > 4) AppPill('+${tournament.categories.length - 4}'),
          ]),
          const SizedBox(height: 14),
          AppButton(label: 'Đăng ký', icon: Icons.arrow_forward_rounded, onPressed: onRegister),
        ]),
      );
}

/// Registrations of the active club, grouped per person per tournament.
class _RegisteredList extends StatelessWidget {
  final ValueChanged<Registration> onEdit;
  final ValueChanged<Registration> onDelete;

  const _RegisteredList({required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final groups = <String, List<Registration>>{};
    for (final r in state.visibleRegistrations) {
      groups.putIfAbsent(r.personKey, () => []).add(r);
    }
    if (groups.isEmpty) return const SizedBox();
    final sorted = groups.values.toList()
      ..sort((a, b) {
        final t = compareVi(state.tournamentById(a.first.tournamentId)?.name ?? '', state.tournamentById(b.first.tournamentId)?.name ?? '');
        return t != 0 ? t : compareVi(a.first.fullName, b.first.fullName);
      });
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.only(top: 20),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Danh sách đã đăng ký (${sorted.length} vận động viên)', style: AppTextStyle.h3),
        const SizedBox(height: 6),
        for (final g in sorted) _PersonRow(group: g, onEdit: onEdit, onDelete: onDelete),
      ]),
    );
  }
}

class _PersonRow extends StatelessWidget {
  final List<Registration> group;
  final ValueChanged<Registration> onEdit;
  final ValueChanged<Registration> onDelete;

  const _PersonRow({required this.group, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final first = group.first;
    final photo = group.map((r) => r.portraitPath).whereType<String>().firstOrNull ?? state.athleteById(first.athleteId)?.portraitPath;
    final tournament = state.tournamentById(first.tournamentId)?.name ?? 'Giải đấu đã xóa';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: UIColor.line))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        StorageImage(path: photo, width: 72, height: 96, placeholder: 'Chưa có\nảnh 3×4', radius: 7),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(first.fullName, style: AppTextStyle.bodyStrong),
              AppOutlineButton(
                label: 'Thẻ VĐV',
                icon: Icons.badge_outlined,
                compact: true,
                onPressed: () => showAthleteCard(context, group),
              ),
            ]),
            const SizedBox(height: 4),
            Text('${first.birthYear} · ${first.gender} · ${state.clubName(first.clubId)} · $tournament', style: AppTextStyle.small),
            for (final r in group)
              Container(
                margin: const EdgeInsets.only(top: 9),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: UIColor.surfaceSoft,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: UIColor.line),
                ),
                child: Wrap(spacing: 9, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 180),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.category, style: AppTextStyle.bodyStrong.copyWith(fontSize: 12)),
                      Text('Đăng ký ${formatDate(r.createdAt?.toLocal())}', style: AppTextStyle.small),
                    ]),
                  ),
                  AppOutlineButton(label: 'Sửa', compact: true, onPressed: () => onEdit(r)),
                  AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: () => onDelete(r)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}
