import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/overview/guide_videos_section.dart';
import 'package:presentation/screen/scoreboard/scoreboard_control.dart';
import 'package:presentation/screen/tournaments/athlete_card_dialog.dart';
import 'package:presentation/screen/tournaments/athlete_loans.dart';
import 'package:presentation/screen/tournaments/card_painter.dart';
import 'package:presentation/screen/tournaments/club_reminders.dart';
import 'package:presentation/screen/tournaments/guest_profiles_dialog.dart';
import 'package:presentation/screen/tournaments/registration_grid.dart';
import 'package:presentation/screen/tournaments/results_widgets.dart';
import 'package:presentation/screen/tournaments/brackets_section.dart';
import 'package:presentation/screen/tournaments/schedule_section.dart';
import 'package:presentation/screen/tournaments/tournament_requests.dart';
import 'package:presentation/screen/tournaments/tournament_unit_dialog.dart';
import 'package:presentation/screen/tournaments/unit_name.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/default_art.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:presentation/widgets/export_buttons.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:presentation/widgets/phone_download.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:presentation/widgets/tab_strip.dart';
import 'package:ui_kit/ui_kit.dart';

/// Public tournament schedule with regulations and results; registration of athletes (VĐV,
/// individual and team categories) and club officials below it (login required); live
/// statistics for federation staff.
class TournamentsPage extends StatefulWidget {
  const TournamentsPage({super.key});

  @override
  State<TournamentsPage> createState() => _TournamentsPageState();
}

class _TournamentsPageState extends State<TournamentsPage> with KeepOnBack {
  final _formKey = GlobalKey<FormState>();
  final _formAnchor = GlobalKey();
  final _name = TextEditingController();
  final _year = TextEditingController();
  final _memberFilter = TextEditingController();
  String? _tournamentId;
  String? _athleteId;
  String? _gender;
  String? _category;

  /// New athlete entries: the individual categories ticked, each saved as its own registration.
  final Set<String> _picked = {};

  /// Registering an official (trưởng đoàn, HLV, săn sóc viên) instead of an athlete.
  bool _coach = false;
  String? _role;
  PickedImage? _photo;
  String? _existingPhoto;
  String? _editingId;

  /// Team categories: chosen team, members picked from the profiles and typed-in people.
  int? _teamNo;
  final Set<String> _teamPicked = {};
  final List<_NewMember> _newMembers = [];
  bool _saving = false;
  String? _status;
  bool _statusError = false;

  /// Tab of the registration panel picked by the user: [_tabForm], [_tabList], [_tabSigned] or
  /// [_tabLoans]; null = the form while registrations may change, else the list.
  String? _tab;
  static const _tabForm = 'form', _tabList = 'list', _tabSigned = 'signed', _tabLoans = 'loans';

  /// The brackets, where the QR code of the draw screen and printed sheets leads
  /// (`/giai-dau?giai=<id>&so-do=1`).
  final _bracketsAnchor = GlobalKey();

  @override
  void initState() {
    super.initState();
    final q = Uri.base.queryParameters;
    if (_tournamentId == null && (q['giai'] ?? '').isNotEmpty) _tournamentId = q['giai'];
    if (q['so-do'] == '1' && _tournamentId != null) {
      _showBrackets(8);
      // the brackets are for the units' accounts: ask to sign in once the session had time to come back
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted && !AppScope.read(context).hasDataAccess) showAccessDialog(context);
      });
    }
  }

  /// Scrolls to the brackets once they are loaded (tries a few times while the page fills).
  void _showBrackets(int tries) => Future.delayed(const Duration(milliseconds: 700), () {
        if (!mounted) return;
        final loaded = AppScope.read(context).brackets.containsKey(_tournamentId);
        final at = _bracketsAnchor.currentContext;
        if (loaded && at != null && at.mounted) {
          Scrollable.ensureVisible(at, duration: const Duration(milliseconds: 400));
        } else if (tries > 0) {
          _showBrackets(tries - 1);
        }
      });

  @override
  Map<String, Object?> keepOnBack() => {'tournaments-picked': _tournamentId, 'tournaments-tab': _tab};

  @override
  void restoreOnBack(Map<String, Object?> kept) {
    _tournamentId = kept['tournaments-picked'] as String?;
    _tab = kept['tournaments-tab'] as String?;
  }

  @override
  void dispose() {
    _name.dispose();
    _year.dispose();
    _memberFilter.dispose();
    for (final m in _newMembers) {
      m.dispose();
    }
    super.dispose();
  }

  void _clearTeam() {
    _teamNo = null;
    _teamPicked.clear();
    for (final m in _newMembers) {
      m.dispose();
    }
    _newMembers.clear();
    _memberFilter.clear();
  }

  void _reset() {
    _formKey.currentState?.reset();
    _name.clear();
    _year.clear();
    setState(() {
      _athleteId = null;
      _gender = null;
      _category = null;
      _picked.clear();
      _role = null;
      _photo = null;
      _existingPhoto = null;
      _editingId = null;
      _clearTeam();
    });
  }

  void _pickTournament(String id) {
    setState(() {
      _tournamentId = id;
      _tab = _tabForm;
      _category = null;
      _picked.clear();
      _clearTeam();
    });
    Scrollable.ensureVisible(_formAnchor.currentContext!, duration: const Duration(milliseconds: 300));
  }

  /// Chosen tournament, else the first one still open for registration, else the first one.
  /// Staff start on a tournament they may see.
  Tournament? _selected(AppState state) {
    final picked = state.tournamentById(_tournamentId);
    if (picked != null) return picked;
    final mine = state.isStaff ? _listed(state) : state.tournaments;
    return mine.where((t) => t.isOpen).firstOrNull ??
        mine.firstOrNull ??
        state.tournaments.where((t) => t.isOpen).firstOrNull ??
        state.tournaments.firstOrNull;
  }

  /// Tournaments in the registration form's picker: every one for clubs, those staff may see.
  List<Tournament> _listed(AppState state) =>
      state.isStaff ? state.tournaments.where((t) => state.canViewTournament(t.id)).toList() : state.tournaments;

  /// New registrations in a team category pick several people at once.
  bool _teamMode(Tournament? t) => !_coach && _editingId == null && t != null && _category != null && t.isTeam(_category!);

  /// New athlete entries tick their categories (several individual ones at once, or one team
  /// category); editing an entry keeps the single-category dropdown.
  bool get _multiPick => !_coach && _editingId == null;

  /// Categories the form is about: the ticked ones for a new entry, else the single one.
  Iterable<String> get _chosen => _category != null ? [_category!] : _picked;

  /// A profile the club may enter: one of its own, or one lent by another club for the chosen
  /// tournament (an approved loan).
  Athlete? _profile(AppState state, String? id) =>
      state.athleteById(id) ??
      state.borrowedAthletes(_selected(state)?.id, state.activeClubId).where((l) => l.athleteId == id).firstOrNull?.athlete;

  void _useAthlete(String? id) {
    final state = AppScope.read(context);
    final a = _profile(state, id);
    setState(() {
      _athleteId = id;
      if (a != null) {
        _name.text = a.fullName;
        _year.text = '${a.birthYear}';
        _gender = a.gender;
        if (_photo == null) _existingPhoto = a.portraitPath;
      }
      _dropUnfitCategory(_selected(state));
    });
  }

  /// Birth year typed in the form, or null while it is still being typed ("201" is below 1900).
  /// A year in the future is left to the field's validator.
  int? get _birthYear {
    final y = int.tryParse(_year.text.trim());
    return y == null || y < 1900 ? null : y;
  }

  /// The person's gender or birth year changed: a chosen category that no longer fits them is
  /// cleared, since the category list at the bottom only offers the ones that do.
  void _dropUnfitCategory(Tournament? t) {
    if (_coach || t == null || _teamMode(t)) return;
    final year = _birthYear;
    bool unfit(String c) => !t.fitsGender(c, _gender) || (year != null && !t.fitsAge(c, year));
    _picked.removeWhere(unfit);
    final c = _category;
    if (c != null && unfit(c)) {
      _category = null;
      _teamNo = null;
    }
  }

  void _edit(Registration r) {
    _name.text = r.fullName;
    _year.text = '${r.birthYear}';
    setState(() {
      _clearTeam();
      _editingId = r.id;
      _tournamentId = r.tournamentId;
      _athleteId = r.athleteId;
      _gender = r.gender;
      _coach = r.isCoach;
      _category = r.isCoach ? null : r.category;
      _role = r.isCoach ? r.category : null;
      _teamNo = r.teamNo;
      _photo = null;
      _existingPhoto = r.portraitPath;
      _status = null;
      _tab = _tabForm;
    });
    Scrollable.ensureVisible(_formAnchor.currentContext!, duration: const Duration(milliseconds: 300));
  }

  /// Athletes of [clubId] in team [team] of the chosen category (without the one being edited).
  List<Registration> _teamOf(AppState state, Tournament t, String clubId, int team) => state.registrations
      .where((r) =>
          r.tournamentId == t.id &&
          r.clubId == clubId &&
          !r.isCoach &&
          r.category == _category &&
          (r.teamNo ?? 1) == team &&
          r.id != _editingId)
      .toList();

  /// Team chosen in the form, else the first one with room left, else a new one.
  int _team(AppState state, Tournament t, String clubId) {
    if (_teamNo != null) return _teamNo!;
    final max = t.kindOf(_category!).maxPeople;
    final teams = state.clubTeams(t.id, clubId, _category!);
    for (final n in teams) {
      if (_teamOf(state, t, clubId, n).length < max) return n;
    }
    return (teams.isEmpty ? 0 : teams.last) + 1;
  }

  void _fail(String message) => setState(() {
        _status = message;
        _statusError = true;
      });

  Future<void> _submit() async {
    final state = AppScope.read(context);
    final clubId = state.activeClubId;
    final t = _selected(state);
    if (clubId == null) {
      _fail('Quản trị viên cần chọn một câu lạc bộ ở thanh phía trên trước khi đăng ký.');
      return;
    }
    if (t == null) {
      _fail('Vui lòng chọn giải đấu.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final List<(Registration, PickedImage?)> items;
    final String done;
    if (_teamMode(t)) {
      final built = _teamItems(state, t, clubId);
      if (built == null) return;
      items = built;
      done = 'Đã đăng ký ${items.length} người vào Đội ${_team(state, t, clubId)} – ${t.categoryLabel(_category!)}.';
    } else if (_multiPick) {
      final built = _individualItems(state, t, clubId);
      if (built == null) return;
      (items, done) = built;
    } else {
      final team = !_coach && t.isTeam(_category!) ? _team(state, t, clubId) : null;
      if (team != null) {
        final max = t.kindOf(_category!).maxPeople;
        if (_teamOf(state, t, clubId, team).length >= max) {
          _fail('Đội $team đã đủ $max người.');
          return;
        }
      }
      items = [
        (
          Registration(
            id: _editingId,
            tournamentId: t.id,
            clubId: clubId,
            athleteId: _athleteId,
            fullName: _name.text,
            birthYear: int.parse(_year.text.trim()),
            gender: _gender!,
            category: _coach ? _role! : _category!,
            portraitPath: _existingPhoto,
            isCoach: _coach,
            teamNo: team,
          ),
          _photo,
        ),
      ];
      done = _coach ? 'Đã lưu đăng ký cán bộ đơn vị.' : 'Đã lưu đăng ký vận động viên.';
    }
    setState(() {
      _saving = true;
      _status = null;
    });
    try {
      await state.saveRegistrations(items);
      final keepTournament = t.id;
      final keepCategory = _teamMode(t) ? _category : null;
      final edited = _editingId != null;
      _reset();
      setState(() {
        _tournamentId = keepTournament;
        _category = keepCategory;
        _statusError = false;
        // an edit came from the list: back there; new entries stay on the form for the next one
        if (edited) {
          _status = null;
          _tab = _tabList;
        } else {
          _status = done;
        }
      });
      if (edited && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      _fail(AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// One registration per ticked individual category, all with the same details and portrait (the
  /// portrait is uploaded once). Categories the person is already entered in are skipped, as the
  /// database would refuse them. Null (with a message) when nothing is left to save.
  (List<(Registration, PickedImage?)>, String)? _individualItems(AppState state, Tournament t, String clubId) {
    final name = _name.text.trim();
    final year = int.parse(_year.text.trim());
    // registrations_unique_entry: same tournament, club, name (case aside), birth year and category
    bool samePerson(Registration r) =>
        (_athleteId != null && r.athleteId == _athleteId) ||
        (r.birthYear == year && r.fullName.trim().toLowerCase() == name.toLowerCase());
    final entered = {
      for (final r in state.registrations)
        if (r.tournamentId == t.id && r.clubId == clubId && !r.isCoach && samePerson(r)) r.category,
    };
    final chosen = [for (final c in t.categories) if (_picked.contains(c)) c];
    for (final c in chosen) {
      if (!t.fitsAge(c, year)) {
        _fail('Năm sinh $year (${t.ageOf(year)} tuổi) không hợp lứa tuổi của nội dung ${t.categoryLabel(c)}: ${t.ageRule(c) ?? ''}.');
        return null;
      }
      if (!t.fitsGender(c, _gender)) {
        _fail('Nội dung ${t.categoryLabel(c)} chỉ dành cho ${t.categoryGenders[c]}.');
        return null;
      }
    }
    final fresh = [for (final c in chosen) if (!entered.contains(c)) c];
    if (fresh.isEmpty) {
      _fail('$name đã được đăng ký ${chosen.length == 1 ? 'nội dung này' : 'các nội dung này'} trong giải.');
      return null;
    }
    final items = [
      for (final c in fresh)
        (
          Registration(
            tournamentId: t.id,
            clubId: clubId,
            athleteId: _athleteId,
            fullName: name,
            birthYear: year,
            gender: _gender!,
            category: c,
            portraitPath: _existingPhoto,
          ),
          _photo,
        ),
    ];
    final skipped = chosen.length - fresh.length;
    final done = fresh.length == 1
        ? 'Đã đăng ký $name – ${t.categoryLabel(fresh.single)}.'
        : 'Đã đăng ký $name vào ${fresh.length} nội dung: ${fresh.map(t.categoryLabel).join('; ')}.';
    return (items, skipped == 0 ? done : '$done Bỏ qua $skipped nội dung đã đăng ký trước đó.');
  }

  /// Registrations for the people chosen for a team, or null (with a message) when invalid.
  List<(Registration, PickedImage?)>? _teamItems(AppState state, Tournament t, String clubId) {
    final category = _category!;
    final kind = t.kindOf(category);
    final team = _team(state, t, clubId);
    final current = _teamOf(state, t, clubId, team).length;
    final picked = [for (final id in _teamPicked) ?_profile(state, id)];
    final typed = _newMembers.where((m) => !m.isBlank).toList();
    final count = picked.length + typed.length;
    if (count == 0) {
      _fail('Chọn hồ sơ hoặc nhập ít nhất một người cho đội.');
      return null;
    }
    if (current + count > kind.maxPeople) {
      _fail('Đội $team đã có $current người; nội dung này tối đa ${kind.maxPeople} người một đội '
          '(đang chọn thêm $count người).');
      return null;
    }
    String? ageProblem(String name, int year) => t.fitsAge(category, year)
        ? null
        : '$name sinh năm $year (${t.ageOf(year)} tuổi) không hợp lứa tuổi của nội dung này: ${t.ageRule(category) ?? ''}.';
    String? genderProblem(String name, String gender) =>
        t.fitsGender(category, gender) ? null : '$name là $gender; nội dung này chỉ dành cho ${t.categoryGenders[category]}.';
    final items = <(Registration, PickedImage?)>[];
    for (final a in picked) {
      if (a.gender == null) {
        _fail('Hồ sơ ${a.fullName} chưa ghi giới tính: cập nhật hồ sơ hoặc nhập người này ở phần "Thêm người mới".');
        return null;
      }
      final problem = ageProblem(a.fullName, a.birthYear) ?? genderProblem(a.fullName, a.gender!);
      if (problem != null) {
        _fail(problem);
        return null;
      }
      items.add((
        Registration(
          tournamentId: t.id,
          clubId: clubId,
          athleteId: a.id,
          fullName: a.fullName,
          birthYear: a.birthYear,
          gender: a.gender!,
          category: category,
          portraitPath: a.portraitPath,
          teamNo: team,
        ),
        null,
      ));
    }
    for (final (i, m) in typed.indexed) {
      final name = m.name.text.trim();
      final year = int.tryParse(m.year.text.trim());
      final who = name.isEmpty ? 'Người mới thứ ${i + 1}' : name;
      if (name.isEmpty) {
        _fail('$who: chưa nhập họ và tên.');
        return null;
      }
      if (year == null || year < 1900 || year > DateTime.now().year) {
        _fail('$who: năm sinh không hợp lệ.');
        return null;
      }
      if (m.gender == null) {
        _fail('$who: chưa chọn giới tính.');
        return null;
      }
      final problem = ageProblem(name, year) ?? genderProblem(name, m.gender!);
      if (problem != null) {
        _fail(problem);
        return null;
      }
      items.add((
        Registration(
          tournamentId: t.id,
          clubId: clubId,
          fullName: name,
          birthYear: year,
          gender: m.gender!,
          category: category,
          teamNo: team,
        ),
        m.photo,
      ));
    }
    return items;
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
    final locked = selected != null && !selected.isOpen && !state.canManageTournament(selected.id);
    // Staff entering people after the deadline: late entries (late fee, masters are told).
    final late = selected != null && selected.isPastDeadline && state.canManageTournament(selected.id);
    final canChange = state.canEditRegistrationsOf(selected?.id) && !locked;
    // Staff without rights on the selected tournament only see the live statistics.
    final seesRegistrations = !state.isStaff || (selected != null && state.canViewTournament(selected.id));
    final team = _teamMode(selected);
    // a club entering people for an open tournament has its form first, the medal standings after it
    final tallyLast = state.hasDataAccess && !state.isStaff && selected != null && selected.isOpen;
    final tabs = _tabsFor(state, selected);
    final tab = tabs.any((x) => x.$1 == _tab) ? _tab! : (canChange || tabs.isEmpty ? _tabForm : _tabList);
    return PageBody(children: [
      const AppPageHeader(
        eyebrow: 'Võ Đường Số',
        title: 'Giải đấu & đăng ký tham gia',
        subtitle: 'Câu lạc bộ đăng ký vận động viên và cán bộ đơn vị '
            '(trưởng đoàn, huấn luyện viên, săn sóc viên) trước hạn chót; hết hạn trang tự khóa.',
      ),
      // shown once there is a guide (a PDF or a video), and always to masters, who upload them
      if (state.canManageGuideVideos || state.guideVideosAt(GuideVideoPlacement.tournamentGuest).isNotEmpty) ...[
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            key: const ValueKey('tournament-guest-videos'),
            label: 'Tài liệu hướng dẫn cho đơn vị khách',
            icon: Icons.menu_book_outlined,
            onPressed: () => showGuestGuideVideos(context),
          ),
        ),
      ],
      const SizedBox(height: 22),
      if (state.tournaments.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.emoji_events_outlined,
            title: 'Chưa có giải đấu',
            message: 'Ban tổ chức chưa công bố giải đấu nào.',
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
      // the schedule by mat, once published (its staff see it before)
      ScheduleSection(preferred: selected),
      // the draws, for the tournament's staff and, once published, the units with entries
      BracketsSection(key: _bracketsAnchor, tournament: selected),
      // medal standings by unit, for everyone once a tournament has results
      if (!tallyLast) MedalTallySection(preferredId: selected?.id),
      if (selected != null && state.canManageTournament(selected.id)) ...[
        ScoreboardLauncher(tournament: selected),
        const SizedBox(height: 26),
      ],
      if (state.isStaff && selected != null) ...[
        TournamentLiveStats(tournament: selected),
        const SizedBox(height: 26),
      ],
      if (!state.hasDataAccess)
        KeyedSubtree(
          key: _formAnchor,
          child: const AccessGate(
            message: 'Tài khoản câu lạc bộ đăng nhập để đăng ký vận động viên, cán bộ đơn vị kèm ảnh chân dung, '
                'gửi danh sách có chữ ký và tạo thẻ vận động viên / cán bộ.',
          ),
        )
      else if (!seesRegistrations)
        KeyedSubtree(key: _formAnchor, child: const SizedBox())
      else ...[
        // the rental shows the club in the sidebar; only the organisers choose a unit here
        if (state.isStaff) ClubBar(
          // units that sent their list straight to the organisers, entered by them
          // and the profiles of a unit outside the federation, entered for it before registering
          staffAction: selected != null && state.canManageTournament(selected.id)
              ? Wrap(spacing: 8, runSpacing: 8, children: [
                  AppOutlineButton(
                    key: const ValueKey('tournament-unit-add'),
                    label: 'Thêm đơn vị tham gia giải',
                    icon: Icons.add_business_outlined,
                    compact: true,
                    onPressed: () => showAddTournamentUnitDialog(context, selected),
                  ),
                  if (state.adminClubId case final unit? when state.isGuestClub(unit) && state.canEditAthletesOf(unit))
                    AppOutlineButton(
                      key: const ValueKey('guest-profiles-open'),
                      label: 'Hồ sơ của đơn vị (${state.athletes.where((a) => a.clubId == unit).length})',
                      icon: Icons.badge_outlined,
                      compact: true,
                      onPressed: () => showGuestProfilesDialog(context, unit),
                    ),
                ])
              : null,
        ),
        const SizedBox(height: 18),
        AppPanel(
          key: _formAnchor,
          padding: EdgeInsets.all(phone ? 18 : 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppDropdown<String>(
              label: 'Giải đấu *',
              value: selected?.id,
              hint: 'Chọn giải đấu',
              items: [
                for (final t in _listed(state))
                  (t.id!, '${t.name}${t.notYetOpen ? ' (chưa mở đăng ký)' : (t.isOpen ? '' : ' (đã khóa)')}'),
              ],
              onChanged: (v) => setState(() {
                _tournamentId = v;
                _category = null;
                _picked.clear();
                _clearTeam();
              }),
            ),
            if (selected != null && state.activeClubId != null) ...[
              const SizedBox(height: 14),
              UnitNameRow(tournament: selected, clubId: state.activeClubId!),
            ],
            // the club's own to-dos for this tournament: the deadline, its signed list, its fee
            if (selected != null && !state.isStaff && state.activeClubId != null)
              ClubRemindersPanel(
                tournament: selected,
                onOpen: (kind) => setState(() {
                  _tab = switch (kind) {
                    ClubReminderKind.signed => _tabSigned,
                    ClubReminderKind.fee => _tabList,
                    _ => _tabForm,
                  };
                  if (_tab != _tabForm) _status = null;
                }),
              ),
            // one part at a time: the form, the people entered, the signed list, the loans
            if (tabs.length > 1) ...[
              const SizedBox(height: 18),
              TabStrip(
                key: const ValueKey('registration-tabs'),
                tabs: tabs,
                selected: tab,
                keyPrefix: 'reg-tab',
                onSelect: (v) => setState(() {
                  _tab = v;
                  if (v != _tabForm) _status = null;
                }),
              ),
            ],
            const SizedBox(height: 20),
            if (tab == _tabList && selected != null)
              _RegisteredList(
                tournament: selected,
                onEdit: canChange ? _edit : null,
                onDelete: canChange ? _delete : null,
                officialsFirst: _coach,
              )
            else if (tab == _tabSigned && selected != null)
              _SignedListPanel(tournament: selected)
            else if (tab == _tabLoans && selected != null)
              AthleteLoansPanel(tournament: selected)
            else ...[
            Text(
              _editingId != null
                  ? 'Sửa đăng ký'
                  : (_coach ? 'Đăng ký cán bộ đơn vị' : (team ? 'Đăng ký nội dung đồng đội' : 'Đăng ký vận động viên')),
              style: AppTextStyle.h2,
            ),
            const SizedBox(height: 6),
            Text(
              _coach
                  ? 'Trưởng đoàn, huấn luyện viên, săn sóc viên: chọn từ hồ sơ thành viên hoặc nhập tay, rồi chọn chức danh.'
                  : team
                      ? 'Chọn nhiều hồ sơ có sẵn và / hoặc nhập thêm người mới; mỗi đội tối đa '
                          '${selected!.kindOf(_category!).maxPeople} người.'
                      : _editingId != null
                          ? 'Sửa thông tin hoặc đổi nội dung của lượt đăng ký này: chỉ hiện các nội dung hợp giới tính và lứa tuổi.'
                          : 'Chọn hồ sơ có sẵn hoặc nhập tay, rồi chọn các nội dung ở cuối: chọn được nhiều nội dung cá nhân một lần, '
                              'chỉ hiện các nội dung hợp giới tính và lứa tuổi (vượt tối đa 1 nhóm tuổi).',
              style: AppTextStyle.muted,
            ),
            if (_editingId == null && canChange) ...[
              const SizedBox(height: 14),
              Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      icon: const Icon(Icons.sports_martial_arts_rounded, size: 16),
                      label: Text('Vận động viên', style: AppTextStyle.label),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: const Icon(Icons.badge_outlined, size: 16),
                      label: Text('Cán bộ đơn vị', style: AppTextStyle.label),
                    ),
                  ],
                  selected: {_coach},
                  onSelectionChanged: (v) {
                    _reset();
                    setState(() => _coach = v.first);
                  },
                ),
                // many athletes and categories at once, from the club's profiles
                if (selected != null && state.activeClubId != null)
                  AppOutlineButton(
                    key: const ValueKey('registration-grid'),
                    label: 'Đăng ký theo bảng',
                    icon: Icons.grid_on_rounded,
                    onPressed: () => showRegistrationGrid(context, selected, state.activeClubId!),
                  ),
              ]),
            ],
            if (locked && selected.notYetOpen) ...[
              const SizedBox(height: 16),
              AppNotice(
                'Giải mở đăng ký từ ${formatDateTime(selected.registrationOpensAt!.toLocal())}'
                '${selected.registrationDeadline == null ? '' : ' đến ${formatDateTime(selected.registrationDeadline!.toLocal())}'}.',
              ),
            ] else if (locked) ...[
              const SizedBox(height: 16),
              AppNotice(
                'Giải đã hết hạn đăng ký lúc ${formatDateTime(selected.registrationDeadline)}. '
                'Trang đăng ký đã tự động khóa; liên hệ ban tổ chức nếu cần đăng ký muộn.',
                error: true,
              ),
            ] else if (!state.canEditRegistrationsOf(selected?.id)) ...[
              const SizedBox(height: 16),
              const AppNotice('Tài khoản chỉ xem: không thể thêm hoặc sửa đăng ký.'),
            ] else ...[
              // what a master adds after the deadline is not late (SQL validate_registration)
              if (late && state.isMaster && _editingId == null) ...[
                const SizedBox(height: 16),
                const AppNotice('Đã quá hạn đăng ký: người do ban tổ chức thêm không tính là đăng ký muộn, không cộng lệ phí muộn.'),
              ],
              if (late && !state.isMaster && _editingId == null) ...[
                const SizedBox(height: 16),
                AppNotice(
                  'Đã quá hạn đăng ký: người nhập bây giờ là đăng ký muộn'
                  '${selected.feeLate == null || !state.canSeeTournamentFees(selected.id) ? '' : ', cộng ${formatVnd(selected.feeLate)} lệ phí muộn mỗi VĐV'}'
                  ' và ban tổ chức nhận thông báo kèm tài khoản đã nhập.',
                  error: true,
                ),
              ],
              const SizedBox(height: 16),
              _form(state, selected),
              if (_status != null) ...[const SizedBox(height: 14), AppNotice(_status!, error: _statusError)],
              const SizedBox(height: 16),
              Wrap(spacing: 10, runSpacing: 10, children: [
                AppButton(
                  label: _editingId == null ? (team ? 'Đăng ký cho đội' : 'Đăng ký') : 'Lưu thay đổi',
                  icon: Icons.how_to_reg_outlined,
                  loading: _saving,
                  onPressed: _submit,
                ),
                if (_editingId != null)
                  AppOutlineButton(
                    label: 'Hủy sửa',
                    onPressed: () {
                      _reset();
                      setState(() => _tab = _tabList);
                    },
                  ),
              ]),
            ],
            ],
          ]),
        ),
      ],
      if (tallyLast) ...[
        const SizedBox(height: 26),
        MedalTallySection(preferredId: selected.id),
      ],
      if (state.canRequestTournament) ...[
        const SizedBox(height: 26),
        const ClubTournamentRequests(),
      ],
    ]);
  }

  /// The registration panel's tabs for [t], with counts: the form, the people entered, the
  /// signed lists and, when there is anything to show, the loans.
  List<TabItem> _tabsFor(AppState state, Tournament? t) {
    if (t == null) return const [];
    final people = groupCards(state.visibleRegistrations.where((r) => r.tournamentId == t.id).toList()).length;
    final clubId = state.activeClubId;
    final signed = state.documents
        .where((d) => d.kind == DocumentKind.tournamentList && d.tournamentId == t.id && (clubId == null || d.clubId == clubId))
        .length;
    return [
      (_tabForm, Icons.how_to_reg_outlined, _editingId != null ? 'Sửa đăng ký' : 'Đăng ký'),
      (_tabList, Icons.groups_outlined, 'Đã đăng ký ($people)'),
      (_tabSigned, Icons.draw_outlined, 'Danh sách có chữ ký ($signed)'),
      if (AthleteLoansPanel.shows(state, t))
        (_tabLoans, Icons.swap_horiz_rounded, 'Mượn VĐV (${AthleteLoansPanel.loansOf(state, t).length})'),
    ];
  }

  Widget _clubField(AppState state) => AppField(
        label: 'Đơn vị (câu lạc bộ) *',
        child: InputDecorator(
          decoration: appInputDecoration(),
          child: Text(
            state.activeClubId == null ? 'Chọn câu lạc bộ ở thanh phía trên' : state.clubName(state.activeClubId),
            style: state.activeClubId == null ? AppTextStyle.hint : AppTextStyle.input,
          ),
        ),
      );

  /// Last field of the athlete form. Once the gender and birth year are filled in above, only the
  /// categories open to them are listed, one age group up included. A team
  /// being put together has no single person, so it lists every category.
  Widget _categoryField(Tournament? tournament, {required bool team}) {
    final gender = team ? null : _gender;
    final year = team ? null : _birthYear;
    final all = tournament?.categories ?? const <String>[];
    final shown = [
      for (final c in all)
        if (c == _category || (tournament!.fitsGender(c, gender) && (year == null || tournament.fitsAge(c, year)))) c,
    ];
    final who = [
      if (gender != null) gender.toLowerCase(),
      if (year != null && tournament != null) 'sinh năm $year (${tournament.ageOf(year)} tuổi)',
    ].join(', ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppDropdown<String>(
        label: 'Nội dung đăng ký thi đấu *',
        value: _category,
        hint: tournament == null
            ? 'Chọn giải đấu trước'
            : (shown.isEmpty && all.isNotEmpty ? 'Không có nội dung phù hợp' : 'Chọn nội dung thi đấu'),
        items: [
          for (final c in shown)
            (c, tournament!.categoryLabel(c)),
        ],
        validator: (v) {
          if (v == null) return 'Vui lòng chọn nội dung.';
          if (_teamMode(tournament)) return null;
          final year = int.tryParse(_year.text.trim());
          if (tournament != null && year != null && !tournament.fitsAge(v, year)) {
            return 'Năm sinh $year (${tournament.ageOf(year)} tuổi) không hợp lứa tuổi của nội dung này: '
                '${tournament.ageRule(v)}.';
          }
          return null;
        },
        onChanged: (v) => setState(() {
          _category = v;
          _teamNo = null;
          _teamPicked.clear();
          // a men's or women's category fills in the gender
          final g = v == null ? null : tournament?.categoryGenders[v];
          if (g != null) _gender = g;
        }),
      ),
      if (who.isNotEmpty && shown.length < all.length) ...[
        const SizedBox(height: 6),
        Text('Chỉ hiện ${shown.length}/${all.length} nội dung hợp với $who.', style: AppTextStyle.small),
      ],
    ]);
  }

  /// New athlete entries: the categories as chips, several ticked at once. Individual ones add up,
  /// each saved as its own registration; a team category is picked alone and opens the team form.
  /// Like the dropdown, only the categories open to the gender and birth year above are listed.
  Widget _categoryChips(Tournament? tournament, {required bool team}) {
    final gender = team ? null : _gender;
    final year = team ? null : _birthYear;
    final all = tournament?.categories ?? const <String>[];
    bool fits(String c) => tournament!.fitsGender(c, gender) && (year == null || tournament.fitsAge(c, year));
    final shown = [for (final c in all) if (c == _category || _picked.contains(c) || fits(c)) c];
    final singles = [for (final c in shown) if (!tournament!.isTeam(c)) c];
    final teams = [for (final c in shown) if (tournament!.isTeam(c)) c];
    final who = [
      if (gender != null) gender.toLowerCase(),
      if (year != null && tournament != null) 'sinh năm $year (${tournament.ageOf(year)} tuổi)',
    ].join(', ');
    return FormField<void>(
      key: const ValueKey('reg-categories'),
      validator: (_) => _chosen.isEmpty ? 'Vui lòng chọn ít nhất một nội dung.' : null,
      builder: (field) {
        Widget chip(String c, double maxWidth) {
          final on = tournament!.isTeam(c) ? _category == c : _picked.contains(c);
          return ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: FilterChip(
              key: ValueKey('reg-category:$c'),
              label: Text(
                tournament.categoryLabel(c),
                style: AppTextStyle.label,
                overflow: TextOverflow.ellipsis,
              ),
              selected: on,
              selectedColor: UIColor.redSoft,
              checkmarkColor: UIColor.red,
              backgroundColor: UIColor.white,
              side: BorderSide(color: on ? UIColor.red : UIColor.fieldLine),
              onSelected: (v) {
                setState(() => _tick(tournament, c, v));
                if (field.hasError) field.validate();
              },
            ),
          );
        }

        return AppField(
          label: 'Nội dung đăng ký thi đấu *',
          child: LayoutBuilder(
            builder: (context, box) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (tournament == null)
                Text('Chọn giải đấu trước.', style: AppTextStyle.muted)
              else if (shown.isEmpty)
                Text(all.isEmpty ? 'Giải chưa có nội dung thi đấu.' : 'Không có nội dung phù hợp.', style: AppTextStyle.muted)
              else ...[
                if (singles.isNotEmpty) ...[
                  Text('Cá nhân · chọn được nhiều nội dung', style: AppTextStyle.small),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [for (final c in singles) chip(c, box.maxWidth)]),
                ],
                if (teams.isNotEmpty) ...[
                  if (singles.isNotEmpty) const SizedBox(height: 14),
                  Text('Đồng đội · chọn một nội dung để lập đội', style: AppTextStyle.small),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [for (final c in teams) chip(c, box.maxWidth)]),
                ],
              ],
              if (_picked.length > 1) ...[
                const SizedBox(height: 10),
                Text(
                  'Đã chọn ${_picked.length} nội dung: mỗi nội dung là một lượt đăng ký, dùng chung thông tin và ảnh chân dung.',
                  style: AppTextStyle.small,
                ),
              ],
              if (who.isNotEmpty && shown.length < all.length) ...[
                const SizedBox(height: 6),
                Text('Chỉ hiện ${shown.length}/${all.length} nội dung hợp với $who.', style: AppTextStyle.small),
              ],
              if (field.hasError) ...[
                const SizedBox(height: 6),
                Text(field.errorText!, style: AppTextStyle.small.copyWith(color: UIColor.redText)),
              ],
            ]),
          ),
        );
      },
    );
  }

  /// Ticks or unticks [c] in the chip picker: individual categories add up, a team category is
  /// alone (it turns the form into the team form), and picking one kind clears the other.
  void _tick(Tournament t, String c, bool on) {
    if (t.isTeam(c)) {
      _picked.clear();
      _clearTeam();
      _category = on ? c : null;
      return;
    }
    if (_category != null) {
      _category = null;
      _clearTeam();
    }
    on ? _picked.add(c) : _picked.remove(c);
    // a men's or women's category fills in a missing gender; picks that no longer fit drop out
    final g = t.categoryGenders[c];
    if (on && g != null && _gender == null) {
      _gender = g;
      _dropUnfitCategory(t);
    }
  }

  Widget _teamField(AppState state, Tournament t, String clubId) {
    final max = t.kindOf(_category!).maxPeople;
    final teams = state.clubTeams(t.id, clubId, _category!);
    final next = (teams.isEmpty ? 0 : teams.last) + 1;
    return AppDropdown<int>(
      label: 'Đội *',
      value: _team(state, t, clubId),
      items: [
        for (final n in teams) (n, 'Đội $n (${_teamOf(state, t, clubId, n).length}/$max người)'),
        (next, 'Đội mới (Đội $next)'),
      ],
      onChanged: (v) => setState(() => _teamNo = v),
    );
  }

  Widget _form(AppState state, Tournament? tournament) {
    final clubId = state.activeClubId;
    final members = clubId == null ? <Athlete>[] : state.visibleAthletes;
    // a unit outside the federation writes "Trưởng đoàn", "Săn sóc viên" under "Khác"
    final guestUnit = state.isGuestClub(clubId);
    final staffOfClub = members.where((a) => a.position.isStaffOfClub || (guestUnit && a.position.isOfficial)).toList();
    // athletes other clubs agreed to lend for this tournament
    final loans = tournament == null ? const <AthleteLoan>[] : state.borrowedAthletes(tournament.id, clubId);
    final lentBy = {for (final l in loans) l.athleteId: l.fromClubName};
    final competitors = [...members, for (final l in loans) l.athlete];
    // Every profile is offered: the category, chosen last, is the one that adapts to the person.
    final clubAthletes = _coach ? (staffOfClub.isEmpty ? members : staffOfClub) : competitors;
    final team = _teamMode(tournament);
    final editingTeam = !_coach && !team && tournament != null && _category != null && tournament.isTeam(_category!) && clubId != null;
    return Form(
      key: _formKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FormRow(children: [
          if (_coach)
            AppDropdown<String>(
              label: 'Chức danh trong đoàn *',
              value: _role,
              hint: 'Chọn chức danh',
              items: [for (final r in kCoachRoles) (r, r)],
              validator: (v) => v == null ? 'Vui lòng chọn chức danh.' : null,
              onChanged: (v) => setState(() => _role = v),
            ),
          _clubField(state),
        ]),
        const SizedBox(height: 16),
        if (team)
          clubId == null ? const SizedBox() : _teamSection(state, tournament!, clubId, competitors)
        else ...[
          FormRow(children: [
            if (editingTeam) _teamField(state, tournament, clubId),
            AppDropdown<String?>(
              label: 'Chọn hồ sơ có sẵn (không bắt buộc)',
              value: clubAthletes.any((a) => a.id == _athleteId) ? _athleteId : null,
              hint: 'Chọn hồ sơ',
              items: [
                (null, 'Không chọn'),
                for (final a in clubAthletes)
                  (
                    a.id,
                    '${a.fullName} · ${_coach ? a.positionLabel : _yearLabel(tournament, a)}'
                        '${lentBy[a.id] == null ? '' : ' · mượn từ ${lentBy[a.id]}'}',
                  ),
              ],
              onChanged: _useAthlete,
            ),
            if (!editingTeam)
              AppTextField(
                label: 'Họ và tên *',
                controller: _name,
                maxLength: 120,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null,
              ),
          ]),
          const SizedBox(height: 16),
          FormRow(children: [
            if (editingTeam)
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
              onChanged: (_) => setState(() => _dropUnfitCategory(tournament)),
            ),
            AppDropdown<String>(
              label: 'Giới tính *',
              value: _gender,
              hint: 'Chọn giới tính',
              items: [for (final g in kGenders) (g, g)],
              validator: (v) {
                if (v == null) return 'Vui lòng chọn giới tính.';
                final unfit = _coach || tournament == null ? null : _chosen.where((c) => !tournament.fitsGender(c, v)).firstOrNull;
                if (unfit != null) return 'Nội dung này chỉ dành cho ${tournament!.categoryGenders[unfit]}.';
                return null;
              },
              onChanged: (v) => setState(() {
                _gender = v;
                _dropUnfitCategory(tournament);
              }),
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
            note: _coach ? 'Ảnh dùng cho thẻ cán bộ đơn vị.' : 'Ảnh dùng cho thẻ vận động viên.',
          ),
        ],
        // last, since the categories offered depend on the gender and birth year above
        if (!_coach) ...[
          const SizedBox(height: 18),
          _multiPick ? _categoryChips(tournament, team: team) : _categoryField(tournament, team: team),
        ],
      ]),
    );
  }

  /// Profiles whose gender and age fit the chosen team category; a profile without a gender stays,
  /// and the submit asks for it.
  List<Athlete> _fitting(Tournament? t, List<Athlete> members) => t == null || _category == null
      ? members
      : members.where((a) => t.fitsAge(_category!, a.birthYear) && t.fitsGender(_category!, a.gender)).toList();

  /// The birth year shown next to a profile's name.
  String _yearLabel(Tournament? t, Athlete a) => '${a.birthYear}';

  /// Team category: team number, members already in it, profiles to tick and people to type in.
  Widget _teamSection(AppState state, Tournament t, String clubId, List<Athlete> all) {
    final members = _fitting(t, all);
    final max = t.kindOf(_category!).maxPeople;
    final team = _team(state, t, clubId);
    final current = _teamOf(state, t, clubId, team);
    // People already in any team of this category cannot join a second one.
    final taken = {
      for (final r in state.registrations)
        if (r.tournamentId == t.id && r.clubId == clubId && !r.isCoach && r.category == _category) r.athleteId,
    };
    final q = foldVietnamese(_memberFilter.text.trim());
    final candidates = members
        .where((a) => !taken.contains(a.id))
        .where((a) => q.isEmpty || foldVietnamese(a.fullName).contains(q) || _teamPicked.contains(a.id))
        .toList();
    final chosen = _teamPicked.length + _newMembers.where((m) => !m.isBlank).length;
    final room = max - current.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FormRow(children: [
        _teamField(state, t, clubId),
        AppField(
          label: 'Thành viên',
          child: InputDecorator(
            decoration: appInputDecoration(),
            child: Text(
              current.isEmpty
                  ? 'Đội chưa có ai · đang chọn $chosen/$max'
                  : '${current.map((r) => r.fullName).join(', ')} · đang chọn thêm $chosen (còn $room chỗ)',
              style: chosen > room ? AppTextStyle.input.copyWith(color: UIColor.redText) : AppTextStyle.input,
            ),
          ),
        ),
      ]),
      const SizedBox(height: 16),
      Text('Chọn từ hồ sơ thành viên', style: AppTextStyle.label),
      const SizedBox(height: 8),
      if (members.length > 12) ...[
        AppTextField(
          controller: _memberFilter,
          hint: 'Tìm theo tên',
          prefixIcon: Icons.search_rounded,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
      ],
      if (candidates.isEmpty)
        Text(
          all.isEmpty
              ? 'Câu lạc bộ chưa có hồ sơ thành viên.'
              : (members.isEmpty ? 'Không có hồ sơ hợp giới tính, lứa tuổi của nội dung này.' : 'Không còn hồ sơ phù hợp.'),
          style: AppTextStyle.muted,
        )
      else
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: SingleChildScrollView(
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in candidates)
                FilterChip(
                  label: Text('${a.fullName} · ${_yearLabel(t, a)}', style: AppTextStyle.label),
                  selected: _teamPicked.contains(a.id),
                  selectedColor: UIColor.redSoft,
                  checkmarkColor: UIColor.red,
                  backgroundColor: UIColor.white,
                  side: const BorderSide(color: UIColor.fieldLine),
                  onSelected: (v) => setState(() => v ? _teamPicked.add(a.id!) : _teamPicked.remove(a.id)),
                ),
            ]),
          ),
        ),
      const SizedBox(height: 18),
      Text('Thêm người mới (chưa có hồ sơ)', style: AppTextStyle.label),
      for (final (i, m) in _newMembers.indexed)
        _NewMemberRow(
          key: ObjectKey(m),
          member: m,
          index: i,
          onChanged: () => setState(() {}),
          onRemove: () => setState(() {
            _newMembers.remove(m);
            m.dispose();
          }),
        ),
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerLeft,
        child: AppOutlineButton(
          label: 'Thêm người',
          icon: Icons.person_add_alt_outlined,
          compact: true,
          onPressed: _newMembers.length >= max ? null : () => setState(() => _newMembers.add(_NewMember())),
        ),
      ),
    ]);
  }
}

/// Public card of one tournament: competition photo with the name, decision, place and a
/// large registration deadline (categories are in the registration form and the regulation).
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
    final fallback = Image.asset(pickArt(kCoverArt, t.cardLayout.cover).asset, fit: BoxFit.cover);
    final cover = t.coverPath == null
        ? fallback
        : Image.network(state.publicImageUrl(t.coverPath!), fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: selected ? UIColor.red : UIColor.line, width: selected ? 1.5 : 1),
        boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 18, offset: Offset(0, 5))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 168,
          child: Stack(fit: StackFit.expand, children: [
            cover,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [UIColor.coverShadeTop, UIColor.coverShade],
                  stops: [0.25, 1],
                ),
              ),
            ),
            Positioned(top: 12, right: 12, child: DeadlinePill(t.registrationDeadline)),
            Positioned(
              left: 18,
              right: 18,
              bottom: 14,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  formatDateRange(t.startDate, t.days).toUpperCase(),
                  style: AppTextStyle.meta.copyWith(color: UIColor.white, letterSpacing: 0.6),
                ),
                const SizedBox(height: 5),
                Text(
                  t.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.h3.copyWith(color: UIColor.white, fontSize: 17, height: 1.3),
                ),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (t.decisionNo != null) line(Icons.gavel_rounded, 'Quyết định số ${t.decisionNo}'),
            if (t.location != null) line(Icons.place_outlined, t.location!),
            const SizedBox(height: 12),
            if (t.notYetOpen) ...[
              line(Icons.schedule_rounded, 'Mở đăng ký từ ${formatDateTime(t.registrationOpensAt!.toLocal())}'),
              const SizedBox(height: 8),
            ],
            DeadlineBox(t.registrationDeadline),
            if (t.description != null) ...[
              const SizedBox(height: 10),
              Text(t.description!, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppTextStyle.muted),
            ],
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
                    if (url != null) await openOrDownload(url, t.regulationName ?? 'dieu-le-giai.pdf');
                  },
                ),
              if (state.resultsOf(t.id).isNotEmpty || (!state.canSeeMedalTally(t) && !state.resultsArchived(t)))
                AppOutlineButton(label: 'Kết quả', icon: Icons.military_tech_outlined, onPressed: () => showResultsDialog(context, t)),
              if (state.isStaff && state.canExportCards(t.id))
                AppOutlineButton(label: 'Xuất thẻ', icon: Icons.badge_outlined, onPressed: () => showBulkCards(context, t)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Registration deadline in large type (orange while open, red once closed).
class DeadlineBox extends StatelessWidget {
  final DateTime? deadline;

  const DeadlineBox(this.deadline, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = deadline;
    final closed = d != null && DateTime.now().isAfter(d);
    final color = closed ? UIColor.redText : UIColor.deadlineText;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: closed ? UIColor.redSoft : UIColor.deadlineBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: closed ? UIColor.redLine : UIColor.deadlineLine),
      ),
      child: Row(children: [
        Icon(closed ? Icons.lock_clock_outlined : Icons.timer_outlined, size: 28, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              d == null ? 'HẠN ĐĂNG KÝ' : (closed ? 'ĐÃ HẾT HẠN ĐĂNG KÝ' : 'HẠN CHÓT ĐĂNG KÝ'),
              style: AppTextStyle.eyebrow.copyWith(color: color),
            ),
            const SizedBox(height: 2),
            Text(
              d == null ? 'Chưa công bố' : formatDateTime(d),
              style: AppTextStyle.statText.copyWith(color: color, fontSize: 20),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Export the club's lists for this tournament and send the signed copy back to the federation.
class _SignedListPanel extends StatelessWidget {
  final Tournament tournament;

  const _SignedListPanel({required this.tournament});

  /// The unit's list on the organisers' form. Only the head, from their own account and for the club they
  /// work on, may put their signature on it and send it from here.
  Future<void> _openEntryList(BuildContext context, String clubId) async {
    final state = AppScope.read(context);
    final t = tournament;
    final list = tournamentEntryList(state, t, clubId);
    if (list.entries == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đơn vị chưa đăng ký vận động viên nào cho giải này.')));
      return;
    }
    final head = state.isClub && state.isClubHead && state.activeClubId == clubId && !state.isGuestClub(clubId);
    Uint8List? signature;
    if (head) {
      try {
        signature = await state.repo.mySignature();
      } catch (_) {
        // without it the list is still made, to be signed by hand
      }
    }
    if (!context.mounted) return;
    final fileName = exportFileName(['danh sach dang ky thi dau', t.name, state.unitName(t.id, clubId)]);
    final messenger = ScaffoldMessenger.of(context);
    await showEntryListPreview(
      context,
      list: list,
      fileName: fileName,
      signed: signature == null ? null : tournamentEntryList(state, t, clubId, signature: signature),
      noSignature: head && signature == null,
      send: signature == null
          ? null
          : (pdf) async {
              await state.sendDocument(
                ClubDocument(
                  clubId: clubId,
                  toFederation: true,
                  kind: DocumentKind.tournamentList,
                  tournamentId: t.id,
                  title: 'Danh sách đăng ký thi đấu (bản tự tạo, chữ ký điện tử, ${list.athletes} VĐV) – ${t.name}',
                  fileName: '',
                ),
                PickedFile(pdf, '$fileName.pdf', kPdfMime),
              );
              messenger.showSnackBar(SnackBar(content: Text('Đã gửi danh sách ${list.athletes} vận động viên có chữ ký cho ban tổ chức.')));
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubId = state.activeClubId;
    final docs = state.documents
        .where((d) => d.kind == DocumentKind.tournamentList && d.tournamentId == tournament.id && (clubId == null || d.clubId == clubId))
        .toList();
    final club = clubId == null ? null : state.unitName(tournament.id, clubId);
    Widget exportRow(String label, ExportTable Function() table, String file) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(width: 230, child: Text(label, style: AppTextStyle.label)),
            ExportButtons(table: table, fileName: exportFileName([file, tournament.name, ?club])),
          ]),
        );
    // a tab of the registration panel
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Danh sách có chữ ký HLV',
          note: state.isClub
              ? 'Tạo danh sách theo mẫu (Trưởng CLB chèn chữ ký và gửi thẳng), hoặc xuất danh sách, in, ký tên, chụp và gửi lại cho ban tổ chức.'
              : 'Bản danh sách các câu lạc bộ đã ký và gửi cho giải này.',
        ),
        // the organisers' form, made from the unit's entries: the head signs it with their picture and sends
        // it from here; anyone else downloads it, prints it and signs by hand
        if (clubId != null)
          Container(
            key: const ValueKey('entry-list'),
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: UIColor.surfaceSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: UIColor.line),
            ),
            child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Danh sách đăng ký thi đấu (theo mẫu của giải)', style: AppTextStyle.bodyStrong),
                  const SizedBox(height: 4),
                  Text(
                    state.isClubHead && state.activeClubId == clubId
                        ? 'Web tự điền theo danh sách đã đăng ký. Bật "Chèn chữ ký của tôi" rồi gửi thẳng cho ban tổ chức.'
                        : 'Web tự điền theo danh sách đã đăng ký. Tải về, in, ký tay rồi gửi bản chụp bằng "Gửi danh sách đã ký".',
                    style: AppTextStyle.small,
                  ),
                ]),
              ),
              AppButton(
                key: const ValueKey('entry-list-open'),
                label: 'Tạo danh sách',
                icon: Icons.description_outlined,
                onPressed: () => _openEntryList(context, clubId),
              ),
            ]),
          ),
        exportRow(
          tournament.hasFees && state.canSeeTournamentFees(tournament.id) ? 'Vận động viên (kèm lệ phí)' : 'Vận động viên',
          () => tournamentExport(state, tournament, clubId: clubId),
          'danh sach vdv',
        ),
        exportRow('Cán bộ đơn vị', () => tournamentOfficialsExport(state, tournament, clubId: clubId), 'danh sach can bo'),
        if (state.isStaff && tournament.hasFees && state.canConfirmFeesOf(tournament.id))
          exportRow('Tổng hợp lệ phí các đơn vị', () => tournamentFeeSummaryExport(state, tournament), 'tong hop le phi'),
        const SizedBox(height: 16),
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
      ]);
  }
}

/// Fees of the active club (or of every club for staff) and whether they were confirmed.
class _FeeSummary extends StatelessWidget {
  final Tournament tournament;

  const _FeeSummary({required this.tournament});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = tournament;
    final fees = TournamentFees.compute(t, state.registrations);
    final clubId = state.activeClubId;
    final String text;
    final bool ok;
    FeePayment? payment;
    if (clubId != null) {
      final c = fees.of(clubId);
      final paid = state.feeConfirmed(FeeKind.tournament, t.id, clubId);
      final due = FeePayment.tournament(state, t, clubId, c.total);
      if (due.amount > 0) payment = due;
      ok = paid && due.amount == 0;
      final parts = [
        if (c.individualFirst > 0) '${c.individualFirst} cá nhân nội dung 1',
        if (c.individualFurther > 0) '${c.individualFurther} cá nhân nội dung 2 trở đi',
        if (c.teams4 > 0) '${c.teams4} đội 4 người',
        if (c.teams7 > 0) '${c.teams7} đội 7 người',
        if (c.lateTotal > 0) '${c.lateAthletes} VĐV đăng ký muộn ${formatVnd(c.lateTotal)}',
      ];
      text = 'Lệ phí thi đấu của đơn vị: ${formatVnd(c.total)}'
          '${parts.isEmpty ? '' : ' (${parts.join(', ')})'}. '
          '${paid && !ok ? 'Đã xác nhận trước đó, còn thiếu ${formatVnd(due.amount)} do đăng ký thêm.' : ok ? 'Ban tổ chức đã xác nhận nộp đủ: mã QR trên thẻ đã hợp lệ.' : 'Chưa được xác nhận nộp đủ: mã QR trên thẻ chỉ hợp lệ sau khi thư ký giải xác nhận.'}';
    } else {
      final clubs = fees.byClub.keys.toList();
      final done = clubs.where((c) => state.feeConfirmed(FeeKind.tournament, t.id, c)).length;
      ok = clubs.isNotEmpty && done == clubs.length;
      text = 'Tổng lệ phí các đơn vị: ${formatVnd(fees.total)} · đã xác nhận $done/${clubs.length} đơn vị.';
    }
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: ok ? UIColor.successSoft : UIColor.deadlineBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ok ? UIColor.line : UIColor.deadlineLine),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(ok ? Icons.verified_outlined : Icons.payments_outlined, size: 20, color: ok ? UIColor.success : UIColor.deadlineText),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: AppTextStyle.body.copyWith(color: ok ? UIColor.success : UIColor.deadlineText)),
            if (payment case final p?) ...[
              const SizedBox(height: 8),
              AppOutlineButton(
                key: const ValueKey('tournament-fee-qr'),
                label: 'Mã QR chuyển khoản',
                icon: Icons.qr_code_2_rounded,
                compact: true,
                onPressed: () => showFeeQrDialog(context, p),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// Registrations of the active club, grouped per person, under two small tabs: the athletes, or
/// the club's officials.
class _RegisteredList extends StatefulWidget {
  final Tournament? tournament;
  final ValueChanged<Registration>? onEdit;
  final ValueChanged<Registration>? onDelete;

  /// Opens on the officials (the form was entering one).
  final bool officialsFirst;

  const _RegisteredList({required this.tournament, this.onEdit, this.onDelete, this.officialsFirst = false});

  @override
  State<_RegisteredList> createState() => _RegisteredListState();
}

class _RegisteredListState extends State<_RegisteredList> {
  late bool _officials = widget.officialsFirst;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = widget.tournament;
    final onEdit = widget.onEdit, onDelete = widget.onDelete;
    final regs = state.visibleRegistrations.where((r) => t == null || r.tournamentId == t.id).toList();
    if (regs.isEmpty) {
      return const AppEmptyState(
        key: ValueKey('registered-none'),
        icon: Icons.groups_outlined,
        title: 'Chưa có lượt đăng ký nào cho giải này',
        message: 'Người được đăng ký ở thẻ "Đăng ký" hoặc bằng "Đăng ký theo bảng" sẽ hiện ở đây.',
      );
    }
    // Fees: the club's own, or masters and the thư ký giải.
    final fees = t != null && t.hasFees && state.canSeeTournamentFees(t.id) ? TournamentFees.compute(t, state.registrations) : null;
    int byName(List<Registration> a, List<Registration> b) {
      final k = compareVi(state.unitName(a.first.tournamentId, a.first.clubId), state.unitName(b.first.tournamentId, b.first.clubId));
      return k != 0 ? k : compareVi(a.first.fullName, b.first.fullName);
    }

    final groups = groupCards(regs);
    final athletes = groups.where((g) => !g.first.isCoach).toList()..sort(byName);
    final officials = groups.where((g) => g.first.isCoach).toList()..sort(byName);
    final shown = _officials ? officials : athletes;
    final phone = isPhone(context);
    // a tab of the registration panel
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Danh sách đã đăng ký', style: AppTextStyle.h2),
          if (t != null)
            AppOutlineButton(
              label: 'Xem / tải tất cả thẻ',
              icon: Icons.badge_outlined,
              compact: true,
              onPressed: () => showBulkCards(context, t, clubId: state.activeClubId),
            ),
        ]),
        if (t != null && fees != null) _FeeSummary(tournament: t),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            key: const ValueKey('registered-view'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: false,
                icon: phone ? null : const Icon(Icons.sports_martial_arts_rounded, size: 16),
                label: Text('Vận động viên (${athletes.length})', key: const ValueKey('registered-view:athletes'), style: AppTextStyle.label),
              ),
              ButtonSegment(
                value: true,
                icon: phone ? null : const Icon(Icons.badge_outlined, size: 16),
                label: Text('Cán bộ đơn vị (${officials.length})', key: const ValueKey('registered-view:officials'), style: AppTextStyle.label),
              ),
            ],
            selected: {_officials},
            onSelectionChanged: (v) => setState(() => _officials = v.first),
          ),
        ),
        if (_officials)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Trưởng đoàn, huấn luyện viên, săn sóc viên.', style: AppTextStyle.small),
          ),
        const SizedBox(height: 4),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(_officials ? 'Chưa đăng ký cán bộ đơn vị.' : 'Chưa đăng ký vận động viên.', style: AppTextStyle.muted),
          ),
        for (final g in shown) _PersonRow(group: g, fees: fees, onEdit: onEdit, onDelete: onDelete),
      ]);
  }
}

class _PersonRow extends StatelessWidget {
  final List<Registration> group;
  final TournamentFees? fees;
  final ValueChanged<Registration>? onEdit;
  final ValueChanged<Registration>? onDelete;

  const _PersonRow({required this.group, this.fees, this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final first = group.first;
    final photo = group.map((r) => r.portraitPath).whereType<String>().firstOrNull ?? state.athleteById(first.athleteId)?.portraitPath;
    final t = state.tournamentById(first.tournamentId);
    final tournament = t?.name ?? 'Giải đấu đã xóa';
    final showFee = !first.isCoach && (t?.hasFees ?? false) && fees != null;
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
              if (first.isCoach) AppPill(officialRole(group), red: true),
              AppOutlineButton(
                label: first.isCoach ? 'Thẻ cán bộ' : 'Thẻ VĐV',
                icon: Icons.badge_outlined,
                compact: true,
                onPressed: () => showAthleteCard(context, group),
              ),
            ]),
            const SizedBox(height: 4),
            Text('${first.birthYear} · ${first.gender} · ${state.unitName(first.tournamentId, first.clubId)} · $tournament', style: AppTextStyle.small),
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
                        r.isCoach
                            ? 'Chức danh: ${r.category}'
                            : '${t?.categoryLabel(r.category) ?? r.category}${(t?.isTeam(r.category) ?? false) ? ' · Đội ${r.teamNo ?? 1}' : ''}',
                        style: AppTextStyle.bodyStrong.copyWith(fontSize: 12),
                      ),
                      Text(
                        [
                          'Đăng ký ${formatDate(r.createdAt?.toLocal())}',
                          if (showFee) 'Lệ phí: ${formatVnd(fees!.amountOf(r))}',
                        ].join(' · '),
                        style: AppTextStyle.small,
                      ),
                      if (r.isLate)
                        Text('Đăng ký muộn', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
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

/// A person typed in by hand for a team category.
class _NewMember {
  final name = TextEditingController();
  final year = TextEditingController();
  String? gender;
  PickedImage? photo;

  bool get isBlank => name.text.trim().isEmpty && year.text.trim().isEmpty && photo == null;

  void dispose() {
    name.dispose();
    year.dispose();
  }
}

class _NewMemberRow extends StatelessWidget {
  final _NewMember member;
  final int index;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  const _NewMemberRow({super.key, required this.member, required this.index, required this.onChanged, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final photo = member.photo;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: UIColor.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UIColor.line),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () async {
            final img = await pickImageFile(context, kind: PictureKind.portrait);
            if (img == null) return;
            member.photo = img;
            onChanged();
          },
          child: photo == null
              ? const AppImagePlaceholder(width: 54, height: 72, text: '+ Ảnh\n3×4')
              : ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.memory(photo.bytes, width: 54, height: 72, fit: BoxFit.cover),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FormRow(children: [
            AppTextField(label: 'Họ và tên (người ${index + 1})', controller: member.name, maxLength: 120),
            AppTextField(label: 'Năm sinh', controller: member.year, maxLength: 4, keyboardType: TextInputType.number),
            AppDropdown<String>(
              label: 'Giới tính',
              value: member.gender,
              hint: 'Chọn',
              items: [for (final g in kGenders) (g, g)],
              onChanged: (v) {
                member.gender = v;
                onChanged();
              },
            ),
          ]),
        ),
        AppIconButton(icon: Icons.close_rounded, tooltip: 'Bỏ dòng này', onPressed: onRemove),
      ]),
    );
  }
}
