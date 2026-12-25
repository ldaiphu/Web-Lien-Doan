import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a backup zips one JSON file per table read, and a note naming the tables that failed', () {
    final at = DateTime(2026, 12, 25, 14, 5);
    final zip = backupZip([
      const BackupTable('clubs', [
        {'id': 'c1', 'name': 'CLB Mẫu'},
      ]),
      const BackupTable('athletes', [
        {'id': 'a1'},
        {'id': 'a2'},
      ]),
      const BackupTable('entry_seeds', [], error: 'Không có quyền đọc bảng này.'),
    ], at);
    final files = {for (final f in ZipDecoder().decodeBytes(zip)) f.name: utf8.decode(f.content as List<int>)};
    expect(files.keys, unorderedEquals(['DOC-TRUOC.txt', 'clubs.json', 'athletes.json']));
    expect(jsonDecode(files['clubs.json']!), [
      {'id': 'c1', 'name': 'CLB Mẫu'},
    ]);
    final note = files['DOC-TRUOC.txt']!;
    expect(note, contains('25/12/2026 14:05'));
    expect(note, contains('Số bảng: 2, tổng số dòng: 3.'));
    expect(note, contains('athletes.json: 2 dòng'));
    expect(note, contains('KHÔNG ĐỌC ĐƯỢC:'));
    expect(note, contains('entry_seeds: Không có quyền đọc bảng này.'));
    expect(backupFileName(at), 'sao-luu-karatelamdong-2026-12-25-1405.zip');
  });

  test('the backup covers the federation\'s records, not sign-in bookkeeping', () {
    expect(kBackupTables, containsAll(['athletes', 'tournaments', 'tournament_results', 'belt_exam_entries', 'certificates']));
    expect(kBackupTables, isNot(contains('club_sessions')));
    expect(kBackupTables, isNot(contains('account_profile_drafts')));
    expect(kBackupTables.toSet().length, kBackupTables.length);
  });
}
