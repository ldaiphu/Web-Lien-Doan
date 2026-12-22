import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/state/app_state.dart';

import 'fake_repository.dart';

StaffMember _m(String id, StaffRole role, {int? slot, int day = 1}) =>
    StaffMember(userId: id, email: '$id@x.vn', role: role, masterSlot: slot, createdAt: DateTime(2026, 12, day));

void main() {
  test('masters without a server slot are numbered by creation order (at most two)', () {
    final s = AppState(FakeRepository());
    s.staffMembers = [_m('b', StaffRole.master, day: 2), _m('a', StaffRole.master, day: 1), _m('k', StaffRole.accountant)];
    expect(s.staffLabel(s.staffMembers[1]), 'Admin Liên đoàn 1');
    expect(s.staffLabel(s.staffMembers[0]), 'Admin Liên đoàn 2');
    expect(s.staffLabel(s.staffMembers[2]), 'Văn phòng Liên đoàn');

    s.staffMembers = [_m('a', StaffRole.master, day: 3), _m('b', StaffRole.master, slot: 1)];
    expect(s.staffLabel(s.staffMembers[0]), 'Admin Liên đoàn 2');
    expect(s.staffLabel(s.staffMembers[1]), 'Admin Liên đoàn 1');

    // More than two masters (to be fixed by the master): no number.
    s.staffMembers = [_m('a', StaffRole.master), _m('b', StaffRole.master), _m('c', StaffRole.master)];
    expect(s.staffLabel(s.staffMembers[0]), 'Admin Liên đoàn');
  });
}
