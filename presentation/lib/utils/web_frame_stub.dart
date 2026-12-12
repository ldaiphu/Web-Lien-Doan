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
