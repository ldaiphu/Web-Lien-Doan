import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:presentation/state/browser_history.dart';

/// Where the pages of the shell keep their entries: the browser's history on the web, a list in
/// memory elsewhere (tests).
abstract class HistoryBackend {
  /// Starts keeping one entry per page and returns the state of the entry the tab is on now.
  Future<Object?> start();

  /// [onMove] runs when the browser goes back or forward to another entry. On the web the app's
  /// route listener (see `LienDoanApp`) reports those moves instead.
  void listen(void Function(String location, Object? state) onMove);

  void push(String location, Map<String, Object> state);

  void replace(String location, Map<String, Object> state);

  /// What the browser's back button does.
  void back();

  /// What the browser's forward button does.
  void forward();
}

/// The browser history as a list, for tests and platforms without a browser.
class MemoryHistoryBackend implements HistoryBackend {
  final entries = <(String, Object?)>[('/', null)];
  var at = 0;
  void Function(String location, Object? state)? _onMove;

  /// The address bar.
  String get location => entries[at].$1;

  @override
  Future<Object?> start() async => entries[at].$2;

  @override
  void listen(void Function(String location, Object? state) onMove) => _onMove = onMove;

  @override
  void push(String location, Map<String, Object> state) {
    entries
      ..removeRange(at + 1, entries.length)
      ..add((location, state));
    at++;
  }

  @override
  void replace(String location, Map<String, Object> state) => entries[at] = (location, state);

  @override
  void back() => go(-1);

  @override
  void forward() => go(1);

  /// The browser's back (-1) or forward (+1) button; the app hears of it a moment later, like a
  /// popstate event.
  void go(int delta) {
    final to = at + delta;
    if (to < 0 || to >= entries.length) return;
    at = to;
    final (location, state) = entries[to];
    scheduleMicrotask(() => _onMove?.call(location, state));
  }
}

/// One page visit in this tab: [index] 0 is where the site was opened (a link, a new tab, another
/// site), each page opened after it adds one.
@immutable
class HistoryEntry {
  final int id;
  final int index;

  const HistoryEntry(this.id, this.index);

  Map<String, Object> toState() => {'id': id, 'index': index};

  /// The entry a browser state stands for; null for one the site did not write.
  static HistoryEntry? fromState(Object? state) {
    if (state is! Map) return null;
    final id = state['id'], index = state['index'];
    return id is num && index is num ? HistoryEntry(id.toInt(), index.toInt()) : null;
  }
}

/// The pages of the shell in the browser history: each page opened gets an entry, so the browser's
/// back and forward buttons, a phone's back gesture and "Quay lại" move between pages. A page left
/// keeps what its widgets hand to [keep] (filters, scroll position) until the browser comes back
/// to it.
class PageHistory {
  PageHistory([HistoryBackend? backend]) : _backend = backend ?? createBrowserHistory() ?? MemoryHistoryBackend();

  final HistoryBackend _backend;

  /// The app's root navigator: a dialog or menu open when the browser goes back closes first.
  final navigatorKey = GlobalKey<NavigatorState>();

  static var _lastId = 0;

  /// Unique across reloads, which keep the browser's entries but not this memory.
  static int _newId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    _lastId = now > _lastId ? now : _lastId + 1;
    return _lastId;
  }

  bool _started = false;
  HistoryEntry _entry = HistoryEntry(_newId(), 0);
  final _saved = <int, Map<String, Object?>>{};
  final _keepers = <Object, Map<String, Object?> Function()>{};
  Map<String, Object?> _restored = const {};
  var _generation = 0;

  /// Counts the pages opened (pushed, replaced, gone back or forward to), so each gets fresh widgets.
  int get visit => _generation;

  bool get started => _started;
  HistoryEntry get entry => _entry;

  /// The page before this one in the tab's history is a page of the site.
  bool get hasPrevious => _started && _entry.index > 0;

  /// What the page shown now held when it was left, for its widgets to take back while they are
  /// first built after the browser returned to it; empty on a fresh visit.
  Map<String, Object?> get restored => _restored;

  /// [snapshot] tells what [owner] wants back when the browser returns to this page.
  void keep(Object owner, Map<String, Object?> Function() snapshot) => _keepers[owner] = snapshot;

  void forget(Object owner) => _keepers.remove(owner);

  /// The shell is up: the tab's entry becomes this page's, at [location()] (the page shown once
  /// the browser answers), and [onMove] hears of the browser's back and forward buttons.
  Future<void> start(String Function() location, void Function(String location, Object? state) onMove) async {
    if (_started) return;
    _backend.listen(onMove);
    final state = await _backend.start();
    // a reload keeps the entry, so a page opened before it still counts as previous
    final known = HistoryEntry.fromState(state);
    if (known != null) _entry = known;
    _started = true;
    _backend.replace(location(), _entry.toState());
  }

  /// Another page opens: a new entry after this one.
  void push(String location) {
    if (!_started) return;
    _save();
    _enter(HistoryEntry(_newId(), _entry.index + 1), const {});
    _backend.push(location, _entry.toState());
  }

  /// Another page takes this one's place (Trang chủ instead of a page opened by link, a page the
  /// account can no longer open).
  void replace(String location) {
    if (!_started) return;
    _enter(HistoryEntry(_newId(), _entry.index), const {});
    _backend.replace(location, _entry.toState());
  }

  /// The page shown now changes its address (another admin tab): same entry, same widgets.
  void rename(String location) {
    if (_started) _backend.replace(location, _entry.toState());
  }

  /// The browser went to the entry with [state]: the page there takes back what it kept.
  void moved(Object? state) {
    _save();
    final to = HistoryEntry.fromState(state) ?? HistoryEntry(_newId(), 0);
    _enter(to, _saved[to.id] ?? const {});
  }

  /// Whether the page shown stays though the browser moved to the entry with [state]: a dialog or menu
  /// was open, so a move back only closes it. The browser then goes forward to the page's entry, as a
  /// new one made without a tap is skipped by Chrome's back button.
  Future<bool> stayed(Object? state) async {
    final to = HistoryEntry.fromState(state);
    if (to?.id == _entry.id) return true; // that step forward
    final navigator = navigatorKey.currentState;
    if (navigator == null || !navigator.canPop()) return false;
    await navigator.maybePop();
    if (to != null && to.index > _entry.index) return false;
    _backend.forward();
    return true;
  }

  /// What the browser's back button does.
  void back() => _backend.back();

  void _save() {
    final snapshot = <String, Object?>{for (final f in _keepers.values) ...f()};
    _saved
      ..remove(_entry.id)
      ..[_entry.id] = snapshot;
    // a long session keeps the latest pages only
    while (_saved.length > 60) {
      _saved.remove(_saved.keys.first);
    }
  }

  void _enter(HistoryEntry to, Map<String, Object?> restored) {
    _entry = to;
    _restored = restored;
    // only the widgets built for the page that opens take it back, not those built later on it
    final generation = ++_generation;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        if (generation == _generation) _restored = const {};
      })
      ..scheduleFrame();
  }
}
