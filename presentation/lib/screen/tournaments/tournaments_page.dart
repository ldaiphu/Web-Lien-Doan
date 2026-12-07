import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/tournaments/athlete_card_dialog.dart';
import 'package:presentation/screen/tournaments/results_widgets.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

/// Public tournament schedule with regulations and results; registration of athletes (VĐV)
/// and coaches (HLV) below it (login required); live statistics for federation staff.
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

  /// Registering a coach (HLV) instead of an athlete.
  bool _coach = false;
  String? _role;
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
      _role = null;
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

  /// Chosen tournament, else the first one still open for registration, else the first one.
  Tournament? _selected(AppState state) =>
      state.tournamentById(_tournamentId) ??
      state.tournaments.where((t) => t.isOpen).firstOrNull ??
      state.tournaments.firstOrNull;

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
      _coach = r.isCoach;
      _category = r.isCoach ? null : r.category;
      _role = r.isCoach ? r.category : null;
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
    if (_selected(state) == null) {
      setState(() {
        _status = 'Vui lòng chọn giải đấu.';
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
          tournamentId: _selected(state)?.id,
          clubId: clubId,
          athleteId: _athleteId,
          fullName: _name.text,
          birthYear: int.parse(_year.text.trim()),
          gender: _gender!,
          category: _coach ? _role! : _category!,
          portraitPath: _existingPhoto,
          isCoach: _coach,
        ),
        portrait: _photo,
      );
      final keepTournament = _selected(state)?.id;
      _reset();
      setState(() {
        _tournamentId = keepTournament;
        _status = _coach ? 'Đã lưu đăng ký huấn luyện viên.' : 'Đã lưu đăng ký vận động viên.';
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
    final phone = isPhone(context);
    final selected = _selected(state);
    final locked = selected != null && !selected.isOpen && !state.canManageTournaments;
    final canChange = state.canEditRegistrations && !locked;
    // Staff without tournament rights (board, media) only see the live statistics.
    final seesRegistrations = !state.isStaff || state.canViewTournaments;
    return PageBody(children: [
      const AppPageHeader(
        eyebrow: 'Liên đoàn Karate tỉnh Lâm Đồng',
        title: 'Giải đấu & đăng ký tham gia',
        subtitle: 'Lịch thi đấu theo quyết định của liên đoàn. Câu lạc bộ đăng ký vận động viên và huấn luyện viên '
            'trước hạn chót; hết hạn trang tự khóa.',
      ),
      const SizedBox(height: 22),
      if (state.tournaments.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.emoji_events_outlined,
            title: 'Chưa có giải đấu',
            message: 'Liên đoàn chưa công bố giải đấu nào.',
          ),
        )
      else
        LayoutBuilder(builder: (context, c) {
          final columns = c.maxWidth >= 1100 ? 3 : (c.maxWidth >= 640 ? 2 : 1);
          final w = (c.maxWidth - (columns - 1) * 15) / columns;
          return Wrap(spacing: 15, runSpacing: 15, children: [
            for (final t in state.tournaments)
              SizedBox(
                width: w,
                child: TournamentCard(tournament: t, selected: t.id == selected?.id, onRegister: () => _pickTournament(t.id!)),
              ),
          ]);
        }),
      const SizedBox(height: 26),
      if (state.isStaff && selected != null) ...[
        TournamentLiveStats(tournament: selected),
        const SizedBox(height: 26),
      ],
      if (!state.hasDataAccess)
        KeyedSubtree(
          key: _formAnchor,
          child: const AccessGate(
            message: 'Tài khoản câu lạc bộ đăng nhập để đăng ký vận động viên, huấn luyện viên kèm ảnh chân dung, '
                'gửi danh sách có chữ ký và tạo thẻ VĐV / HLV.',
          ),
        )
      else if (!seesRegistrations)
        KeyedSubtree(key: _formAnchor, child: const SizedBox())
      else ...[
        const ClubBar(),
        const SizedBox(height: 18),
        AppPanel(
          key: _formAnchor,
          padding: EdgeInsets.all(phone ? 18 : 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              _editingId != null ? 'Sửa đăng ký' : (_coach ? 'Đăng ký huấn luyện viên' : 'Đăng ký vận động viên'),
              style: AppTextStyle.h2,
            ),
            const SizedBox(height: 6),
            Text(
              _coach
                  ? 'Chọn Trưởng CLB / HLV / Trợ giảng từ hồ sơ thành viên hoặc nhập tay; chọn chức danh trong đoàn.'
                  : 'Có thể chọn hồ sơ có sẵn để điền nhanh. Một vận động viên có thể đăng ký nhiều nội dung trong cùng giải.',
              style: AppTextStyle.muted,
            ),
            if (_editingId == null && canChange) ...[
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, icon: const Icon(Icons.sports_martial_arts_rounded, size: 16), label: Text('Vận động viên', style: AppTextStyle.label)),
                    ButtonSegment(value: true, icon: const Icon(Icons.badge_outlined, size: 16), label: Text('Huấn luyện viên', style: AppTextStyle.label)),
                  ],
                  selected: {_coach},
                  onSelectionChanged: (v) {
                    _reset();
                    setState(() => _coach = v.first);
                  },
                ),
              ),
            ],
            const SizedBox(height: 20),
            AppDropdown<String>(
              label: 'Giải đấu *',
              value: selected?.id,
              hint: 'Chọn giải đấu',
              items: [for (final t in state.tournaments) (t.id!, '${t.name}${t.isOpen ? '' : ' (đã khóa)'}')],
              onChanged: (v) => setState(() {
                _tournamentId = v;
                _category = null;
              }),
            ),
            if (locked) ...[
              const SizedBox(height: 16),
              AppNotice(
                'Giải đã hết hạn đăng ký lúc ${formatDateTime(selected.registrationDeadline)}. '
                'Trang đăng ký đã tự động khóa; liên hệ liên đoàn nếu cần điều chỉnh.',
                error: true,
              ),
            ] else if (!state.canEditRegistrations) ...[
              const SizedBox(height: 16),
              const AppNotice('Tài khoản chỉ xem: không thể thêm hoặc sửa đăng ký.'),
            ] else ...[
              const SizedBox(height: 16),
              _form(state, selected),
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
            ],
            _RegisteredList(
              tournamentId: selected?.id,
              onEdit: canChange ? _edit : null,
              onDelete: canChange ? _delete : null,
            ),
          ]),
        ),
        if (selected != null) ...[
          const SizedBox(height: 18),
          _SignedListPanel(tournament: selected),
        ],
      ],
    ]);
  }

  Widget _form(AppState state, Tournament? tournament) {
    final members = state.activeClubId == null ? <Athlete>[] : state.visibleAthletes;
    final staffOfClub = members.where((a) => a.position.isStaffOfClub).toList();
    final clubAthletes = _coach ? (staffOfClub.isEmpty ? members : staffOfClub) : members;
    return Form(
      key: _formKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FormRow(children: [
          AppDropdown<String?>(
            label: 'Chọn hồ sơ có sẵn (không bắt buộc)',
            value: _athleteId,
            hint: 'Chọn hồ sơ',
            items: [
              (null, 'Không chọn'),
              for (final a in clubAthletes) (a.id, '${a.fullName} · ${_coach ? a.positionLabel : a.birthYear}'),
            ],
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
          if (_coach)
            AppDropdown<String>(
              label: 'Chức danh trong đoàn *',
              value: _role,
              hint: 'Chọn chức danh',
              items: [for (final r in kCoachRoles) (r, r)],
              validator: (v) => v == null ? 'Vui lòng chọn chức danh.' : null,
              onChanged: (v) => setState(() => _role = v),
            )
          else
            AppDropdown<String>(
              label: 'Nội dung đăng ký thi đấu *',
              value: _category,
              hint: tournament == null ? 'Chọn giải đấu trước' : 'Chọn nội dung thi đấu',
              items: [for (final c in tournament?.categories ?? const <String>[]) (c, tournament!.categoryLabel(c))],
              validator: (v) {
                if (v == null) return 'Vui lòng chọn nội dung.';
                final year = int.tryParse(_year.text.trim());
                if (tournament != null && year != null && !tournament.fitsAge(v, year)) {
                  return 'Năm sinh $year (${tournament.ageOf(year)} tuổi) không thuộc lứa tuổi '
                      '${tournament.categoryAges[v]!.range} của nội dung này.';
                }
                return null;
              },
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
          note: _coach ? 'Ảnh dùng cho thẻ huấn luyện viên.' : 'Ảnh dùng cho thẻ vận động viên.',
        ),
      ]),
    );
  }
}

/// Public card of one tournament: dates, decision, place, deadline and categories.
class TournamentCard extends StatelessWidget {
  final Tournament tournament;
  final bool selected;
  final VoidCallback onRegister;

  const TournamentCard({super.key, required this.tournament, this.selected = false, required this.onRegister});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final state = AppScope.of(context);
    Widget line(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 15, color: UIColor.iconMuted),
            const SizedBox(width: 7),
            Expanded(child: Text(text, style: AppTextStyle.small.copyWith(color: UIColor.textBody))),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: selected ? UIColor.red : UIColor.line, width: selected ? 1.5 : 1),
        boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 18, offset: Offset(0, 5))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(formatDateRange(t.startDate, t.days), style: AppTextStyle.meta)),
          DeadlinePill(t.registrationDeadline),
        ]),
        const SizedBox(height: 9),
        Text(t.name, style: AppTextStyle.h3.copyWith(fontSize: 16)),
        if (t.decisionNo != null) line(Icons.gavel_rounded, 'Quyết định số ${t.decisionNo}'),
        if (t.location != null) line(Icons.place_outlined, t.location!),
        if (t.registrationDeadline != null) line(Icons.timer_outlined, 'Hạn đăng ký: ${formatDateTime(t.registrationDeadline)}'),
        if (t.description != null) ...[
          const SizedBox(height: 8),
          Text(t.description!, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppTextStyle.muted),
        ],
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in t.categories.take(4)) AppPill(t.categoryLabel(c)),
          if (t.categories.length > 4) AppPill('+${t.categories.length - 4} nội dung'),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          t.isOpen
              ? AppButton(label: 'Đăng ký', icon: Icons.arrow_forward_rounded, onPressed: onRegister)
              : AppOutlineButton(label: 'Xem danh sách', icon: Icons.list_alt_rounded, onPressed: onRegister),
          if (t.regulationPath != null)
            AppOutlineButton(
              label: 'Điều lệ',
              icon: Icons.menu_book_outlined,
              onPressed: () async {
                final url = await AppScope.read(context).regulationUrl(t);
                if (url != null) openUrl(url);
              },
            ),
          if (state.resultsOf(t.id).isNotEmpty)
            AppOutlineButton(label: 'Kết quả', icon: Icons.military_tech_outlined, onPressed: () => showResultsDialog(context, t)),
        ]),
      ]),
    );
  }
}

/// Export the club's list for this tournament and send the signed copy back to the federation.
class _SignedListPanel extends StatelessWidget {
  final Tournament tournament;

  const _SignedListPanel({required this.tournament});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubId = state.activeClubId;
    final docs = state.documents
        .where((d) => d.kind == DocumentKind.tournamentList && d.tournamentId == tournament.id && (clubId == null || d.clubId == clubId))
        .toList();
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Danh sách có chữ ký HLV',
          note: state.isClub
              ? '1. Xuất danh sách Excel / Word / PDF · 2. In, HLV ký tên · 3. Chụp hoặc quét rồi gửi lại cho liên đoàn.'
              : 'Bản danh sách các câu lạc bộ đã ký và gửi cho giải này.',
          trailing: ExportButtons(
            table: () => tournamentExport(state, tournament, clubId: clubId),
            fileName: exportFileName(['danh sach thi dau', tournament.name, if (clubId != null) state.clubName(clubId)]),
          ),
        ),
        const SizedBox(height: 14),
        if (state.isClub)
          Align(
            alignment: Alignment.centerLeft,
            child: UploadDocumentButton(
              label: 'Gửi danh sách đã ký',
              meta: ClubDocument(
                clubId: clubId,
                toFederation: true,
                kind: DocumentKind.tournamentList,
                tournamentId: tournament.id,
                title: 'Danh sách thi đấu – ${tournament.name}',
                fileName: '',
              ),
            ),
          ),
        if (docs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(state.isClub ? 'Chưa gửi bản có chữ ký nào cho giải này.' : 'Chưa có câu lạc bộ nào gửi.', style: AppTextStyle.muted),
          )
        else
          for (final d in docs) DocumentTile(doc: d),
      ]),
    );
  }
}

/// Registrations of the active club, grouped per person per tournament.
class _RegisteredList extends StatelessWidget {
  final String? tournamentId;
  final ValueChanged<Registration>? onEdit;
  final ValueChanged<Registration>? onDelete;

  const _RegisteredList({required this.tournamentId, this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final groups = <String, List<Registration>>{};
    for (final r in state.visibleRegistrations.where((r) => tournamentId == null || r.tournamentId == tournamentId)) {
      groups.putIfAbsent(r.personKey, () => []).add(r);
    }
    if (groups.isEmpty) return const SizedBox();
    final sorted = groups.values.toList()
      ..sort((a, b) {
        final t = compareVi(state.tournamentById(a.first.tournamentId)?.name ?? '', state.tournamentById(b.first.tournamentId)?.name ?? '');
        if (t != 0) return t;
        if (a.first.isCoach != b.first.isCoach) return a.first.isCoach ? -1 : 1;
        return compareVi(a.first.fullName, b.first.fullName);
      });
    final coaches = sorted.where((g) => g.first.isCoach).length;
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.only(top: 20),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Danh sách đã đăng ký (${sorted.length - coaches} VĐV · $coaches HLV)', style: AppTextStyle.h3),
        const SizedBox(height: 6),
        for (final g in sorted) _PersonRow(group: g, onEdit: onEdit, onDelete: onDelete),
      ]),
    );
  }
}

class _PersonRow extends StatelessWidget {
  final List<Registration> group;
  final ValueChanged<Registration>? onEdit;
  final ValueChanged<Registration>? onDelete;

  const _PersonRow({required this.group, this.onEdit, this.onDelete});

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
              if (first.isCoach) const AppPill('HLV', red: true),
              AppOutlineButton(
                label: first.isCoach ? 'Thẻ HLV' : 'Thẻ VĐV',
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
                      Text(
                        r.isCoach ? 'Chức danh: ${r.category}' : (state.tournamentById(r.tournamentId)?.categoryLabel(r.category) ?? r.category),
                        style: AppTextStyle.bodyStrong.copyWith(fontSize: 12),
                      ),
                      Text('Đăng ký ${formatDate(r.createdAt?.toLocal())}', style: AppTextStyle.small),
                    ]),
                  ),
                  if (onEdit != null) AppOutlineButton(label: 'Sửa', compact: true, onPressed: () => onEdit!(r)),
                  if (onDelete != null) AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: () => onDelete!(r)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}
