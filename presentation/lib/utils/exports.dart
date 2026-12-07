import 'package:data/data.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';

/// Lists the federation prints or files: club athletes, belt-exam and competition entries.
List<String> _issuer(AppState s, String? clubId) => [
      'LIÊN ĐOÀN KARATE LÂM ĐỒNG',
      if (clubId != null) s.clubName(clubId).toUpperCase(),
    ];

String _scope(AppState s, String? clubId) => clubId == null ? 'Tất cả câu lạc bộ' : s.clubName(clubId);

List<String> _signers(String? clubId) =>
    clubId == null ? const ['Người lập biểu', 'Liên đoàn Karate Lâm Đồng'] : const ['Người lập biểu', 'Huấn luyện viên'];

/// ASCII file name, e.g. "danh_sach_vo_sinh_clb_da_lat".
String exportFileName(List<String> parts) => parts
    .map((p) => foldVietnamese(p).replaceAll(RegExp(r'[^a-z0-9]+'), '_'))
    .join('_')
    .replaceAll(RegExp(r'_+'), '_')
    .replaceAll(RegExp(r'^_|_$'), '');

ExportTable athletesExport(AppState s, {String? clubId}) {
  final list = s.athletes.where((a) => clubId == null || a.clubId == clubId).toList()
    ..sort((a, b) {
      final c = compareVi(s.clubName(a.clubId), s.clubName(b.clubId));
      return c != 0 ? c : compareVi(a.fullName, b.fullName);
    });
  return ExportTable(
    issuer: _issuer(s, clubId),
    title: 'Danh sách võ sinh câu lạc bộ',
    subtitle: '${_scope(s, clubId)} · Cập nhật ngày ${formatDate(DateTime.now())}',
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Họ và tên', width: 26),
      const ExportColumn('Năm sinh', width: 10, center: true),
      const ExportColumn('Giới tính', width: 10, center: true),
      const ExportColumn('Cấp đai', width: 20),
      const ExportColumn('Số chứng nhận', width: 16),
      const ExportColumn('Ngày cấp', width: 12, center: true),
      const ExportColumn('Điện thoại', width: 14),
      if (clubId == null) const ExportColumn('Câu lạc bộ', width: 22),
    ],
    rows: [
      for (final (i, a) in list.indexed)
        [
          i + 1,
          a.fullName,
          a.birthYear,
          a.gender ?? '',
          a.beltRank ?? '',
          a.beltCertificateNo ?? '',
          a.beltCertificateDate == null ? '' : formatDate(a.beltCertificateDate),
          a.phone ?? '',
          if (clubId == null) s.clubName(a.clubId),
        ],
    ],
    signers: _signers(clubId),
  );
}

ExportTable examExport(AppState s, BeltExam exam, {String? clubId}) {
  final list = s.examEntries.where((e) => e.examId == exam.id && (clubId == null || e.clubId == clubId)).toList()
    ..sort((a, b) {
      final c = compareVi(s.clubName(a.clubId), s.clubName(b.clubId));
      return c != 0 ? c : compareVi(a.fullName, b.fullName);
    });
  final where = exam.location == null ? '' : ' · ${exam.location}';
  return ExportTable(
    issuer: _issuer(s, clubId),
    title: 'Danh sách đăng ký thi thăng đai',
    subtitle: '${exam.name} · Ngày thi ${formatDate(exam.examDate)}$where · ${_scope(s, clubId)}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 26),
      ExportColumn('Năm sinh', width: 10, center: true),
      ExportColumn('Giới tính', width: 10, center: true),
      ExportColumn('Câu lạc bộ', width: 22),
      ExportColumn('Đai hiện tại', width: 18),
      ExportColumn('Đai dự thi', width: 18),
      ExportColumn('Kết quả', width: 12, center: true),
    ],
    rows: [
      for (final (i, e) in list.indexed)
        [
          i + 1,
          e.fullName,
          e.birthYear,
          e.gender ?? '',
          s.clubName(e.clubId),
          e.currentBelt ?? '',
          e.targetBelt,
          e.result == ExamResult.pending ? '' : e.result.label,
        ],
    ],
    signers: _signers(clubId),
  );
}

ExportTable tournamentExport(AppState s, Tournament t, {String? clubId}) {
  final list = s.registrations.where((r) => r.tournamentId == t.id && (clubId == null || r.clubId == clubId)).toList()
    ..sort((a, b) {
      final c = compareVi(a.category, b.category);
      if (c != 0) return c;
      final k = compareVi(s.clubName(a.clubId), s.clubName(b.clubId));
      return k != 0 ? k : compareVi(a.fullName, b.fullName);
    });
  final where = t.location == null ? '' : ' · ${t.location}';
  return ExportTable(
    issuer: _issuer(s, clubId),
    title: 'Danh sách vận động viên đăng ký thi đấu',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}$where · ${_scope(s, clubId)}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 26),
      ExportColumn('Năm sinh', width: 10, center: true),
      ExportColumn('Giới tính', width: 10, center: true),
      ExportColumn('Câu lạc bộ', width: 22),
      ExportColumn('Nội dung thi đấu', width: 34),
    ],
    rows: [
      for (final (i, r) in list.indexed) [i + 1, r.fullName, r.birthYear, r.gender, s.clubName(r.clubId), r.category],
    ],
    signers: _signers(clubId),
  );
}

/// Club directory (contact page), grouped by area then name.
ExportTable contactsExport(AppState s) {
  final list = [...s.directory]
    ..sort((a, b) {
      final c = compareVi(a.area ?? '~', b.area ?? '~');
      return c != 0 ? c : compareVi(a.name, b.name);
    });
  return ExportTable(
    title: 'Danh bạ câu lạc bộ trực thuộc',
    subtitle: 'Cập nhật ngày ${formatDate(DateTime.now())}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Câu lạc bộ', width: 24),
      ExportColumn('Khu vực', width: 14),
      ExportColumn('Địa chỉ tập luyện', width: 34),
      ExportColumn('Điện thoại', width: 16),
      ExportColumn('Người phụ trách', width: 20),
      ExportColumn('Lịch tập', width: 24),
      ExportColumn('Email', width: 22),
      ExportColumn('Số võ sinh', width: 10, center: true),
    ],
    rows: [
      for (final (i, c) in list.indexed)
        [
          i + 1,
          c.listed ? c.name : '${c.name} (đang ẩn)',
          c.area ?? '',
          c.address ?? '',
          c.phone ?? '',
          c.contactPerson ?? '',
          c.schedule ?? '',
          c.email ?? '',
          c.athletes,
        ],
    ],
    signers: const ['Người lập biểu', 'Liên đoàn Karate Lâm Đồng'],
  );
}
