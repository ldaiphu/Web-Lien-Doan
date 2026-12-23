/// Administrative units after the 2025 reorganisation, for the board profile pickers.
library;

import 'vn_communes.dart';

/// The 34 provinces and centrally-run cities (Nghị quyết 202/2025/QH15; Đồng Nai,
/// Quảng Ninh and Bắc Ninh became cities in 2026): the 9 cities first, then the 25 provinces,
/// alphabetically. Values saved before may still say "Tỉnh" for those three.
const List<String> kVietnamProvinces = [
  'Thành phố Hà Nội',
  'Thành phố Huế',
  'Thành phố Hải Phòng',
  'Thành phố Đà Nẵng',
  'Thành phố Hồ Chí Minh',
  'Thành phố Cần Thơ',
  'Thành phố Đồng Nai',
  'Thành phố Quảng Ninh',
  'Thành phố Bắc Ninh',
  'Tỉnh An Giang',
  'Tỉnh Cà Mau',
  'Tỉnh Cao Bằng',
  'Tỉnh Đắk Lắk',
  'Tỉnh Điện Biên',
  'Tỉnh Đồng Tháp',
  'Tỉnh Gia Lai',
  'Tỉnh Hà Tĩnh',
  'Tỉnh Hưng Yên',
  'Tỉnh Khánh Hòa',
  'Tỉnh Lai Châu',
  'Tỉnh Lâm Đồng',
  'Tỉnh Lạng Sơn',
  'Tỉnh Lào Cai',
  'Tỉnh Nghệ An',
  'Tỉnh Ninh Bình',
  'Tỉnh Phú Thọ',
  'Tỉnh Quảng Ngãi',
  'Tỉnh Quảng Trị',
  'Tỉnh Sơn La',
  'Tỉnh Tây Ninh',
  'Tỉnh Thái Nguyên',
  'Tỉnh Thanh Hóa',
  'Tỉnh Tuyên Quang',
  'Tỉnh Vĩnh Long',
];

/// The 124 commune-level units of Lâm Đồng province from 1/7/2025 (Nghị quyết
/// 1671/NQ-UBTVQH15): 20 phường, 103 xã and the special zone Phú Quý, in the resolution's order.
const List<String> kLamDongCommunes = [
  // phường
  'Phường Xuân Hương - Đà Lạt',
  'Phường Cam Ly - Đà Lạt',
  'Phường Lâm Viên - Đà Lạt',
  'Phường Xuân Trường - Đà Lạt',
  'Phường Lang Biang - Đà Lạt',
  'Phường 1 Bảo Lộc',
  'Phường 2 Bảo Lộc',
  'Phường 3 Bảo Lộc',
  'Phường B’Lao',
  'Phường Hàm Thắng',
  'Phường Bình Thuận',
  'Phường Mũi Né',
  'Phường Phú Thủy',
  'Phường Phan Thiết',
  'Phường Tiến Thành',
  'Phường La Gi',
  'Phường Phước Hội',
  'Phường Bắc Gia Nghĩa',
  'Phường Nam Gia Nghĩa',
  'Phường Đông Gia Nghĩa',
  // xã
  'Xã Lạc Dương',
  'Xã Đơn Dương',
  'Xã Ka Đô',
  'Xã Quảng Lập',
  'Xã D’Ran',
  'Xã Hiệp Thạnh',
  'Xã Đức Trọng',
  'Xã Tân Hội',
  'Xã Tà Hine',
  'Xã Tà Năng',
  'Xã Đinh Văn Lâm Hà',
  'Xã Phú Sơn Lâm Hà',
  'Xã Nam Hà Lâm Hà',
  'Xã Nam Ban Lâm Hà',
  'Xã Tân Hà Lâm Hà',
  'Xã Phúc Thọ Lâm Hà',
  'Xã Đam Rông 1',
  'Xã Đam Rông 2',
  'Xã Đam Rông 3',
  'Xã Đam Rông 4',
  'Xã Di Linh',
  'Xã Hòa Ninh',
  'Xã Hòa Bắc',
  'Xã Đinh Trang Thượng',
  'Xã Bảo Thuận',
  'Xã Sơn Điền',
  'Xã Gia Hiệp',
  'Xã Bảo Lâm 1',
  'Xã Bảo Lâm 2',
  'Xã Bảo Lâm 3',
  'Xã Bảo Lâm 4',
  'Xã Bảo Lâm 5',
  'Xã Đạ Huoai',
  'Xã Đạ Huoai 2',
  'Xã Đạ Huoai 3',
  'Xã Đạ Tẻh',
  'Xã Đạ Tẻh 2',
  'Xã Đạ Tẻh 3',
  'Xã Cát Tiên',
  'Xã Cát Tiên 2',
  'Xã Cát Tiên 3',
  'Xã Vĩnh Hảo',
  'Xã Liên Hương',
  'Xã Tuy Phong',
  'Xã Phan Rí Cửa',
  'Xã Bắc Bình',
  'Xã Hồng Thái',
  'Xã Hải Ninh',
  'Xã Phan Sơn',
  'Xã Sông Lũy',
  'Xã Lương Sơn',
  'Xã Hòa Thắng',
  'Xã Đông Giang',
  'Xã La Dạ',
  'Xã Hàm Thuận Bắc',
  'Xã Hàm Thuận',
  'Xã Hồng Sơn',
  'Xã Hàm Liêm',
  'Xã Tuyên Quang',
  'Xã Hàm Thạnh',
  'Xã Hàm Kiệm',
  'Xã Tân Thành',
  'Xã Hàm Thuận Nam',
  'Xã Tân Lập',
  'Xã Tân Minh',
  'Xã Hàm Tân',
  'Xã Sơn Mỹ',
  'Xã Tân Hải',
  'Xã Nghị Đức',
  'Xã Bắc Ruộng',
  'Xã Đồng Kho',
  'Xã Tánh Linh',
  'Xã Suối Kiết',
  'Xã Nam Thành',
  'Xã Đức Linh',
  'Xã Hoài Đức',
  'Xã Trà Tân',
  'Xã Đắk Wil',
  'Xã Nam Dong',
  'Xã Cư Jút',
  'Xã Thuận An',
  'Xã Đức Lập',
  'Xã Đắk Mil',
  'Xã Đắk Sắk',
  'Xã Nam Đà',
  'Xã Krông Nô',
  'Xã Nâm Nung',
  'Xã Quảng Phú',
  'Xã Đắk Song',
  'Xã Đức An',
  'Xã Thuận Hạnh',
  'Xã Trường Xuân',
  'Xã Tà Đùng',
  'Xã Quảng Khê',
  'Xã Quảng Tân',
  'Xã Tuy Đức',
  'Xã Kiến Đức',
  'Xã Nhân Cơ',
  'Xã Quảng Tín',
  'Xã Quảng Hòa',
  'Xã Quảng Sơn',
  'Xã Quảng Trực',
  'Xã Ninh Gia',
  // đặc khu
  'Đặc khu Phú Quý',
];

const String _lamDong = 'Tỉnh Lâm Đồng';

/// The provinces of the residence picker: Lâm Đồng first, since most members live there.
final List<String> kResidenceProvinces = [_lamDong, ...kVietnamProvinces.where((p) => p != _lamDong)];

String _bareProvince(String name) => name.replaceFirst(RegExp(r'^(Tỉnh|Thành phố) '), '');

/// The communes (phường, xã, đặc khu) of [province], named with or without "Tỉnh" / "Thành phố".
List<String> communesOf(String province) {
  final name = _bareProvince(province);
  return name == 'Lâm Đồng' ? kLamDongCommunes : kCommunesByProvince[name]?.split('|') ?? const [];
}

/// "Thường trú / tạm trú" as saved: "Phường Ba Đình, Thành phố Hà Nội". Values saved before
/// 2026-12-24 hold only a commune, always of Lâm Đồng.
class Residence {
  final String? province;
  final String? commune;

  const Residence(this.province, this.commune);

  factory Residence.parse(String? text) {
    final v = text?.trim() ?? '';
    if (v.isEmpty) return const Residence(null, null);
    final cut = v.lastIndexOf(', ');
    if (cut > 0) {
      final name = _bareProvince(v.substring(cut + 2));
      for (final p in kVietnamProvinces) {
        if (_bareProvince(p) == name) return Residence(p, v.substring(0, cut));
      }
    }
    return Residence(kLamDongCommunes.contains(v) ? _lamDong : null, v);
  }

  String? get text => commune == null ? null : [commune, ?province].join(', ');
}
