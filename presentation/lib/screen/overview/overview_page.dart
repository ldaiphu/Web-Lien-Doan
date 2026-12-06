import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// Public numbers: athlete profiles and per-tournament participation.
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
      final s = await AppScope.read(context).repo.tournamentStats(id);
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
      const AppPageHeader(
        eyebrow: 'Hồ sơ Karate Lâm Đồng',
        title: 'Tổng quan',
        subtitle: 'Theo dõi riêng số liệu hồ sơ võ sinh và tình hình tham gia giải đấu.',
      ),
      // The shell already shows load errors; avoid repeating the same message.
      if (_error != null && _error != state.loadError) ...[const SizedBox(height: 18), AppNotice(_error!, error: true)],
      const SizedBox(height: 26),
      const AppSectionHeader(title: 'Tổng hợp hồ sơ võ sinh', note: 'Số liệu hồ sơ, câu lạc bộ và chứng nhận cấp đai.'),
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
            caption: 'Nam / Nữ',
            icon: Icons.people_outline_rounded,
          ),
        ]),
    ]);
  }
}
