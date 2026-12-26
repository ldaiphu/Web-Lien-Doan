import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<Map<String, dynamic>> table(int n) => [for (var i = 0; i < n; i++) {'id': 'r$i'}];
  Future<List<Map<String, dynamic>>> cut(List<Map<String, dynamic>> t, int from, int to) async =>
      from >= t.length ? [] : t.sublist(from, to + 1 > t.length ? t.length : to + 1);

  test('a list longer than the API limit is read whole, in order', () async {
    for (final n in [0, 999, 1000, 1001, 5000, 5230]) {
      final t = table(n);
      expect(await readAllRows((from, to) => cut(t, from, to)), t, reason: '$n rows');
    }
  });

  test('a row added between two pages does not show another one twice', () async {
    var t = table(1500);
    final rows = await readAllRows((from, to) async {
      final part = await cut(t, from, to);
      if (from == 0) t = [{'id': 'new'}, ...t];
      return part;
    });
    expect(rows.map((r) => r['id']).toSet(), hasLength(rows.length));
    expect(rows, hasLength(1500));
  });
}
