import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/board_admin.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Tổng quan": the executive board, a public member search and, at the bottom,
/// the profile and tournament statistics.
class OverviewPage extends StatefulWidget {
  const OverviewPage({super.key});

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  OverviewStats? _stats;
  TournamentStats? _eventStats;
  String? _tournamentId;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final state = AppScope.read(context);
    try {
      final stats = await state.repo.overviewStats();
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _error = null;
      });
      _tournamentId ??= state.tournaments.isEmpty ? null : state.tournaments.first.id;
      await _loadEvent();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  Future<void> _loadEvent() async {
    final id = _tournamentId;
    if (id == null) {
      setState(() => _eventStats = null);
      return;
    }
    try {
      final s = await AppScope.read(context).tournamentStats(id);
      if (mounted && id == _tournamentId) setState(() => _eventStats = s);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // Tournaments may arrive after the first build.
    if (_tournamentId == null && state.tournaments.isNotEmpty && _stats != null) {
      _tournamentId = state.tournaments.first.id;
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadEvent());
    }
    final cols = isPhone(context) ? 1 : 3;
    final event = state.tournamentById(_tournamentId);
    String n(int? v) => v?.toString() ?? '…';
    return PageBody(children: [
      const AppPageHeader(title: 'Tổng quan'),
      // The shell already shows load errors; avoid repeating the same message.
      if (_error != null && _error != state.loadError) ...[const SizedBox(height: 18), AppNotice(_error!, error: true)],
      const SizedBox(height: 24),
      const _BoardSection(),
      const SizedBox(height: 34),
      const LegalDocumentsSection(),
      const SizedBox(height: 34),
      const MemberSearchSection(),
      const SizedBox(height: 34),
      const AppSectionHeader(title: 'Tổng hợp hồ sơ thành viên', note: 'Số liệu hồ sơ, câu lạc bộ và chứng nhận cấp đai.'),
      const SizedBox(height: 16),
      ResponsiveGrid(columns: cols, children: [
        AppStatCard(label: 'Tổng hồ sơ', value: n(_stats?.athletes), icon: Icons.people_outline_rounded),
        AppStatCard(label: 'Câu lạc bộ', value: n(_stats?.clubs), icon: Icons.apartment_outlined),
        AppStatCard(label: 'Có chứng nhận cấp đai', value: n(_stats?.certified), icon: Icons.workspace_premium_outlined, red: true),
      ]),
      const SizedBox(height: 34),
      AppSectionHeader(
        title: 'Tổng hợp số liệu giải đấu',
        note: 'Mỗi vận động viên được tính một lần trong từng giải, dù đăng ký nhiều nội dung.',
        trailing: SizedBox(
          width: isPhone(context) ? double.infinity : 260,
          child: AppDropdown<String>(
            label: 'Chọn giải đấu',
            value: _tournamentId,
            hint: 'Chọn giải đấu',
            items: [for (final t in state.tournaments) (t.id!, t.name)],
            onChanged: (v) {
              setState(() {
                _tournamentId = v;
                _eventStats = null;
              });
              _loadEvent();
            },
          ),
        ),
      ),
      const SizedBox(height: 16),
      if (state.tournaments.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.emoji_events_outlined,
            title: 'Chưa có giải đấu',
            message: 'Quản trị viên chưa tạo giải đấu nào.',
          ),
        )
      else
        ResponsiveGrid(columns: cols, children: [
          AppStatCard(
            label: 'Tên giải đấu',
            value: event?.name ?? '—',
            icon: Icons.emoji_events_outlined,
            red: true,
            textValue: true,
          ),
          AppStatCard(label: 'Tổng đơn vị tham gia', value: n(_eventStats?.clubs), icon: Icons.apartment_outlined),
          AppStatCard(
            label: 'Vận động viên Nam / Nữ',
            value: _eventStats == null ? '…' : '${_eventStats!.male} / ${_eventStats!.female}',
            caption: _eventStats == null ? 'Nam / Nữ' : 'Nam / Nữ · ${_eventStats!.coaches} HLV',
            icon: Icons.people_outline_rounded,
          ),
        ]),
    ]);
  }
}

// ------------------------------------------------------------------ board

/// "Ban chấp hành liên đoàn" on a background chosen by masters (a calm default otherwise),
/// with white cards so the details stay easy to read.
class _BoardSection extends StatelessWidget {
  const _BoardSection();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final bg = state.federation.boardBgPath;
    final phone = isPhone(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSectionHeader(
        title: 'Ban chấp hành liên đoàn',
        note: state.canSeeBoardDetails
            ? 'Thông tin liên hệ và trình độ chuyên môn của thành viên Ban chấp hành.'
            : 'Số điện thoại và trình độ chuyên môn chỉ hiển thị với tài khoản Trưởng CLB trở lên.',
        trailing: state.isMaster
            ? Wrap(spacing: 8, runSpacing: 8, children: [
                const BackgroundImageButton(which: FederationImage.boardBackground, label: 'Đổi ảnh nền'),
                AppOutlineButton(
                  label: 'Quản lý BCH',
                  icon: Icons.edit_outlined,
                  compact: true,
                  onPressed: () => showBoardAdminDialog(context),
                ),
              ])
            : null,
      ),
      const SizedBox(height: 16),
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(children: [
          Positioned.fill(
            child: bg == null
                ? const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [UIColor.sidebar, UIColor.sidebarActive, UIColor.ink],
                      ),
                    ),
                  )
                : Image.network(
                    state.publicImageUrl(bg),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const ColoredBox(color: UIColor.sidebar),
                  ),
          ),
          // keeps the cards and captions readable on any photo
          const Positioned.fill(child: ColoredBox(color: UIColor.boardShade)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: phone ? 12 : 24, vertical: phone ? 18 : 26),
            child: state.board.isEmpty
                ? const AppEmptyState(
                    icon: Icons.groups_2_outlined,
                    title: 'Đang cập nhật',
                    message: 'Danh sách Ban chấp hành liên đoàn sẽ hiển thị tại đây.',
                    light: true,
                  )
                : const BoardPyramid(),
          ),
        ]),
      ),
    ]);
  }
}

/// Order inside one tier: the second row follows the federation's order (accountant and
/// general secretary, vice-chairmen, control committee), then the admin's order, then by name.
int _pyramidOrder(BoardMember a, BoardMember b) {
  final ra = a.rank?.index ?? 99, rb = b.rank?.index ?? 99;
  if (ra != rb) return ra.compareTo(rb);
  if (a.sortOrder != b.sortOrder) return a.sortOrder.compareTo(b.sortOrder);
  return compareVi(a.fullName, b.fullName);
}

/// The board as a pyramid: chairman on top; accountant, general secretary, vice-chairmen
/// and control committee on the second row (at most two lines); the other members below.
class BoardPyramid extends StatelessWidget {
  const BoardPyramid({super.key});

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final phone = w < 640;
      final base = phone ? (w - _gap) / 2 : 190.0;
      // second row: as many per line as needed to stay within two lines
      double secondRow(int n) {
        final perLine = (n / 2).ceil().clamp(1, 99);
        final fit = (w - (perLine - 1) * _gap) / perLine;
        return fit.clamp(phone ? base : 130.0, base);
      }

      final tiers = [
        for (final tier in BoardTier.values) (tier, state.board.where((m) => m.tier == tier).toList()..sort(_pyramidOrder)),
      ].where((t) => t.$2.isNotEmpty).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, (tier, members)) in tiers.indexed) ...[
          if (i > 0)
            const Center(
              child: SizedBox(height: 22, child: VerticalDivider(width: 2, thickness: 2, color: UIColor.brandRing)),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              tier.label.toUpperCase(),
              textAlign: TextAlign.center,
              style: AppTextStyle.eyebrow.copyWith(color: UIColor.white),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: _gap,
            runSpacing: _gap,
            children: [
              for (final m in members)
                SizedBox(
                  width: switch (tier) {
                    BoardTier.chairman => phone ? w : 240.0,
                    BoardTier.deputy => secondRow(members.length),
                    BoardTier.member => base,
                  },
                  child: BoardMemberCard(m, highlight: tier == BoardTier.chairman),
                ),
            ],
          ),
        ],
      ]);
    });
  }
}

/// Photo, board title, name, workplace and, for Trưởng CLB accounts and above, the phone
/// number and professional qualification (with its files).
class BoardMemberCard extends StatelessWidget {
  final BoardMember member;

  /// Red outline (the chairman at the top of the pyramid).
  final bool highlight;

  const BoardMemberCard(this.member, {super.key, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = member;
    final phones = phoneNumbers(m.phone);
    final details = state.canSeeBoardDetails;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: highlight ? UIColor.red : UIColor.line, width: highlight ? 1.6 : 1),
        boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 18, offset: Offset(0, 5))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        LayoutBuilder(builder: (context, box) {
          final pw = (box.maxWidth * 0.62).clamp(70.0, 120.0);
          final placeholder = AppImagePlaceholder(width: pw, height: pw * 4 / 3, text: '3×4');
          return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: m.photoPath == null
                ? placeholder
                : Image.network(
                    state.publicImageUrl(m.photoPath!),
                    width: pw,
                    height: pw * 4 / 3,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => placeholder,
                  ),
          );
        }),
        const SizedBox(height: 10),
        if (m.title != null) AppPill(m.title!, red: true),
        const SizedBox(height: 6),
        Text(m.fullName, style: AppTextStyle.h3, textAlign: TextAlign.center),
        if (m.workplace != null) ...[
          const SizedBox(height: 6),
          _Line(Icons.business_outlined, m.workplace!),
        ],
        if (details && m.phone != null) ...[
          const SizedBox(height: 4),
          InkWell(
            onTap: phones.isEmpty ? null : () => openUrl(telUrl(phones.first)),
            child: _Line(Icons.call_outlined, m.phone!),
          ),
        ],
        if (details && m.qualification != null) ...[
          const SizedBox(height: 4),
          _Line(Icons.school_outlined, m.qualification!),
        ],
        if (details && m.qualificationPaths.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
            for (final (i, p) in m.qualificationPaths.indexed)
              AppOutlineButton(
                label: m.qualificationPaths.length == 1 ? 'Xem văn bằng' : 'Văn bằng ${i + 1}',
                icon: Icons.description_outlined,
                compact: true,
                onPressed: () => showFilePreview(
                  context,
                  title: 'Trình độ chuyên môn · ${m.fullName}',
                  fileName: p.split('/').last,
                  signedUrl: () => AppScope.read(context).boardFileUrl(p),
                ),
              ),
          ]),
        ],
      ]),
    );
  }
}

class _Line extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Line(this.icon, this.text);

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 15, color: UIColor.iconMuted)),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: AppTextStyle.muted, textAlign: TextAlign.center)),
      ]);
}

// ------------------------------------------------------------------ legal documents

/// "Hồ sơ pháp lý": public files of the federation; masters and the general secretary
/// upload, edit and delete them.
class LegalDocumentsSection extends StatelessWidget {
  const LegalDocumentsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final docs = [...state.legalDocuments]
      ..sort((a, b) => a.sortOrder != b.sortOrder ? a.sortOrder.compareTo(b.sortOrder) : compareVi(a.title, b.title));
    final manage = state.canManageLegalDocuments;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSectionHeader(
        title: 'Hồ sơ pháp lý',
        note: 'Quyết định thành lập, điều lệ, quy chế và các văn bản pháp lý của liên đoàn.',
        trailing: manage
            ? AppButton(
                label: 'Thêm hồ sơ',
                icon: Icons.upload_file_rounded,
                onPressed: () => showLegalDocumentDialog(context, null),
              )
            : null,
      ),
      const SizedBox(height: 16),
      if (docs.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.gavel_outlined,
            title: 'Đang cập nhật',
            message: 'Hồ sơ pháp lý của liên đoàn sẽ được đăng tại đây.',
          ),
        )
      else
        AppPanel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final (i, d) in docs.indexed)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  border: i == 0 ? null : const Border(top: BorderSide(color: UIColor.line)),
                ),
                child: Row(children: [
                  const AppIconBadge(Icons.gavel_outlined, red: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(d.title, style: AppTextStyle.bodyStrong),
                      if (d.note != null) Text(d.note!, style: AppTextStyle.small),
                      Text('${d.fileName} · ${formatDate(d.createdAt)}', style: AppTextStyle.small),
                    ]),
                  ),
                  AppIconButton(
                    icon: Icons.visibility_outlined,
                    tooltip: 'Xem / tải về',
                    onPressed: () => showFilePreview(
                      context,
                      title: d.title,
                      fileName: d.fileName,
                      signedUrl: () => AppScope.read(context).legalFileUrl(d),
                    ),
                  ),
                  if (manage) ...[
                    AppIconButton(icon: Icons.edit_outlined, tooltip: 'Sửa', onPressed: () => showLegalDocumentDialog(context, d)),
                    AppIconButton(
                      icon: Icons.delete_outline_rounded,
                      tooltip: 'Xóa',
                      onPressed: () async {
                        final ok = await confirmDialog(context, title: 'Xóa hồ sơ?', message: 'Xóa "${d.title}" và tệp đính kèm.');
                        if (ok && context.mounted) {
                          await runWithFeedback(context, () => AppScope.read(context).deleteLegalDocument(d), success: 'Đã xóa.');
                        }
                      },
                    ),
                  ],
                ]),
              ),
          ]),
        ),
    ]);
  }
}

Future<void> showLegalDocumentDialog(BuildContext context, LegalDocument? doc) =>
    showDialog(context: context, builder: (_) => _LegalDocumentDialog(doc: doc));

class _LegalDocumentDialog extends StatefulWidget {
  final LegalDocument? doc;

  const _LegalDocumentDialog({required this.doc});

  @override
  State<_LegalDocumentDialog> createState() => _LegalDocumentDialogState();
}

class _LegalDocumentDialogState extends State<_LegalDocumentDialog> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.doc?.title);
  late final _note = TextEditingController(text: widget.doc?.note);
  late final _order = TextEditingController(text: '${widget.doc?.sortOrder ?? (AppScope.read(context).legalDocuments.length + 1)}');
  PickedFile? _file;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _note, _order]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final f = await pickFile(accept: kDocumentAccept);
    if (f == null || !mounted) return;
    if (f.bytes.length > kDocumentMaxBytes) {
      setState(() => _error = 'Tệp quá lớn (tối đa 10 MB).');
      return;
    }
    setState(() {
      _file = f;
      _error = null;
      if (_title.text.trim().isEmpty) {
        final dot = f.name.lastIndexOf('.');
        _title.text = dot > 0 ? f.name.substring(0, dot) : f.name;
      }
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (widget.doc == null && _file == null) {
      setState(() => _error = 'Chọn tệp hồ sơ để tải lên.');
      return;
    }
    final d = LegalDocument(
      id: widget.doc?.id,
      title: _title.text,
      note: _note.text,
      filePath: widget.doc?.filePath ?? '',
      fileName: widget.doc?.fileName ?? '',
      sortOrder: int.tryParse(_order.text.trim()) ?? 0,
    );
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).saveLegalDocument(d, file: _file),
      success: 'Đã lưu hồ sơ "${d.title.trim()}".',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final current = _file?.name ?? widget.doc?.fileName;
    return AppDialog(
      title: widget.doc == null ? 'Thêm hồ sơ pháp lý' : 'Sửa hồ sơ pháp lý',
      subtitle: 'Hồ sơ công khai trên trang Tổng quan (PDF, Word, Excel hoặc ảnh, tối đa 10 MB).',
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            label: 'Tên hồ sơ *',
            controller: _title,
            maxLength: 200,
            validator: (v) => (v?.trim().isEmpty ?? true) ? 'Vui lòng nhập tên hồ sơ.' : null,
          ),
          const SizedBox(height: 14),
          FormRow(children: [
            AppTextField(label: 'Ghi chú (số, ngày ban hành…)', controller: _note, maxLength: 500),
            AppTextField(label: 'Thứ tự hiển thị', controller: _order, keyboardType: TextInputType.number, maxLength: 4),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Text(current ?? 'Chưa chọn tệp', style: AppTextStyle.body, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 10),
            AppOutlineButton(
              label: widget.doc == null ? 'Chọn tệp' : 'Thay tệp',
              icon: Icons.attach_file_rounded,
              compact: true,
              onPressed: _pick,
            ),
          ]),
          if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!, error: true)],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(label: 'Lưu', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}

// ------------------------------------------------------------------ member search

/// "Tra cứu thành viên": results show the photo, name and birth year; a click opens the
/// public profile (no phone number, no certificate data).
class MemberSearchSection extends StatefulWidget {
  const MemberSearchSection({super.key});

  @override
  State<MemberSearchSection> createState() => _MemberSearchSectionState();
}

class _MemberSearchSectionState extends State<MemberSearchSection> {
  final _query = TextEditingController();
  List<MemberSearchResult>? _found;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.length < 2) {
      setState(() => _error = 'Nhập ít nhất 2 ký tự của họ tên hoặc tên câu lạc bộ.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final found = await AppScope.read(context).searchMembers(q);
      if (mounted) setState(() => _found = found);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    final found = _found;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const AppSectionHeader(
        title: 'Tra cứu thành viên',
        note: 'Tìm theo họ tên hoặc tên câu lạc bộ (không cần gõ dấu). Bấm vào một người để xem hồ sơ.',
      ),
      const SizedBox(height: 14),
      AppPanel(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Flex(
            direction: phone ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: phone ? CrossAxisAlignment.stretch : CrossAxisAlignment.end,
            children: [
              Flexible(
                flex: phone ? 0 : 1,
                child: AppTextField(
                  label: 'Họ tên / câu lạc bộ',
                  controller: _query,
                  hint: 'VD: Nguyễn Văn An',
                  prefixIcon: Icons.search_rounded,
                  onSubmitted: (_) => _search(),
                ),
              ),
              SizedBox(width: 12, height: phone ? 12 : 0),
              AppButton(label: 'Tìm kiếm', icon: Icons.person_search_outlined, loading: _busy, onPressed: _search),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: AppTextStyle.muted.copyWith(color: UIColor.redText)),
          ],
          if (found != null) ...[
            const SizedBox(height: 16),
            if (found.isEmpty)
              const AppEmptyState(icon: Icons.person_off_outlined, title: 'Không tìm thấy', message: 'Thử tìm với họ tên đầy đủ hoặc tên câu lạc bộ.')
            else ...[
              Text('${found.length} kết quả${found.length >= 40 ? ' (hiển thị 40 kết quả đầu)' : ''}', style: AppTextStyle.small),
              const SizedBox(height: 10),
              LayoutBuilder(builder: (context, box) {
                final cols = box.maxWidth >= 900 ? 4 : (box.maxWidth >= 560 ? 3 : 2);
                final w = (box.maxWidth - (cols - 1) * 10) / cols;
                return Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final m in found) SizedBox(width: w, child: _MemberTile(m)),
                ]);
              }),
            ],
          ],
        ]),
      ),
    ]);
  }
}

/// Photo, name and birth year; opens the public profile.
class _MemberTile extends StatelessWidget {
  final MemberSearchResult m;

  const _MemberTile(this.m);

  @override
  Widget build(BuildContext context) => Material(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showDialog(context: context, builder: (_) => _MemberProfileDialog(m)),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              StorageImage(path: m.portraitPath, width: 48, height: 64, placeholder: '3×4', radius: 6),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.fullName, style: AppTextStyle.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text('Năm sinh ${m.birthYear}', style: AppTextStyle.small),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// Public profile from the member search: no phone number and no certificate data.
class _MemberProfileDialog extends StatelessWidget {
  final MemberSearchResult m;

  const _MemberProfileDialog(this.m);

  @override
  Widget build(BuildContext context) {
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(m.fullName, style: AppTextStyle.h2),
      const SizedBox(height: 6),
      AppPill(m.positionLabel, red: m.position.isStaffOfClub),
      const SizedBox(height: 10),
      _Line(Icons.cake_outlined, 'Năm sinh ${m.birthYear}${m.gender == null ? '' : ' · ${m.gender}'}'),
      const SizedBox(height: 4),
      _Line(Icons.groups_outlined, m.clubName),
      if (m.beltRank != null) ...[const SizedBox(height: 8), BeltBadge(m.beltRank)],
    ]);
    return AppDialog(
      title: 'Hồ sơ thành viên',
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(builder: (context, box) {
          final photo = StorageImage(path: m.portraitPath, width: 120, height: 160, placeholder: 'Ảnh 3×4', radius: 10);
          if (box.maxWidth < 360) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [photo, const SizedBox(height: 12), info]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [photo, const SizedBox(width: 16), Expanded(child: info)]);
        }),
        const SizedBox(height: 16),
        Text('Thành tích', style: AppTextStyle.label),
        const SizedBox(height: 6),
        if (m.achievements.isEmpty)
          Text('Chưa có thành tích được ghi nhận.', style: AppTextStyle.muted)
        else
          for (final a in m.achievements)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                MedalDot(a.medal),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${a.medal.label} · ${a.eventName}${a.category == null ? '' : ' · ${a.category}'}',
                    style: AppTextStyle.small,
                  ),
                ),
              ]),
            ),
      ]),
    );
  }
}
