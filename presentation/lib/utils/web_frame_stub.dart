import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Shows [url] in an iframe (web only); [player] lets an embedded video player go full screen.
Widget webFrame(String url, {bool player = false}) => Center(child: Text(url));

/// Plays the video at [url] with the browser's own controls (web only).
Widget webVideo(String url) => Center(child: Text(url));

/// A short clip that starts by itself, muted and looping, with the browser's controls (web only).
Widget webClip(String url) => Center(child: Text(url));

/// Object URL for [bytes]; free it with [revokeBlobUrl].
String blobUrl(Uint8List bytes, String mimeType) => '';

void revokeBlobUrl(String url) {}

/// Prints a same-origin page (a blob URL) through a hidden iframe.
Future<void> printUrl(String url) async {}

/// Downloads [url] into memory (null when it fails).
Future<Uint8List?> fetchBytes(String url) async => null;

/// Sends a message to the podium screen (second window) of this browser.
void broadcastPodium(String message) {}

/// Listens for podium messages; returns a function that stops listening.
void Function() listenPodium(void Function(String message) onMessage) => () {};

/// Opens [url] in a separate window (the second screen).
void openWindow(String url, String name) {}

/// Opens [url] in the tab called [name], reusing it when it is already open.
void openTab(String url, String name) {}

/// Sends a draw to the draw screen (another window of this browser).
void broadcastDraw(String message) {}

/// Listens for draw messages; returns a function that stops listening.
void Function() listenDraw(void Function(String message) onMessage) => () {};

/// Sends the scoreboard to the big screens (other windows of this browser).
void broadcastScoreboard(String message) {}

/// Listens for scoreboard messages; returns a function that stops listening.
void Function() listenScoreboard(void Function(String message) onMessage) => () {};

/// Sends the belt exam results to the big screen (another window of this browser).
void broadcastExamResult(String message) {}

/// Listens for belt exam result messages; returns a function that stops listening.
void Function() listenExamResult(void Function(String message) onMessage) => () {};

/// Tells the other windows of this browser that a bout result of tournament [tournamentId] changed.
void broadcastBracketChange(String tournamentId) {}

/// Listens for [broadcastBracketChange]; returns a function that stops listening.
void Function() listenBracketChange(void Function(String tournamentId) onChange) => () {};

/// A buzzer: [count] short beeps (web only; the browser plays sound after a click on the page).
void beep({int count = 1, int ms = 260}) {}

/// Draw screen sounds: 'tick', 'ding' or 'done' (web only).
void drawSound(String kind) {}

/// Keeps a small text in this browser (localStorage), or removes it with null.
void keepLocal(String key, String? value) {}

/// A text kept by [keepLocal].
String? readLocal(String key) => null;

/// Puts the page in full screen, or back (a click on the page must start it).
void toggleFullscreen() {}
