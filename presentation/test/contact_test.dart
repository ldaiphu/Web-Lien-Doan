import 'package:flutter_test/flutter_test.dart';
import 'package:presentation/utils/contact.dart';

void main() {
  test('phone numbers are pulled out of free text', () {
    expect(phoneNumbers('0913 123 456 – (0263) 382.2222'), ['0913123456', '02633822222']);
    expect(phoneNumbers('+84 913 123 456'), ['0913123456']);
    expect(phoneNumbers('Gọi thầy An: 0913.123.456 hoặc 0913123456'), ['0913123456']);
    expect(phoneNumbers('123'), isEmpty);
    expect(phoneNumbers(null), isEmpty);
  });

  test('formatPhone groups mobile and landline numbers', () {
    expect(formatPhone('0913123456'), '0913 123 456');
    expect(formatPhone('02633822222'), '0263 382 2222');
    expect(formatPhone('12345678'), '12345678');
  });

  test('Zalo links only for mobile numbers', () {
    expect(zaloUrl('0913123456'), 'https://zalo.me/0913123456');
    expect(zaloUrl('0387123456'), isNotNull);
    expect(zaloUrl('02633822222'), isNull);
  });

  test('map links prefer the saved link and add the province to bare addresses', () {
    expect(mapsUrl(mapUrl: 'https://maps.app.goo.gl/x', address: 'a'), 'https://maps.app.goo.gl/x');
    expect(mapsUrl(address: '12 Quang Trung, Đà Lạt'), contains(Uri.encodeComponent('12 Quang Trung, Đà Lạt, Lâm Đồng')));
    expect(mapsUrl(address: 'Đà Lạt, Lâm Đồng'), endsWith(Uri.encodeComponent('Đà Lạt, Lâm Đồng')));
    expect(mapsUrl(), isNull);
  });

  test('email / link validation and club initials', () {
    expect(isValidEmail('clb@example.com'), isTrue);
    expect(isValidEmail('clb@'), isFalse);
    expect(isValidLink('https://facebook.com/clb'), isTrue);
    expect(isValidLink('facebook.com/clb'), isFalse);
    expect(clubInitials('CLB Karate Quang Trung'), 'QT');
    expect(clubInitials('Karate Center'), 'C');
    expect(clubInitials('Karate'), 'K');
  });
}
