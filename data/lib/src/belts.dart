/// Belt ranks and member positions used by the federation (Word file
/// "Cải thiện và chỉnh sửa trang web liên đoàn").
library;

/// Current belt, lowest first: the dropdown order of the member form.
const List<String> kBeltRanks = [
  'Đai trắng',
  'Đai vàng',
  'Đai cam',
  'Đai xanh lá',
  'Đai xanh dương',
  'Đai đỏ',
  'Đai nâu cấp 1',
  'Huyền đai Nhất đẳng',
  'Huyền đai Nhị đẳng',
  'Huyền đai Tam đẳng',
  'Huyền đai Tứ đẳng',
  'Huyền đai Ngũ đẳng',
  'Huyền đai Lục đẳng',
  'Huyền đai Thất đẳng',
];

/// Levels of a belt exam ("Thi lên"), lowest first: the belts a club exam can promote to, with the
/// federation's check levels ([kExamCheckLevels]) next to the belt they check. Black belt is
/// "Huyền đai Nhất đẳng", printed "Đai đen" on the federation's decision.
const List<String> kExamTargetBelts = [
  'Đai vàng',
  'Đai cam',
  'Đai xanh lá',
  'Đai xanh dương',
  'Kiểm tra đai đỏ',
  'Đai đỏ',
  'Đai nâu cấp 1',
  'Kiểm tra đai nâu lần 2',
  'Huyền đai Nhất đẳng',
];

/// Check levels of a belt exam, as on the federation's decisions: passing one reads "Đạt" but gives
/// no certificate and leaves the profile's belt unchanged (SQL `publish_exam_results` skips them).
/// Each names the belt it checks, and whether holders of that belt take it (a repeat check) or only
/// members below it.
const Map<String, ({String belt, bool forHolders})> kExamCheckLevels = {
  'Kiểm tra đai đỏ': (belt: 'Đai đỏ', forHolders: false),
  'Kiểm tra đai nâu lần 2': (belt: 'Đai nâu cấp 1', forHolders: true),
};

/// Whether [target] is a check level: a pass gives neither a new belt nor a certificate.
bool isExamCheckLevel(String? target) => kExamCheckLevels.containsKey(target?.trim());

/// Position of an exam level in [kExamTargetBelts] (-1 when unknown), for sorting highest first.
int examLevelIndex(String? target) => kExamTargetBelts.indexOf(target?.trim() ?? '');

/// An exam level as the federation writes it: black belt is "Đai đen".
String examLevelName(String level) => level == 'Huyền đai Nhất đẳng' ? 'Đai đen' : level;

/// An exam level in a form's list: black belt with its rank, check levels with what they don't give.
String examLevelLabel(String level) => level == 'Huyền đai Nhất đẳng'
    ? 'Đai đen (Huyền đai Nhất đẳng)'
    : (isExamCheckLevel(level) ? '$level (không cấp GCN)' : level);

const _danNames = ['Nhất', 'Nhị', 'Tam', 'Tứ', 'Ngũ', 'Lục', 'Thất'];

/// Maps older free-text belt names ("Đai cam 7 Kyu", "Huyền đai 1 Đẳng") to the list above.
/// Unknown text returns null; values already in the list are returned as they are.
String? normalizeBelt(String? value) {
  final v = value?.trim();
  if (v == null || v.isEmpty) return null;
  if (kBeltRanks.contains(v)) return v;
  final l = v.toLowerCase();
  if (l.contains('huyền') || l.contains('đẳng') || l.contains('dan')) {
    final n = int.tryParse(RegExp(r'\d+').firstMatch(l)?.group(0) ?? '');
    if (n != null) return 'Huyền đai ${_danNames[(n.clamp(1, 7)) - 1]} đẳng';
    for (final name in _danNames) {
      if (l.contains(name.toLowerCase())) return 'Huyền đai $name đẳng';
    }
    return kBeltRanks[7];
  }
  if (l.contains('nâu')) return 'Đai nâu cấp 1';
  if (l.contains('đỏ')) return 'Đai đỏ';
  if (l.contains('xanh dương') || l.contains('xanh da trời')) return 'Đai xanh dương';
  if (l.contains('xanh lá') || l.contains('xanh lục')) return 'Đai xanh lá';
  if (l.contains('cam')) return 'Đai cam';
  if (l.contains('vàng')) return 'Đai vàng';
  if (l.contains('trắng')) return 'Đai trắng';
  return null;
}

/// Position in [kBeltRanks] (-1 when unknown), used for sorting and "next belt".
int beltIndex(String? belt) => kBeltRanks.indexOf(normalizeBelt(belt) ?? '');

/// Exam levels open to a member holding [current] (all of them when current is unknown): the belts
/// above it, and the check levels of a belt above it (or of their own belt, for a repeat check).
List<String> examTargetsAbove(String? current) {
  final i = beltIndex(current);
  bool open(String level) => switch (kExamCheckLevels[level]) {
        final check? => i < kBeltRanks.indexOf(check.belt) || (check.forHolders && i == kBeltRanks.indexOf(check.belt)),
        null => kBeltRanks.indexOf(level) > i,
      };
  return [for (final b in kExamTargetBelts) if (open(b)) b];
}

/// Position of a member inside the club, in list order.
enum MemberPosition {
  clubHead('truong_clb', 'Trưởng CLB'),
  coach('hlv', 'Huấn luyện viên'),
  assistant('tro_giang', 'Trợ giảng'),
  student('vo_sinh', 'Võ sinh'),
  other('khac', 'Khác');

  final String value;
  final String label;

  const MemberPosition(this.value, this.label);

  static MemberPosition parse(Object? v) => values.firstWhere((p) => p.value == v, orElse: () => student);

  /// Positions a club account can hold (one account each per club code).
  static const accountPositions = [clubHead, coach, assistant];

  /// Coaches, club heads and assistants can be registered as coaches for a tournament.
  bool get isStaffOfClub => this == clubHead || this == coach || this == assistant;

  /// Club officials (every position but võ sinh) keep the board's personal fields in their profile.
  bool get isOfficial => this != student;
}
