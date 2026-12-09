import 'package:web/web.dart' as web;

const _key = 'karatelamdong.lastActivity';

DateTime? readLastActivity() {
  try {
    final ms = int.tryParse(web.window.localStorage.getItem(_key) ?? '');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  } catch (_) {
    return null; // storage blocked (private mode): this tab's own clock decides
  }
}

void writeLastActivity(DateTime at) {
  try {
    web.window.localStorage.setItem(_key, '${at.millisecondsSinceEpoch}');
  } catch (_) {}
}
