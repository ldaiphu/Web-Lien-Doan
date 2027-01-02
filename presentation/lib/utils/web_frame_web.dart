import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

Widget webFrame(String url, {bool player = false}) => HtmlElementView.fromTagName(
      key: ValueKey(url),
      tagName: 'iframe',
      onElementCreated: (e) {
        final frame = e as web.HTMLIFrameElement;
        if (player) {
          // embedded video players (YouTube, Google Drive) need these to play and go full screen
          frame
            ..allowFullscreen = true
            ..allow = 'autoplay; encrypted-media; picture-in-picture; fullscreen';
        }
        frame.src = url;
        frame.style
          ..border = 'none'
          ..width = '100%'
          ..height = '100%'
          ..backgroundColor = '#ffffff';
      },
    );

Widget webVideo(String url) => HtmlElementView.fromTagName(
      key: ValueKey('video:$url'),
      tagName: 'video',
      onElementCreated: (e) {
        final video = e as web.HTMLVideoElement;
        video
          ..src = url
          ..controls = true
          ..preload = 'metadata'
          ..setAttribute('playsinline', '');
        video.style
          ..width = '100%'
          ..height = '100%'
          ..backgroundColor = '#000000';
      },
    );

Widget webClip(String url) => HtmlElementView.fromTagName(
      key: ValueKey('clip:$url'),
      tagName: 'video',
      onElementCreated: (e) {
        final video = e as web.HTMLVideoElement;
        // browsers only start a video by themselves when it is muted; the controls can turn the sound on
        video
          ..muted = true
          ..defaultMuted = true
          ..autoplay = true
          ..loop = true
          ..controls = true
          ..preload = 'auto'
          ..setAttribute('playsinline', '')
          ..setAttribute('muted', '')
          ..src = url;
        video.style
          ..width = '100%'
          ..height = '100%'
          ..objectFit = 'cover'
          ..backgroundColor = '#000000';
      },
    );

String blobUrl(Uint8List bytes, String mimeType) =>
    web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType)));

void revokeBlobUrl(String url) {
  if (url.startsWith('blob:')) web.URL.revokeObjectURL(url);
}

Future<void> printUrl(String url) {
  final done = Completer<void>();
  final frame = web.HTMLIFrameElement()
    ..src = url
    ..style.position = 'fixed'
    ..style.right = '0'
    ..style.bottom = '0'
    ..style.width = '0'
    ..style.height = '0'
    ..style.border = '0';
  frame.addEventListener(
    'load',
    ((web.Event _) {
      // Give the PDF viewer a moment to lay out before printing.
      Timer(const Duration(milliseconds: 400), () {
        try {
          frame.contentWindow?.focus();
          frame.contentWindow?.print();
        } catch (_) {
          web.window.open(url, '_blank');
        }
        Timer(const Duration(minutes: 2), () => frame.remove());
        if (!done.isCompleted) done.complete();
      });
    }).toJS,
  );
  web.document.body?.append(frame);
  return done.future;
}

Future<Uint8List?> fetchBytes(String url) async {
  try {
    final res = await web.window.fetch(url.toJS).toDart;
    if (!res.ok) return null;
    final buffer = await res.arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  } catch (_) {
    return null;
  }
}

const _podiumChannel = 'karate-lam-dong-podium';

void broadcastPodium(String message) {
  final channel = web.BroadcastChannel(_podiumChannel);
  channel.postMessage(message.toJS);
  channel.close();
}

void Function() listenPodium(void Function(String message) onMessage) {
  final channel = web.BroadcastChannel(_podiumChannel);
  channel.onmessage = ((web.MessageEvent e) {
    final data = e.data;
    if (data.isA<JSString>()) onMessage((data as JSString).toDart);
  }).toJS;
  return () => channel.close();
}

void openWindow(String url, String name) {
  web.window.open(url, name, 'popup=yes,width=1280,height=760');
}

void openTab(String url, String name) {
  web.window.open(url, name);
}

const _drawChannel = 'karate-lam-dong-draw';

void broadcastDraw(String message) {
  final channel = web.BroadcastChannel(_drawChannel);
  channel.postMessage(message.toJS);
  channel.close();
}

void Function() listenDraw(void Function(String message) onMessage) {
  final channel = web.BroadcastChannel(_drawChannel);
  channel.onmessage = ((web.MessageEvent e) {
    final data = e.data;
    if (data.isA<JSString>()) onMessage((data as JSString).toDart);
  }).toJS;
  return () => channel.close();
}

const _scoreboardChannel = 'karate-lam-dong-scoreboard';

void broadcastScoreboard(String message) {
  final channel = web.BroadcastChannel(_scoreboardChannel);
  channel.postMessage(message.toJS);
  channel.close();
}

void Function() listenScoreboard(void Function(String message) onMessage) {
  final channel = web.BroadcastChannel(_scoreboardChannel);
  channel.onmessage = ((web.MessageEvent e) {
    final data = e.data;
    if (data.isA<JSString>()) onMessage((data as JSString).toDart);
  }).toJS;
  return () => channel.close();
}

const _examResultChannel = 'karate-lam-dong-exam-result';

void broadcastExamResult(String message) {
  final channel = web.BroadcastChannel(_examResultChannel);
  channel.postMessage(message.toJS);
  channel.close();
}

void Function() listenExamResult(void Function(String message) onMessage) {
  final channel = web.BroadcastChannel(_examResultChannel);
  channel.onmessage = ((web.MessageEvent e) {
    final data = e.data;
    if (data.isA<JSString>()) onMessage((data as JSString).toDart);
  }).toJS;
  return () => channel.close();
}

const _bracketChannel = 'karate-lam-dong-bracket';

void broadcastBracketChange(String tournamentId) {
  final channel = web.BroadcastChannel(_bracketChannel);
  channel.postMessage(tournamentId.toJS);
  channel.close();
}

void Function() listenBracketChange(void Function(String tournamentId) onChange) {
  final channel = web.BroadcastChannel(_bracketChannel);
  channel.onmessage = ((web.MessageEvent e) {
    final data = e.data;
    if (data.isA<JSString>()) onChange((data as JSString).toDart);
  }).toJS;
  return () => channel.close();
}

web.AudioContext? _audio;

void beep({int count = 1, int ms = 260}) {
  try {
    final ctx = _audio ??= web.AudioContext();
    if (ctx.state == 'suspended') ctx.resume();
    for (var i = 0; i < count; i++) {
      final osc = ctx.createOscillator();
      final gain = ctx.createGain();
      osc.type = 'square';
      osc.frequency.value = 880;
      gain.gain.value = 0.25;
      osc.connect(gain);
      gain.connect(ctx.destination);
      final at = ctx.currentTime + i * (ms + 140) / 1000;
      osc.start(at);
      osc.stop(at + ms / 1000);
    }
  } catch (_) {}
}

/// Draw screen sounds, like a lottery drum: 'tick' while the names spin, 'ding' when one lands,
/// 'done' (a short fanfare) at the end.
void drawSound(String kind) {
  try {
    final ctx = _audio ??= web.AudioContext();
    if (ctx.state == 'suspended') ctx.resume();
    void tone(double freq, double at, double length, {String type = 'sine', double volume = 0.22}) {
      final osc = ctx.createOscillator();
      final gain = ctx.createGain();
      osc.type = type;
      osc.frequency.value = freq;
      final t0 = ctx.currentTime + at;
      gain.gain.setValueAtTime(volume, t0);
      gain.gain.exponentialRampToValueAtTime(0.001, t0 + length);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(t0);
      osc.stop(t0 + length + 0.02);
    }
    switch (kind) {
      case 'tick':
        tone(900 + DateTime.now().microsecond % 600, 0, 0.04, type: 'triangle', volume: 0.12);
      case 'ding':
        tone(880, 0, 0.35);
        tone(1320, 0.06, 0.45, volume: 0.16);
      case 'done':
        for (final (i, f) in [523.25, 659.25, 783.99, 1046.5].indexed) {
          tone(f, i * 0.14, i == 3 ? 0.7 : 0.22, type: 'triangle', volume: 0.2);
        }
    }
  } catch (_) {}
}

void keepLocal(String key, String? value) {
  try {
    value == null ? web.window.localStorage.removeItem(key) : web.window.localStorage.setItem(key, value);
  } catch (_) {}
}

String? readLocal(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void toggleFullscreen() {
  try {
    if (web.document.fullscreenElement != null) {
      web.document.exitFullscreen();
    } else {
      web.document.documentElement?.requestFullscreen();
    }
  } catch (_) {}
}
