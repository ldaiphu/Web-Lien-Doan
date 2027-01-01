import 'package:data/data.dart';
import 'package:presentation/utils/format.dart';

/// Labels of the admin tabs that waiting work and notifications open.
const kAdminTabClubs = 'CLB & tài khoản';
const kAdminTabHeads = 'Xác thực Trưởng CLB';
const kAdminTabTournaments = 'Giải đấu';
const kAdminTabExams = 'Thi thăng đai';
const kAdminTabWebFees = 'VIP & phí web';
const kAdminTabExports = 'Xuất dữ liệu';

/// The part of the address naming the tab [label]: '/quan-tri/xac-thuc-truong-clb'.
String adminTabSlug(String label) =>
    foldVietnamese(label).toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');

/// The admin tab a notification is about. Those pointing to the admin page are a new club account,
/// or something of a Trưởng CLB to verify (profile, club, founding decision).
String? adminTabOf(AppNotification n) {
  if (n.page != 'admin') return null;
  if (n.title.startsWith('Tờ trình xin tổ chức giải') || n.title.startsWith('Báo cáo của Ban tổ chức giải')) return kAdminTabTournaments;
  if (n.title.startsWith('Bill chuyển khoản')) return kAdminTabWebFees;
  return n.title.startsWith('Tài khoản câu lạc bộ mới') ? kAdminTabClubs : kAdminTabHeads;
}
