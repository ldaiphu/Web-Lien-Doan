/// The API answers with at most this many rows, and says nothing about the ones it left out.
const kApiRowLimit = 1000;

/// Reads a long list whole, [limit] rows at a time: [page] gets the first and last row numbers
/// (inclusive, as `range` wants them) and must sort by something unique last, so no row falls
/// between two pages. A row pushed onto the next page by one added meanwhile is kept once (by id).
Future<List<Map<String, dynamic>>> readAllRows(
  Future<List<Map<String, dynamic>>> Function(int from, int to) page, {
  int limit = kApiRowLimit,
}) async {
  final rows = <Map<String, dynamic>>[];
  final seen = <Object>{};
  for (var from = 0;; from += limit) {
    final part = await page(from, from + limit - 1);
    for (final r in part) {
      final id = r['id'];
      if (id == null || seen.add(id as Object)) rows.add(r);
    }
    if (part.length < limit) return rows;
  }
}
