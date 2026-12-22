import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/widgets/common.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Mượn VĐV" on the tournament page. A club asks another club to lend one of its athletes for this
/// tournament; the home club (or the tournament's owners) agrees or refuses. Approved athletes are
/// offered in the borrower's profile picker, and in this tournament they compete only for it.
class AthleteLoansPanel extends StatelessWidget {
  final Tournament tournament;

  const AthleteLoansPanel({super.key, required this.tournament});

  /// Loans of [t] this session sees: a club's own both ways, every loan for staff without a club.
  static List<AthleteLoan> loansOf(AppState state, Tournament t) {
    final clubId = state.activeClubId;
    return [
      for (final l in state.athleteLoans)
        if (l.tournamentId == t.id && (clubId == null || l.fromClubId == clubId || l.toClubId == clubId)) l,
    ];
  }

  /// The active club may ask to borrow an athlete for [t].
  static bool canAsk(AppState state, Tournament t) =>
      state.activeClubId != null && state.canEditRegistrationsOf(t.id) && (t.isOpen || state.canManageTournament(t.id));

  /// Whether the "Mượn VĐV" tab has anything to show.
  static bool shows(AppState state, Tournament t) => canAsk(state, t) || loansOf(state, t).isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubId = state.activeClubId;
    final loans = [for (final l in state.athleteLoans) if (l.tournamentId == tournament.id) l];
    final canAsk = AthleteLoansPanel.canAsk(state, tournament);
    if (loans.isEmpty && !canAsk) return const SizedBox();
    // a club sees its own loans both ways; staff without a club chosen see every loan of the tournament
    final groups = clubId == null
        ? [('Phiếu mượn trong giải', loans)]
        : [
            ('CLB khác xin mượn VĐV của CLB mình', [for (final l in loans) if (l.fromClubId == clubId) l]),
            ('CLB mình mượn VĐV', [for (final l in loans) if (l.toClubId == clubId) l]),
          ];
    final shown = groups.where((g) => g.$2.isNotEmpty).toList();
    // a tab of the registration panel on the tournaments page
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Mượn VĐV',
          note: 'Võ sinh của CLB khác thi đấu cho CLB mình trong giải này khi CLB gốc đồng ý. '
              'Trong giải đó, võ sinh được mượn chỉ thi đấu cho CLB mượn.',
          trailing: canAsk
              ? AppOutlineButton(
                  label: 'Xin mượn VĐV',
                  icon: Icons.person_add_alt_1_outlined,
                  onPressed: () => showDialog<void>(context: context, builder: (_) => _RequestLoanDialog(tournament: tournament)),
                )
              : null,
        ),
        if (shown.isEmpty) ...[
          const SizedBox(height: 12),
          Text('Chưa có phiếu mượn nào.', style: AppTextStyle.muted),
        ],
        for (final (title, items) in shown) ...[
          const SizedBox(height: 16),
          Text('$title (${items.length})', style: AppTextStyle.label),
          const SizedBox(height: 8),
          for (final l in items) _LoanRow(loan: l),
        ],
      ]);
  }
}

/// One loan: who, from which club to which, its state and what the user may do with it.
class _LoanRow extends StatefulWidget {
  final AthleteLoan loan;

  const _LoanRow({required this.loan});

  @override
  State<_LoanRow> createState() => _LoanRowState();
}

class _LoanRowState extends State<_LoanRow> {
  bool _busy = false;

  Future<void> _act(Future<void> Function() action, String success) async {
    setState(() => _busy = true);
    await runWithFeedback(context, action, success: success);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _cancel() async {
    final l = widget.loan;
    final ok = await confirmDialog(
      context,
      title: 'Hủy phiếu mượn',
      message: 'Hủy phiếu mượn VĐV ${l.fullName} (CLB gốc ${l.fromClubName}, CLB mượn ${l.toClubName})?',
      confirmLabel: 'Hủy phiếu',
    );
    if (!ok || !mounted) return;
    await _act(() => AppScope.read(context).cancelAthleteLoan(l.id), 'Đã hủy phiếu mượn.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final l = widget.loan;
    final decide = l.isPending && state.canDecideLoan(l);
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${l.fullName} · ${l.birthYear}${l.gender == null ? '' : ' · ${l.gender}'}', style: AppTextStyle.bodyStrong),
      const SizedBox(height: 3),
      Text('CLB gốc: ${l.fromClubName} · CLB mượn: ${l.toClubName}', style: AppTextStyle.small),
      if (l.note != null) ...[
        const SizedBox(height: 3),
        Text('Ghi chú: ${l.note}', style: AppTextStyle.small),
      ],
      const SizedBox(height: 6),
      AppPill(l.status.label, red: !l.isApproved),
    ]);
    final actions = Wrap(spacing: 8, runSpacing: 8, children: [
      if (decide) ...[
        AppButton(
          label: 'Đồng ý',
          icon: Icons.check_rounded,
          loading: _busy,
          onPressed: () => _act(() => state.decideAthleteLoan(l.id, approve: true), 'Đã đồng ý cho mượn ${l.fullName}.'),
        ),
        AppOutlineButton(
          label: 'Từ chối',
          danger: true,
          onPressed: _busy ? null : () => _act(() => state.decideAthleteLoan(l.id, approve: false), 'Đã từ chối phiếu mượn.'),
        ),
      ],
      if (state.canCancelLoan(l)) AppOutlineButton(label: 'Hủy phiếu', compact: true, onPressed: _busy ? null : _cancel),
    ]);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.lineSoft), borderRadius: BorderRadius.circular(10)),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth < 560
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [info, const SizedBox(height: 10), actions])
            : Row(children: [Expanded(child: info), const SizedBox(width: 12), actions]),
      ),
    );
  }
}

/// Finds a member of another club (search by name, accents optional) and asks to borrow them.
class _RequestLoanDialog extends StatefulWidget {
  final Tournament tournament;

  const _RequestLoanDialog({required this.tournament});

  @override
  State<_RequestLoanDialog> createState() => _RequestLoanDialogState();
}

class _RequestLoanDialogState extends State<_RequestLoanDialog> {
  final _query = TextEditingController();
  final _note = TextEditingController();
  List<MemberSearchResult>? _results;
  MemberSearchResult? _picked;
  bool _searching = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.length < 2) {
      setState(() => _error = 'Nhập ít nhất 2 ký tự của họ tên.');
      return;
    }
    final state = AppScope.read(context);
    final own = state.clubName(state.activeClubId);
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final found = await state.repo.searchMembers(q);
      if (!mounted) return;
      setState(() {
        // members of the club asking are not borrowed
        _results = [for (final r in found) if (r.clubName != own) r];
        _picked = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _send() async {
    final picked = _picked;
    if (picked == null) return;
    final state = AppScope.read(context);
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => state.requestAthleteLoan(widget.tournament.id!, picked.id, toClubId: state.activeClubId, note: _note.text.trim()),
      success: 'Đã gửi phiếu mượn ${picked.fullName}. ${picked.clubName} sẽ nhận thông báo để đồng ý.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final results = _results;
    return AppDialog(
      title: 'Xin mượn VĐV',
      subtitle: 'Cho ${state.clubName(state.activeClubId)} mượn võ sinh của CLB khác trong ${widget.tournament.name}. '
          'CLB gốc nhận thông báo và quyết định đồng ý hay từ chối.',
      maxWidth: 560,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: AppTextField(
              key: const ValueKey('loan-search'),
              label: 'Họ tên võ sinh (không cần gõ dấu)',
              controller: _query,
              hint: 'VD: Nguyễn Văn An',
              onSubmitted: (_) => _search(),
            ),
          ),
          const SizedBox(width: 10),
          AppButton(label: 'Tìm', icon: Icons.search_rounded, loading: _searching, onPressed: _search),
        ]),
        if (_error != null) ...[const SizedBox(height: 10), AppNotice(_error!, error: true)],
        if (results != null) ...[
          const SizedBox(height: 14),
          if (results.isEmpty)
            Text('Không tìm thấy võ sinh nào của CLB khác.', style: AppTextStyle.muted)
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(
                child: Column(children: [
                  for (final r in results)
                    InkWell(
                      onTap: () => setState(() => _picked = r),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: _picked?.id == r.id ? UIColor.redSoft : null,
                          border: Border.all(color: _picked?.id == r.id ? UIColor.red : UIColor.lineSoft),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${r.fullName} · ${r.birthYear}${r.gender == null ? '' : ' · ${r.gender}'}', style: AppTextStyle.bodyStrong),
                          Text(r.clubName, style: AppTextStyle.small),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
        ],
        if (_picked != null) ...[
          const SizedBox(height: 12),
          AppTextField(label: 'Ghi chú cho CLB gốc (không bắt buộc)', controller: _note, maxLength: 300),
        ],
      ]),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppButton(
          label: 'Gửi phiếu mượn',
          icon: Icons.send_rounded,
          loading: _saving,
          onPressed: _picked == null || _saving ? null : _send,
        ),
      ],
    );
  }
}
