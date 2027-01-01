import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/admin/tournament_admin.dart' show TournamentFormDialog;
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:presentation/widgets/search_pick_field.dart';
import 'package:presentation/widgets/web_payments.dart';
import 'package:ui_kit/ui_kit.dart';

/// Clubs ask to hold a tournament ("Tờ trình xin tổ chức giải"); the office approves it with a
/// numbered decision ("Quyết định cho phép tổ chức giải") or refuses it; the thư ký giải creates
/// the tournament from the decision. Every decision the site numbers is in the book of decisions.

// ------------------------------------------------------------------ papers

/// The club's request as a paper to print and sign.
OfficialLetter requestLetterOf(AppState state, TournamentRequest r) => tournamentRequestLetter(
      clubName: state.clubName(r.clubId),
      tournamentName: r.name,
      startDate: r.startDate,
      days: r.days,
      location: r.location,
      commune: r.commune,
      expectedAthletes: r.expectedAthletes,
      categories: r.categories,
      note: r.note,
      useWeb: r.useWeb,
      webFee: r.webFee,
      headName: clubHeadName(state, r.clubId),
      wording: state.formWording,
      createdAt: r.createdAt,
    );

/// The federation's decision allowing [r], with its number from the book.
OfficialLetter approvalDecisionOf(AppState state, TournamentRequest r) => tournamentApprovalDecision(
      clubName: state.clubName(r.clubId),
      tournamentName: r.name,
      startDate: r.startDate,
      days: r.days,
      location: r.location,
      commune: r.commune,
      requestDate: r.createdAt,
      number: r.decisionNo?.toString() ?? '',
      decisionDate: r.decisionDate,
      signerTitle: state.federation.signerTitle?.trim() ?? '',
      signerName: state.federation.signerName?.trim() ?? '',
      wording: state.formWording,
    );

Future<void> _showRequestLetter(BuildContext context, AppState state, TournamentRequest r) => showLetterPreview(
      context,
      letter: requestLetterOf(state, r),
      fileName: exportFileName(['to trinh xin to chuc giai', r.name]),
      keyPrefix: 'treq-letter',
      note: 'Khổ A4 đứng. In ra, Trưởng CLB ký tên và đóng dấu (nếu có). Tệp Word sửa được trước khi in.',
    );

Future<void> _showDecision(BuildContext context, AppState state, TournamentRequest r, {bool canSend = false}) => showLetterPreview(
      context,
      letter: approvalDecisionOf(state, r),
      fileName: exportFileName(['quyet dinh cho phep to chuc giai', r.name]),
      keyPrefix: 'treq-decision',
      note: 'Khổ A4 đứng. Số quyết định lấy từ sổ của liên đoàn; con dấu và chữ ký không in sẵn, ký và đóng dấu trên bản in.',
      sendLabel: 'Gửi bản tự tạo cho CLB',
      send: !canSend
          ? null
          : (Uint8List pdf) async {
              await state.sendDocument(
                ClubDocument(
                  clubId: r.clubId,
                  toFederation: false,
                  kind: DocumentKind.other,
                  title: 'Quyết định cho phép tổ chức giải (bản tự tạo, chưa ký) – ${r.name}',
                  fileName: '',
                ),
                PickedFile(pdf, '${exportFileName(['quyet dinh cho phep to chuc giai', r.name])}.pdf', kPdfMime),
              );
            },
    );

String _when(TournamentRequest r) {
  final range = r.days <= 1 ? formatDate(r.startDate) : '${formatDate(r.startDate)} – ${formatDate(r.startDate.add(Duration(days: r.days - 1)))}';
  return [range, if (r.location.trim().isNotEmpty) r.location.trim(), if (r.commune.trim().isNotEmpty) r.commune.trim()].join(' · ');
}

/// Whether the tournament runs on the federation's website, and the fee.
String _webLine(TournamentRequest r) =>
    r.useWeb! ? 'Dùng web Liên đoàn · phí ${formatVnd(r.webFee)}/giải' : 'Không dùng web Liên đoàn';

/// "Đến 100 VĐV: 200.000 đ · 101 đến 300 VĐV: …".
String _feeTiers(WebPrices p) => [for (final (i, l) in p.tierLabels.indexed) '$l: ${formatVnd(p.tournamentFees[i])}'].join(' · ');

Widget _statusPill(TournamentRequest r) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: switch (r.status) {
          TournamentRequestStatus.approved => UIColor.successSoft,
          TournamentRequestStatus.rejected => UIColor.redSoft,
          TournamentRequestStatus.pending => UIColor.iconBg,
        },
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        r.status.label,
        style: AppTextStyle.label.copyWith(
          color: switch (r.status) {
            TournamentRequestStatus.approved => UIColor.success,
            TournamentRequestStatus.rejected => UIColor.redText,
            TournamentRequestStatus.pending => UIColor.textMuted,
          },
        ),
      ),
    );

// ------------------------------------------------------------------ the club's side

/// "Xin tổ chức giải" on the "Giải đấu" page of a federation club's full account.
class ClubTournamentRequests extends StatelessWidget {
  const ClubTournamentRequests({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.canRequestTournament) return const SizedBox.shrink();
    final mine = state.tournamentRequests.where((r) => r.clubId == state.activeClubId).toList();
    return AppPanel(
      key: const ValueKey('club-tournament-requests'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const AppIconBadge(Icons.flag_outlined, red: true),
          const SizedBox(width: 12),
          Expanded(child: Text('Xin tổ chức giải', style: AppTextStyle.h3)),
        ]),
        const SizedBox(height: 8),
        Text(
          'Câu lạc bộ muốn tổ chức một giải: gửi tờ trình cho liên đoàn. Khi được duyệt, liên đoàn ra quyết định cho phép '
          '(có số)${state.webPrices.tournamentOpen ? '. Nếu dùng web Liên đoàn (phí mỗi giải: ${_feeTiers(state.webPrices)}), giải' : ' và giải'} được tạo trên web để các đơn vị đăng ký.',
          style: AppTextStyle.muted,
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            key: const ValueKey('treq-new'),
            label: 'Gửi tờ trình xin tổ chức giải',
            icon: Icons.add_rounded,
            onPressed: () => showTournamentRequestDialog(context),
          ),
        ),
        for (final r in mine) ...[
          const SizedBox(height: 12),
          _ClubRequestRow(request: r),
        ],
      ]),
    );
  }
}

class _ClubRequestRow extends StatelessWidget {
  final TournamentRequest request;

  const _ClubRequestRow({required this.request});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final r = request;
    return Container(
      key: ValueKey('treq-row:${r.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(r.name, style: AppTextStyle.bodyStrong)),
          const SizedBox(width: 8),
          _statusPill(r),
        ]),
        const SizedBox(height: 4),
        Text(_when(r), style: AppTextStyle.small),
        if (r.useWeb != null) Text(_webLine(r), style: AppTextStyle.small),
        if (webFeeStatus(state, r) case final fee?) Text(fee, key: ValueKey('treq-fee:${r.id}'), style: AppTextStyle.small),
        if (r.approved)
          Text(
            'Quyết định ${r.decisionLabel == null ? '' : 'số ${r.decisionLabel} '}ngày ${formatDate(r.decisionDate)}'
            '${r.tournamentId != null ? ' · giải đã được tạo trên web' : ''}',
            style: AppTextStyle.small.copyWith(color: UIColor.success),
          ),
        if (r.status == TournamentRequestStatus.rejected && (r.rejectReason ?? '').isNotEmpty)
          Text('Lý do: ${r.rejectReason}', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppOutlineButton(
            key: ValueKey('treq-letter:${r.id}'),
            label: 'Xem tờ trình',
            icon: Icons.description_outlined,
            compact: true,
            onPressed: () => _showRequestLetter(context, state, r),
          ),
          if (r.useWeb == true && state.webPrices.tournamentOpen && r.status != TournamentRequestStatus.rejected && state.webPaymentOfRequest(r.id) == null)
            AppButton(
              key: ValueKey('treq-pay:${r.id}'),
              label: 'Đóng phí web',
              icon: Icons.qr_code_2_rounded,
              onPressed: () => showWebFeeDialog(context, r),
            ),
          if (r.pending) ...[
            AppOutlineButton(
              key: ValueKey('treq-edit:${r.id}'),
              label: 'Sửa',
              icon: Icons.edit_outlined,
              compact: true,
              onPressed: () => showTournamentRequestDialog(context, request: r),
            ),
            AppOutlineButton(
              key: ValueKey('treq-delete:${r.id}'),
              label: 'Xóa',
              icon: Icons.delete_outline_rounded,
              compact: true,
              onPressed: () async {
                final ok = await confirmDialog(context, title: 'Xóa tờ trình', message: 'Xóa tờ trình "${r.name}"?');
                if (!ok || !context.mounted) return;
                await runWithFeedback(context, () => state.deleteTournamentRequest(r.id!), success: 'Đã xóa tờ trình.');
              },
            ),
          ],
          if (r.approved)
            AppOutlineButton(
              key: ValueKey('treq-decision:${r.id}'),
              label: 'Xem quyết định',
              icon: Icons.verified_outlined,
              compact: true,
              onPressed: () => _showDecision(context, state, r),
            ),
        ]),
      ]),
    );
  }
}

/// The club's request form: a new request, or [request] while it waits.
Future<void> showTournamentRequestDialog(BuildContext context, {TournamentRequest? request}) => showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RequestDialog(request: request),
    );

class _RequestDialog extends StatefulWidget {
  final TournamentRequest? request;

  const _RequestDialog({this.request});

  @override
  State<_RequestDialog> createState() => _RequestDialogState();
}

class _RequestDialogState extends State<_RequestDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _date = TextEditingController();
  final _days = TextEditingController(text: '1');
  final _location = TextEditingController();
  final _athletes = TextEditingController();
  final _categories = TextEditingController();
  final _note = TextEditingController();
  String? _commune;
  bool? _useWeb;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.request;
    if (r != null) {
      _name.text = r.name;
      _date.text = formatDate(r.startDate);
      _days.text = '${r.days}';
      _location.text = r.location;
      _athletes.text = r.expectedAthletes?.toString() ?? '';
      _categories.text = r.categories;
      _note.text = r.note;
      _useWeb = r.useWeb;
      _commune = r.commune.isEmpty ? null : r.commune;
    }
    // the website fee follows the number typed
    _athletes.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_name, _date, _days, _location, _athletes, _categories, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final state = AppScope.read(context);
    final r = TournamentRequest(
      id: widget.request?.id,
      clubId: widget.request?.clubId ?? state.activeClubId!,
      name: _name.text,
      startDate: parseDate(_date.text)!,
      days: int.parse(_days.text.trim()),
      location: _location.text,
      commune: _commune ?? '',
      expectedAthletes: int.tryParse(_athletes.text.trim()),
      categories: _categories.text,
      note: _note.text,
      useWeb: _useWeb,
    );
    setState(() => _saving = true);
    final ok = await runWithFeedback(context, () => state.saveTournamentRequest(r),
        success: widget.request == null ? 'Đã gửi tờ trình cho liên đoàn.' : 'Đã lưu tờ trình.');
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    final navigator = Navigator.of(context)..pop();
    // the fee's QR code comes right after the request that chose the website
    final sent = state.tournamentRequests
        .where((x) => x.useWeb == true && (r.id == null ? x.clubId == r.clubId && x.name == r.name.trim() && x.pending : x.id == r.id))
        .firstOrNull;
    if (sent != null && state.webPrices.tournamentOpen && state.webPaymentOfRequest(sent.id) == null) await showWebFeeDialog(navigator.context, sent);
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final prices = AppScope.of(context).webPrices;
    final athletes = int.tryParse(_athletes.text.trim());
    final old = widget.request;
    // a request already sent keeps its fee while its number of athletes stays
    final fee = athletes == null
        ? null
        : old?.webFee != null && old!.expectedAthletes == athletes ? old.webFee : prices.tournamentFee(athletes);
    return AppDialog(
      key: const ValueKey('treq-dialog'),
      title: widget.request == null ? 'Tờ trình xin tổ chức giải' : 'Sửa tờ trình xin tổ chức giải',
      subtitle: 'Liên đoàn xem và duyệt; khi đã duyệt thì không sửa được nữa.',
      maxWidth: 640,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            key: const ValueKey('treq-name'),
            label: 'Tên giải *',
            controller: _name,
            maxLength: 200,
            hint: 'VD: Giải Karate các CLB mở rộng năm 2027',
            validator: (v) => (v ?? '').trim().length < 3 ? 'Nhập tên giải.' : null,
          ),
          const SizedBox(height: 12),
          FormRow(children: [
            DateField(
              key: const ValueKey('treq-date'),
              label: 'Ngày bắt đầu *',
              controller: _date,
              required: true,
              firstDate: today,
              lastDate: DateTime(today.year + 3, 12, 31),
            ),
            AppTextField(
              key: const ValueKey('treq-days'),
              label: 'Số ngày *',
              controller: _days,
              keyboardType: TextInputType.number,
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                return n == null || n < 1 || n > 30 ? 'Từ 1 đến 30 ngày.' : null;
              },
            ),
          ]),
          const SizedBox(height: 12),
          AppTextField(
            key: const ValueKey('treq-location'),
            label: 'Địa điểm *',
            controller: _location,
            maxLength: 300,
            hint: 'VD: Nhà thi đấu …, số … đường …',
            validator: (v) => (v ?? '').trim().length < 2 ? 'Nhập địa điểm.' : null,
          ),
          const SizedBox(height: 12),
          FormRow(children: [
            SearchPickField(
              key: const ValueKey('treq-commune'),
              label: 'Xã, phường, đặc khu',
              title: 'Xã, phường, đặc khu tổ chức giải (tỉnh Lâm Đồng)',
              hint: 'Chọn xã, phường, đặc khu',
              value: _commune,
              options: kLamDongCommunes,
              onChanged: (v) => setState(() => _commune = v),
            ),
            AppTextField(
              key: const ValueKey('treq-athletes'),
              label: 'Số VĐV dự kiến',
              controller: _athletes,
              keyboardType: TextInputType.number,
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return _useWeb == true ? 'Nhập số VĐV để tính phí web.' : null;
                final n = int.tryParse(t);
                return n == null || n < 1 || n > 5000 ? 'Từ 1 đến 5000.' : null;
              },
            ),
          ]),
          const SizedBox(height: 12),
          AppTextField(
            key: const ValueKey('treq-categories'),
            label: 'Nội dung thi đấu dự kiến (mỗi dòng một nội dung)',
            controller: _categories,
            maxLines: 5,
            maxLength: 4000,
            hint: 'VD: Kata cá nhân nam, nữ các lứa tuổi',
          ),
          // asked while masters keep the fee on, and on a request that answered it
          if (prices.tournamentOpen || old?.useWeb != null) ...[const SizedBox(height: 12), FormField<bool>(
            initialValue: _useWeb,
            validator: (v) => v == null ? 'Chọn có hoặc không.' : null,
            builder: (field) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Sử dụng web Liên đoàn để tổ chức giải *', style: AppTextStyle.label),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (value, label) in [(true, fee == null ? 'Có' : 'Có, phí ${formatVnd(fee)}/giải'), (false, 'Không sử dụng')])
                  ChoiceChip(
                    key: ValueKey('treq-web:$value'),
                    label: Text(label, style: AppTextStyle.small),
                    selected: _useWeb == value,
                    onSelected: (_) {
                      setState(() => _useWeb = value);
                      field.didChange(value);
                    },
                  ),
              ]),
              const SizedBox(height: 4),
              Text(
                'Phí mỗi giải theo số VĐV dự kiến: ${_feeTiers(prices)}.\n'
                'Gồm đăng ký VĐV, thẻ, bốc thăm, kết quả và trao huy chương trên web. Không sử dụng thì giải không được tạo trên web. '
                'Mã QR chuyển khoản hiện ngay sau khi gửi tờ trình.',
                style: AppTextStyle.small,
              ),
              if (field.hasError) Text(field.errorText!, style: AppTextStyle.small.copyWith(color: UIColor.redText)),
            ]),
          )],
          const SizedBox(height: 12),
          AppTextField(
            key: const ValueKey('treq-note'),
            label: 'Đề xuất khác',
            controller: _note,
            maxLines: 3,
            maxLength: 2000,
          ),
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: _saving ? null : () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('treq-save'),
          label: widget.request == null ? 'Gửi tờ trình' : 'Lưu',
          icon: Icons.send_rounded,
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ the federation's side

/// "Tờ trình xin tổ chức giải" at the top of the admin tab "Giải đấu": the office approves or
/// refuses; the thư ký giải creates the tournament from an approved one.
class TournamentRequestsAdmin extends StatefulWidget {
  const TournamentRequestsAdmin({super.key});

  @override
  State<TournamentRequestsAdmin> createState() => _TournamentRequestsAdminState();
}

class _TournamentRequestsAdminState extends State<TournamentRequestsAdmin> {
  bool _showDone = false;

  Future<void> _approve(AppState state, TournamentRequest r) async {
    final date = await showDialog<DateTime>(context: context, builder: (_) => _ApproveDialog(request: r));
    if (date == null || !mounted) return;
    await runWithFeedback(context, () => state.decideTournamentRequest(r.id!, approve: true, date: date),
        success: 'Đã duyệt và cấp số quyết định: bấm "Quyết định" để in hoặc gửi CLB.');
  }

  Future<void> _reject(AppState state, TournamentRequest r) async {
    final reason = await showDialog<String>(context: context, builder: (_) => const _RejectDialog());
    if (reason == null || !mounted) return;
    await runWithFeedback(context, () => state.decideTournamentRequest(r.id!, approve: false, reason: reason),
        success: 'Đã trả lời CLB: chưa duyệt.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.canViewTournamentRequests) return const SizedBox.shrink();
    final all = state.tournamentRequests;
    final waiting = all.where((r) => r.pending).toList();
    // still to act on: waiting ones, and approved ones whose tournament is not made yet
    final open = all.where((r) => r.pending || r.needsTournament).toList();
    final shown = _showDone ? all : open;
    if (all.isEmpty && !state.canViewDecisionBook) return const SizedBox.shrink();
    return AppPanel(
      key: const ValueKey('tournament-requests-admin'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const AppIconBadge(Icons.flag_outlined, red: true),
          Text('Tờ trình xin tổ chức giải (${waiting.length} chờ duyệt)', style: AppTextStyle.h3),
          if (state.canViewDecisionBook)
            AppOutlineButton(
              key: const ValueKey('decision-book-open'),
              label: 'Sổ số quyết định',
              icon: Icons.menu_book_outlined,
              compact: true,
              onPressed: () => showDecisionBookDialog(context),
            ),
        ]),
        const SizedBox(height: 8),
        Text(
          state.canDecideTournamentRequests
              ? 'Duyệt thì web cấp số quyết định tiếp theo trong sổ của năm và tạo quyết định cho phép tổ chức giải để in, ký '
                  'và gửi CLB. Thư ký giải tạo giải trên web từ quyết định đó.'
              : 'Các CLB gửi tờ trình; Văn phòng Liên đoàn duyệt. Giải được tạo từ quyết định đã duyệt.',
          style: AppTextStyle.muted,
        ),
        if (all.length > open.length)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('treq-show-done'),
              onPressed: () => setState(() => _showDone = !_showDone),
              child: Text(_showDone ? 'Chỉ hiện tờ trình còn việc cần làm' : 'Hiện cả tờ trình đã xử lý xong', style: AppTextStyle.label),
            ),
          ),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Không có tờ trình nào cần xử lý.', key: const ValueKey('treq-none'), style: AppTextStyle.small),
          ),
        for (final r in shown) ...[const SizedBox(height: 10), _adminRow(state, r)],
      ]),
    );
  }

  Widget _adminRow(AppState state, TournamentRequest r) {
    return Container(
      key: ValueKey('treq-admin:${r.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.name, style: AppTextStyle.bodyStrong),
              Text('${state.clubName(r.clubId)} · ${_when(r)}', style: AppTextStyle.small),
              if (r.useWeb != null) Text(_webLine(r), key: ValueKey('treq-web-line:${r.id}'), style: AppTextStyle.small),
              if (webFeeStatus(state, r) case final fee?) Text(fee, key: ValueKey('treq-admin-fee:${r.id}'), style: AppTextStyle.small),
              if (r.expectedAthletes != null) Text('Dự kiến ${r.expectedAthletes} VĐV', style: AppTextStyle.small),
              if (r.approved)
                Text('Quyết định ${r.decisionLabel == null ? '' : 'số ${r.decisionLabel} '}ngày ${formatDate(r.decisionDate)}',
                    style: AppTextStyle.small.copyWith(color: UIColor.success)),
              if (r.status == TournamentRequestStatus.rejected && (r.rejectReason ?? '').isNotEmpty)
                Text('Lý do: ${r.rejectReason}', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
            ]),
          ),
          const SizedBox(width: 8),
          _statusPill(r),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppOutlineButton(
            key: ValueKey('treq-letter:${r.id}'),
            label: 'Xem tờ trình',
            icon: Icons.description_outlined,
            compact: true,
            onPressed: () => _showRequestLetter(context, state, r),
          ),
          if (r.pending && state.canDecideTournamentRequests) ...[
            AppButton(
              key: ValueKey('treq-approve:${r.id}'),
              label: 'Duyệt & cấp số',
              icon: Icons.check_rounded,
              onPressed: () => _approve(state, r),
            ),
            AppOutlineButton(
              key: ValueKey('treq-reject:${r.id}'),
              label: 'Không duyệt',
              icon: Icons.close_rounded,
              compact: true,
              onPressed: () => _reject(state, r),
            ),
          ],
          if (r.useWeb == true && state.isMaster && r.status != TournamentRequestStatus.rejected && state.webPaymentOfRequest(r.id) == null)
            AppOutlineButton(
              key: ValueKey('treq-fee-paid:${r.id}'),
              label: 'Đã thu phí web',
              icon: Icons.payments_outlined,
              compact: true,
              onPressed: () async {
                final ok = await confirmDialog(context,
                    title: 'Đã thu phí web',
                    message: 'Ghi nhận đã thu ${formatVnd(r.webFee)} của ${state.clubName(r.clubId)} cho giải "${r.name}"?',
                    confirmLabel: 'Đã thu');
                if (!ok || !mounted) return;
                await runWithFeedback(
                    context, () => state.recordWebPayment(WebPaymentKind.tournament, amount: r.webFee!, requestId: r.id),
                    success: 'Đã ghi vào sổ "VIP & phí web".');
              },
            ),
          if (r.approved) ...[
            AppOutlineButton(
              key: ValueKey('treq-decision:${r.id}'),
              label: 'Quyết định',
              icon: Icons.verified_outlined,
              compact: true,
              onPressed: () => _showDecision(context, state, r, canSend: state.canDecideTournamentRequests),
            ),
            if (r.needsTournament && state.canCreateTournaments)
              AppOutlineButton(
                key: ValueKey('treq-create:${r.id}'),
                label: 'Tạo giải từ quyết định',
                icon: Icons.add_circle_outline_rounded,
                compact: true,
                onPressed: () => showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => TournamentFormDialog(request: r, requestDecision: r.decisionLabel),
                ),
              ),
            if (r.tournamentId != null)
              Text('Đã tạo giải: ${state.tournamentById(r.tournamentId)?.name ?? ''}',
                  key: ValueKey('treq-linked:${r.id}'), style: AppTextStyle.small.copyWith(color: UIColor.success)),
          ],
        ]),
      ]),
    );
  }
}

class _ApproveDialog extends StatefulWidget {
  final TournamentRequest request;

  const _ApproveDialog({required this.request});

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  final _date = TextEditingController(text: formatDate(DateTime.now()));
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        key: const ValueKey('treq-approve-dialog'),
        title: 'Duyệt tờ trình',
        subtitle: widget.request.name,
        maxWidth: 480,
        body: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DateField(key: const ValueKey('treq-decision-date'), label: 'Ngày ra quyết định *', controller: _date, required: true),
            const SizedBox(height: 10),
            Text(
              'Web cấp số quyết định tiếp theo trong sổ của năm đó, báo cho CLB và mở quyết định để in hoặc gửi CLB.',
              style: AppTextStyle.small,
            ),
          ]),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(
            key: const ValueKey('treq-approve-confirm'),
            label: 'Duyệt & cấp số',
            onPressed: () {
              if (_form.currentState!.validate()) Navigator.of(context).pop(parseDate(_date.text));
            },
          ),
        ],
      );
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog();

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        key: const ValueKey('treq-reject-dialog'),
        title: 'Không duyệt tờ trình',
        subtitle: 'CLB nhận thông báo kèm lý do.',
        maxWidth: 480,
        body: AppTextField(key: const ValueKey('treq-reject-reason'), label: 'Lý do', controller: _reason, maxLines: 3, maxLength: 1000),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(
            key: const ValueKey('treq-reject-confirm'),
            label: 'Không duyệt',
            onPressed: () => Navigator.of(context).pop(_reason.text.trim()),
          ),
        ],
      );
}

// ------------------------------------------------------------------ the book of decision numbers

/// "Sổ số quyết định": every number the site gave, by year, the next number, and fixes.
Future<void> showDecisionBookDialog(BuildContext context) => showDialog(context: context, builder: (_) => const _DecisionBook());

class _DecisionBook extends StatefulWidget {
  const _DecisionBook();

  @override
  State<_DecisionBook> createState() => _DecisionBookState();
}

class _DecisionBookState extends State<_DecisionBook> {
  late int _year = DateTime.now().year;
  int? _next;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = AppScope.read(context);
    setState(() => _loading = true);
    int? next;
    try {
      next = await state.decisionSeriesNext(_year);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _next = next;
      _loading = false;
    });
  }

  Future<void> _setNext(AppState state) async {
    final n = await _askNumber(context, title: 'Số quyết định tiếp theo năm $_year',
        note: 'Nhập số kế tiếp trong sổ quyết định của liên đoàn (số đã cấp trên giấy cộng 1).', initial: _next);
    if (n == null || !mounted) return;
    final ok = await runWithFeedback(context, () => state.setDecisionSeries(_year, n), success: 'Đã đặt số tiếp theo.');
    if (ok) await _load();
  }

  Future<void> _renumber(AppState state, DecisionNumber d) async {
    final n = await _askNumber(context, title: 'Sửa số quyết định', note: d.title, initial: d.number);
    if (n == null || n == d.number || !mounted) return;
    final ok = await runWithFeedback(context, () => state.renumberDecision(d.id, n), success: 'Đã sửa số quyết định.');
    if (ok) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final years = {DateTime.now().year, _year, for (final d in state.decisionNumbers) d.year}.toList()..sort((a, b) => b.compareTo(a));
    final rows = state.decisionNumbers.where((d) => d.year == _year).toList()..sort((a, b) => b.number.compareTo(a.number));
    final manage = state.canDecideTournamentRequests;
    return AppDialog(
      key: const ValueKey('decision-book'),
      title: 'Sổ số quyết định',
      subtitle: 'Số các quyết định web đã cấp (…/QĐ-LĐKRT), mỗi năm một sổ.',
      maxWidth: 760,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
          SizedBox(
            width: 140,
            child: AppDropdown<int>(
              key: const ValueKey('decision-year'),
              label: 'Năm',
              value: _year,
              items: [for (final y in years) (y, '$y')],
              onChanged: (y) {
                if (y == null) return;
                setState(() => _year = y);
                _load();
              },
            ),
          ),
          Text(
            key: const ValueKey('decision-next'),
            _loading ? 'Đang đọc…' : (_next == null ? 'Chưa đặt số tiếp theo: số đầu tiên là 1.' : 'Số tiếp theo: $_next'),
            style: AppTextStyle.bodyStrong,
          ),
          if (manage)
            AppOutlineButton(
              key: const ValueKey('decision-series-set'),
              label: 'Đặt số tiếp theo',
              icon: Icons.edit_outlined,
              compact: true,
              onPressed: () => _setNext(state),
            ),
        ]),
        const SizedBox(height: 14),
        if (rows.isEmpty)
          Text('Năm $_year chưa cấp số quyết định nào trên web.', key: const ValueKey('decision-none'), style: AppTextStyle.small)
        else
          for (final d in rows)
            Container(
              key: ValueKey('decision-row:${d.id}'),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: UIColor.line))),
              child: Row(children: [
                SizedBox(width: 120, child: Text(d.label, style: AppTextStyle.bodyStrong)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.title, style: AppTextStyle.body),
                    Text('${DecisionKind.label(d.kind)} · cấp ngày ${formatDate(d.issuedAt)}', style: AppTextStyle.small),
                  ]),
                ),
                if (manage)
                  AppOutlineButton(
                    key: ValueKey('decision-renumber:${d.id}'),
                    label: 'Sửa số',
                    compact: true,
                    onPressed: () => _renumber(state, d),
                  ),
              ]),
            ),
      ]),
      actions: [AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop())],
    );
  }
}

Future<int?> _askNumber(BuildContext context, {required String title, required String note, int? initial}) =>
    showDialog<int>(context: context, builder: (_) => _NumberDialog(title: title, note: note, initial: initial));

class _NumberDialog extends StatefulWidget {
  final String title;
  final String note;
  final int? initial;

  const _NumberDialog({required this.title, required this.note, this.initial});

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final _number = TextEditingController(text: widget.initial?.toString() ?? '');
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        key: const ValueKey('decision-number-dialog'),
        title: widget.title,
        subtitle: widget.note,
        maxWidth: 420,
        body: Form(
          key: _form,
          child: AppTextField(
            key: const ValueKey('decision-number'),
            label: 'Số',
            controller: _number,
            keyboardType: TextInputType.number,
            validator: (v) {
              final n = int.tryParse((v ?? '').trim());
              return n == null || n < 1 || n > 9999999 ? 'Nhập một số từ 1.' : null;
            },
          ),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(
            key: const ValueKey('decision-number-save'),
            label: 'Lưu',
            onPressed: () {
              if (_form.currentState!.validate()) Navigator.of(context).pop(int.parse(_number.text.trim()));
            },
          ),
        ],
      );
}
