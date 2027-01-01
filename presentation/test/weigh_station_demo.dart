// Made-up data for "Màn hình tổ cân": card codes, officials and an open link (`?can-ky=mau`).
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/widgets/qr_scan_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const weighDemoToken = 'mau';

/// Gives the people of tournament [id] a card code each, and its units c1 and c2 their officials.
void seedWeighStationDemo(FakeRepository repo, {String id = 't9', String token = weighDemoToken}) {
  final codes = <String, String>{};
  for (final (i, r) in repo.registrationList.indexed.toList()) {
    if (r.tournamentId != id) continue;
    final code = codes.putIfAbsent('${r.clubId}|${r.fullName}|${r.birthYear}', () => 'VDV${1000 + codes.length}');
    repo.registrationList[i] = _person(id, r.id!, r.clubId, r.fullName, r.category, code,
        year: r.birthYear, gender: r.gender, team: r.teamNo, coach: false);
  }
  repo.registrationList.addAll([
    _person(id, 'o1', 'c1', 'Trưởng Đoàn Mẫu', 'Trưởng đoàn', 'TD1001'),
    _person(id, 'o2', 'c1', 'Huấn Luyện Mẫu', 'Huấn luyện viên', 'HLV1002'),
    _person(id, 'o3', 'c1', 'Săn Sóc Mẫu', 'Săn sóc viên', 'SSV1003'),
    _person(id, 'o4', 'c2', 'Huấn Luyện Hai', 'Huấn luyện viên', 'HLV2001'),
  ]);
  final today = DateTime.now();
  repo.weighLinkList.add(WeighLink(tournamentId: id, token: token, expiresAt: DateTime(today.year, today.month, today.day + 1)));
}

Registration _person(String t, String id, String club, String name, String category, String code,
        {int year = 1985, String gender = 'Nam', int? team, bool coach = true}) =>
    Registration(
      id: id,
      tournamentId: t,
      clubId: club,
      fullName: name,
      birthYear: year,
      gender: gender,
      category: category,
      teamNo: team,
      cardCode: code,
      isCoach: coach,
      createdAt: DateTime(2027, 3, 1),
    );

/// In a preview there are no printed cards: scanning offers made-up ones besides the real camera.
void offerDemoCards(FakeRepository repo) {
  final camera = QrScanDialog.scan;
  QrScanDialog.scan = (context, title, hint) async {
    final units = {for (final c in repo.clubList) c.id: c.name};
    final people = repo.registrationList.where((r) => r.tournamentId == 't9' && r.cardCode != null);
    final pick = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(title: Text('$title (bản xem thử)'), children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(context, 'camera'), child: Text('Mở camera thật', style: AppTextStyle.bodyStrong)),
        for (final r in [...people.where((r) => r.isCoach), ...people.where((r) => isWeightCategoryName(r.category)).take(3)])
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, r.cardCode),
            child: Text('Thẻ mẫu: ${r.fullName} · ${r.isCoach ? r.category : 'VĐV'} · ${units[r.clubId]}', style: AppTextStyle.body),
          ),
      ]),
    );
    if (pick != 'camera' || !context.mounted) return pick;
    return camera(context, title, hint);
  };
}

bool isWeightCategoryName(String c) => c.startsWith('Kumite cá nhân');
