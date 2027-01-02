import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:presentation/state/page_history.dart';
import 'package:web/web.dart' as web;

HistoryBackend? createBrowserHistory() => _BrowserHistory();

/// The engine's multi-entry browser history: each push is a browser entry, and the browser's back
/// and forward buttons come back as route information (see `LienDoanApp`).
class _BrowserHistory implements HistoryBackend {
  @override
  Future<Object?> start() async {
    await SystemNavigator.selectMultiEntryHistory();
    // the engine keeps the app's state under 'state', next to its own serial count
    try {
      final raw = web.window.history.state.dartify();
      return raw is Map ? raw['state'] : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void listen(void Function(String location, Object? state) onMove) {}

  @override
  void push(String location, Map<String, Object> state) =>
      SystemNavigator.routeInformationUpdated(uri: Uri.parse(location), state: state);

  @override
  void replace(String location, Map<String, Object> state) =>
      SystemNavigator.routeInformationUpdated(uri: Uri.parse(location), state: state, replace: true);

  @override
  void back() => web.window.history.back();

  @override
  void forward() => web.window.history.forward();
}
