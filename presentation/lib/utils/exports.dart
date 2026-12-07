import 'package:data/data.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';

/// Lists the federation prints or files: club members, belt-exam and competition entries,
/// and the certificate lists with QR codes.
List<String> _issuer(AppState s, String? clubId) => [
      kFederationName,
      if (clubId != null) s.clubName(clubId).toUpperCase(),
    ];

String _scope(AppState s, String? clubId) => clubId == null ? 'Tất cả câu lạc bộ' : s.clubName(clubId);

List<String> _signers(String? clubId) =>
    clubId == null ? const ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'] : const ['Người lập biểu', 'Huấn luyện viên'];

/// ASCII file name, e.g. "danh_sach_vo_sinh_clb_da_lat".
String exportFileName(List<String> parts) => parts
    .map((p) => foldVietnamese(p).replaceAll(RegExp(r'[^a-z0-9]+'), '_'))
    .join('_')
    .replaceAll(RegExp(r'_+'), '_')
    .replaceAll(RegExp(r'^_|_$'), '');

/// Site address for links printed on paper (the live site when running elsewhere, e.g. tests).
String siteOrigin() {
  final b = Uri.base;
  return (b.scheme == 'http' || b.scheme == 'https') ? b.origin : 'https://karatelamdong.pages.dev';
}

/// Page that a certificate QR code opens.
String certificateLink(String code) => '${siteOrigin()}/xac-nhan/$code';

ExportTable athletesExport(AppState s, {String? clubId}) {
  final list = s.athletes.where((a) => clubId == null || a.clubId == clubId).toList()
    ..sort((a, b) {
      final c = compareVi(s.clubName(a.clubId), s.clubName(b.clubId));
      return c != 0 ? c : compareMembers(a, b, compareVi);
    });
  return ExportTable(
    issuer: _issuer(s, clubId),
    title: 'Danh sách thành viên câu lạc bộ',
    subtitle: '${_scope(s, clubId)} · Cập nhật ngày ${formatDate(DateTime.now())}',
    columns: [
      const ExportColumn('STT', width: 6, center: true),
      const ExportColumn('Họ và tên', width: 26),
      const ExportColumn('Chức vụ', width: 14),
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
          a.positionLabel,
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
      if (a.isCoach != b.isCoach) return a.isCoach ? 1 : -1;
      final c = compareVi(a.category, b.category);
      if (c != 0) return c;
      final k = compareVi(s.clubName(a.clubId), s.clubName(b.clubId));
      return k != 0 ? k : compareVi(a.fullName, b.fullName);
    });
  final where = t.location == null ? '' : ' · ${t.location}';
  return ExportTable(
    issuer: _issuer(s, clubId),
    title: 'Danh sách vận động viên và huấn luyện viên đăng ký thi đấu',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}$where · ${_scope(s, clubId)}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 26),
      ExportColumn('Năm sinh', width: 10, center: true),
      ExportColumn('Giới tính', width: 10, center: true),
      ExportColumn('Câu lạc bộ', width: 22),
      ExportColumn('Đối tượng', width: 10, center: true),
      ExportColumn('Nội dung thi đấu / vai trò', width: 34),
    ],
    rows: [
      for (final (i, r) in list.indexed)
        [
          i + 1,
          r.fullName,
          r.birthYear,
          r.gender,
          s.clubName(r.clubId),
          r.isCoach ? 'HLV' : 'VĐV',
          r.isCoach ? r.category : t.categoryLabel(r.category),
        ],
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
    signers: const ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'],
  );
}

/// Medal winners of a tournament with their certificate QR codes (after
/// "Cập nhật thành tích vào hồ sơ").
ExportTable tournamentCertificatesExport(AppState s, Tournament t) {
  final list = s.resultsOf(t.id);
  return ExportTable(
    title: 'Danh sách cấp giấy chứng nhận thành tích',
    subtitle: '${t.name} · ${formatDateRange(t.startDate, t.days)}${t.location == null ? '' : ' · ${t.location}'}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 24),
      ExportColumn('Câu lạc bộ', width: 20),
      ExportColumn('Nội dung', width: 28),
      ExportColumn('Huy chương', width: 13, center: true),
      ExportColumn('Mã chứng nhận', width: 16, center: true),
    ],
    rows: [
      for (final (i, r) in list.indexed)
        [
          i + 1,
          r.fullName,
          r.clubName ?? s.clubName(r.clubId),
          t.categoryLabel(r.category),
          r.medal.label.replaceFirst('Huy chương ', ''),
          s.certificateFor(forBelt: false, sourceId: r.id)?.code ?? 'Chưa cấp',
        ],
    ],
    qrLinks: [
      for (final r in list)
        switch (s.certificateFor(forBelt: false, sourceId: r.id)) {
          final c? when !c.revoked => certificateLink(c.code),
          _ => null,
        },
    ],
    unit: 'giấy chứng nhận',
    signers: const ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'],
  );
}

/// Passed members of a belt exam with their certificate QR codes.
ExportTable examCertificatesExport(AppState s, BeltExam exam) {
  final list = s.examEntries.where((e) => e.examId == exam.id && e.result == ExamResult.passed).toList()
    ..sort((a, b) {
      final c = compareVi(s.clubName(a.clubId), s.clubName(b.clubId));
      return c != 0 ? c : compareVi(a.fullName, b.fullName);
    });
  return ExportTable(
    title: 'Danh sách cấp giấy chứng nhận thăng đai',
    subtitle: '${exam.name} · Ngày thi ${formatDate(exam.examDate)}${exam.location == null ? '' : ' · ${exam.location}'}',
    columns: const [
      ExportColumn('STT', width: 6, center: true),
      ExportColumn('Họ và tên', width: 24),
      ExportColumn('Năm sinh', width: 10, center: true),
      ExportColumn('Câu lạc bộ', width: 20),
      ExportColumn('Đai được cấp', width: 18),
      ExportColumn('Mã chứng nhận', width: 16, center: true),
    ],
    rows: [
      for (final (i, e) in list.indexed)
        [
          i + 1,
          e.fullName,
          e.birthYear,
          s.clubName(e.clubId),
          e.targetBelt,
          s.certificateFor(forBelt: true, sourceId: e.id)?.code ?? 'Chưa cấp',
        ],
    ],
    qrLinks: [
      for (final e in list)
        switch (s.certificateFor(forBelt: true, sourceId: e.id)) {
          final c? when !c.revoked => certificateLink(c.code),
          _ => null,
        },
    ],
    unit: 'giấy chứng nhận',
    signers: const ['Người lập biểu', 'Liên đoàn Karate tỉnh Lâm Đồng'],
  );
}
