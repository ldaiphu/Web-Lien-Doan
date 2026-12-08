import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/board_admin.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/common.dart';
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

class _BoardSection extends StatelessWidget {
  const _BoardSection();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSectionHeader(
        title: 'Ban chấp hành liên đoàn',
        note: state.canSeePhones
            ? 'Thông tin liên hệ của thành viên Ban chấp hành.'
            : 'Số điện thoại chỉ hiển thị với tài khoản HLV trở lên.',
        trailing: state.isMaster
            ? AppOutlineButton(
                label: 'Quản lý BCH',
                icon: Icons.edit_outlined,
                compact: true,
                onPressed: () => showBoardAdminDialog(context),
              )
            : null,
      ),
      const SizedBox(height: 16),
      if (state.board.isEmpty)
        const AppPanel(
          child: AppEmptyState(
            icon: Icons.groups_2_outlined,
            title: 'Đang cập nhật',
            message: 'Danh sách Ban chấp hành liên đoàn sẽ hiển thị tại đây.',
          ),
        )
      else
        const BoardPyramid(),
    ]);
  }
}

/// Inside one tier: the admin's order first, then vice-chairmen before the general secretary, then by name.
int _pyramidOrder(BoardMember a, BoardMember b) {
  int secretary(BoardMember m) => (m.title ?? '').toLowerCase().contains('tổng thư ký') ? 1 : 0;
  if (a.sortOrder != b.sortOrder) return a.sortOrder.compareTo(b.sortOrder);
  if (secretary(a) != secretary(b)) return secretary(a).compareTo(secretary(b));
  return compareVi(a.fullName, b.fullName);
}

/// The board as a pyramid: chairman on top, vice-chairmen and the general secretary
/// below, then the other members.
class BoardPyramid extends StatelessWidget {
  const BoardPyramid({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return LayoutBuilder(builder: (context, box) {
      final phone = box.maxWidth < 640;
      final cardWidth = phone ? box.maxWidth : (box.maxWidth - 2 * 14) / 3;
      final tiers = [
        for (final tier in BoardTier.values) (tier, state.board.where((m) => m.tier == tier).toList()..sort(_pyramidOrder)),
      ].where((t) => t.$2.isNotEmpty).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, (tier, members)) in tiers.indexed) ...[
          if (i > 0)
            const Center(
              child: SizedBox(height: 22, child: VerticalDivider(width: 2, thickness: 2, color: UIColor.redLine)),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(tier.label.toUpperCase(), textAlign: TextAlign.center, style: AppTextStyle.eyebrow),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final m in members)
                SizedBox(width: cardWidth, child: BoardMemberCard(m, highlight: tier == BoardTier.chairman)),
            ],
          ),
        ],
      ]);
    });
  }
}

/// Photo, name, board title, workplace and (for accounts) phone of a board member.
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
    final placeholder = AppImagePlaceholder(width: 84, height: 112, text: '3×4');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: UIColor.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: highlight ? UIColor.red : UIColor.line, width: highlight ? 1.5 : 1),
        boxShadow: const [BoxShadow(color: UIColor.shadow, blurRadius: 18, offset: Offset(0, 5))],
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: m.photoPath == null
              ? placeholder
              : Image.network(
                  state.publicImageUrl(m.photoPath!),
                  width: 84,
                  height: 112,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => placeholder,
                ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (m.title != null) AppPill(m.title!, red: true),
            const SizedBox(height: 6),
            Text(m.fullName, style: AppTextStyle.h3),
            if (m.workplace != null) ...[
              const SizedBox(height: 6),
              _Line(Icons.business_outlined, m.workplace!),
            ],
            if (state.canSeePhones && m.phone != null) ...[
              const SizedBox(height: 4),
              InkWell(
                onTap: phones.isEmpty ? null : () => openUrl(telUrl(phones.first)),
                child: _Line(Icons.call_outlined, m.phone!),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _Line extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Line(this.icon, this.text);

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 15, color: UIColor.iconMuted)),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: AppTextStyle.muted)),
      ]);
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
