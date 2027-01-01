/// What the weigh-in team's tablets show ("Link cho tổ cân"), opened by a link without an account.
library;

import 'models.dart';
import 'qr_read.dart' show cardCodeOf;
import 'weigh_in.dart';

/// The link that opens a tournament's weigh-in on a tablet.
class WeighLink {
  final String tournamentId;
  final String token;
  final DateTime expiresAt;

  const WeighLink({required this.tournamentId, required this.token, required this.expiresAt});

  bool get active => expiresAt.isAfter(DateTime.now());

  factory WeighLink.fromJson(Map<String, dynamic> j) => WeighLink(
        tournamentId: j['tournament_id'] as String,
        token: j['token'] as String,
        expiresAt: DateTime.parse(j['expires_at'] as String).toLocal(),
      );
}

/// An official of a unit, who may sign for it: trưởng đoàn or HLV.
class StationOfficial {
  final String clubId;
  final String name;
  final String role;
  final Set<String> cardCodes;
  final String? portraitPath;

  const StationOfficial({required this.clubId, required this.name, required this.role, this.cardCodes = const {}, this.portraitPath});

  bool get maySign => role == kCoachRoles[0] || role == kCoachRoles[1];
}

/// What a scanned card says about the person about to sign for a unit.
class SignerCheck {
  final String code;

  /// The unit's trưởng đoàn or HLV; null when the card is not theirs ([problem] says whose it is).
  final StationOfficial? official;
  final String? problem;

  const SignerCheck(this.code, {this.official, this.problem});
}

/// The entries to weigh, unit by unit, with the results so far.
class WeighStation {
  final Tournament tournament;
  final DateTime expiresAt;

  /// Individual Kumite entries with a weight class.
  final List<Registration> entries;

  /// Unit names by club.
  final Map<String, String> units;
  final List<StationOfficial> officials;

  /// Codes of the cards an athlete may show, by entry id.
  final Map<String, Set<String>> cardCodes;
  final Map<String, WeighIn> _weighIns;

  /// Who signed for the units already confirmed, with their position when their card was scanned.
  final Map<String, (String, String?)> confirmed;

  const WeighStation({
    required this.tournament,
    required this.expiresAt,
    required this.entries,
    required this.units,
    this.officials = const [],
    this.cardCodes = const {},
    Map<String, WeighIn> weighIns = const {},
    this.confirmed = const {},
  }) : _weighIns = weighIns;

  factory WeighStation.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> rows(String key) => [for (final x in (j[key] as List?) ?? const []) (x as Map).cast<String, dynamic>()];
    final t = Tournament.fromJson((j['tournament'] as Map).cast<String, dynamic>());
    Set<String> codes(Map<String, dynamic> r) => {for (final c in (r['card_codes'] as List?) ?? const []) '$c'.toUpperCase()};
    return WeighStation(
      tournament: t,
      expiresAt: DateTime.parse(j['expires_at'] as String).toLocal(),
      entries: [for (final r in rows('entries').map(Registration.fromJson)) if (isWeightCategory(t, r.category)) r],
      units: {for (final e in ((j['units'] as Map?) ?? const {}).entries) '${e.key}': '${e.value ?? ''}'},
      officials: [
        for (final o in rows('officials'))
          StationOfficial(
            clubId: o['club_id'] as String,
            name: '${o['full_name']}'.trim(),
            role: '${o['role']}',
            cardCodes: codes(o),
            portraitPath: o['portrait_path'] as String?,
          ),
      ],
      cardCodes: {for (final r in rows('entries')) r['id'] as String: codes(r)},
      weighIns: {for (final w in rows('weigh_ins').map(WeighIn.fromJson)) w.registrationId: w},
      confirmed: {for (final c in rows('confirmations')) c['club_id'] as String: ('${c['signer_name']}', c['signer_role'] as String?)},
    );
  }

  /// The result of [r], if it was weighed in its current class.
  WeighIn? weighInOf(Registration r) {
    final w = _weighIns[r.id];
    return w != null && w.category == r.category ? w : null;
  }

  /// The name to propose for [clubId]'s signature: its trưởng đoàn, else its HLV.
  String signerOf(String clubId) {
    for (final role in kCoachRoles.take(2)) {
      final o = officials.where((o) => o.clubId == clubId && o.role == role).firstOrNull;
      if (o != null) return o.name;
    }
    return '';
  }

  /// Whether the card read as [text] is the trưởng đoàn's or an HLV's of [clubId].
  SignerCheck checkSigner(String text, String clubId) {
    final code = cardCodeOf(text);
    final held = [for (final o in officials) if (o.cardCodes.contains(code)) o];
    final right = held.where((o) => o.clubId == clubId && o.maySign).toList()
      ..sort((a, b) => kCoachRoles.indexOf(a.role).compareTo(kCoachRoles.indexOf(b.role)));
    if (right.isNotEmpty) return SignerCheck(code, official: right.first);
    final o = held.firstOrNull;
    return SignerCheck(
      code,
      problem: o == null
          ? cardCodes.values.any((c) => c.contains(code))
              ? 'Đây là thẻ vận động viên, không phải thẻ trưởng đoàn hay huấn luyện viên.'
              : 'Mã này không phải thẻ trưởng đoàn hay huấn luyện viên của giải.'
          : o.clubId != clubId
              ? 'Không đúng đơn vị: đây là thẻ ${o.role.toLowerCase()} ${o.name} của ${units[o.clubId] ?? 'đơn vị khác'}.'
              : '${o.name} là ${o.role.toLowerCase()}: cần trưởng đoàn hoặc huấn luyện viên ký.',
    );
  }

  int get weighed => entries.where((r) => weighInOf(r) != null).length;
}
