/// A master's backup of the federation's data: every table they can read, one JSON file each,
/// zipped with a short note in Vietnamese.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:data/src/schedule_draws.dart' show zipFiles;

/// The tables a backup copies. Sign-in bookkeeping (attempts, sessions, read and hidden marks)
/// and the accounts' own drafts are left out: they are not the federation's records.
const kBackupTables = [
  'federation_info',
  'admins',
  'clubs',
  'club_members',
  'club_head_links',
  'club_head_id_cards',
  'club_head_records',
  'club_vip',
  'club_payment_accounts',
  'head_invites',
  'account_profiles',
  'athletes',
  'athlete_loans',
  'board_members',
  'legal_documents',
  'posts',
  'documents',
  'guide_videos',
  'sponsors',
  'notifications',
  'audit_log',
  'tournaments',
  'tournament_units',
  'tournament_staff_access',
  'tournament_schedules',
  'tournament_reports',
  'referees',
  'tournament_referees',
  'registrations',
  'entry_seeds',
  'weigh_ins',
  'weigh_in_confirmations',
  'tournament_results',
  'achievements',
  'certificates',
  'certificate_series',
  'certificate_forms',
  'certificate_prints',
  'fee_confirmations',
  'payment_accounts',
  'web_payment_account',
  'web_prices',
  'web_payments',
  'finance_entries',
  'belt_exams',
  'belt_exam_proposals',
  'belt_exam_entries',
  'belt_exam_marks',
  'belt_exam_mark_sheets',
  'attendance_marks',
  'attendance_off_days',
  'student_terms',
  'tuition_rates',
  'tuition_payments',
  'club_exam_fees',
  'club_exam_payments',
  'form_texts',
];

/// One table of a backup: its rows, or why they could not be read.
class BackupTable {
  final String name;
  final List<Map<String, dynamic>> rows;
  final String? error;

  const BackupTable(this.name, this.rows, {this.error});

  bool get ok => error == null;
}

/// The file name of a backup made at [at]: "sao-luu-karatelamdong-2026-12-25-1430.zip".
String backupFileName(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'sao-luu-karatelamdong-${at.year}-${two(at.month)}-${two(at.day)}-${two(at.hour)}${two(at.minute)}.zip';
}

/// The ZIP of a backup made at [at]: `<table>.json` per table read, and `DOC-TRUOC.txt` saying
/// what is inside, what is not, and which tables could not be read.
Uint8List backupZip(List<BackupTable> tables, DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  final when = '${two(at.day)}/${two(at.month)}/${at.year} ${two(at.hour)}:${two(at.minute)}';
  final read = tables.where((t) => t.ok).toList();
  final failed = tables.where((t) => !t.ok).toList();
  final rows = read.fold(0, (n, t) => n + t.rows.length);
  final note = StringBuffer()
    ..writeln('SAO LƯU DỮ LIỆU – LIÊN ĐOÀN KARATE TỈNH LÂM ĐỒNG (karatelamdong.com)')
    ..writeln('Thời điểm sao lưu: $when')
    ..writeln('Số bảng: ${read.length}, tổng số dòng: $rows.')
    ..writeln()
    ..writeln('Mỗi bảng là một file JSON (danh sách các dòng, đúng như trong cơ sở dữ liệu).')
    ..writeln('Ảnh chân dung, ảnh giấy tờ và các tệp đính kèm KHÔNG có trong file này: chúng vẫn nằm')
    ..writeln('trong kho lưu trữ của máy chủ (Supabase Storage); các bảng chỉ ghi đường dẫn tới chúng.')
    ..writeln()
    ..writeln('File chứa dữ liệu cá nhân của thành viên, có cả trẻ em: cất ở nơi an toàn,')
    ..writeln('không gửi qua Zalo, email hay mạng xã hội.')
    ..writeln()
    ..writeln('CÁC BẢNG:');
  for (final t in read) {
    note.writeln('  ${t.name}.json: ${t.rows.length} dòng');
  }
  if (failed.isNotEmpty) {
    note
      ..writeln()
      ..writeln('KHÔNG ĐỌC ĐƯỢC:');
    for (final t in failed) {
      note.writeln('  ${t.name}: ${t.error}');
    }
  }
  return zipFiles({
    'DOC-TRUOC.txt': Uint8List.fromList(utf8.encode(note.toString().replaceAll('\n', '\r\n'))),
    for (final t in read) '${t.name}.json': Uint8List.fromList(utf8.encode(jsonEncode(t.rows))),
  });
}
