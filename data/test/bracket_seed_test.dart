import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

/// [n] made-up entrants of four clubs, the first [seeds] seeded 1, 2, 3…
List<BracketEntrant> _entrants(int n, int seeds) => [
      for (var i = 0; i < n; i++) BracketEntrant(registrationId: 'r$i', clubId: 'c${i % 4}', name: 'VĐV $i', seed: i < seeds ? i + 1 : null),
    ];

/// The seed on each 1-based line.
Map<int, int> _seedLines(List<BracketEntrant> e, List<int?> positions) => {
      for (var l = 0; l < positions.length; l++)
        if (positions[l] != null && e[positions[l]!].seed != null) l + 1: e[positions[l]!].seed!,
    };

void main() {
  test('seeds go where SET puts them, and the byes beside seed 1, 2, 3… (12 entrants, 8 seeds)', () {
    final e = _entrants(12, 8);
    final p = drawPositions(e, 4242);
    expect(p, hasLength(16));
    expect(_seedLines(e, p), {2: 8, 4: 4, 6: 6, 8: 2, 10: 7, 12: 3, 14: 5, 16: 1});
    // seeds 1–4 have a bye beside them, as in SET
    for (final line in [3, 7, 11, 15]) {
      expect(p[line - 1], isNull, reason: 'bye on line $line');
    }
    expect(checkSlots(p, 12), isNull);
  });

  test('a 32-line table seeds 16 on its even lines (24 entrants)', () {
    final e = _entrants(24, 16);
    final p = drawPositions(e, 7);
    expect(_seedLines(e, p), {2: 16, 4: 8, 6: 12, 8: 4, 10: 14, 12: 6, 14: 10, 16: 2, 18: 15, 20: 7, 22: 11, 24: 3, 26: 13, 28: 5, 30: 9, 32: 1});
    expect(p.where((x) => x == null), hasLength(8));
    expect(checkSlots(p, 24), isNull);
  });

  test('without seeds the draw stays as before, and labels carry the seed', () {
    final e = _entrants(6, 0);
    expect(drawPositions(e, 99), drawPositions(e, 99));
    expect(bracketLabel(const BracketEntrant(name: 'An', unit: 'CLB Karate Mẫu', seed: 3)), '(*3) An (Mẫu)');
    expect(seedLine(1, 8), 7);
    expect(seedLine(2, 8), 3);
    expect(seedLine(9, 8), isNull);
  });
}
