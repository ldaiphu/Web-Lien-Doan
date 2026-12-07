/// Helpers for the contact page: phone numbers, call / Zalo / map links, validation.
library;

import 'package:presentation/utils/format.dart';

/// Phone numbers found in free text such as "0913 123 456 – (0263) 382.2222".
/// Each result keeps digits only (a leading +84 becomes 0); 8–12 digits are kept.
List<String> phoneNumbers(String? text) {
  if (text == null) return const [];
  final found = <String>[];
  for (final m in RegExp(r'\+?\d[\d\s().-]{6,}\d').allMatches(text)) {
    var digits = m.group(0)!.replaceAll(RegExp(r'\D'), '');
    if (m.group(0)!.startsWith('+84')) digits = '0${digits.substring(2)}';
    if (digits.length >= 8 && digits.length <= 12 && !found.contains(digits)) found.add(digits);
  }
  return found;
}

/// "0913123456" → "0913 123 456"; landlines "02633822222" → "0263 382 2222".
String formatPhone(String digits) {
  if (digits.length == 10 && digits.startsWith('0')) {
    return '${digits.substring(0, 4)} ${digits.substring(4, 7)} ${digits.substring(7)}';
  }
  if (digits.length == 11 && digits.startsWith('02')) {
    return '${digits.substring(0, 4)} ${digits.substring(4, 7)} ${digits.substring(7)}';
  }
  return digits;
}

String telUrl(String digits) => 'tel:$digits';

/// Vietnamese mobile numbers (03x, 05x, 07x, 08x, 09x) usually have Zalo.
String? zaloUrl(String digits) =>
    RegExp(r'^0[35789]\d{8}$').hasMatch(digits) ? 'https://zalo.me/$digits' : null;

/// Zalo link from the federation's Zalo field: a zalo.me link as it is, or a phone number.
String? federationZaloUrl(String? zalo) {
  final v = zalo?.trim();
  if (v == null || v.isEmpty) return null;
  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(v)) return v;
  final digits = phoneNumbers(v);
  return digits.isEmpty ? null : 'https://zalo.me/${digits.first}';
}

/// The club's own map link, or a Google Maps search for its address.
String? mapsUrl({String? mapUrl, String? address}) {
  if (mapUrl != null) return mapUrl;
  if (address == null) return null;
  final query = foldVietnamese(address).contains('lam dong') ? address : '$address, Lâm Đồng';
  return 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}';
}

bool isValidEmail(String v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim());

bool isValidLink(String v) => RegExp(r'^https?://\S+\.\S+$', caseSensitive: false).hasMatch(v.trim());

/// Up to two initials for a club badge, skipping generic words ("CLB Karate Quang Trung" → "QT").
String clubInitials(String name) {
  const skip = {'clb', 'cau', 'lac', 'bo', 'karate', 'karatedo', 'vo', 'duong', 'do', 'doan', 'lien'};
  final words = name.split(RegExp(r'[\s\-–.,]+')).where((w) => w.isNotEmpty).toList();
  final picked = words.where((w) => !skip.contains(foldVietnamese(w))).toList();
  final source = picked.isEmpty ? words : picked;
  final letters = source.take(2).map((w) => String.fromCharCode(w.runes.first).toUpperCase()).join();
  return letters.isEmpty ? 'K' : letters;
}
