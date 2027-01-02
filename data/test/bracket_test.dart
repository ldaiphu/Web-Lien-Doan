import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

List<BracketEntrant> _entrants(List<String> clubs) =>
    [for (var i = 0; i < clubs.length; i++) BracketEntrant(registrationId: 'r$i', clubId: clubs[i], name: 'VĐV $i', unit: 'CLB ${clubs[i]}')];

TournamentBracket _bracket(int n, {BracketMode mode = BracketMode.bronzePair, int seed = 7, List<int?>? slots}) => TournamentBracket(
      id: 'b1',
      tournamentId: 't1',
      category: 'Kumite nam -60kg',
      mode: mode,
      entrants: _entrants([for (var i = 0; i < n; i++) 'c$i']),
      seed: seed,
      slots: slots,
    );

/// Records every ready bout, the entrant with the lower index winning, until nothing is left.
TournamentBracket _playOut(TournamentBracket t) {
  var b = t;
  while (true) {
    final ready = b.play.readyBouts;
    if (ready.isEmpty) return b;
    final bout = ready.first;
    final w = bout.a < bout.b ? bout.a : bout.b;
    final l = bout.a < bout.b ? bout.b : bout.a;
    b = b.copyWith(results: {...b.results, bout.key: BoutResult(winner: w, loser: l)});
  }
}

void main() {
  test('the bracket size is the next power of two', () {
    expect([for (final n in [1, 2, 3, 4, 5, 8, 9, 17]) bracketSize(n)], [1, 2, 4, 4, 8, 8, 16, 32]);
  });

  test('a draw places everyone once, spreads the byes and never puts two byes together', () {
    for (var n = 1; n <= 40; n++) {
      for (final seed in [1, 2, 99, 123456, 2147483646]) {
        final entrants = _entrants([for (var i = 0; i < n; i++) 'c${i % 3}']);
        final p = drawPositions(entrants, seed);
        expect(checkSlots(p, n), isNull, reason: 'n=$n seed=$seed: $p');
        // byes only in the first round: each half holds at least half its positions
        final half = p.length ~/ 2;
        if (n > 1) {
          expect(p.take(half).whereType<int>().length * 2, greaterThanOrEqualTo(half), reason: 'n=$n');
          expect(p.skip(half).whereType<int>().length * 2, greaterThanOrEqualTo(half), reason: 'n=$n');
        }
      }
    }
  });

  test('the same entrants and seed always give the same draw', () {
    final entrants = _entrants(['a', 'a', 'b', 'b', 'b', 'c', 'd', 'e', 'e', 'f', 'g']);
    expect(drawPositions(entrants, 424242), drawPositions(entrants, 424242));
    // pinned: brackets already drawn on the site depend on these exact positions
    expect(drawPositions(entrants, 424242), [8, null, 9, 2, 3, null, 0, 10, 7, null, 4, null, 6, null, 5, 1]);
    expect(drawPositions(_entrants(['a', 'b', 'c', 'd', 'e']), 1), [3, 0, 2, null, 1, null, 4, null]);
  });

  test('a club’s entrants meet as late as possible', () {
    for (final seed in [3, 17, 2024, 99999]) {
      // two of one club in eight: opposite halves
      final two = _entrants(['x', 'x', 'a', 'b', 'c', 'd', 'e', 'f']);
      final p = drawPositions(two, seed);
      final half = [for (var i = 0; i < p.length; i++) if (p[i] == 0 || p[i] == 1) i ~/ 4];
      expect(half.toSet().length, 2, reason: 'seed=$seed: $p');
      // four of one club in sixteen: one per quarter
      final four = _entrants(['x', 'x', 'x', 'x', for (var i = 0; i < 12; i++) 'o$i']);
      final q = drawPositions(four, seed);
      final quarters = [for (var i = 0; i < q.length; i++) if (q[i] != null && q[i]! < 4) i ~/ 4];
      expect(quarters.toSet().length, 4, reason: 'seed=$seed: $q');
    }
  });

  test('a master’s arrangement is checked', () {
    expect(checkSlots([0, 1, 2, null], 3), isNull);
    expect(checkSlots([0, 1, 2], 3), isNotNull);
    expect(checkSlots([0, 0, 2, null], 3), isNotNull);
    expect(checkSlots([0, 1, null, null, 2, 3, 4, 5], 6), contains('miễn đấu'));
    expect(checkSlots([0, 1, 2, 7], 4), isNotNull);
  });

  test('byes go through, and the final gives gold and silver', () {
    final t = _bracket(5, slots: [0, 1, 2, null, 3, null, 4, null]);
    final play = t.play;
    expect(play.rounds.length, 3);
    expect(play.rounds[0].where((b) => b.isBye).length, 3);
    expect([for (final b in play.rounds[1]) (b.a, b.b)], [(kBracketPending, 2), (3, 4)]);
    final done = _playOut(t).play;
    expect(done.finalDecided, isTrue);
    expect(done.podium[1], 0);
    expect(done.podium[2], 3);
  });

  test('"đồng hạng ba": both semi-final losers take bronze', () {
    final done = _playOut(_bracket(8, slots: [0, 7, 1, 6, 2, 5, 3, 4])).play;
    expect(done.complete, isTrue);
    expect(done.repechage.every((r) => r.isEmpty), isTrue);
    // semis: 0 beat 1, 2 beat 3; final: 0 beat 2
    expect(done.podium, {1: 0, 2: 2, 3: 1, 4: 3});
  });

  test('repechage: those beaten by each finalist fight in the order they lost', () {
    final t = _bracket(8, mode: BracketMode.repechage, slots: [0, 7, 1, 6, 2, 5, 3, 4]);
    // first round and semi-finals only
    var b = t;
    for (final (key, w, l) in [('m1-0', 0, 7), ('m1-1', 1, 6), ('m1-2', 2, 5), ('m1-3', 3, 4), ('m2-0', 0, 1), ('m2-1', 2, 3)]) {
      b = b.copyWith(results: {...b.results, key: BoutResult(winner: w, loser: l)});
    }
    final play = b.play;
    expect(play.finalDecided, isFalse);
    // finalist 0 beat 7 then 1; finalist 2 beat 5 then 3
    expect([for (final r in play.repechage[0]) (r.key, r.a, r.b)], [('r0-1', 7, 1)]);
    expect([for (final r in play.repechage[1]) (r.key, r.a, r.b)], [('r1-1', 5, 3)]);
    // the repechage comes before the final
    expect([for (final x in play.bouts) x.key].sublist(6), ['r0-1', 'r1-1', 'm3-0']);
    final done = _playOut(b).play;
    expect(done.complete, isTrue);
    expect(done.podium, {1: 0, 2: 2, 3: 1, 4: 3});
  });

  test('repechage with byes: a finalist who beat one entrant gives the bronze without a bout', () {
    final done = _playOut(_bracket(3, mode: BracketMode.repechage, slots: [0, null, 1, 2])).play;
    expect(done.repechage.every((r) => r.isEmpty), isTrue);
    // 1 beat 2 in the semi; final 0 beat 1; 0 beat nobody, 1 beat 2
    expect(done.podium, {1: 0, 2: 1, 3: 2});
    expect(done.complete, isTrue);
  });

  test('a changed bout voids the later results it touched, and restores them when undone', () {
    final full = _playOut(_bracket(4, slots: [0, 1, 2, 3]));
    expect(full.play.podium[1], 0);
    // 1 now beats 0 in the semi: the final (0 v 2) no longer counts
    final changed = full.copyWith(results: {...full.results, 'm1-0': const BoutResult(winner: 1, loser: 0)});
    expect(changed.play.finalDecided, isFalse);
    expect(changed.play.podium, {3: 0, 4: 3});
    final undone = changed.copyWith(results: {...changed.results, 'm1-0': const BoutResult(winner: 0, loser: 1)});
    expect(undone.play.podium, full.play.podium);
  });

  test('one entrant takes gold at once; two fight only the final', () {
    expect(_bracket(1).play.podium, {1: 0});
    expect(_bracket(1).play.complete, isTrue);
    final two = _bracket(2);
    expect(two.play.bouts.single.key, 'm1-0');
    expect(_playOut(two).play.podium, {1: 0, 2: 1});
  });

  test('round names', () {
    expect([for (var r = 1; r <= 5; r++) bracketRoundName(r, 5)], ['Vòng 1/16', 'Vòng 1/8', 'Tứ kết', 'Bán kết', 'Chung kết']);
  });

  test('brackets read from the server', () {
    final t = TournamentBracket.fromJson({
      'id': 'b1',
      'tournament_id': 't1',
      'category': 'Kata đồng đội nữ',
      'mode': 'repechage',
      'entrants': [
        {'reg': 'r1', 'club': 'c1', 'name': 'Đồng đội CLB A', 'unit': 'CLB A', 'team': 1, 'members': ['An', 'Bình', 'Chi']},
        {'reg': 'r2', 'club': 'c2', 'name': 'Đồng đội CLB B', 'unit': 'CLB B', 'team': 1},
      ],
      'seed': 5,
      'slots': null,
      'results': {
        'm1-0': {'w': 1, 'l': 0, 's': 'Cờ 3 – 2'},
      },
      'draw_no': 2,
      'drawn_at': '2026-12-14T08:00:00Z',
      'updated_at': '2026-12-14T09:00:00Z',
    });
    expect(t.mode, BracketMode.repechage);
    expect(t.entrants.first.members, ['An', 'Bình', 'Chi']);
    expect(t.entrants.first.isTeam, isTrue);
    expect(t.play.podium, {1: 1, 2: 0});
    expect(t.results['m1-0']!.toJson(), {'w': 1, 'l': 0, 's': 'Cờ 3 – 2'});
  });
}
