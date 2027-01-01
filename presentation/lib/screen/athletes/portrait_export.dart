import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/download.dart';
import 'package:presentation/utils/exports.dart';

/// The stored portraits of [members], by file name ("ho_ten_2012.jpg"), and how many could not be read.
Future<(Map<String, Uint8List>, int)> memberPortraitFiles(AppState state, List<Athlete> members) async {
  final files = <String, Uint8List>{};
  var failed = 0;
  final wanted = [for (final m in members) if (m.portraitPath != null && state.canDownloadPortraitsOf(m.clubId)) m];
  // a few at a time: a club may have more than a hundred
  for (var i = 0; i < wanted.length; i += 6) {
    final some = wanted.skip(i).take(6).toList();
    final bytes = await Future.wait([for (final m in some) state.repo.athleteImageBytes(m.portraitPath!)]);
    for (final (j, b) in bytes.indexed) {
      if (b == null) {
        failed++;
        continue;
      }
      final m = some[j];
      final base = exportFileName([m.fullName, '${m.birthYear}']);
      final ext = m.portraitPath!.split('.').last.toLowerCase();
      var name = '$base.$ext';
      for (var n = 2; files.containsKey(name); n++) {
        name = '${base}_$n.$ext';
      }
      files[name] = b;
    }
  }
  return (files, failed);
}

/// A Trưởng CLB downloads the portraits of its own club's [members]: one picture as it is, several as a ZIP.
Future<void> downloadPortraits(BuildContext context, List<Athlete> members) async {
  final state = AppScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  say('Đang tải ảnh thẻ…');
  final (files, failed) = await memberPortraitFiles(state, members);
  if (files.isEmpty) return say('Không tải được ảnh thẻ. Vui lòng thử lại.');
  if (files.length == 1) {
    final (name, bytes) = (files.keys.first, files.values.first);
    downloadBytes(bytes, name, name.endsWith('.png') ? 'image/png' : name.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
  } else {
    downloadBytes(buildZip(files), '${exportFileName(['anh the', state.clubName(members.first.clubId)])}.zip', 'application/zip');
  }
  say('Đã tải ${files.length} ảnh thẻ.${failed > 0 ? ' $failed ảnh không đọc được.' : ''}');
}
