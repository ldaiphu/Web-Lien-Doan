/// Vietnamese-style date helpers (no intl dependency needed).
String _two(int v) => v.toString().padLeft(2, '0');

/// dd/MM/yyyy
String formatDate(DateTime? d) => d == null ? '—' : '${_two(d.day)}/${_two(d.month)}/${d.year}';

/// dd/MM/yyyy HH:mm (local time)
String formatDateTime(DateTime? d) {
  if (d == null) return '—';
  final l = d.toLocal();
  return '${formatDate(l)} ${_two(l.hour)}:${_two(l.minute)}';
}

/// "12/03/2027 – 14/03/2027 · 3 ngày" or "12/03/2027 · 1 ngày".
String formatDateRange(DateTime start, int days) {
  final end = start.add(Duration(days: days - 1));
  final range = days <= 1 ? formatDate(start) : '${formatDate(start)} – ${formatDate(end)}';
  return '$range · $days ngày';
}

/// Parses dd/MM/yyyy (also accepts d/M/yyyy and yyyy-MM-dd). Returns null when invalid.
DateTime? parseDate(String input) {
  final s = input.trim();
  if (s.isEmpty) return null;
  final iso = DateTime.tryParse(s);
  if (iso != null) return DateTime(iso.year, iso.month, iso.day);
  final m = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$').firstMatch(s);
  if (m == null) return null;
  final day = int.parse(m[1]!), month = int.parse(m[2]!), year = int.parse(m[3]!);
  final d = DateTime(year, month, day);
  if (d.year != year || d.month != month || d.day != day) return null;
  return d;
}

/// 23:59:59 local time of [day] (deadlines are inclusive).
DateTime? endOfDay(DateTime? day) => day == null ? null : DateTime(day.year, day.month, day.day, 23, 59, 59);

/// Case/diacritic-insensitive contains, good enough for Vietnamese search boxes.
bool searchMatches(String haystack, String query) {
  final q = foldVietnamese(query.trim());
  if (q.isEmpty) return true;
  return foldVietnamese(haystack).contains(q);
}

const _from = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
const _to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

/// Lower-cases and strips Vietnamese diacritics.
String foldVietnamese(String s) {
  final lower = s.toLowerCase();
  final buf = StringBuffer();
  for (final ch in lower.split('')) {
    final i = _from.indexOf(ch);
    buf.write(i >= 0 ? _to[i] : ch);
  }
  return buf.toString();
}

/// A login suggested from a person's name: "Lê Thị Mới" → "le.thi.moi". Empty when the name
/// gives no valid login (3–32 characters: letters without accents, digits, dots).
String usernameFrom(String name) {
  // names typed with combining marks (not NFC) lose the marks, not the letters
  final folded = foldVietnamese(name).replaceAll(RegExp('[̀-ͯ]'), '');
  final words = folded.split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
  var login = words.join('.');
  if (login.length > 32) login = login.substring(0, 32).replaceAll(RegExp(r'\.+$'), '');
  return RegExp(r'^[a-z0-9][a-z0-9._-]{2,31}$').hasMatch(login) ? login : '';
}

/// Vietnamese-aware sort key.
int compareVi(String a, String b) => foldVietnamese(a).compareTo(foldVietnamese(b));

/// "820 KB", "1,4 MB".
String formatBytes(int? bytes) {
  if (bytes == null) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  if (bytes >= 1024 * 1024 * 1024) return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} GB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB';
}

/// "HLV Nguyễn A" — without doubling the prefix when the name already has it.
String coachTitle(String name) {
  final n = name.trim();
  return foldVietnamese(n).startsWith('hlv') ? n : 'HLV $n';
}
