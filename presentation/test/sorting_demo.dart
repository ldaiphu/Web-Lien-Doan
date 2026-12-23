import 'package:data/data.dart';

import 'fake_repository.dart';

/// Made-up members, and a club exam with an invited club, entered out of order: for the test and
/// the preview of the lists' order.
FakeRepository sortingDemo() {
  final repo = FakeRepository();
  // (name, year, gender, current belt, target belt, club)
  const people = [
    ('Đỗ Hải Yến', 2014, 'Nữ', 'Đai trắng', 'Đai vàng', 'c1'),
    ('Phan Thị Mai', 2013, 'Nữ', 'Đai trắng', 'Đai vàng', 'c2'),
    ('Trịnh Văn Khoa', 2013, 'Nam', 'Đai vàng', 'Đai cam', 'c1'),
    ('Mai Thu Hà', 2010, 'Nữ', 'Đai vàng', 'Đai cam', 'c1'),
    ('Bùi Đức Long', 2009, 'Nam', 'Đai cam', 'Đai xanh lá', 'c2'),
    ('Lý Minh Quân', 2011, 'Nam', 'Đai cam', 'Đai xanh lá', 'c1'),
    ('Tô Ngọc Ánh', 2012, 'Nữ', 'Đai trắng', 'Đai vàng', 'c1'),
  ];
  final start = DateTime.now();
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai mẫu',
    examDate: DateTime(2099, 3, 15),
    location: 'Nhà tập mẫu',
    clubId: 'c1',
    guestClubIds: const ['c2'],
  ));
  for (final (i, (name, year, gender, belt, target, club)) in people.indexed) {
    repo.athleteList.add(Athlete(id: 's$i', clubId: club, fullName: name, birthYear: year, gender: gender, beltRank: belt));
    repo.entryList.add(BeltExamEntry(
      id: 'm$i',
      examId: 'e2',
      clubId: club,
      athleteId: 's$i',
      fullName: name,
      birthYear: year,
      gender: gender,
      currentBelt: belt,
      targetBelt: target,
      createdAt: start.add(Duration(minutes: i)),
    ));
  }
  return repo;
}
