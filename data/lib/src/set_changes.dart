/// "Thay đổi cho SET": what changed in a tournament's athlete entries since the athletes file was
/// last exported for Sportdata SET. SET only adds entries on import, so the thư ký giải imports the
/// new lines ([SetChanges.csvLines]) and removes or moves the others by hand, from the list
/// ([SetChanges.toTable]).
library;

import 'dart:typed_data';

import 'export.dart';
import 'set_export.dart';

/// The athletes file last exported for a tournament: its lines, when, and by whom (a name, if known).
class SetExportSnapshot {
  final List<List<String>> lines;
  final DateTime exportedAt;

  const SetExportSnapshot({required this.lines, required this.exportedAt});

  factory SetExportSnapshot.fromJson(Map<String, dynamic> j) => SetExportSnapshot(
        lines: [
          for (final l in (j['lines'] as List? ?? const []))
            [for (final f in (l as List)) '$f'],
        ],
        exportedAt: DateTime.parse(j['exported_at'] as String).toLocal(),
      );
}

/// One change: an entry [added], [removed], or [moved] from one category to another.
enum SetChangeKind {
  added('Thêm'),
  removed('Rút'),
  moved('Đổi nội dung');

  const SetChangeKind(this.label);
  final String label;
}

class SetChange {
  final SetChangeKind kind;

  /// The line as it was exported before (removed, moved).
  final List<String>? before;

  /// The line as it is now (added, moved).
  final List<String>? now;

  const SetChange(this.kind, {this.before, this.now});

  List<String> get _line => (now ?? before)!;
  String get unit => _line[0];

  /// "Họ Đệm Tên", from SET's last name (family and middle) and first name (given).
  String get name => '${_line[4]} ${_line[3]}'.trim();
  String get birthYear => _line[6].length >= 4 ? _line[6].substring(0, 4) : _line[6];
  String get categoryBefore => before?[7].trim() ?? '';
  String get categoryNow => now?[7].trim() ?? '';
  String get team => _line[10];
}

class SetChanges {
  final List<SetChange> changes;

  const SetChanges(this.changes);

  /// An entry is the same when its unit, person, category and team are (the seed and the ages do
  /// not count). A person is the same when their unit, names, sex and birth date are.
  static String entryKey(List<String> l) => [for (var i = 0; i < 11 && i < l.length; i++) l[i].trim()].join('|');
  static String personKey(List<String> l) => [for (final i in const [0, 3, 4, 5, 6]) if (i < l.length) l[i].trim()].join('|');

  /// What changed from [before] (the last export) to [now] (the file as it would be exported now).
  /// A person who left one category and entered another counts as moved, as many times as they
  /// both left and entered; the rest are added or removed.
  factory SetChanges.compare(List<List<String>> before, List<List<String>> now) {
    final beforeKeys = {for (final l in before) entryKey(l)};
    final nowKeys = {for (final l in now) entryKey(l)};
    final gone = [for (final l in before) if (!nowKeys.contains(entryKey(l))) l];
    final fresh = [for (final l in now) if (!beforeKeys.contains(entryKey(l))) l];
    final changes = <SetChange>[];
    final unpaired = [...gone];
    for (final l in fresh) {
      final i = unpaired.indexWhere((g) => personKey(g) == personKey(l));
      if (i < 0) {
        changes.add(SetChange(SetChangeKind.added, now: l));
      } else {
        changes.add(SetChange(SetChangeKind.moved, before: unpaired.removeAt(i), now: l));
      }
    }
    changes.addAll([for (final l in unpaired) SetChange(SetChangeKind.removed, before: l)]);
    changes.sort((a, b) {
      final u = a.unit.compareTo(b.unit);
      if (u != 0) return u;
      final k = a.kind.index.compareTo(b.kind.index);
      if (k != 0) return k;
      return a.name.compareTo(b.name);
    });
    return SetChanges(changes);
  }

  bool get isEmpty => changes.isEmpty;
  int count(SetChangeKind k) => changes.where((c) => c.kind == k).length;

  /// The lines to import into SET: every entry added, and the new category of every move.
  List<List<String>> get csvLines => [for (final c in changes) if (c.now != null) c.now!];

  /// The list the thư ký giải works through in SET, one row per change.
  ExportTable toTable({required String tournament, required DateTime since}) {
    String two(int n) => n.toString().padLeft(2, '0');
    final when = '${two(since.hour)}:${two(since.minute)} ngày ${two(since.day)}/${two(since.month)}/${since.year}';
    return ExportTable(
      title: 'Thay đổi đăng ký cần cập nhật vào SET',
      subtitle: '$tournament · từ lần xuất file Vận động viên lúc $when',
      columns: const [
        ExportColumn('STT', width: 6),
        ExportColumn('Thay đổi', width: 14),
        ExportColumn('Đơn vị', width: 26),
        ExportColumn('Họ và tên', width: 26),
        ExportColumn('Năm sinh', width: 9),
        ExportColumn('Nội dung trước', width: 34),
        ExportColumn('Nội dung mới', width: 34),
        ExportColumn('Việc làm trong SET', width: 30),
      ],
      rows: [
        for (final (i, c) in changes.indexed)
          [
            i + 1,
            c.kind.label,
            c.unit,
            c.name,
            c.birthYear,
            c.categoryBefore,
            c.categoryNow,
            switch (c.kind) {
              SetChangeKind.added => 'Nhập file CSV bổ sung',
              SetChangeKind.removed => 'Xóa khỏi nội dung trong SET',
              SetChangeKind.moved => 'Xóa ở nội dung trước; nhập file CSV bổ sung',
            },
          ],
      ],
      summary: '${count(SetChangeKind.added)} thêm, ${count(SetChangeKind.removed)} rút, '
          '${count(SetChangeKind.moved)} đổi nội dung.',
    );
  }

  /// [csvLines] as the bytes of a SET import file.
  Uint8List get csvBytes => SetEntryExport.bytesOf(csvLines);
}
