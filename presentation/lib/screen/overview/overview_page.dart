import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/board_admin.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/files.dart';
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
    final width = MediaQuery.sizeOf(context).width;
    final cols = width < 700 ? 1 : (width < 1250 ? 2 : 3);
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
        ResponsiveGrid(columns: cols, children: [for (final m in state.board) BoardMemberCard(m)]),
    ]);
  }
}

/// Photo, name, board title, workplace and (for accounts) phone of a board member.
class BoardMemberCard extends StatelessWidget {
  final BoardMember member;

  const BoardMemberCard(this.member, {super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = member;
    final phones = phoneNumbers(m.phone);
    final placeholder = AppImagePlaceholder(width: 84, height: 112, text: '3×4');
    return AppPanel(
      padding: const EdgeInsets.all(16),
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

/// "Tra cứu thành viên": photo, name, position, birth year, club, belt and achievements;
/// the phone only for club accounts and staff.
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
        note: 'Tìm theo họ tên hoặc tên câu lạc bộ (không cần gõ dấu).',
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
              for (final m in found) _MemberResult(m),
            ],
          ],
        ]),
      ),
    ]);
  }
}

class _MemberResult extends StatelessWidget {
  final MemberSearchResult m;

  const _MemberResult(this.m);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final phones = phoneNumbers(m.phone);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        StorageImage(path: m.portraitPath, width: 72, height: 96, placeholder: '3×4', radius: 8),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(m.fullName, style: AppTextStyle.h3),
              AppPill(m.positionLabel, red: m.position.isStaffOfClub),
            ]),
            const SizedBox(height: 6),
            Text('Năm sinh ${m.birthYear}${m.gender == null ? '' : ' · ${m.gender}'} · ${m.clubName}', style: AppTextStyle.muted),
            const SizedBox(height: 6),
            if (m.beltRank != null) BeltBadge(m.beltRank),
            if (state.canSeePhones && m.phone != null) ...[
              const SizedBox(height: 6),
              InkWell(
                onTap: phones.isEmpty ? null : () => openUrl(telUrl(phones.first)),
                child: _Line(Icons.call_outlined, m.phone!),
              ),
            ],
            if (m.achievements.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Thành tích', style: AppTextStyle.label),
              const SizedBox(height: 4),
              for (final a in m.achievements.take(6))
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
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
            ],
          ]),
        ),
      ]),
    );
  }
}
