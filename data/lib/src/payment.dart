/// Bank transfers of fees: the receiving account and its VietQR code. The code is built here, so no
/// account number or amount goes to an outside service.
library;

import 'dart:convert';

import 'exam_decision.dart' show ExamDecision;
import 'federation_models.dart' show FeeKind;
import 'vi_text.dart';

/// Banks and their NAPAS numbers (BIN), as listed by VietQR.
const kVietQrBanks = <(String bin, String name)>[
  ('970436', 'Vietcombank'),
  ('970415', 'VietinBank'),
  ('970418', 'BIDV'),
  ('970405', 'Agribank'),
  ('970422', 'MBBank'),
  ('970407', 'Techcombank'),
  ('970416', 'ACB'),
  ('970432', 'VPBank'),
  ('970423', 'TPBank'),
  ('970403', 'Sacombank'),
  ('970437', 'HDBank'),
  ('970448', 'OCB'),
  ('970441', 'VIB'),
  ('970443', 'SHB'),
  ('970431', 'Eximbank'),
  ('970426', 'MSB'),
  ('970449', 'LPBank'),
  ('970440', 'SeABank'),
  ('970425', 'ABBANK'),
  ('970409', 'BacABank'),
  ('970438', 'BaoVietBank'),
  ('970454', 'BVBank (Bản Việt)'),
  ('546034', 'CAKE'),
  ('970446', 'Co-opBank'),
  ('970408', 'GPBank'),
  ('458761', 'HSBC'),
  ('970452', 'KienLongBank'),
  ('970414', 'MBV'),
  ('970428', 'NamABank'),
  ('970419', 'NCB'),
  ('970430', 'PGBank'),
  ('970439', 'PublicBank'),
  ('970412', 'PVcomBank'),
  ('970400', 'SaigonBank'),
  ('970429', 'SCB'),
  ('970424', 'ShinhanBank'),
  ('970410', 'Standard Chartered'),
  ('963388', 'Timo'),
  ('546035', 'Ubank'),
  ('970458', 'UOB'),
  ('970427', 'VietABank'),
  ('970433', 'VietBank'),
  ('970406', 'Vikki Bank'),
  ('970457', 'Woori Bank'),
];

/// The account clubs transfer to: the office's one for belt exams ([tournamentId] null), or a
/// tournament's.
class PaymentAccount {
  final String? tournamentId;
  final String bankBin;
  final String accountNo;
  final String accountName;
  final DateTime? updatedAt;

  const PaymentAccount({
    this.tournamentId,
    required this.bankBin,
    required this.accountNo,
    required this.accountName,
    this.updatedAt,
  });

  String get bankName => kVietQrBanks.where((b) => b.$1 == bankBin).firstOrNull?.$2 ?? 'Ngân hàng $bankBin';

  factory PaymentAccount.fromJson(Map<String, dynamic> j) => PaymentAccount(
        tournamentId: j['tournament_id'] as String?,
        bankBin: j['bank_bin'] as String,
        accountNo: j['account_no'] as String,
        accountName: j['account_name'] as String,
        updatedAt: DateTime.tryParse('${j['updated_at']}'),
      );

  Map<String, dynamic> toJson() => {
        'tournament_id': tournamentId,
        'bank_bin': bankBin,
        'account_no': accountNo.trim(),
        'account_name': accountName.trim(),
      };

  /// Text of the QR code: a transfer of [amount] VND with [content].
  String vietQr({required int amount, required String content}) =>
      vietQrPayload(bankBin: bankBin, accountNo: accountNo, amount: amount, content: content);
}

/// Accents, đ and punctuation removed, in capitals: bank transfer notes keep nothing else.
String transferText(String s) {
  const groups = {
    'A': 'àáảãạăằắẳẵặâầấẩẫậ',
    'E': 'èéẻẽẹêềếểễệ',
    'I': 'ìíỉĩị',
    'O': 'òóỏõọôồốổỗộơờớởỡợ',
    'U': 'ùúủũụưừứửữự',
    'Y': 'ỳýỷỹỵ',
    'D': 'đ',
  };
  final plain = composeVi(s).toLowerCase().split('').map((c) {
    for (final g in groups.entries) {
      if (g.value.contains(c)) return g.key;
    }
    return c.toUpperCase();
  }).join();
  return plain.replaceAll(RegExp('[^A-Z0-9]+'), ' ').trim();
}

/// The transfer note naming the event by its day and the club, at most 25 characters (the limit of
/// a VietQR note): "THIDAI 1503 QUANG TRUNG", "GIAI 2012 KARATE CENTER".
String feeTransferContent(FeeKind target, DateTime day, String club) {
  String two(int n) => '$n'.padLeft(2, '0');
  final head = '${target == FeeKind.exam ? 'THIDAI' : 'GIAI'} ${two(day.day)}${two(day.month)}';
  final full = '$head ${transferText(ExamDecision.shortClubName(club))}'.trim();
  return full.length <= 25 ? full : full.substring(0, 25).trim();
}

/// The transfer note of one student's tuition, at most 25 characters. It names every month paid:
/// "HP T10 T11 NGUYEN VAN AN". From five months on they no longer fit, so it gives their number
/// with the first and the last: "HP 6T T7 DEN T12 N V AN".
String tuitionTransferContent(List<DateTime> months, String student) {
  final head = months.length <= 4
      ? 'HP ${months.map((m) => 'T${m.month}').join(' ')}'
      : 'HP ${months.length}T T${months.first.month} DEN T${months.last.month}';
  return _noteWithName(head, student);
}

/// The transfer note of one student's belt exam fee to their club: "THI DAI NGUYEN VAN AN". The months of
/// [tuition] paid in the same transfer are named too, from three on by their number so the name still fits:
/// "THI DAI HP T12 T1 N V AN", "THI DAI HP 3T N VAN AN".
String examFeeTransferContent(String student, {List<DateTime> tuition = const []}) => _noteWithName(
      switch (tuition.length) {
        0 => 'THI DAI',
        1 || 2 => 'THI DAI HP ${tuition.map((m) => 'T${m.month}').join(' ')}',
        final n => 'THI DAI HP ${n}T',
      },
      student,
    );

/// [head] and the student's name in 25 characters. A long name turns into initials from its first word
/// on, then loses them; the given name stays.
String _noteWithName(String head, String student) {
  final words = transferText(student).split(' ');
  String full() => '$head ${words.join(' ')}'.trim();
  for (var i = 0; i < words.length - 1 && full().length > 25; i++) {
    if (words[i].isNotEmpty) words[i] = words[i][0];
  }
  while (words.length > 1 && full().length > 25) {
    words.removeAt(0);
  }
  final text = full();
  return text.length <= 25 ? text : text.substring(0, 25).trim();
}

/// EMVCo merchant QR text as NAPAS / VietQR defines it (transfer to an account, VND).
String vietQrPayload({required String bankBin, required String accountNo, required int amount, required String content}) {
  String f(String id, String value) => '$id${'${value.length}'.padLeft(2, '0')}$value';
  final note = transferText(content);
  final body = f('00', '01') +
      f('01', '12') +
      f('38', f('00', 'A000000727') + f('01', f('00', bankBin) + f('01', accountNo.trim())) + f('02', 'QRIBFTTA')) +
      f('53', '704') +
      f('54', '$amount') +
      f('58', 'VN') +
      f('62', f('08', note.length > 25 ? note.substring(0, 25).trim() : note));
  return '${body}6304${crc16('${body}6304')}';
}

/// CRC-16/CCITT-FALSE as four capital hex digits.
String crc16(String s) {
  var crc = 0xFFFF;
  for (final b in utf8.encode(s)) {
    crc ^= b << 8;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) & 0xFFFF : (crc << 1) & 0xFFFF;
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}
