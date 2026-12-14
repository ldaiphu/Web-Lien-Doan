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
