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

/// Belts a club exam can promote to ("Thi lên").
const List<String> kExamTargetBelts = [
  'Đai vàng',
  'Đai cam',
  'Đai xanh lá',
  'Đai xanh dương',
  'Đai đỏ',
  'Đai nâu cấp 1',
];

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

/// Exam targets above [current] (all of them when current is unknown).
List<String> examTargetsAbove(String? current) {
  final i = beltIndex(current);
  return [for (final b in kExamTargetBelts) if (kBeltRanks.indexOf(b) > i) b];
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
