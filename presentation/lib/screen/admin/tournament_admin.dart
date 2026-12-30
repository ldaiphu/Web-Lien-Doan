import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/screen/admin/admin_events.dart' show LockButton;
import 'package:presentation/screen/admin/brackets_dialog.dart';
import 'package:presentation/screen/admin/category_import_dialog.dart';
import 'package:presentation/screen/admin/quick_categories_dialog.dart';
import 'package:presentation/screen/admin/guest_files_dialog.dart';
import 'package:presentation/screen/admin/referees_dialog.dart';
import 'package:presentation/screen/admin/schedule_dialog.dart';
import 'package:presentation/screen/admin/card_layout_dialog.dart';
import 'package:presentation/screen/admin/set_results_import.dart';
import 'package:presentation/screen/admin/tournament_overview.dart' show showTournamentExportsDialog;
import 'package:presentation/screen/tournaments/athlete_card_dialog.dart';
import 'package:presentation/screen/tournaments/certificate_print.dart';
import 'package:presentation/screen/tournaments/results_widgets.dart';
import 'package:presentation/screen/admin/tournament_decisions_dialog.dart';
import 'package:presentation/screen/admin/tournament_report_dialog.dart';
import 'package:presentation/screen/tournaments/tournament_requests.dart' show TournamentRequestsAdmin;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/default_art.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/utils/pdf_text.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/default_art_picker.dart';
import 'package:presentation/widgets/fee_payment.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:presentation/widgets/step_chip.dart';
import 'package:ui_kit/ui_kit.dart';

const String _regulationAccept = '.pdf,.doc,.docx';
const String _imageAccept = '.png,.jpg,.jpeg,.webp';
const int _maxFileBytes = 10 * 1024 * 1024;

/// Same tournament with another registration deadline (everything else kept).
Tournament withDeadline(Tournament t, DateTime? deadline) =>
    t.copyWith(registrationDeadline: deadline, clearDeadline: deadline == null);

// ------------------------------------------------------------------ age group picker

bool _sameAge(AgeGroup a, AgeGroup b) => a.name == b.name && a.minAge == b.minAge && a.maxAge == b.maxAge;

/// "Lứa tuổi" dropdown: none, the presets, or a custom range typed in a small dialog.
class AgeGroupDropdown extends StatelessWidget {
  final String? label;
  final AgeGroup? value;
  final ValueChanged<AgeGroup?> onChanged;

  const AgeGroupDropdown({super.key, this.label = 'Lứa tuổi', required this.value, required this.onChanged});

  static const _none = 'none';
  static const _custom = 'custom';
  static const _current = 'current';

  @override
  Widget build(BuildContext context) {
    final v = value;
    final preset = v == null ? -1 : kAgeGroupPresets.indexWhere((p) => _sameAge(p, v));
    final key = v == null ? _none : (preset >= 0 ? 'p$preset' : _current);
    return AppDropdown<String>(
      label: label,
      value: key,
      items: [
        (_none, 'Mọi lứa tuổi'),
        for (final (i, p) in kAgeGroupPresets.indexed) ('p$i', p.label),
        if (key == _current) (_current, v!.label),
        (_custom, 'Tùy chỉnh lứa tuổi…'),
      ],
      onChanged: (k) async {
        if (k == null || k == key) return;
        if (k == _none) return onChanged(null);
        if (k == _custom) {
          final custom = await showCustomAgeDialog(context, v);
          if (custom != null) onChanged(custom);
          return;
        }
        if (k.startsWith('p')) onChanged(kAgeGroupPresets[int.parse(k.substring(1))]);
      },
    );
  }
}

/// Name plus minimum / maximum age (each optional).
Future<AgeGroup?> showCustomAgeDialog(BuildContext context, AgeGroup? initial) async {
  final name = TextEditingController(text: initial?.name);
  final min = TextEditingController(text: initial?.minAge?.toString());
  final max = TextEditingController(text: initial?.maxAge?.toString());
  final form = GlobalKey<FormState>();
  String? age(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    final n = int.tryParse(t);
    return (n == null || n < 3 || n > 99) ? '3–99' : null;
  }

  final result = await showDialog<AgeGroup>(
    context: context,
    builder: (ctx) => AppDialog(
      title: 'Lứa tuổi tùy chỉnh',
      subtitle: 'Tuổi tính theo năm sinh trong năm thi đấu.',
      maxWidth: 480,
      body: Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(label: 'Tên lứa tuổi', controller: name, maxLength: 60, hint: 'VD: U14'),
          const SizedBox(height: 14),
          FormRow(children: [
            AppTextField(label: 'Từ tuổi', controller: min, maxLength: 2, keyboardType: TextInputType.number, validator: age),
            AppTextField(label: 'Đến tuổi', controller: max, maxLength: 2, keyboardType: TextInputType.number, validator: age),
          ]),
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(ctx).pop()),
        AppButton(
          label: 'Chọn',
          onPressed: () {
            if (!form.currentState!.validate()) return;
            final lo = int.tryParse(min.text.trim()), hi = int.tryParse(max.text.trim());
            if (lo != null && hi != null && lo > hi) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('"Từ tuổi" phải nhỏ hơn "Đến tuổi".')));
              return;
            }
            Navigator.of(ctx).pop(AgeGroup(name.text.trim(), minAge: lo, maxAge: hi));
          },
        ),
      ],
    ),
  );
  name.dispose();
  min.dispose();
  max.dispose();
  return result;
}

// ------------------------------------------------------------------ tournaments

/// The tab's list of tournaments. Masters and the thư ký giải create them, and whoever manages one
/// edits it, in [TournamentFormDialog].
class TournamentsAdmin extends StatefulWidget {
  const TournamentsAdmin({super.key});

  @override
  State<TournamentsAdmin> createState() => _TournamentsAdminState();
}

class _TournamentsAdminState extends State<TournamentsAdmin> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open([Tournament? t]) => showDialog<void>(
        context: context,
        // typed details stay until the form is closed on purpose
        barrierDismissible: false,
        builder: (_) => TournamentFormDialog(tournament: t),
      );

  Future<void> _delete(Tournament t) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa giải đấu',
      message: 'Xóa ${t.name}? Các đăng ký đã lưu vẫn còn và hiển thị với nhãn "Giải đấu đã xóa".',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteTournament(t.id!), success: 'Đã xóa giải đấu.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // Masters and an unbound thư ký giải see every tournament; a bound one theirs; other staff
    // the tournaments they were granted. The office sees every one, for its fees.
    final all = state.tournaments.where((t) => state.canViewTournament(t.id) || state.canConfirmFeesOf(t.id)).toList();
    final list = all.where((t) => searchMatches(t.name, _search.text)).toList();
    final create = state.canCreateTournaments;
    final requests = state.canViewTournamentRequests && (state.tournamentRequests.isNotEmpty || state.canViewDecisionBook);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (requests) ...[const TournamentRequestsAdmin(), const SizedBox(height: 16)],
      if (state.sentReports.isNotEmpty) ...[const TournamentReportsPanel(), const SizedBox(height: 16)],
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(
            title: 'Giải đấu',
            note: create
                ? '"Tạo giải đấu" mở biểu mẫu theo từng bước: thông tin giải, nội dung thi đấu, lệ phí, ảnh và phôi thẻ, rồi xem '
                    'lại trước khi lưu. "Chỉnh sửa" trên mỗi giải mở lại biểu mẫu đó.'
                : state.canManageTournaments
                    ? 'Tài khoản thư ký giải được giao một giải: toàn quyền với giải này, kể cả lệ phí và cấp quyền cho tài khoản '
                        'khác; tài khoản tự xóa 7 ngày sau khi giải kết thúc.'
                    : state.canConfirmExamFees
                        ? 'Văn phòng Liên đoàn kiểm soát lệ phí của các giải do Liên đoàn tổ chức: bấm "Lệ phí" để nhập tài khoản nhận '
                            'tiền, đối chiếu và xác nhận từng đơn vị. Mức lệ phí do admin Liên đoàn và thư ký giải đặt. Việc khác của giải '
                            '(danh sách, thẻ, kết quả) cần được cấp quyền.'
                    : 'Các giải admin Liên đoàn hoặc thư ký giải đã cấp quyền cho bạn. "Chỉ xem": danh sách đăng ký, thẻ và kết quả, tải về '
                        'Excel / Word / PDF. "Xem và sửa": thêm chỉnh sửa giải, đăng ký và kết quả. Lệ phí do admin Liên đoàn và thư ký giải quản lý.',
          ),
          if (create || all.length > 3 || state.canViewReferees) ...[
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                if (all.length > 3)
                  SizedBox(
                    width: 320,
                    child: AppTextField(
                      controller: _search,
                      hint: 'Tìm giải đấu',
                      prefixIcon: Icons.search_rounded,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  if (state.canViewReferees)
                    AppOutlineButton(
                      key: const ValueKey('referees-open'),
                      label: 'Danh sách trọng tài (${state.referees.length})',
                      icon: Icons.sports_rounded,
                      onPressed: () => showRefereesDialog(context),
                    ),
                  if (create)
                    AppButton(
                      key: const ValueKey('tournament-create'),
                      label: 'Tạo giải đấu',
                      icon: Icons.add_rounded,
                      onPressed: () => _open(),
                    ),
                ]),
              ],
            ),
          ],
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(all.isEmpty ? 'Chưa có giải đấu.' : 'Không có giải đấu phù hợp.', style: AppTextStyle.muted),
            )
          else
            for (final t in list)
              _TournamentRow(
                tournament: t,
                onEdit: state.canManageTournament(t.id) ? () => _open(t) : null,
                onDelete: () => _delete(t),
              ),
        ]),
      ),
    ]);
  }
}

/// The steps of [TournamentFormDialog]; every step can be opened at any time.
enum _TStep {
  info('Thông tin giải'),
  categories('Nội dung thi đấu'),
  fees('Lệ phí & chứng nhận'),
  media('Ảnh & phôi thẻ'),
  review('Xem lại & lưu');

  const _TStep(this.label);
  final String label;
}

/// Creates a tournament, or edits [tournament], in steps. A new tournament is saved from the last
/// step; an edit can be saved from any step. Closing with unsaved changes asks first.
class TournamentFormDialog extends StatefulWidget {
  final Tournament? tournament;

  /// A club's approved request the new tournament is made from: its name, dates, place and the
  /// decision's number fill the form, and the request is linked to the tournament once saved.
  final TournamentRequest? request;
  final String? requestDecision;

  const TournamentFormDialog({super.key, this.tournament, this.request, this.requestDecision});

  @override
  State<TournamentFormDialog> createState() => _TournamentFormDialogState();
}

class _TournamentFormDialogState extends State<TournamentFormDialog> {
  final _name = TextEditingController();
  final _date = TextEditingController();
  final _days = TextEditingController(text: '1');
  final _category = TextEditingController();
  final _location = TextEditingController();
  final _decision = TextEditingController();
  final _deadline = TextEditingController();
  final _description = TextEditingController();
  final _fee1 = TextEditingController();
  final _fee2 = TextEditingController();
  final _feeTeam4 = TextEditingController();
  final _feeTeam7 = TextEditingController();
  final _signerName = TextEditingController();
  final _signerTitle = TextEditingController();
  final _opens = TextEditingController();
  final _issuer = TextEditingController();
  final _feeLate = TextEditingController();
  CardLayout _layout = CardLayout.standard;
  AgeGroup? _newAge;
  CategoryKind _newKind = CategoryKind.individual;
  String? _newGender;
  List<String> _categories = [];
  Map<String, AgeGroup> _ages = {};
  Map<String, CategoryKind> _kinds = {};
  Map<String, String> _genders = {};
  bool _allowAgeUp = true;
  bool _drawsInSet = true;

  /// Saved category name → its current name, for renames of existing categories.
  Map<String, String> _renames = {};
  PickedFile? _regulation;
  bool _clearRegulation = false;

  /// "Giải đã có điều lệ và quyết định": the text of the papers read so far, the decision's file
  /// name, and what the last reading filled in.
  String? _regulationText;
  String? _decisionText;
  String? _decisionFileName;
  String? _docsNote;
  bool _docsReading = false;
  PickedImage? _athleteCard;
  PickedImage? _coachCard;
  bool _clearAthleteCard = false;
  bool _clearCoachCard = false;
  PickedImage? _cover;
  bool _clearCover = false;
  PickedImage? _logo;
  bool _clearLogo = false;
  bool _saving = false;
  final _categoryScroll = ScrollController();
  final _top = GlobalKey();
  _TStep _step = _TStep.info;

  /// Steps opened so far: a step with nothing required shows its tick only once it was seen.
  final Set<_TStep> _seen = {_TStep.info};
  String? _error;

  /// Something other than the text fields changed (categories, files, switches).
  bool _touched = false;
  late final List<String> _initialTexts;

  Tournament? get _old => widget.tournament;

  /// The text fields that belong to the tournament ([_category] only names the next category).
  List<TextEditingController> get _fields => [
        _name, _date, _days, _location, _decision, _deadline, _description, //
        _fee1, _fee2, _feeTeam4, _feeTeam7, _signerName, _signerTitle, _opens, _issuer, _feeLate,
      ];

  bool get _dirty => _touched || [for (final c in _fields) c.text].join('\u0000') != _initialTexts.join('\u0000');

  @override
  void initState() {
    super.initState();
    final t = _old;
    if (t != null) {
      _name.text = t.name;
      _date.text = formatDate(t.startDate);
      _days.text = '${t.days}';
      _location.text = t.location ?? '';
      _decision.text = t.decisionNo ?? '';
      _description.text = t.description ?? '';
      _deadline.text = t.registrationDeadline == null ? '' : formatDate(t.registrationDeadline!.toLocal());
      String money(int? v) => v == null ? '' : groupThousands(v);
      _fee1.text = money(t.feeIndividual1);
      _fee2.text = money(t.feeIndividual2);
      _feeTeam4.text = money(t.feeTeam4);
      _feeTeam7.text = money(t.feeTeam7);
      _signerName.text = t.signerName ?? '';
      _signerTitle.text = t.signerTitle ?? '';
      _opens.text = t.registrationOpensAt == null ? '' : formatDate(t.registrationOpensAt!.toLocal());
      _issuer.text = t.certificateIssuer ?? '';
      _feeLate.text = money(t.feeLate);
      _layout = t.cardLayout;
      _categories = [...t.categories];
      _ages = {...t.categoryAges};
      _kinds = {...t.categoryKinds};
      _genders = {...t.categoryGenders};
      _allowAgeUp = t.allowAgeUp;
      _drawsInSet = t.drawsInSet;
      _renames = {for (final c in t.categories) c: c};
    } else if (widget.request case final r?) {
      _name.text = r.name;
      _date.text = formatDate(r.startDate);
      _days.text = '${r.days}';
      _location.text = [r.location.trim(), r.commune.trim()].where((x) => x.isNotEmpty).join(', ');
      _decision.text = widget.requestDecision ?? '';
    }
    _initialTexts = [for (final c in _fields) c.text];
    // the step chips and the review follow what is typed
    for (final c in _fields) {
      c.addListener(_typed);
    }
  }

  void _typed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [..._fields, _category]) {
      c.dispose();
    }
    _categoryScroll.dispose();
    super.dispose();
  }

  /// A change other than typing.
  void _change(VoidCallback f) => setState(() {
        f();
        _touched = true;
      });

  // ------------------------------------------------------------------ checks

  int? get _dayCount {
    final d = int.tryParse(_days.text.trim());
    return d == null || d < 1 || d > 365 ? null : d;
  }

  List<(String, int?)> get _feeValues => [
        for (final c in [_fee1, _fee2, _feeTeam4, _feeTeam7, _feeLate]) (c.text.trim(), parseVnd(c.text)),
      ];

  bool get _registrationDatesOk {
    final opens = parseDate(_opens.text), deadline = parseDate(_deadline.text);
    if (_opens.text.trim().isNotEmpty && opens == null) return false;
    if (_deadline.text.trim().isNotEmpty && deadline == null) return false;
    return opens == null || deadline == null || !opens.isAfter(deadline);
  }

  /// What must be right before saving: label, ok, the step that holds it.
  List<(String, bool, _TStep)> _checks(bool feesShown) => [
        ('Tên giải đấu', _name.text.trim().isNotEmpty, _TStep.info),
        ('Ngày bắt đầu thi đấu', parseDate(_date.text) != null, _TStep.info),
        ('Số ngày thi đấu (1–365)', _dayCount != null, _TStep.info),
        ('Ngày đăng ký (dd/mm/yyyy, bắt đầu trước hạn)', _registrationDatesOk, _TStep.info),
        ('Ít nhất một nội dung thi đấu', _categories.isNotEmpty, _TStep.categories),
        if (feesShown)
          (
            'Lệ phí chỉ gồm chữ số, tối đa 1 tỷ đồng',
            !_feeValues.any((f) => f.$1.isNotEmpty && (f.$2 == null || f.$2! > 1000000000)),
            _TStep.fees,
          ),
      ];

  // ------------------------------------------------------------------ navigation

  void _go(_TStep step, {String? error}) {
    setState(() {
      _step = step;
      _seen.add(step);
      _error = error;
    });
    _toTop();
  }

  /// Scrolls the form to its top, where the steps and the error are, also when the buttons were far down.
  void _toTop() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final top = _top.currentContext;
        if (top == null || !top.mounted) return;
        final position = Scrollable.maybeOf(top)?.position;
        if (position != null && position.pixels > 0) position.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      });

  void _next(bool feesShown) {
    final missing = [for (final c in _checks(feesShown)) if (c.$3 == _step && !c.$2) c.$1];
    if (missing.isNotEmpty) {
      setState(() => _error = 'Còn thiếu hoặc chưa đúng: ${missing.join('; ')}.');
      _toTop();
      return;
    }
    _go(_TStep.values[_step.index + 1]);
  }

  Future<void> _close() async {
    if (_saving) return;
    if (_dirty) {
      final ok = await confirmDialog(
        context,
        title: 'Bỏ các thay đổi?',
        message: _old == null
            ? 'Giải đấu chưa được tạo: các thông tin vừa nhập sẽ mất.'
            : 'Các thay đổi của ${_old!.name} chưa được lưu sẽ mất.',
        confirmLabel: 'Bỏ thay đổi',
      );
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  // ------------------------------------------------------------------ categories and files

  void _addCategory() {
    final c = _category.text.trim();
    if (c.isEmpty) return;
    if (_categories.contains(c)) {
      setState(() => _error = 'Nội dung "$c" đã có.');
      return;
    }
    _change(() {
      _error = null;
      _categories = [..._categories, c];
      if (_newAge != null) _ages[c] = _newAge!;
      if (_newKind.isTeam) _kinds[c] = _newKind;
      if (_newGender != null) _genders[c] = _newGender!;
    });
    _category.clear();
  }

  /// "Lấy nội dung từ điều lệ": adds the categories ticked in the dialog, with their settings.
  Future<void> _importCategories() async {
    final picked = await showCategoryImportDialog(
      context,
      categories: _categories,
      ages: _ages,
      kinds: _kinds,
      genders: _genders,
      regulation: _regulation,
    );
    _addCategories(picked, 'từ điều lệ');
  }

  /// "Tạo nhanh nội dung": the same, made from age groups, kinds and weight classes.
  Future<void> _quickCategories() async {
    final picked = await showQuickCategoriesDialog(context, categories: _categories, ages: _ages, kinds: _kinds, genders: _genders);
    _addCategories(picked, 'thi đấu');
  }

  void _addCategories(List<ImportedCategory>? picked, String what) {
    if (picked == null || picked.isEmpty || !mounted) return;
    var added = 0;
    _change(() {
      _error = null;
      for (final c in picked) {
        if (_categories.contains(c.name)) continue;
        _categories = [..._categories, c.name];
        if (c.age != null) _ages[c.name] = c.age!;
        if (c.kind.isTeam) _kinds[c.name] = c.kind;
        if (c.gender != null) _genders[c.name] = c.gender!;
        added++;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã thêm $added nội dung $what.')));
  }

  Future<void> _editCategory(String c) async {
    final result = await showDialog<(String, AgeGroup?, CategoryKind, String?)>(
      context: context,
      builder: (_) => _CategoryDialog(
        name: c,
        age: _ages[c],
        kind: _kinds[c] ?? CategoryKind.individual,
        gender: _genders[c],
        taken: _categories.where((x) => x != c).toSet(),
      ),
    );
    if (result == null || !mounted) return;
    final (name, age, kind, gender) = result;
    _change(() {
      _categories = [for (final x in _categories) x == c ? name : x];
      _ages.remove(c);
      if (age != null) _ages[name] = age;
      _kinds.remove(c);
      if (kind.isTeam) _kinds[name] = kind;
      _genders.remove(c);
      if (gender != null) _genders[name] = gender;
      for (final e in _renames.entries.toList()) {
        if (e.value == c) _renames[e.key] = name;
      }
    });
  }

  void _removeCategory(String c) => _change(() {
        _categories = _categories.where((x) => x != c).toList();
        _ages.remove(c);
        _kinds.remove(c);
        _genders.remove(c);
        _renames.removeWhere((_, v) => v == c);
      });

  /// Reads the regulation ([regulation]) or the decision and fills in what the papers say. The
  /// regulation also becomes the tournament's regulation file, and its categories are added.
  Future<void> _readPaper({required bool regulation}) async {
    final f = await pickFile(accept: '.pdf,.docx');
    if (f == null || !mounted) return;
    if (f.bytes.length > _maxFileBytes) {
      setState(() => _docsNote = 'Tệp quá lớn (tối đa 10 MB).');
      return;
    }
    setState(() => _docsReading = true);
    String? text;
    try {
      text = f.name.toLowerCase().endsWith('.docx') ? docxText(f.bytes) : await pdfText(f.bytes);
    } catch (_) {
      text = null;
    }
    if (!mounted) return;
    final empty = text == null || text.trim().isEmpty;
    final owns = AppScope.read(context).ownsTournament(_old?.id);
    final before = _categories.length;
    _change(() {
      _docsReading = false;
      _error = null;
      if (regulation) {
        _regulation = f;
        _clearRegulation = false;
        if (!empty) _regulationText = text;
      } else {
        _decisionFileName = f.name;
        if (!empty) _decisionText = text;
      }
      if (empty) {
        _docsNote = '${regulation ? 'Điều lệ' : 'Quyết định'} này là bản scan (ảnh chụp), không có chữ để đọc: nhập các ô bằng tay.'
            '${regulation ? ' File vẫn được lưu làm điều lệ của giải.' : ''}';
        return;
      }
      final i = readTournamentDocs(regulation: _regulationText, decision: _decisionText);
      String money(int v) => groupThousands(v);
      final filled = <String>[];
      void fill(TextEditingController c, String? v, String label) {
        if (v == null || v.isEmpty) return;
        c.text = v;
        filled.add(label);
      }

      fill(_name, i.name, 'tên giải');
      fill(_decision, i.decisionNo, 'số quyết định');
      fill(_date, i.startDate == null ? null : formatDate(i.startDate!), 'ngày thi đấu');
      fill(_days, i.days?.toString(), 'số ngày');
      fill(_location, i.location, 'địa điểm');
      fill(_deadline, i.registrationDeadline == null ? null : formatDate(i.registrationDeadline!), 'hạn đăng ký');
      if (owns) {
        fill(_fee1, i.feeIndividual1 == null ? null : money(i.feeIndividual1!), 'lệ phí cá nhân');
        fill(_fee2, i.feeIndividual2 == null ? null : money(i.feeIndividual2!), 'lệ phí nội dung thứ 2');
        if (i.feeTeam != null) {
          fill(_feeTeam4, money(i.feeTeam!), 'lệ phí đồng đội');
          _feeTeam7.text = money(i.feeTeam!);
        }
        fill(_feeLate, i.feeLate == null ? null : money(i.feeLate!), 'lệ phí muộn');
      }
      if (regulation) {
        for (final c in i.categories) {
          if (_categories.contains(c.name)) continue;
          _categories = [..._categories, c.name];
          if (c.age != null) _ages[c.name] = c.age!;
          if (c.kind.isTeam) _kinds[c.name] = c.kind;
          if (c.gender != null) _genders[c.name] = c.gender!;
        }
      }
      final added = _categories.length - before;
      final missing = [
        if (_name.text.trim().isEmpty) 'tên giải',
        if (_date.text.trim().isEmpty) 'ngày thi đấu',
        if (_location.text.trim().isEmpty) 'địa điểm',
        if (_decision.text.trim().isEmpty) 'số quyết định (tải quyết định)',
        if (_deadline.text.trim().isEmpty) 'hạn đăng ký',
      ];
      _docsNote = [
        if (filled.isEmpty && added == 0)
          'Không thấy thông tin giải trong file này.'
        else
          'Đã điền ${filled.join(', ')}${added > 0 ? '${filled.isEmpty ? '' : ' và '}thêm $added nội dung thi đấu' : ''}: kiểm tra lại ở từng bước.',
        if (missing.isNotEmpty) 'Chưa có: ${missing.join(', ')}.',
        if (i.minCategoryEntries != null)
          'Điều lệ quy định mỗi nội dung từ ${i.minCategoryEntries} VĐV: web đặt quy định này khi lưu giải.',
        if (i.weighToleranceMale != null || i.weighToleranceFemale != null)
          'Dung sai cân${i.weighToleranceFemale != null && i.weighToleranceFemale != i.weighToleranceMale ? ' (nam ${formatKg(i.weighToleranceMale ?? 0)} kg, nữ ${formatKg(i.weighToleranceFemale!)} kg)' : ' ${formatKg(i.weighToleranceMale ?? 0)} kg'}: web đặt khi lưu giải.',
      ].join(' ');
    });
  }

  Future<void> _pickRegulation() async {
    final f = await pickFile(accept: _regulationAccept);
    if (f == null || !mounted) return;
    if (f.bytes.length > _maxFileBytes) {
      setState(() => _error = 'Tệp điều lệ quá lớn (tối đa 10 MB).');
      return;
    }
    _change(() {
      _error = null;
      _regulation = f;
      _clearRegulation = false;
    });
  }

  /// A picture from the device; [kind] fits it (a card template is kept as it is, for printing).
  Future<PickedImage?> _pickImage({PictureKind? kind}) async {
    final f = await pickFile(accept: _imageAccept);
    if (f == null || !mounted) return null;
    if (f.bytes.length > 5 * 1024 * 1024) {
      setState(() => _error = 'Ảnh quá lớn (tối đa 5 MB).');
      return null;
    }
    setState(() => _error = null);
    final picked = PickedImage(f.bytes, f.mimeType);
    return kind == null ? picked : picked.fitted(kind);
  }

  // ------------------------------------------------------------------ save

  Future<void> _save(bool feesShown) async {
    final missing = [for (final c in _checks(feesShown)) if (!c.$2) c];
    if (missing.isNotEmpty) {
      _go(missing.first.$3, error: 'Còn thiếu hoặc chưa đúng: ${missing.map((m) => m.$1).join('; ')}.');
      return;
    }
    final date = parseDate(_date.text)!;
    final days = _dayCount!;
    final deadlineDay = parseDate(_deadline.text);
    final opensDay = parseDate(_opens.text);
    final fees = _feeValues;
    setState(() {
      _saving = true;
      _error = null;
    });
    final state = AppScope.read(context);
    final old = _old;
    final ok = await runWithFeedback(
      context,
      () async {
        var regulationPath = _clearRegulation ? null : old?.regulationPath;
        var regulationName = _clearRegulation ? null : old?.regulationName;
        if (_regulation != null) {
          regulationPath = await state.uploadRegulation(_regulation!);
          regulationName = _regulation!.name;
        }
        final athleteCard = _athleteCard != null
            ? await state.uploadCardTemplate(_athleteCard!)
            : (_clearAthleteCard ? null : old?.athleteCardPath);
        final coachCard = _coachCard != null
            ? await state.uploadCardTemplate(_coachCard!)
            : (_clearCoachCard ? null : old?.coachCardPath);
        final cover = _cover != null ? await state.uploadTournamentCover(_cover!) : (_clearCover ? null : old?.coverPath);
        final logo = _logo != null ? await state.uploadTournamentLogo(_logo!) : (_clearLogo ? null : old?.logoPath);
        await state.saveTournament(
          Tournament(
            id: old?.id,
            name: _name.text,
            startDate: date,
            days: days,
            categories: sortCategories(_categories, ages: _ages, kinds: _kinds, genders: _genders),
            location: _location.text,
            decisionNo: _decision.text,
            description: _description.text,
            registrationDeadline: endOfDay(deadlineDay),
            categoryAges: {
              for (final c in _categories)
                if (_ages[c] != null) c: _ages[c]!,
            },
            regulationPath: regulationPath,
            regulationName: regulationName,
            athleteCardPath: athleteCard,
            coachCardPath: coachCard,
            resultsPublishedAt: old?.resultsPublishedAt,
            categoryKinds: {
              for (final c in _categories)
                if (_kinds[c]?.isTeam ?? false) c: _kinds[c]!,
            },
            categoryGenders: {
              for (final c in _categories)
                if (_genders[c] != null) c: _genders[c]!,
            },
            allowAgeUp: _allowAgeUp,
            drawsInSet: _drawsInSet,
            // a grantee who edits doesn't see the fee fields: they keep the values loaded
            feeIndividual1: fees[0].$2,
            feeIndividual2: fees[1].$2,
            feeTeam4: fees[2].$2,
            feeTeam7: fees[3].$2,
            signerName: _signerName.text.trim().isEmpty ? null : _signerName.text.trim(),
            signerTitle: _signerTitle.text.trim().isEmpty ? null : _signerTitle.text.trim(),
            coverPath: cover,
            logoPath: logo,
            registrationOpensAt: opensDay,
            certificateIssuer: _issuer.text.trim().isEmpty ? null : _issuer.text.trim(),
            feeLate: fees[4].$2,
            cardLayout: _layout,
          ),
          renames: {
            for (final e in _renames.entries)
              if (e.key != e.value) e.key: e.value,
          },
        );
      },
      success: old != null ? 'Đã cập nhật giải đấu.' : 'Đã tạo giải đấu ${_name.text.trim()}.',
    );
    // the regulation's rules kept apart from the form: the minimum athletes per category and the
    // weigh-in tolerances
    if (ok && _regulationText != null) {
      final i = readTournamentDocs(regulation: _regulationText);
      final saved = old?.id != null
          ? state.tournaments.where((t) => t.id == old!.id).firstOrNull
          : state.tournaments.where((t) => t.name.trim() == _name.text.trim() && t.startDate == date).firstOrNull;
      if (saved?.id != null && state.canManageTournament(saved!.id)) {
        try {
          if (i.minCategoryEntries != null && i.minCategoryEntries != saved.minCategoryEntries) {
            await state.setCategoryMinimums(saved, i.minCategoryEntries!.clamp(1, 8), saved.minCategoryUnits);
          }
          if (i.weighToleranceMale != null && i.weighToleranceMale != saved.weighTolerance) {
            await state.setWeighTolerance(saved, i.weighToleranceMale);
          }
          if (i.weighToleranceFemale != null && i.weighToleranceFemale != i.weighToleranceMale) {
            await state.setWeighTolerance(saved, i.weighToleranceFemale, female: true);
          }
        } catch (_) {
          // the tournament is saved; these are set again in the weigh-in and merge dialogs
        }
      }
    }
    // a tournament made from a club's request: link the request to it
    if (ok && old == null && widget.request?.id != null) {
      final made = state.tournaments.where((t) => t.name.trim() == _name.text.trim() && t.startDate == date).firstOrNull;
      if (made?.id != null) {
        try {
          await state.linkTournamentRequest(widget.request!.id!, made!.id!);
        } catch (_) {
          // the tournament stays; the request just does not show it
        }
      }
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final old = _old;
    // Fee settings: masters and the thư ký giải only; a grantee who edits keeps them unchanged.
    final feesShown = state.ownsTournament(old?.id);
    final checks = _checks(feesShown);
    final last = _step == _TStep.review;
    String stepLabel(_TStep s) => s == _TStep.fees && !feesShown ? 'Giấy chứng nhận' : s.label;
    return PopScope(
      canPop: false,
      // browser back, Esc: ask before unsaved details are lost
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AppDialog(
        key: const ValueKey('tournament-form'),
        title: old == null ? 'Tạo giải đấu' : 'Chỉnh sửa giải đấu',
        subtitle: old?.name ?? 'Theo quyết định tổ chức của liên đoàn.',
        maxWidth: 960,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(key: _top, spacing: 6, runSpacing: 6, children: [
            for (final s in _TStep.values)
              StepChip(
                key: ValueKey('tournament-step:${s.name}'),
                number: s.index + 1,
                label: stepLabel(s),
                current: s == _step,
                done: s != _TStep.review && (_old != null || _seen.contains(s)) && checks.where((c) => c.$3 == s).every((c) => c.$2),
                onTap: _saving ? null : () => _go(s),
              ),
          ]),
          if (_error != null) ...[const SizedBox(height: 14), AppNotice(_error!, error: true)],
          const SizedBox(height: 18),
          ...switch (_step) {
            _TStep.info => _infoStep(),
            _TStep.categories => _categoriesStep(),
            _TStep.fees => _feesStep(feesShown),
            _TStep.media => _mediaStep(),
            _TStep.review => _review(checks, feesShown),
          },
        ]),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : _close),
          if (_step.index > 0)
            AppOutlineButton(
              label: 'Quay lại',
              icon: Icons.arrow_back_rounded,
              onPressed: _saving ? null : () => _go(_TStep.values[_step.index - 1]),
            ),
          if (!last)
            old == null
                ? AppButton(label: 'Tiếp tục', icon: Icons.arrow_forward_rounded, onPressed: _saving ? null : () => _next(feesShown))
                // an edit is saved from any step: "Lưu thay đổi" is the main button
                : AppOutlineButton(label: 'Tiếp tục', icon: Icons.arrow_forward_rounded, onPressed: _saving ? null : () => _next(feesShown)),
          if (last || old != null)
            AppButton(
              label: old == null ? 'Tạo giải đấu' : 'Lưu thay đổi',
              icon: Icons.check_rounded,
              loading: _saving,
              onPressed: _saving ? null : () => _save(feesShown),
            ),
        ],
      ),
    );
  }

  /// "Giải đã có điều lệ và quyết định": reads them to fill in the form.
  Widget _papersBox() => Container(
        key: const ValueKey('tournament-papers'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: UIColor.page, border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Giải đã có điều lệ và quyết định?', style: AppTextStyle.label),
          const SizedBox(height: 4),
          Text(
            'Tải file PDF (xuất từ Word) hoặc Word: web tự điền tên giải, ngày, địa điểm, số quyết định, hạn đăng ký, lệ phí '
            'và các nội dung thi đấu. Điều lệ được lưu làm điều lệ của giải.',
            style: AppTextStyle.small,
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            AppOutlineButton(
              key: const ValueKey('tournament-read-regulation'),
              label: _regulationText == null ? 'Tải điều lệ' : 'Tải điều lệ khác',
              icon: Icons.description_outlined,
              onPressed: _docsReading || _saving ? null : () => _readPaper(regulation: true),
            ),
            AppOutlineButton(
              key: const ValueKey('tournament-read-decision'),
              label: _decisionFileName == null ? 'Tải quyết định / công văn' : 'Tải quyết định khác',
              icon: Icons.gavel_rounded,
              onPressed: _docsReading || _saving ? null : () => _readPaper(regulation: false),
            ),
            if (_docsReading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          if (_docsNote != null) ...[
            const SizedBox(height: 8),
            AppNotice(key: const ValueKey('tournament-papers-note'), _docsNote!),
          ],
        ]),
      );

  List<Widget> _infoStep() {
    final old = _old;
    final regulationLabel = _regulation?.name ?? (_clearRegulation ? null : old?.regulationName ?? (old?.regulationPath == null ? null : 'Điều lệ đã tải'));
    return [
      _papersBox(),
      const SizedBox(height: 16),
      FormRow(children: [
        AppTextField(key: const ValueKey('tournament-name'), label: 'Tên giải đấu *', controller: _name, maxLength: 200),
        AppTextField(label: 'Số quyết định tổ chức', controller: _decision, maxLength: 100, hint: 'VD: 25/QĐ-LĐKLĐ'),
      ]),
      const SizedBox(height: 16),
      FormRow(children: [
        DateField(label: 'Ngày bắt đầu thi đấu *', controller: _date),
        AppTextField(label: 'Số ngày thi đấu *', controller: _days, keyboardType: TextInputType.number, maxLength: 3),
      ]),
      const SizedBox(height: 16),
      FormRow(children: [
        DateField(label: 'Bắt đầu đăng ký (từ đầu ngày)', controller: _opens),
        DateField(label: 'Hạn đăng ký (hết ngày)', controller: _deadline),
      ]),
      const SizedBox(height: 6),
      Text(
        'Câu lạc bộ đăng ký từ ngày bắt đầu đến hết hạn đăng ký; sau hạn chỉ quản trị viên nhập được (đăng ký muộn, cộng '
        'lệ phí muộn và báo cho admin Liên đoàn).',
        style: AppTextStyle.small,
      ),
      const SizedBox(height: 16),
      FormRow(children: [
        AppTextField(label: 'Địa điểm', controller: _location, maxLength: 200),
        AppTextField(label: 'Ghi chú cho câu lạc bộ', controller: _description, maxLength: 2000),
      ]),
      const SizedBox(height: 16),
      AppField(
        label: 'File điều lệ giải (PDF, Word)',
        child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppOutlineButton(
            label: regulationLabel == null ? 'Tải file điều lệ lên' : 'Đổi file điều lệ',
            icon: Icons.upload_file_rounded,
            compact: true,
            onPressed: _pickRegulation,
          ),
          if (regulationLabel != null) ...[
            Text(regulationLabel, style: AppTextStyle.small.copyWith(color: UIColor.ink)),
            AppIconButton(
              icon: Icons.close_rounded,
              tooltip: 'Bỏ điều lệ',
              onPressed: () => _change(() {
                _regulation = null;
                _clearRegulation = true;
              }),
            ),
          ] else
            Text('Chưa có điều lệ', style: AppTextStyle.small),
        ]),
      ),
    ];
  }

  /// The individual or the team categories in [sortCategories] order, in runs of one discipline and
  /// age group: ("Kumite · Đến 10 tuổi", [...]). A run without an age group is named by its discipline.
  List<(String, List<String>)> _categoryGroups(bool team) {
    final sorted = sortCategories(
      _categories.where((c) => (_kinds[c]?.isTeam ?? false) == team),
      ages: _ages,
      kinds: _kinds,
      genders: _genders,
    );
    final groups = <(String, List<String>)>[];
    for (final c in sorted) {
      final age = _ages[c];
      final title = [CategoryDiscipline.of(c).label, if (age != null) age.label].join(' · ');
      if (groups.isNotEmpty && groups.last.$1 == title) {
        groups.last.$2.add(c);
      } else {
        groups.add((title, [c]));
      }
    }
    return groups;
  }

  Widget _categoryChip(String c) => InputChip(
        key: ValueKey('category-chip:$c'),
        label: Text(
          [
            c,
            if (_kinds[c]?.isTeam ?? false) 'tối đa ${_kinds[c]!.maxPeople} người',
            // always shown here, so the setting is visible even when the name says it
            if (_genders[c] != null) _genders[c]!,
            if (_ages[c] != null) _ages[c]!.label,
          ].join(' · '),
          style: AppTextStyle.small.copyWith(color: UIColor.ink),
        ),
        avatar: const Icon(Icons.edit_outlined, size: 15, color: UIColor.iconMuted),
        backgroundColor: UIColor.iconBg,
        side: const BorderSide(color: UIColor.line),
        deleteIcon: const Icon(Icons.close_rounded, size: 15),
        onPressed: () => _editCategory(c),
        onDeleted: () => _removeCategory(c),
      );

  List<Widget> _categoriesStep() => [
        AppField(
          label: 'Thêm nội dung: tên, cá nhân / đồng đội, giới tính, lứa tuổi',
          child: LayoutBuilder(builder: (context, c) {
            final name = AppTextField(
              key: const ValueKey('new-category-name'),
              controller: _category,
              hint: 'VD: Kata cá nhân nam',
              maxLength: 200,
              onSubmitted: (_) => _addCategory(),
            );
            final age = AgeGroupDropdown(label: null, value: _newAge, onChanged: (a) => setState(() => _newAge = a));
            final kind = AppDropdown<CategoryKind>(
              value: _newKind,
              items: [for (final k in CategoryKind.values) (k, k.label)],
              onChanged: (k) => setState(() => _newKind = k ?? CategoryKind.individual),
            );
            final gender = CategoryGenderDropdown(
              key: const ValueKey('new-category-gender'),
              value: _newGender,
              onChanged: (g) => setState(() => _newGender = g),
            );
            final add = AppOutlineButton(
              key: const ValueKey('new-category-add'),
              label: 'Thêm',
              icon: Icons.add_rounded,
              onPressed: _addCategory,
            );
            if (c.maxWidth < 760) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                name,
                const SizedBox(height: 8),
                kind,
                const SizedBox(height: 8),
                gender,
                const SizedBox(height: 8),
                age,
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerLeft, child: add),
              ]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 3, child: name),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: kind),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: gender),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: age),
              const SizedBox(width: 8),
              add,
            ]);
          }),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            AppOutlineButton(
              key: const ValueKey('category-quick-open'),
              icon: Icons.playlist_add_rounded,
              label: 'Tạo nhanh nội dung',
              onPressed: _quickCategories,
            ),
            AppOutlineButton(
              key: const ValueKey('category-import-open'),
              icon: Icons.auto_fix_high_rounded,
              label: 'Lấy nội dung từ điều lệ',
              onPressed: _importCategories,
            ),
          ]),
        ),
        const SizedBox(height: 10),
        if (_categories.isEmpty)
          Text('Chưa có nội dung nào.', style: AppTextStyle.small)
        else ...[
          Text(
            'Danh sách tự sắp xếp: Kata trước Kumite, lứa tuổi nhỏ trước, Nam trước Nữ, hạng cân nhẹ trước. '
            'Bấm vào nội dung để đổi tên, loại (cá nhân / đồng đội), giới tính hoặc lứa tuổi.',
            style: AppTextStyle.small,
          ),
          const SizedBox(height: 8),
          // a long list scrolls inside its own box, so the step stays short
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: UIColor.fieldLine),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: Scrollbar(
                controller: _categoryScroll,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _categoryScroll,
                  padding: const EdgeInsets.fromLTRB(12, 4, 16, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (title, team) in const [('Cá nhân', false), ('Đồng đội', true)])
                      if (_categories.any((c) => (_kinds[c]?.isTeam ?? false) == team)) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 2),
                          child: Text(
                            '$title (${_categories.where((c) => (_kinds[c]?.isTeam ?? false) == team).length})',
                            style: AppTextStyle.label,
                          ),
                        ),
                        for (final group in _categoryGroups(team)) ...[
                          Padding(
                            key: ValueKey('category-group:${team ? 'team' : 'single'}:${group.$1}'),
                            padding: const EdgeInsets.only(top: 6, bottom: 6),
                            child: Text('${group.$1} (${group.$2.length})', style: AppTextStyle.small),
                          ),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            for (final c in group.$2) _categoryChip(c),
                          ]),
                        ],
                      ],
                  ]),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        // a plain row: a SwitchListTile would paint under the dialog's background
        Row(children: [
          Switch(
            key: const ValueKey('allow-age-up'),
            value: _allowAgeUp,
            activeTrackColor: UIColor.red,
            onChanged: (v) => _change(() => _allowAgeUp = v),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Cho phép đăng ký vượt lên 1 nhóm tuổi', style: AppTextStyle.label),
              Text(
                'VĐV của nhóm tuổi ngay dưới được đăng ký nội dung của nhóm trên. Tắt nếu điều lệ giải không cho vượt tuổi.',
                style: AppTextStyle.small,
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Switch(
            key: const ValueKey('draws-in-set'),
            value: _drawsInSet,
            activeTrackColor: UIColor.red,
            onChanged: (v) => _change(() => _drawsInSet = v),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Bốc thăm bằng SET (có bản quyền)', style: AppTextStyle.label),
              Text(
                'Bật: bốc thăm trong SET rồi nhập sơ đồ của SET lên web, đó là sơ đồ chính thức. '
                'Tắt nếu giải không dùng SET: bốc thăm ngay trên web.',
                style: AppTextStyle.small,
              ),
            ]),
          ),
        ]),
      ];

  List<Widget> _feesStep(bool feesShown) => [
        if (feesShown) ...[
          AppField(
            label: 'Lệ phí thi đấu (đồng; để trống nếu không thu)',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FormRow(children: [
                AppTextField(label: 'Cá nhân – nội dung thứ 1', controller: _fee1, keyboardType: TextInputType.number, maxLength: 15, hint: 'VD: 200.000'),
                AppTextField(
                  label: 'Cá nhân – nội dung thứ 2 trở đi',
                  controller: _fee2,
                  keyboardType: TextInputType.number,
                  maxLength: 15,
                  hint: 'trống = như nội dung 1',
                ),
              ]),
              const SizedBox(height: 12),
              FormRow(children: [
                AppTextField(label: 'Đồng đội tối đa 4 người (mỗi đội)', controller: _feeTeam4, keyboardType: TextInputType.number, maxLength: 15),
                AppTextField(label: 'Đồng đội tối đa 7 người (mỗi đội)', controller: _feeTeam7, keyboardType: TextInputType.number, maxLength: 15),
              ]),
              const SizedBox(height: 12),
              FormRow(children: [
                AppTextField(
                  label: 'Lệ phí đăng ký muộn (mỗi VĐV, trừ VĐV admin Liên đoàn thêm)',
                  controller: _feeLate,
                  keyboardType: TextInputType.number,
                  maxLength: 15,
                  hint: 'Cộng vào lệ phí thi đấu của đơn vị',
                ),
                const SizedBox.shrink(),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
        ] else ...[
          Text('Lệ phí của giải do admin Liên đoàn và thư ký giải đặt.', style: AppTextStyle.small),
          const SizedBox(height: 12),
        ],
        AppField(
          label: 'Người ký giấy chứng nhận của giải (chỉ hiện ở trang xác nhận mã QR)',
          child: FormRow(children: [
            AppTextField(controller: _signerName, maxLength: 120, hint: 'Họ và tên người ký'),
            AppTextField(controller: _signerTitle, maxLength: 120, hint: 'Chức vụ, VD: Chủ tịch Liên đoàn'),
          ]),
        ),
        const SizedBox(height: 16),
        AppTextField(
          label: 'Cơ quan cấp giấy chứng nhận (phần xác nhận trên giấy chứng nhận của giải)',
          controller: _issuer,
          maxLength: 200,
          hint: 'Trống = Liên đoàn Karate tỉnh Lâm Đồng',
        ),
      ];

  List<Widget> _mediaStep() {
    final old = _old;
    return [
      AppField(
        label: 'Ảnh, logo của giải và phôi thẻ khổ A6 (10,5 × 14,8 cm, ảnh dọc)',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 24, runSpacing: 14, children: [
            _coverSlot(),
            _logoSlot(),
            _cardSlot(
              label: 'Phôi thẻ vận động viên',
              picked: _athleteCard,
              saved: _clearAthleteCard ? null : old?.athleteCardPath,
              onPicked: (img) => _change(() {
                _athleteCard = img;
                _clearAthleteCard = false;
              }),
              onClear: () => _change(() {
                _athleteCard = null;
                _clearAthleteCard = true;
              }),
            ),
            _cardSlot(
              label: 'Phôi thẻ cán bộ đơn vị',
              picked: _coachCard,
              saved: _clearCoachCard ? null : old?.coachCardPath,
              onPicked: (img) => _change(() {
                _coachCard = img;
                _clearCoachCard = false;
              }),
              onClear: () => _change(() {
                _coachCard = null;
                _clearCoachCard = true;
              }),
            ),
          ]),
          const SizedBox(height: 16),
          DefaultArtPicker(
            key: const ValueKey('cover-art-picker'),
            title: 'Ảnh nền thẻ giải có sẵn',
            note: _cover != null || (!_clearCover && old?.coverPath != null)
                ? 'Đang dùng ảnh tải lên; ảnh có sẵn dùng khi bấm "Dùng mặc định".'
                : 'Không tải ảnh: thẻ giải dùng ảnh chọn ở đây.',
            items: kCoverArt,
            selected: _layout.cover,
            keyPrefix: 'cover-art',
            thumbWidth: 112,
            thumbHeight: 51,
            onChanged: (k) => _change(() => _layout = _layout.copyWith(cover: k == kCoverArt.first.key ? '' : k)),
          ),
          const SizedBox(height: 14),
          DefaultArtPicker(
            key: const ValueKey('card-art-picker'),
            title: 'Nền thẻ A6 có sẵn',
            note: (_athleteCard != null || (!_clearAthleteCard && old?.athleteCardPath != null)) &&
                    (_coachCard != null || (!_clearCoachCard && old?.coachCardPath != null))
                ? 'Đang dùng phôi tải lên cho cả hai loại thẻ; nền có sẵn dùng khi bỏ phôi.'
                : 'Thẻ không có phôi tải lên dùng nền chọn ở đây; web tự in logo và tên giải lên nền.',
            items: kCardArt,
            selected: _layout.background,
            keyPrefix: 'card-art',
            thumbWidth: 54,
            thumbHeight: 76,
            onChanged: (k) => _change(() => _layout = _layout.copyWith(background: k == kCardArt.first.key ? '' : k)),
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            AppOutlineButton(
              label: 'Chỉnh vùng thông tin trên thẻ',
              icon: Icons.tune_rounded,
              compact: true,
              onPressed: () async {
                final layout = await showCardLayoutDialog(
                  context,
                  layout: _layout,
                  title: _name.text,
                  categories: _categories,
                  athleteTemplate: _athleteCard,
                  athleteTemplatePath: _clearAthleteCard ? null : old?.athleteCardPath,
                  coachTemplate: _coachCard,
                  coachTemplatePath: _clearCoachCard ? null : old?.coachCardPath,
                  logo: _logo,
                  logoPath: _clearLogo ? null : old?.logoPath,
                );
                if (layout != null && mounted) _change(() => _layout = layout);
              },
            ),
            Text(_layoutLabel, style: AppTextStyle.small),
          ]),
          const SizedBox(height: 14),
          CardLogoChoice(
            value: _layout.logo,
            hasTournamentLogo: _logo != null || (!_clearLogo && old?.logoPath != null),
            allTemplates: (_athleteCard != null || (!_clearAthleteCard && old?.athleteCardPath != null)) &&
                (_coachCard != null || (!_clearCoachCard && old?.coachCardPath != null)),
            onChanged: (v) => _change(() => _layout = _layout.copyWith(logo: v)),
          ),
          const SizedBox(height: 8),
          Text(
            'Phôi in sẵn logo và tên giải trong 3,5 cm phía trên; để trống phần giữa (ảnh và thông tin, từ 3,5 cm '
            'dưới mép trên đến 2,5 cm trên mép dưới). Phôi VĐV in sẵn chữ "VẬN ĐỘNG VIÊN" ở 2,5 cm dưới cùng; '
            'phôi cán bộ để trống 2,5 cm dưới cùng để web in chức danh (Trưởng đoàn / Huấn luyện viên / Săn sóc viên). '
            'Không tải phôi: web dùng mẫu mặc định và tự in logo, tên giải.',
            style: AppTextStyle.small,
          ),
        ]),
      ),
    ];
  }

  String get _layoutLabel => _layout.sameArea(CardLayout.standard)
      ? 'Bố cục mặc định'
      : 'Vùng thông tin ${_layout.infoTop.round()}–${_layout.infoBottom.round()} mm · '
          'QR ${_layout.qrTopRight ? 'góc trên phải' : 'trong vùng thông tin'}';

  /// The last step: what must still be fixed, then a summary of every step with a way back to it.
  List<Widget> _review(List<(String, bool, _TStep)> checks, bool feesShown) {
    final old = _old;
    final missing = checks.where((c) => !c.$2).toList();
    final date = parseDate(_date.text);
    final opens = parseDate(_opens.text), deadline = parseDate(_deadline.text);
    final team = _categories.where((c) => _kinds[c]?.isTeam ?? false).length;
    final fees = _feeValues;
    String money(int i) => formatVnd(fees[i].$2);
    bool has(PickedImage? picked, bool cleared, String? saved) => picked != null || (!cleared && saved != null);
    final pictures = [
      if (has(_cover, _clearCover, old?.coverPath)) 'ảnh nền' else 'ảnh nền có sẵn "${pickArt(kCoverArt, _layout.cover).label}"',
      if (has(_logo, _clearLogo, old?.logoPath)) 'logo',
      if (has(_athleteCard, _clearAthleteCard, old?.athleteCardPath)) 'phôi thẻ VĐV',
      if (has(_coachCard, _clearCoachCard, old?.coachCardPath)) 'phôi thẻ cán bộ',
      if (!has(_athleteCard, _clearAthleteCard, old?.athleteCardPath) || !has(_coachCard, _clearCoachCard, old?.coachCardPath))
        'nền thẻ "${pickArt(kCardArt, _layout.background).label}"',
    ];
    final regulation = _regulation != null || (!_clearRegulation && old?.regulationPath != null);
    final summary = <(String, String, _TStep)>[
      ('Tên giải', _name.text.trim().isEmpty ? '–' : _name.text.trim(), _TStep.info),
      (
        'Thi đấu',
        [
          if (date != null && _dayCount != null) formatDateRange(date, _dayCount!),
          if (_location.text.trim().isNotEmpty) _location.text.trim(),
        ].join(' · '),
        _TStep.info,
      ),
      (
        'Đăng ký',
        [
          if (opens != null) 'từ ${formatDate(opens)}',
          deadline == null ? 'chưa đặt hạn' : 'đến hết ${formatDate(deadline)}',
        ].join(' '),
        _TStep.info,
      ),
      ('Điều lệ', regulation ? 'đã có' : 'chưa có', _TStep.info),
      (
        'Nội dung',
        '${_categories.length - team} cá nhân, $team đồng đội · ${_allowAgeUp ? 'cho' : 'không cho'} vượt 1 nhóm tuổi'
            ' · bốc thăm ${_drawsInSet ? 'bằng SET' : 'trên web'}',
        _TStep.categories,
      ),
      if (feesShown)
        (
          'Lệ phí',
          fees.every((f) => f.$2 == null)
              ? 'không thu'
              : 'cá nhân ND 1: ${money(0)} · ND 2+: ${fees[1].$2 == null ? money(0) : money(1)} · đội 4: ${money(2)} · '
                  'đội 7: ${money(3)} · muộn: ${money(4)}/VĐV',
          _TStep.fees,
        ),
      (
        'Chứng nhận',
        [
          _signerName.text.trim().isEmpty ? 'chưa có người ký' : 'ký: ${_signerName.text.trim()}',
          _issuer.text.trim().isEmpty ? 'Liên đoàn Karate tỉnh Lâm Đồng' : _issuer.text.trim(),
        ].join(' · '),
        _TStep.fees,
      ),
      (
        'Ảnh & phôi',
        '${pictures.isEmpty ? 'ảnh và phôi mặc định' : pictures.join(', ')} · '
            '${_layout.sameArea(CardLayout.standard) ? 'bố cục thẻ mặc định' : 'vùng thông tin trên thẻ đã chỉnh'} · '
            '${has(_athleteCard, _clearAthleteCard, old?.athleteCardPath) && has(_coachCard, _clearCoachCard, old?.coachCardPath) ? 'phôi in sẵn logo' : _layout.logo == CardLogo.tournament && has(_logo, _clearLogo, old?.logoPath) ? 'thẻ in logo giải' : 'thẻ in logo liên đoàn'}',
        _TStep.media,
      ),
    ];
    return [
      Text(missing.isEmpty ? (old == null ? 'Đã đủ để tạo giải' : 'Đã đủ để lưu') : 'Còn ${missing.length} mục cần sửa', style: AppTextStyle.h3),
      const SizedBox(height: 8),
      for (final (label, ok, step) in checks)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, size: 18, color: ok ? UIColor.success : UIColor.redText),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: AppTextStyle.body)),
            if (!ok)
              TextButton(
                key: ValueKey('tournament-fix:${step.name}:$label'),
                style: _compactText,
                onPressed: _saving ? null : () => _go(step),
                child: Text('Sửa', style: AppTextStyle.label.copyWith(color: UIColor.redText)),
              ),
          ]),
        ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        decoration: BoxDecoration(
          color: UIColor.surfaceSoft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: UIColor.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (label, value, step) in summary)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                SizedBox(width: 96, child: Text(label, style: AppTextStyle.label)),
                Expanded(child: Text(value, style: AppTextStyle.body)),
                TextButton(
                  key: ValueKey('tournament-summary:${step.name}:$label'),
                  style: _compactText,
                  onPressed: _saving ? null : () => _go(step),
                  child: Text('Sửa', style: AppTextStyle.label.copyWith(color: UIColor.red)),
                ),
              ]),
            ),
        ]),
      ),
    ];
  }

  Widget _cardSlot({
    required String label,
    required PickedImage? picked,
    required String? saved,
    required ValueChanged<PickedImage> onPicked,
    required VoidCallback onClear,
  }) {
    final state = AppScope.of(context);
    final Widget preview = picked != null
        ? Image.memory(picked.bytes, width: 95, height: 134, fit: BoxFit.cover)
        : saved != null
            ? Image.network(state.publicImageUrl(saved), width: 95, height: 134, fit: BoxFit.cover)
            : Image.asset(pickArt(kCardArt, _layout.background).asset, width: 95, height: 134, fit: BoxFit.cover);
    // Flexible: on phones the label wraps instead of overflowing next to the 95 px preview
    return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      ClipRRect(borderRadius: BorderRadius.circular(6), child: preview),
      const SizedBox(width: 10),
      Flexible(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: AppTextStyle.label),
          const SizedBox(height: 8),
          AppOutlineButton(
            label: picked != null || saved != null ? 'Đổi ảnh' : 'Tải lên',
            icon: Icons.upload_rounded,
            compact: true,
            onPressed: () async {
              final img = await _pickImage();
              if (img != null) onPicked(img);
            },
          ),
          if (picked != null || saved != null) ...[
            const SizedBox(height: 6),
            AppOutlineButton(label: 'Dùng mặc định', compact: true, danger: true, onPressed: onClear),
          ],
        ]),
      ),
    ]);
  }

  /// Photo on the tournament's card (landscape); without one, the built-in picture picked below.
  Widget _coverSlot() {
    final state = AppScope.of(context);
    final saved = _clearCover ? null : _old?.coverPath;
    final Widget preview = _cover != null
        ? Image.memory(_cover!.bytes, width: 190, height: 134, fit: BoxFit.cover)
        : saved != null
            ? Image.network(state.publicImageUrl(saved), width: 190, height: 134, fit: BoxFit.cover)
            : Image.asset(pickArt(kCoverArt, _layout.cover).asset, width: 190, height: 134, fit: BoxFit.cover);
    // Wrap: on phones the buttons go under the 190 px preview instead of overflowing.
    return Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
      ClipRRect(borderRadius: BorderRadius.circular(6), child: preview),
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Ảnh nền thẻ giải (ngang)', style: AppTextStyle.label),
        const SizedBox(height: 8),
        AppOutlineButton(
          label: _cover != null || saved != null ? 'Đổi ảnh' : 'Tải lên',
          icon: Icons.upload_rounded,
          compact: true,
          onPressed: () async {
            final img = await _pickImage(kind: PictureKind.background);
            if (img != null) {
              _change(() {
                _cover = img;
                _clearCover = false;
              });
            }
          },
        ),
        if (_cover != null || saved != null) ...[
          const SizedBox(height: 6),
          AppOutlineButton(
            label: 'Dùng mặc định',
            compact: true,
            danger: true,
            onPressed: () => _change(() {
              _cover = null;
              _clearCover = true;
            }),
          ),
        ],
      ]),
    ]);
  }

  /// Logo of the tournament, shown at the top right of the podium screen (PNG keeps transparency).
  Widget _logoSlot() {
    final state = AppScope.of(context);
    final saved = _clearLogo ? null : _old?.logoPath;
    final has = _logo != null || saved != null;
    final Widget preview = _logo != null
        ? Image.memory(_logo!.bytes, width: 120, height: 120, fit: BoxFit.contain)
        : saved != null
            ? Image.network(state.publicImageUrl(saved), width: 120, height: 120, fit: BoxFit.contain)
            : SizedBox(
                width: 120,
                height: 120,
                child: Center(child: Text('Chưa có logo', textAlign: TextAlign.center, style: AppTextStyle.small)),
              );
    return Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
      Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: UIColor.surfaceSoft,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: UIColor.line),
        ),
        child: preview,
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Logo giải (thẻ và màn hình trao huy chương)', style: AppTextStyle.label),
        const SizedBox(height: 8),
        AppOutlineButton(
          label: has ? 'Đổi logo' : 'Tải logo lên',
          icon: Icons.upload_rounded,
          compact: true,
          onPressed: () async {
            final img = await _pickImage(kind: PictureKind.logo);
            if (img != null) {
              _change(() {
                _logo = img;
                _clearLogo = false;
              });
            }
          },
        ),
        if (has) ...[
          const SizedBox(height: 6),
          AppOutlineButton(
            label: 'Xóa logo',
            compact: true,
            danger: true,
            onPressed: () => _change(() {
              _logo = null;
              _clearLogo = true;
            }),
          ),
        ],
      ]),
    ]);
  }
}

/// A text button no taller than its label, for "Sửa" links in a list.
final ButtonStyle _compactText = TextButton.styleFrom(
  minimumSize: const Size(0, 30),
  padding: const EdgeInsets.symmetric(horizontal: 8),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);


class _TournamentRow extends StatelessWidget {
  final Tournament tournament;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _TournamentRow({required this.tournament, this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = tournament;
    final regs = state.registrations.where((r) => r.tournamentId == t.id).toList();
    final results = state.resultsOf(t.id).length;
    final fees = TournamentFees.compute(t, state.registrations);
    final clubs = fees.byClub.keys.toList();
    final paid = clubs.where((c) => state.feeConfirmed(FeeKind.tournament, t.id, c)).length;
    final manage = state.canManageTournament(t.id);
    final seesFees = state.canConfirmFeesOf(t.id);
    final grant = state.tournamentGrants[t.id];
    final feesOnly = state.onlyFeesOf(t.id);
    return Container(
      margin: const EdgeInsets.only(top: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.name, style: AppTextStyle.bodyStrong),
            const SizedBox(height: 4),
            Text(
              '${formatDateRange(t.startDate, t.days)} · ${t.individualCategories.length} nội dung cá nhân · '
              '${t.teamCategories.length} đồng đội · ${regs.where((r) => !r.isCoach).length} lượt VĐV · '
              '${{for (final r in regs.where((r) => r.isCoach)) r.personKey}.length} cán bộ',
              style: AppTextStyle.small,
            ),
            const SizedBox(height: 5),
            Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (t.notYetOpen) AppPill('Mở đăng ký ${formatDate(t.registrationOpensAt!.toLocal())}'),
              DeadlinePill(t.registrationDeadline),
              if (regs.any((r) => r.isLate)) AppPill('${regs.where((r) => r.isLate).length} đăng ký muộn', red: true),
              if (t.regulationPath != null) const AppPill('Có điều lệ'),
              if (t.athleteCardPath != null || t.coachCardPath != null) const AppPill('Phôi thẻ riêng'),
              if (seesFees && t.hasFees) AppPill('Lệ phí: $paid/${clubs.length} đơn vị đã xác nhận', red: paid < clubs.length),
              if (results > 0) AppPill('$results huy chương'),
              if (t.resultsPublishedAt != null) const AppPill('Đã cập nhật vào hồ sơ'),
              if (grant != null && !state.ownsTournament(t.id)) AppPill('Quyền của bạn: ${grant.label}'),
            ]),
          ]),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (seesFees)
              AppOutlineButton(
                key: ValueKey('tournament-fees:${t.id}'),
                label: 'Lệ phí',
                icon: Icons.payments_outlined,
                compact: true,
                onPressed: () => showDialog(context: context, builder: (_) => TournamentFeesDialog(tournamentId: t.id!)),
              ),
            if (state.canGrantTournament(t.id))
              AppOutlineButton(
                label: 'Quyền truy cập',
                icon: Icons.admin_panel_settings_outlined,
                compact: true,
                onPressed: () => showDialog(context: context, builder: (_) => TournamentAccessDialog(tournament: t)),
              ),
            if (!feesOnly) AppOutlineButton(
              key: ValueKey('tournament-exports:${t.id}'),
              label: 'Xuất danh sách',
              icon: Icons.download_rounded,
              compact: true,
              onPressed: () => showTournamentExportsDialog(context, t),
            ),
            if (!feesOnly) AppOutlineButton(label: 'Xuất thẻ', icon: Icons.badge_outlined, compact: true, onPressed: () => showBulkCards(context, t)),
            if (state.ownsTournament(t.id))
              AppOutlineButton(
                key: ValueKey('tournament-decisions:${t.id}'),
                label: 'Quyết định của giải',
                icon: Icons.gavel_rounded,
                compact: true,
                onPressed: () => showTournamentDecisionsDialog(context, t),
              ),
            if (manage)
              AppOutlineButton(
                key: ValueKey('tournament-referees:${t.id}'),
                label: state.refereesOf(t.id).isEmpty ? 'Trọng tài' : 'Trọng tài (${state.refereesOf(t.id).length})',
                icon: Icons.sports_rounded,
                compact: true,
                onPressed: () => showTournamentRefereesDialog(context, t),
              ),
            if (manage)
              AppOutlineButton(
                key: ValueKey('tournament-report:${t.id}'),
                label: state.reportOf(t.id)?.sent == null ? 'Báo cáo gửi Liên đoàn' : 'Báo cáo (đã gửi)',
                icon: Icons.summarize_outlined,
                compact: true,
                onPressed: () => showTournamentReportDialog(context, t),
              ),
            if (manage)
              AppOutlineButton(
                key: ValueKey('tournament-brackets:${t.id}'),
                label: state.hasBrackets(t.id) ? 'Bốc thăm & sơ đồ' : 'Bốc thăm',
                icon: Icons.account_tree_outlined,
                compact: true,
                onPressed: () => showBracketsDialog(context, t),
              ),
            if (manage)
              AppOutlineButton(
                key: ValueKey('tournament-schedule:${t.id}'),
                label: 'Lịch thi đấu',
                icon: Icons.calendar_view_week_outlined,
                compact: true,
                onPressed: () => showScheduleDialog(context, t),
              ),
            if (manage)
              AppOutlineButton(
                label: 'Kết quả & trao huy chương',
                icon: Icons.military_tech_outlined,
                compact: true,
                onPressed: () => showDialog(context: context, builder: (_) => ResultsEditorDialog(tournamentId: t.id!)),
              ),
            if (state.canClearGuestFiles(t))
              AppOutlineButton(
                key: ValueKey('tournament-guest-files:${t.id}'),
                label: 'Dọn ảnh đơn vị ngoài',
                icon: Icons.delete_sweep_outlined,
                compact: true,
                onPressed: () => showGuestFilesDialog(context, t),
              ),
            if (manage) ...[
              LockButton(open: t.isOpen, onLock: (deadline) => AppScope.read(context).saveTournament(withDeadline(t, deadline))),
              if (onEdit != null) AppOutlineButton(label: 'Chỉnh sửa', compact: true, onPressed: onEdit),
              if (onDelete != null && state.canCreateTournaments)
                AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: onDelete),
            ],
          ]),
        ],
      ),
    );
  }
}

/// Fees of every club in a tournament; masters, the thư ký giải and the office confirm full payment
/// (the QR codes on that club's cards become valid). Nobody else opens it.
class TournamentFeesDialog extends StatelessWidget {
  final String tournamentId;

  const TournamentFeesDialog({super.key, required this.tournamentId});

  Future<void> _toggle(BuildContext context, Tournament t, ClubFees c, bool paid) async {
    final state = AppScope.read(context);
    final club = state.unitName(t.id, c.clubId);
    final ok = await confirmDialog(
      context,
      title: paid ? 'Hủy xác nhận lệ phí' : 'Xác nhận đã nộp đủ lệ phí',
      message: paid
          ? 'Hủy xác nhận lệ phí của $club? Mã QR trên thẻ của đơn vị sẽ báo chưa hợp lệ.'
          : '$club đã nộp đủ ${formatVnd(c.total)} lệ phí thi đấu ${t.name}? Mã QR trên thẻ VĐV và cán bộ của đơn vị sẽ hợp lệ.',
      confirmLabel: paid ? 'Hủy xác nhận' : 'Xác nhận',
    );
    if (!ok || !context.mounted) return;
    await runWithFeedback(
      context,
      () => paid ? state.cancelFee(FeeKind.tournament, t.id!, c.clubId) : state.confirmFee(FeeKind.tournament, t.id!, c.clubId, amount: c.total),
      success: paid ? 'Đã hủy xác nhận lệ phí của $club.' : 'Đã xác nhận lệ phí của $club.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tournamentById(tournamentId);
    if (t == null) return AppDialog(title: 'Lệ phí', body: Text('Không tìm thấy giải đấu.', style: AppTextStyle.muted));
    final fees = TournamentFees.compute(t, state.registrations);
    final clubs = fees.byClub.values.toList()..sort((a, b) => compareVi(state.unitName(t.id, a.clubId), state.unitName(t.id, b.clubId)));
    final canConfirm = state.canConfirmFeesOf(t.id);
    String price(int? v) => v == null ? 'chưa đặt' : formatVnd(v);
    return AppDialog(
      title: 'Lệ phí thi đấu',
      subtitle: '${t.name} · cá nhân ND 1: ${price(t.feeIndividual1)} · ND 2+: ${price(t.feeIndividual2 ?? t.feeIndividual1)} · '
          'đội 4: ${price(t.feeTeam4)} · đội 7: ${price(t.feeTeam7)} · đăng ký muộn: ${price(t.feeLate)}/VĐV',
      maxWidth: 1000,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!t.hasFees)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: AppNotice('Giải chưa đặt mức lệ phí: admin Liên đoàn hoặc thư ký giải nhập lệ phí từng loại nội dung ở "Chỉnh sửa" giải.', error: true),
          ),
        PaymentAccountBar(tournamentId: t.id),
        const SizedBox(height: 10),
        Text(
          canConfirm
              ? 'Bấm "Xác nhận đã nộp đủ" khi đơn vị nộp đủ lệ phí: mã QR trên thẻ VĐV và thẻ cán bộ của đơn vị mới hợp lệ.'
              : 'Chế độ chỉ xem.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 10),
        if (clubs.isEmpty)
          Text('Chưa có đơn vị nào đăng ký.', style: AppTextStyle.muted)
        else
          AppTable(
            columns: const ['ĐƠN VỊ', 'VĐV / CÁN BỘ', 'CÁ NHÂN ND1 / ND2+', 'ĐỘI 4 / ĐỘI 7', 'MUỘN', 'LỆ PHÍ', 'TRẠNG THÁI'],
            minWidth: 940,
            columnWidths: const {
              0: FlexColumnWidth(5),
              1: FlexColumnWidth(3),
              2: FlexColumnWidth(3),
              3: FlexColumnWidth(3),
              4: FlexColumnWidth(4),
              5: FlexColumnWidth(3),
              6: FixedColumnWidth(230),
            },
            rows: [
              for (final c in clubs)
                [
                  Text(state.unitName(t.id, c.clubId), style: AppTextStyle.bodyStrong),
                  Text('${c.athletes} / ${c.officials}', style: AppTextStyle.td),
                  Text('${c.individualFirst} / ${c.individualFurther}', style: AppTextStyle.td),
                  Text('${c.teams4} / ${c.teams7}', style: AppTextStyle.td),
                  Text(
                    c.lateAthletes == 0 ? '—' : '${c.lateAthletes} VĐV · ${formatVnd(c.lateTotal)}',
                    style: AppTextStyle.td.copyWith(color: c.lateAthletes == 0 ? null : UIColor.redText),
                  ),
                  Text(formatVnd(c.total), style: AppTextStyle.bodyStrong),
                  Builder(builder: (context) {
                    final paid = state.feeConfirmed(FeeKind.tournament, t.id, c.clubId);
                    final at = state.feeConfirmation(FeeKind.tournament, t.id, c.clubId)?.confirmedAt;
                    if (!canConfirm) {
                      return AppPill(paid ? 'Đã nộp đủ${at == null ? '' : ' · ${formatDate(at.toLocal())}'}' : 'Chưa xác nhận', red: !paid);
                    }
                    final payment = FeePayment.tournament(state, t, c.clubId, c.total);
                    return FeeStatusCell(payment: payment, paid: paid, onToggle: (confirm) => _toggle(context, t, c, !confirm));
                  }),
                ],
            ],
          ),
        const SizedBox(height: 12),
        Text(
          'Tổng cộng: ${formatVnd(fees.total)} · đã xác nhận '
          '${clubs.where((c) => state.feeConfirmed(FeeKind.tournament, t.id, c.clubId)).length}/${clubs.length} đơn vị.',
          style: AppTextStyle.bodyStrong,
        ),
      ]),
      actions: [
        AppOutlineButton(
          label: 'Danh sách VĐV kèm lệ phí',
          icon: Icons.table_view_outlined,
          onPressed: () => showExportPreview(
            context,
            table: tournamentExport(state, t),
            fileName: exportFileName(['danh sach vdv', t.name]),
            initial: ExportFormat.excel,
          ),
        ),
        AppButton(
          label: 'Bảng tổng hợp lệ phí',
          icon: Icons.summarize_outlined,
          onPressed: () => showExportPreview(
            context,
            table: tournamentFeeSummaryExport(state, t),
            fileName: exportFileName(['tong hop le phi', t.name]),
            initial: ExportFormat.excel,
          ),
        ),
      ],
    );
  }
}

/// Masters and the tournament's thư ký giải grant every other staff account (kế toán, tổng thư
/// ký, chủ tịch, BCH, truyền thông) no access, view, or view and edit on this tournament.
class TournamentAccessDialog extends StatefulWidget {
  final Tournament tournament;

  const TournamentAccessDialog({super.key, required this.tournament});

  @override
  State<TournamentAccessDialog> createState() => _TournamentAccessDialogState();
}

class _TournamentAccessDialogState extends State<TournamentAccessDialog> {
  List<TournamentAccess>? _rows;
  String? _error;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await AppScope.read(context).tournamentAccessList(widget.tournament.id!);
      rows.sort((a, b) => a.role.index != b.role.index ? a.role.index.compareTo(b.role.index) : compareVi(a.login, b.login));
      if (mounted) setState(() => _rows = rows);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  Future<void> _set(TournamentAccess a, TournamentAccessLevel? level) async {
    if (level == a.level) return;
    setState(() => _busy = a.userId);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).setTournamentAccess(widget.tournament.id!, a.userId, level),
      success: level == null ? 'Đã bỏ quyền của ${a.login}.' : 'Đã cấp quyền "${level.label}" cho ${a.login}.',
    );
    if (!mounted) return;
    setState(() {
      _busy = null;
      if (ok) {
        _rows = [
          for (final r in _rows ?? const <TournamentAccess>[])
            r.userId == a.userId ? TournamentAccess(userId: r.userId, email: r.email, role: r.role, level: level) : r,
        ];
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final Widget list;
    if (_error != null) {
      list = AppNotice(_error!, error: true);
    } else if (rows == null) {
      list = const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    } else if (rows.isEmpty) {
      list = Text('Chưa có tài khoản quản trị nào khác để cấp quyền.', style: AppTextStyle.muted);
    } else {
      list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final a in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: UIColor.line))),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 200, maxWidth: 320),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(a.login, style: AppTextStyle.bodyStrong),
                    Text(a.role.label, style: AppTextStyle.small),
                  ]),
                ),
                SizedBox(
                  width: 190,
                  child: _busy == a.userId
                      ? const Padding(padding: EdgeInsets.all(10), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
                      : AppDropdown<TournamentAccessLevel?>(
                          value: a.level,
                          items: [(null, 'Không có quyền'), for (final l in TournamentAccessLevel.values) (l, l.label)],
                          onChanged: _busy != null ? null : (l) => _set(a, l),
                        ),
                ),
              ],
            ),
          ),
      ]);
    }
    return AppDialog(
      title: 'Quyền truy cập giải đấu',
      subtitle: widget.tournament.name,
      maxWidth: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          '"Chỉ xem": danh sách đăng ký, thẻ, kết quả và danh sách có chữ ký của giải, tải về Excel / Word / PDF. '
          '"Xem và sửa": thêm chỉnh sửa thông tin giải, đăng ký (kể cả đăng ký muộn) và kết quả. '
          'Mức lệ phí, cấp quyền, tạo và xóa giải chỉ admin Liên đoàn và thư ký giải làm được. Văn phòng Liên đoàn luôn xem và '
          'xác nhận được lệ phí của giải, không cần cấp quyền.',
          style: AppTextStyle.small,
        ),
        const SizedBox(height: 8),
        list,
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}

/// "Giới tính" of a category: both (null), Nam or Nữ.
class CategoryGenderDropdown extends StatelessWidget {
  final String? label;
  final String? value;
  final ValueChanged<String?> onChanged;

  const CategoryGenderDropdown({super.key, this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => AppDropdown<String?>(
        label: label,
        value: value,
        items: [(null, 'Nam và nữ'), for (final g in kGenders) (g, g)],
        onChanged: onChanged,
      );
}

/// Renames a category and changes its kind, gender and age group.
class _CategoryDialog extends StatefulWidget {
  final String name;
  final AgeGroup? age;
  final CategoryKind kind;
  final String? gender;
  final Set<String> taken;

  const _CategoryDialog({required this.name, required this.age, required this.kind, required this.gender, required this.taken});

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  late AgeGroup? _age = widget.age;
  late CategoryKind _kind = widget.kind;
  late String? _gender = widget.gender;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Sửa nội dung thi đấu',
        subtitle: 'Đổi tên cũng cập nhật các đăng ký và kết quả đã có của nội dung này khi lưu giải đấu. '
            'Nội dung đồng đội: mỗi đội tối đa 4 hoặc 7 người.',
        maxWidth: 520,
        body: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppTextField(
              label: 'Tên nội dung *',
              controller: _name,
              maxLength: 200,
              validator: (v) {
                final t = v?.trim() ?? '';
                if (t.isEmpty) return 'Không được để trống.';
                return widget.taken.contains(t) ? 'Đã có nội dung cùng tên.' : null;
              },
            ),
            const SizedBox(height: 16),
            AppDropdown<CategoryKind>(
              label: 'Loại nội dung',
              value: _kind,
              items: [for (final k in CategoryKind.values) (k, k.label)],
              onChanged: (k) => setState(() => _kind = k ?? CategoryKind.individual),
            ),
            const SizedBox(height: 16),
            CategoryGenderDropdown(
              key: const ValueKey('edit-category-gender'),
              label: 'Giới tính',
              value: _gender,
              onChanged: (g) => setState(() => _gender = g),
            ),
            const SizedBox(height: 16),
            AgeGroupDropdown(value: _age, onChanged: (a) => setState(() => _age = a)),
          ]),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(
            label: 'Xong',
            onPressed: () {
              if (_form.currentState!.validate()) Navigator.of(context).pop((_name.text.trim(), _age, _kind, _gender));
            },
          ),
        ],
      );
}

// ------------------------------------------------------------------ results

/// Four medal rows per category (gold, silver, two bronzes) picked from the registrations,
/// the second-screen podium, and "Cập nhật thành tích vào hồ sơ" with the QR certificate list.
class ResultsEditorDialog extends StatefulWidget {
  final String tournamentId;

  const ResultsEditorDialog({super.key, required this.tournamentId});

  @override
  State<ResultsEditorDialog> createState() => _ResultsEditorDialogState();
}

class _ResultsEditorDialogState extends State<ResultsEditorDialog> {
  String? _category;
  bool _screenOpen = false;
  bool _publishing = false;

  Future<void> _set(Tournament t, String category, int place, TournamentResult? current, String? registrationId) async {
    final state = AppScope.read(context);
    if (registrationId == null) {
      if (current?.id != null) await runWithFeedback(context, () => state.deleteResult(current!.id!));
      return;
    }
    final r = state.registrations.firstWhere((x) => x.id == registrationId);
    await runWithFeedback(
      context,
      () => state.saveResult(
        TournamentResult(
          tournamentId: t.id!,
          category: category,
          place: place,
          registrationId: r.id,
          athleteId: r.athleteId,
          clubId: r.clubId,
          fullName: r.fullName,
        ),
        id: current?.id,
      ),
    );
  }

  void _project(Tournament t, String category) {
    projectPodium(t.id!, category, open: !_screenOpen);
    setState(() => _screenOpen = true);
  }

  Future<void> _publish(Tournament t) async {
    final ok = await confirmDialog(
      context,
      title: 'Cập nhật thành tích vào hồ sơ',
      message: 'Ghi huy chương vào hồ sơ thành viên của các VĐV đạt giải ${t.name} và cấp giấy chứng nhận có mã QR?',
      confirmLabel: 'Cập nhật',
    );
    if (!ok || !mounted) return;
    setState(() => _publishing = true);
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final n = await state.publishTournamentResults(t.id!);
      messenger.showSnackBar(SnackBar(content: Text('Đã cập nhật $n thành tích và cấp giấy chứng nhận.')));
      if (mounted) await _certificates(state.tournamentById(t.id) ?? t);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(AppException.from(e).message), backgroundColor: UIColor.redText));
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  /// Undoes [_publish] (a mistaken or test update): medals out of the profiles, the QR certificates
  /// revoked. The results stay, to be fixed and updated again (which revives the same codes).
  Future<void> _unpublish(Tournament t) async {
    final state = AppScope.read(context);
    final ids = {for (final r in state.resultsOf(t.id)) r.id};
    final valid = state.certificates.where((c) => !c.forBelt && !c.revoked && ids.contains(c.resultId)).length;
    final ok = await confirmDialog(
      context,
      title: 'Hủy cập nhật vào hồ sơ',
      message: 'Dùng khi cập nhật nhầm hoặc thử nghiệm.\n\n'
          '• Huy chương của giải được gỡ khỏi hồ sơ thành viên (thành tích các CLB tự nhập vẫn giữ).\n'
          '• $valid giấy chứng nhận có mã QR bị thu hồi.\n'
          '• Kết quả thi đấu vẫn giữ nguyên; sửa xong thì bấm "Cập nhật thành tích vào hồ sơ" để cập nhật lại.',
      confirmLabel: 'Hủy cập nhật',
    );
    if (!ok || !mounted) return;
    var n = 0;
    final done = await runWithFeedback(context, () async => n = await state.unpublishTournamentResults(t.id!));
    if (!done || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Đã hủy cập nhật: huy chương đã gỡ khỏi hồ sơ, $n giấy chứng nhận đã thu hồi.'),
    ));
  }

  Future<void> _certificates(Tournament t) => showExportPreview(
        context,
        table: tournamentCertificatesExport(AppScope.read(context), t),
        fileName: exportFileName(['giay chung nhan', t.name]),
        initial: ExportFormat.excel,
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tournamentById(widget.tournamentId);
    if (t == null) {
      return AppDialog(title: 'Kết quả thi đấu', body: Text('Không tìm thấy giải đấu.', style: AppTextStyle.muted));
    }
    // 7 days after the tournament its results are read by masters only: nothing to edit here
    if (state.resultsArchived(t)) {
      return AppDialog(
        title: 'Kết quả thi đấu',
        subtitle: t.name,
        body: AppNotice(
          key: const ValueKey('results-archived-admin'),
          'Giải đã kết thúc quá 7 ngày: thành tích chỉ admin Liên đoàn xem được. Cần kiểm tra lại, '
          'hãy liên hệ admin Liên đoàn. Thành tích vẫn có trong hồ sơ thành viên và trang tra cứu.',
        ),
        actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
      );
    }
    final results = state.resultsOf(t.id);
    final category = t.categories.contains(_category) ? _category! : t.categories.firstOrNull;
    final team = category != null && t.isTeam(category);
    var regs = state.registrations
        .where((r) => r.tournamentId == t.id && r.category == category && !r.isCoach && r.id != null)
        .toList()
      ..sort((a, b) => team
          ? compareVi('${state.unitName(t.id, a.clubId)} ${a.teamNo ?? 1}', '${state.unitName(t.id, b.clubId)} ${b.teamNo ?? 1}')
          : compareVi(a.fullName, b.fullName));
    if (team) {
      // One entry per team (the first member stands for it; the server names the row "Đồng đội …").
      final seen = <String>{};
      regs = [for (final r in regs) if (seen.add(r.teamKey)) r];
    }
    int filled(String c) => results.where((r) => r.category == c).length;
    return AppDialog(
      title: 'Kết quả thi đấu',
      subtitle: '${t.name} · mỗi nội dung 4 huy chương: Vàng, Bạc, Đồng, Đồng',
      maxWidth: 760,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (t.categories.isEmpty)
          Text('Giải đấu chưa có nội dung thi đấu.', style: AppTextStyle.muted)
        else ...[
          // the medals Sportdata SET recorded, matched to the registrations, instead of picking each
          if (state.canManageTournament(t.id)) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: AppOutlineButton(
                key: const ValueKey('results-import-set'),
                label: 'Nhập kết quả từ SET',
                icon: Icons.upload_file_rounded,
                onPressed: () => showSetResultsImportDialog(context, t.id!),
              ),
            ),
            const SizedBox(height: 12),
          ],
          AppDropdown<String>(
            label: 'Nội dung',
            value: category,
            items: [for (final c in t.categories) (c, '${t.categoryLabel(c)}  (${filled(c)}/4)')],
            onChanged: (v) => setState(() => _category = v),
          ),
          const SizedBox(height: 14),
          if (regs.isEmpty)
            const AppNotice('Nội dung này chưa có vận động viên đăng ký.')
          else
            for (final place in const [1, 2, 3, 4]) _placeRow(t, category!, place, results, regs),
          if (team) ...[
            const SizedBox(height: 4),
            Text(
              'Nội dung đồng đội: chọn đội; khi cập nhật vào hồ sơ, mỗi thành viên của đội nhận thành tích và giấy chứng nhận riêng.',
              style: AppTextStyle.small,
            ),
          ],
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            AppButton(
              label: _screenOpen ? 'Chiếu nội dung này lên màn hình 2' : 'Mở màn hình 2 (bục trao huy chương)',
              icon: Icons.connected_tv_rounded,
              onPressed: category == null ? null : () => _project(t, category),
            ),
            AppOutlineButton(
              label: 'Sao chép link màn hình 2',
              icon: Icons.link_rounded,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: podiumUrl(t.id!, category)));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Đã sao chép. Mở link trên máy chiếu / màn hình thứ hai.')),
                );
              },
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            'Màn hình 2 hiện ảnh, tên VĐV và đơn vị trên 4 bục. Kéo cửa sổ sang màn hình thứ hai rồi bấm F11 để toàn màn hình; '
            'chọn nội dung khác ở đây rồi bấm "Chiếu" để đổi.',
            style: AppTextStyle.small,
          ),
        ],
      ]),
      // in the order of the work: write the medals into profiles, print the forms, export the sheet
      actions: [
        AppButton(
          key: const ValueKey('results-publish'),
          label: 'Cập nhật thành tích vào hồ sơ',
          icon: Icons.upgrade_rounded,
          loading: _publishing,
          onPressed: results.isEmpty ? null : () => _publish(t),
        ),
        // fill-in text and QR codes onto the organisers' printed forms
        if (results.isNotEmpty)
          AppOutlineButton(
            key: const ValueKey('results-print-forms'),
            label: 'In lên phôi',
            icon: Icons.print_outlined,
            onPressed: () => showCertificatePrintDialog(context, t),
          ),
        // the results sheet: every category with its four places, in the order the forms print
        AppOutlineButton(
          key: const ValueKey('results-export'),
          label: 'Xuất kết quả',
          icon: Icons.file_download_outlined,
          onPressed: () => showExportPreview(
            context,
            table: tournamentResultsExport(AppScope.read(context), t),
            fileName: exportFileName(['ket qua thi dau', t.name]),
            initial: ExportFormat.excel,
          ),
        ),
        if (t.resultsPublishedAt != null) ...[
          AppOutlineButton(label: 'Giấy chứng nhận (QR)', icon: Icons.qr_code_2_rounded, onPressed: () => _certificates(t)),
          if (state.canManageTournament(t.id))
            AppOutlineButton(
              key: const ValueKey('results-unpublish'),
              label: 'Hủy cập nhật vào hồ sơ',
              icon: Icons.undo_rounded,
              onPressed: _publishing ? null : () => _unpublish(t),
            ),
        ],
      ],
    );
  }

  Widget _placeRow(Tournament t, String category, int place, List<TournamentResult> results, List<Registration> regs) {
    final state = AppScope.of(context);
    final current = results.where((r) => r.category == category && r.place == place).firstOrNull;
    final taken = {
      for (final r in results)
        if (r.category == category && r.place != place) r.registrationId,
    };
    final value = regs.any((r) => r.id == current?.registrationId) ? current?.registrationId : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        Icon(Icons.military_tech_rounded, size: 30, color: placeColor(place)),
        const SizedBox(width: 6),
        SizedBox(width: 52, child: Text(placeLabel(place), style: AppTextStyle.bodyStrong)),
        Expanded(
          child: AppDropdown<String?>(
            value: value,
            hint: current == null ? (t.isTeam(category) ? 'Chọn đội' : 'Chọn vận động viên') : current.fullName,
            items: [
              (null, '— Chưa có —'),
              for (final r in regs)
                if (!taken.contains(r.id))
                  (
                    r.id,
                    t.isTeam(category)
                        ? '${state.unitName(t.id, r.clubId)} · Đội ${r.teamNo ?? 1} (${state.teamMembers(r.teamKey).map((m) => m.fullName).join(', ')})'
                        : '${r.fullName} · ${state.unitName(t.id, r.clubId)}',
                  ),
            ],
            onChanged: (id) => _set(t, category, place, current, id),
          ),
        ),
      ]),
    );
  }
}
