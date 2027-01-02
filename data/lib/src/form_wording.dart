/// Wording of the papers the site makes (requests, decisions, reports): the federation's office may
/// rewrite these passages; the names, dates and numbers in them are filled in by the site.
library;

import 'vi_text.dart';

/// A paper the site makes on the federation's form.
enum OfficialForm {
  examRequest('Tờ trình tổ chức thi lên đai', 'Câu lạc bộ', 'Thi thăng đai > kỳ thi của câu lạc bộ > bước 1'),
  examBoard('Quyết định thành lập Ban giám khảo', 'Văn phòng Liên đoàn', 'Thi thăng đai > kỳ thi > bước 2'),
  examResult('Quyết định công nhận kết quả thi', 'Văn phòng Liên đoàn', 'Thi thăng đai > "Chấm kết quả"'),
  tournamentRequest('Tờ trình xin tổ chức giải', 'Câu lạc bộ', 'Giải đấu > "Gửi tờ trình xin tổ chức giải"'),
  tournamentApproval('Quyết định cho phép tổ chức giải', 'Văn phòng Liên đoàn', 'Quản trị viên > Giải đấu > tờ trình đã duyệt'),
  tournamentPlan('Quyết định tổ chức giải', 'Thư ký giải', 'Quản trị viên > Giải đấu > "Quyết định của giải"'),
  tournamentCommittee('Quyết định thành lập Ban tổ chức giải', 'Thư ký giải', 'Quản trị viên > Giải đấu > "Quyết định của giải"'),
  tournamentReport('Báo cáo kết quả giải', 'Ban tổ chức giải', 'Quản trị viên > Giải đấu > "Báo cáo gửi Liên đoàn"'),
  entryList('Danh sách đăng ký thi đấu', 'Câu lạc bộ, đơn vị', 'Giải đấu > "Danh sách có chữ ký"');

  final String label;

  /// Who makes it.
  final String maker;

  /// Where on the site.
  final String place;

  const OfficialForm(this.label, this.maker, this.place);

  /// The passages of this paper alone, in the order they print.
  List<FormPassage> get passages => [for (final p in FormPassage.values) if (p.form == this) p];

  /// The shared passages it prints.
  List<FormPassage> get shared => switch (this) {
        examRequest => const [FormPassage.programGround],
        tournamentRequest || tournamentReport || entryList => const [],
        _ => const [FormPassage.rulesGround, FormPassage.proposer, FormPassage.effect],
      };
}

/// One passage that can be rewritten. `{…}` in [original] is filled in by the site.
enum FormPassage {
  // shared by several papers
  rulesGround('shared.rules_ground', null, 'Căn cứ Quy chế của Liên đoàn',
      'Căn cứ Quyết định số 03/QĐ-LĐKRT ngày 16/01/2026 của Liên đoàn Karate tỉnh Lâm Đồng '
          'về việc Ban hành Quy chế tổ chức và hoạt động;'),
  programGround('shared.program_ground', null, 'Căn cứ Chương trình huấn luyện và thi lên đai',
      'Căn cứ Quyết định số 05/QĐ-LĐKRT ngày 16/01/2026 của Liên đoàn Karate tỉnh Lâm Đồng '
          'về việc ban hành Chương trình huấn luyện và thi lên đai.'),
  proposer('shared.proposer', null, 'Người đề nghị', 'Theo đề nghị của Tổng thư ký Liên đoàn Karate tỉnh Lâm Đồng,'),
  effect('shared.effect', null, 'Điều khoản hiệu lực', 'Quyết định này có hiệu lực kể từ ngày ký.'),

  examRequestIntro('exam_request.intro', OfficialForm.examRequest, 'Lời mở đầu',
      'Câu lạc bộ Karate {câu lạc bộ} kính trình Ban chấp hành Liên đoàn về việc tổ chức kỳ thi lên đai '
          'với các nội dung như sau:'),
  examRequestClosing('exam_request.closing', OfficialForm.examRequest, 'Lời đề nghị',
      'Câu lạc bộ Karate {câu lạc bộ} rất mong nhận được sự quan tâm của Ban chấp hành Liên đoàn và cử '
          'Ban giám khảo chấm thi kỳ thi lên đai do Câu lạc bộ tổ chức.'),
  examRequestThanks('exam_request.thanks', OfficialForm.examRequest, 'Lời kết', 'Trân trọng!'),
  examRequestRecipients('exam_request.recipients', OfficialForm.examRequest, 'Nơi nhận', '- Như trên;\n- Lưu: CLB.', lines: true),

  examBoardSubject('exam_board.subject', OfficialForm.examBoard, 'Trích yếu',
      'Về việc thành lập Ban giám khảo kỳ thi lên đai tại {nơi thi}'),
  examBoardGround('exam_board.request_ground', OfficialForm.examBoard, 'Căn cứ Tờ trình của câu lạc bộ',
      'Căn cứ Tờ trình số {số tờ trình}/TTr-CLB ngày {ngày tờ trình} của Câu lạc bộ Karate {câu lạc bộ} '
          'về việc tổ chức kỳ thi lên đai.'),
  examBoardArticle1('exam_board.article1', OfficialForm.examBoard, 'Điều 1',
      'Thành lập Ban giám khảo kỳ thi lên đai tại {nơi thi} gồm {các Ông, Bà} có tên sau:'),
  examBoardArticle3('exam_board.article3', OfficialForm.examBoard, 'Điều 3',
      'Ban Giám khảo có trách nhiệm thực hiện nhiệm vụ chấm thi theo Chương trình thi lên đai '
          'và báo cáo kết quả về Ban chấp hành Liên đoàn.'),
  examBoardExecution('exam_board.execution', OfficialForm.examBoard, 'Trách nhiệm thi hành',
      'Ban Thường vụ Liên đoàn, {các Ông, Bà} có tên trên{và các câu lạc bộ} chịu trách nhiệm thi hành Quyết định./.'),
  examBoardRecipients('exam_board.recipients', OfficialForm.examBoard, 'Nơi nhận',
      '- Như Điều 3;\n- CLB Karate {từng câu lạc bộ};\n- Lưu: LĐ.',
      lines: true),

  examResultSubject('exam_result.subject', OfficialForm.examResult, 'Trích yếu', 'Về việc công nhận kết quả {kỳ thi}'),
  examResultGround('exam_result.minutes_ground', OfficialForm.examResult, 'Căn cứ Biên bản chấm thi',
      'Căn cứ Biên bản chấm thi lên đai {ngày và nơi thi}.'),
  examResultArticle1('exam_result.article1', OfficialForm.examResult, 'Điều 1',
      'Công nhận kết quả {kỳ thi} cho {số võ sinh} võ sinh và cấp giấy chứng nhận lên đai cho {số giấy chứng nhận} võ sinh.'),
  examResultArticle1Plain('exam_result.article1_plain', OfficialForm.examResult, 'Điều 1 khi không có giấy chứng nhận nào được cấp',
      'Công nhận kết quả {kỳ thi} cho {số võ sinh} võ sinh.'),
  examResultHonors('exam_result.honors', OfficialForm.examResult, 'Điều 2, tặng giấy khen (khi có thủ khoa, á khoa)',
      'Tặng giấy khen cho các võ sinh đạt {danh hiệu} các cấp đai trong kỳ thi như sau:'),
  examResultExecution('exam_result.execution', OfficialForm.examResult, 'Trách nhiệm thi hành',
      'Ban chấp hành Liên đoàn{và các câu lạc bộ} chịu trách nhiệm thi hành Quyết định này.'),
  examResultRecipients('exam_result.recipients', OfficialForm.examResult, 'Nơi nhận', '- Như Điều {điều cuối};\n- Lưu: LĐ.', lines: true),

  requestIntro('tournament_request.intro', OfficialForm.tournamentRequest, 'Lời mở đầu',
      'Câu lạc bộ Karate {câu lạc bộ} kính trình Ban chấp hành Liên đoàn cho phép Câu lạc bộ tổ chức giải '
          'với các nội dung như sau:'),
  requestCommitment('tournament_request.commitment', OfficialForm.tournamentRequest, 'Lời cam kết',
      'Câu lạc bộ Karate {câu lạc bộ} xin cam kết tổ chức giải theo đúng Luật thi đấu Karate hiện hành và các quy định '
          'của Liên đoàn, bảo đảm an ninh, an toàn và y tế cho vận động viên; rất mong nhận được sự chấp thuận của '
          'Ban chấp hành Liên đoàn.'),
  requestThanks('tournament_request.thanks', OfficialForm.tournamentRequest, 'Lời kết', 'Trân trọng!'),
  requestRecipients('tournament_request.recipients', OfficialForm.tournamentRequest, 'Nơi nhận', '- Như trên;\n- Lưu: CLB.', lines: true),

  approvalSubject('tournament_approval.subject', OfficialForm.tournamentApproval, 'Trích yếu',
      'Về việc cho phép Câu lạc bộ Karate {câu lạc bộ} tổ chức {tên giải}'),
  approvalGround('tournament_approval.request_ground', OfficialForm.tournamentApproval, 'Căn cứ Tờ trình của câu lạc bộ',
      'Căn cứ Tờ trình ngày {ngày tờ trình} của Câu lạc bộ Karate {câu lạc bộ} về việc xin tổ chức giải;'),
  approvalArticle1('tournament_approval.article1', OfficialForm.tournamentApproval, 'Điều 1',
      'Cho phép Câu lạc bộ Karate {câu lạc bộ} tổ chức {tên giải}:'),
  approvalArticle2('tournament_approval.article2', OfficialForm.tournamentApproval, 'Điều 2',
      'Câu lạc bộ Karate {câu lạc bộ} có trách nhiệm xây dựng Điều lệ giải gửi Liên đoàn; tổ chức giải theo đúng '
          'Luật thi đấu Karate hiện hành và các quy định của Liên đoàn; bảo đảm an ninh, an toàn, y tế cho vận động viên '
          'và báo cáo kết quả về Liên đoàn sau khi kết thúc giải.'),
  approvalExecution('tournament_approval.execution', OfficialForm.tournamentApproval, 'Trách nhiệm thi hành',
      'Ban Thường vụ Liên đoàn và Câu lạc bộ Karate {câu lạc bộ} chịu trách nhiệm thi hành Quyết định này./.'),
  approvalRecipients('tournament_approval.recipients', OfficialForm.tournamentApproval, 'Nơi nhận',
      '- Như Điều 3;\n- CLB Karate {câu lạc bộ};\n- Lưu: LĐ.',
      lines: true),

  planSubject('tournament_plan.subject', OfficialForm.tournamentPlan, 'Trích yếu', 'Về việc tổ chức {tên giải}'),
  planArticle1('tournament_plan.article1', OfficialForm.tournamentPlan, 'Điều 1', 'Tổ chức {tên giải}:'),
  planAudience('tournament_plan.audience', OfficialForm.tournamentPlan, 'Đối tượng tham gia',
      '3. Đối tượng: vận động viên các câu lạc bộ, đơn vị theo Điều lệ giải.'),
  planArticle2('tournament_plan.article2', OfficialForm.tournamentPlan, 'Điều 2',
      'Giao Ban tổ chức giải xây dựng Điều lệ, kế hoạch và tổ chức giải theo đúng Luật thi đấu Karate hiện hành '
          'và các quy định của Liên đoàn; bảo đảm an ninh, an toàn, y tế cho vận động viên và báo cáo kết quả về Ban chấp hành '
          'Liên đoàn sau khi kết thúc giải.'),
  planExecution('tournament_plan.execution', OfficialForm.tournamentPlan, 'Trách nhiệm thi hành',
      'Ban Thường vụ Liên đoàn, Ban tổ chức giải và các câu lạc bộ, đơn vị tham gia giải chịu trách nhiệm thi hành '
          'Quyết định này./.'),
  planRecipients('tournament_plan.recipients', OfficialForm.tournamentPlan, 'Nơi nhận',
      '- Như Điều 3;\n- Các CLB trực thuộc;\n- Lưu: LĐ.',
      lines: true),

  committeeSubject('tournament_committee.subject', OfficialForm.tournamentCommittee, 'Trích yếu', 'Về việc thành lập Ban tổ chức {tên giải}'),
  committeeGround('tournament_committee.plan_ground', OfficialForm.tournamentCommittee, 'Căn cứ Quyết định tổ chức giải',
      'Căn cứ Quyết định số {số và ngày quyết định} của Liên đoàn Karate tỉnh Lâm Đồng về việc tổ chức {tên giải};'),
  committeeArticle1('tournament_committee.article1', OfficialForm.tournamentCommittee, 'Điều 1',
      'Thành lập Ban tổ chức {tên giải} gồm {các Ông, Bà} có tên sau:'),
  committeeArticle2('tournament_committee.article2', OfficialForm.tournamentCommittee, 'Điều 2',
      'Ban tổ chức có nhiệm vụ xây dựng Điều lệ, kế hoạch và điều hành giải; phân công nhiệm vụ cho các thành viên, '
          'báo cáo kết quả về Ban chấp hành Liên đoàn và tự giải thể sau khi hoàn thành nhiệm vụ.'),
  committeeExecution('tournament_committee.execution', OfficialForm.tournamentCommittee, 'Trách nhiệm thi hành',
      'Ban Thường vụ Liên đoàn và {các Ông, Bà} có tên tại Điều 1 chịu trách nhiệm thi hành Quyết định này./.'),
  committeeRecipients('tournament_committee.recipients', OfficialForm.tournamentCommittee, 'Nơi nhận', '- Như Điều 3;\n- Lưu: LĐ.', lines: true),

  reportIntro('tournament_report.intro', OfficialForm.tournamentReport, 'Lời mở đầu',
      '{đơn vị tổ chức} báo cáo kết quả {tên giải} như sau:'),
  reportClosing('tournament_report.closing', OfficialForm.tournamentReport, 'Lời kết', 'Trên đây là kết quả tổ chức {tên giải}.'),
  reportRecipients('tournament_report.recipients', OfficialForm.tournamentReport, 'Nơi nhận',
      '- Liên đoàn Karate tỉnh Lâm Đồng;\n- Lưu.',
      lines: true),

  entryListTitle('entry_list.title', OfficialForm.entryList, 'Tiêu đề', 'DANH SÁCH ĐĂNG KÝ THI ĐẤU');

  /// How the database names it (`form_texts.id`): never change one.
  final String id;

  /// Null: shared by several papers.
  final OfficialForm? form;
  final String label;
  final String original;

  /// Several printed lines, one per line of the text; else one paragraph.
  final bool lines;

  const FormPassage(this.id, this.form, this.label, this.original, {this.lines = false});

  static const maxLength = 1500;

  static List<FormPassage> get sharedPassages => [for (final p in values) if (p.form == null) p];

  static FormPassage? byId(String id) => values.where((p) => p.id == id).firstOrNull;

  static final _field = RegExp(r'\{([^{}\n]*)\}');

  static List<String> fieldsIn(String text) => [for (final m in _field.allMatches(text)) m[1]!];

  /// What the site can fill in here, each once.
  List<String> get fields => {...fieldsIn(original)}.toList();

  /// [text] as it is kept: composed letters, no stray spaces; a paragraph on one line.
  String tidy(String text) {
    final kept = [for (final l in composeVi(text).split('\n')) if (l.trim().isNotEmpty) l.trim().replaceAll(RegExp(r'[ \t\u00A0]+'), ' ')];
    return kept.join(lines ? '\n' : ' ');
  }

  /// Why [text] cannot be kept, or null.
  String? problemOf(String text) {
    final t = tidy(text);
    if (t.isEmpty) return 'Không để trống. Muốn bỏ phần đã sửa thì bấm "Về câu gốc".';
    if (t.length > maxLength) return 'Dài quá $maxLength ký tự.';
    final unknown = [for (final f in fieldsIn(t)) if (!fields.contains(f)) f];
    if (unknown.isNotEmpty) return 'Web không biết điền {${unknown.first}}. Chỉ dùng các ô có sẵn bên dưới.';
    if (t.replaceAll(_field, '').contains(RegExp(r'[{}]'))) return 'Dấu ngoặc { } chưa đủ cặp.';
    for (final r in t.runes) {
      if (!_prints(r)) return 'Ký tự "${String.fromCharCode(r)}" không in được trên biểu mẫu.';
    }
    return null;
  }

  /// Fields of the original that [text] leaves out: the paper would no longer say them.
  List<String> missingIn(String text) {
    final used = fieldsIn(tidy(text)).toSet();
    return [for (final f in fields) if (!used.contains(f)) f];
  }

  /// Letters and signs the papers' faces hold.
  static bool _prints(int r) =>
      r == 0x0A ||
      (r >= 0x20 && r <= 0x7E) ||
      (r >= 0xC0 && r <= 0x1B4) ||
      (r >= 0x1EA0 && r <= 0x1EF9) ||
      const {0xA0, 0xA7, 0xAB, 0xB0, 0xBB, 0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2026}.contains(r);
}

/// The passages the office rewrote; every other one prints its original.
class FormWording {
  final Map<FormPassage, String> texts;

  /// When each was last rewritten.
  final Map<FormPassage, DateTime> changedAt;

  const FormWording([this.texts = const {}, this.changedAt = const {}]);

  /// From rows of `form_texts`; ids this version does not know are left out.
  factory FormWording.fromRows(List<Map<String, dynamic>> rows) {
    final texts = <FormPassage, String>{}, at = <FormPassage, DateTime>{};
    for (final r in rows) {
      final p = FormPassage.byId(r['id'] as String? ?? '');
      final text = (r['text'] as String? ?? '').trim();
      if (p == null || text.isEmpty) continue;
      texts[p] = text;
      final t = DateTime.tryParse(r['updated_at'] as String? ?? '');
      if (t != null) at[p] = t.toLocal();
    }
    return FormWording(texts, at);
  }

  /// The text of [p] with its `{…}` still in it.
  String of(FormPassage p) => texts[p] ?? p.original;

  bool changed(FormPassage p) => texts.containsKey(p) && texts[p] != p.original;

  /// [p] as it prints, with [values] in place of its fields (an empty one leaves no double space).
  String fill(FormPassage p, [Map<String, String> values = const {}]) =>
      of(p).replaceAllMapped(FormPassage._field, (m) => values[m[1]] ?? m[0]!).replaceAll(RegExp(' {2,}'), ' ');

  /// The printed lines of [p]; a line naming a field of [each] prints once per value (none: left out).
  List<String> linesOf(FormPassage p, {Map<String, String> values = const {}, Map<String, List<String>> each = const {}}) => [
        for (final line in of(p).split('\n'))
          if (line.trim().isNotEmpty)
            if (each.keys.where((k) => line.contains('{$k}')).firstOrNull case final key?)
              for (final v in each[key]!) line.replaceAll('{$key}', v).trim()
            else
              line.replaceAllMapped(FormPassage._field, (m) => values[m[1]] ?? m[0]!).trim(),
      ];

  /// This wording with [changes] (null: back to the original).
  FormWording withChanges(Map<FormPassage, String?> changes) {
    final next = {...texts};
    changes.forEach((p, text) => text == null || text == p.original ? next.remove(p) : next[p] = text);
    return FormWording(next, changedAt);
  }
}
