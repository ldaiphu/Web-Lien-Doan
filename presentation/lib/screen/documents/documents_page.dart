import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/document_widgets.dart';
import 'package:ui_kit/ui_kit.dart';

/// Files exchanged between clubs and the federation: decisions, applications, signed lists.
class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key});

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> with KeepOnBack {
  final _title = TextEditingController();
  final _search = TextEditingController();
  DocumentKind? _kind;
  String? _examId;
  String? _tournamentId;

  /// true: received, false: sent.
  bool _inbox = true;

  @override
  Map<String, Object?> keepOnBack() => {
        'documents-search': _search.text,
        'documents-kind': _kind,
        'documents-exam': _examId,
        'documents-tournament': _tournamentId,
        'documents-inbox': _inbox,
      };

  @override
  void restoreOnBack(Map<String, Object?> kept) {
    if (kept['documents-search'] case final String text) _search.text = text;
    _kind = kept['documents-kind'] as DocumentKind?;
    _examId = kept['documents-exam'] as String?;
    _tournamentId = kept['documents-tournament'] as String?;
    if (kept['documents-inbox'] case final bool inbox) _inbox = inbox;
  }

  @override
  void dispose() {
    _title.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.restoring) return const Center(child: CircularProgressIndicator());
    const header = AppPageHeader(
      eyebrow: 'Liên đoàn Karate tỉnh Lâm Đồng',
      title: 'Văn bản',
      subtitle: 'Trao đổi văn bản giữa câu lạc bộ và liên đoàn: quyết định thăng đai, đơn đăng ký, danh sách có chữ ký HLV. '
          'Bấm biểu tượng con mắt để xem trước trước khi tải hoặc in.',
    );
    if (!state.hasDataAccess) {
      return const PageBody(children: [
        header,
        SizedBox(height: 24),
        AccessGate(message: 'Đăng nhập để nhận quyết định của liên đoàn và gửi đơn, danh sách có chữ ký.'),
      ]);
    }
    final staff = state.isStaff;
    final received = state.visibleDocuments.where((d) => d.toFederation == staff).toList();
    final sent = state.visibleDocuments.where((d) => d.toFederation != staff).toList();
    final list = (_inbox ? received : sent)
        .where((d) => searchMatches('${d.title} ${d.fileName} ${state.clubName(d.clubId)}', _search.text))
        .toList();
    final phone = isPhone(context);

    Widget tab(bool inbox, String label, int count) => Expanded(
          child: Material(
            color: _inbox == inbox ? UIColor.white : UIColor.transparent,
            borderRadius: BorderRadius.circular(8),
            elevation: _inbox == inbox ? 1 : 0,
            shadowColor: UIColor.shadow,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _inbox = inbox),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  '$label ($count)',
                  textAlign: TextAlign.center,
                  style: AppTextStyle.label.copyWith(color: _inbox == inbox ? UIColor.ink : UIColor.textMuted),
                ),
              ),
            ),
          ),
        );

    return PageBody(children: [
      header,
      const SizedBox(height: 20),
      const ClubBar(),
      const SizedBox(height: 18),
      if (state.clubFullAccess || state.canManageExams || state.canManageTournaments) ...[
        _sendPanel(state),
        const SizedBox(height: 18),
      ],
      AppPanel(
        padding: EdgeInsets.all(phone ? 16 : 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              tab(true, staff ? 'Câu lạc bộ gửi lên' : 'Liên đoàn gửi', received.length),
              tab(false, staff ? 'Liên đoàn đã gửi' : 'Đã gửi liên đoàn', sent.length),
            ]),
          ),
          const SizedBox(height: 14),
          AppTextField(
            controller: _search,
            hint: 'Tìm theo tiêu đề, tên tệp, câu lạc bộ',
            prefixIcon: Icons.search_rounded,
            onChanged: (_) => setState(() {}),
          ),
          if (list.isEmpty)
            const AppEmptyState(icon: Icons.folder_open_outlined, title: 'Chưa có văn bản', message: 'Các văn bản sẽ hiển thị tại đây.')
          else
            for (final d in list) DocumentTile(doc: d),
        ]),
      ),
    ]);
  }

  Widget _sendPanel(AppState state) {
    final staff = state.isStaff;
    final kinds = staff
        ? [
            if (state.canManageExams) ...[DocumentKind.examPlan, DocumentKind.examDecision],
            if (state.canManageTournaments) DocumentKind.tournamentList,
            if (state.isMaster) DocumentKind.other,
          ]
        : const [DocumentKind.examApplication, DocumentKind.tournamentList, DocumentKind.other];
    final kind = kinds.contains(_kind) ? _kind! : kinds.first;
    final clubId = state.activeClubId;
    final linkExam = kind == DocumentKind.examApplication || kind == DocumentKind.examPlan || kind == DocumentKind.examDecision;
    final linkTournament = kind == DocumentKind.tournamentList;
    final title = _title.text.trim().isEmpty ? kind.label : _title.text.trim();
    final canSend = staff || clubId != null;
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: staff ? 'Gửi văn bản cho câu lạc bộ' : 'Gửi văn bản cho liên đoàn',
          note: staff
              ? 'Người nhận: ${clubId == null ? 'tất cả câu lạc bộ' : state.clubName(clubId)} (đổi ở thanh phía trên). PDF, ảnh, Word, Excel; tối đa 10 MB.'
              : 'PDF, ảnh chụp, Word hoặc Excel; tối đa 10 MB.',
        ),
        const SizedBox(height: 16),
        FormRow(children: [
          AppDropdown<DocumentKind>(
            label: 'Loại văn bản',
            value: kind,
            items: [for (final k in kinds) (k, k.label)],
            onChanged: (v) => setState(() => _kind = v),
          ),
          AppTextField(
            label: 'Tiêu đề',
            controller: _title,
            hint: kind.label,
            maxLength: 200,
            onChanged: (_) => setState(() {}),
          ),
        ]),
        if (linkExam || linkTournament) ...[
          const SizedBox(height: 16),
          linkExam
              ? AppDropdown<String?>(
                  label: 'Kỳ thi liên quan',
                  value: _examId,
                  hint: 'Không chọn',
                  items: [(null, 'Không chọn'), for (final e in state.beltExams) (e.id, '${e.name} · ${formatDate(e.examDate)}')],
                  onChanged: (v) => setState(() => _examId = v),
                )
              : AppDropdown<String?>(
                  label: 'Giải đấu liên quan',
                  value: _tournamentId,
                  hint: 'Không chọn',
                  items: [(null, 'Không chọn'), for (final t in state.tournaments) (t.id, t.name)],
                  onChanged: (v) => setState(() => _tournamentId = v),
                ),
        ],
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: canSend
              ? UploadDocumentButton(
                  label: 'Chọn tệp và gửi',
                  meta: ClubDocument(
                    clubId: clubId,
                    toFederation: !staff,
                    kind: kind,
                    examId: linkExam ? _examId : null,
                    tournamentId: linkTournament ? _tournamentId : null,
                    title: title,
                    fileName: '',
                  ),
                )
              : Text('Chọn câu lạc bộ trước khi gửi.', style: AppTextStyle.muted),
        ),
      ]),
    );
  }
}
