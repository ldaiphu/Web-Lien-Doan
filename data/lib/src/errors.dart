import 'package:supabase_flutter/supabase_flutter.dart';

/// Error with a message ready to show to Vietnamese users.
class AppException implements Exception {
  final String message;
  const AppException(this.message);

  @override
  String toString() => message;

  /// Maps Supabase / Postgres errors to friendly Vietnamese messages.
  factory AppException.from(Object error) {
    if (error is AppException) return error;
    if (error is AuthException) {
      final m = error.message.toLowerCase();
      if (m.contains('invalid login')) return const AppException('Email hoặc mật khẩu không đúng.');
      if (m.contains('anonymous') && m.contains('disabled')) {
        return const AppException('Máy chủ chưa bật đăng nhập ẩn danh (Anonymous sign-ins).');
      }
      return AppException('Lỗi đăng nhập: ${error.message}');
    }
    if (error is PostgrestException) {
      final m = error.message;
      if (m.contains('invalid_code')) return const AppException('Mã không hợp lệ hoặc đã hết hạn.');
      if (m.contains('too_many_attempts')) {
        return const AppException('Bạn đã nhập sai quá nhiều lần. Vui lòng thử lại sau 15 phút.');
      }
      if (m.contains('tournament_not_found')) return const AppException('Giải đấu không còn tồn tại.');
      if (m.contains('category_not_in_tournament')) {
        return const AppException('Nội dung thi đấu không thuộc giải đấu đã chọn.');
      }
      if (m.contains('athlete_not_in_club')) return const AppException('Hồ sơ không thuộc câu lạc bộ này.');
      switch (error.code) {
        case '23505':
          if (m.contains('registrations_unique_entry')) {
            return const AppException('Vận động viên này đã đăng ký nội dung đó.');
          }
          if (m.contains('clubs_name_ci')) return const AppException('Tên câu lạc bộ đã tồn tại.');
          if (m.contains('clubs_access_code_key')) {
            return const AppException('Mã này đang được dùng bởi câu lạc bộ khác.');
          }
          return const AppException('Dữ liệu bị trùng.');
        case '23503':
          return const AppException('Không thể xóa vì còn hồ sơ hoặc đăng ký liên quan.');
        case '23514':
          return const AppException('Dữ liệu không hợp lệ. Vui lòng kiểm tra lại các trường.');
        case '42501':
          return const AppException('Bạn không có quyền thực hiện thao tác này.');
      }
      return AppException('Lỗi máy chủ: $m');
    }
    if (error is StorageException) return AppException('Lỗi tải ảnh: ${error.message}');
    return const AppException('Không thể kết nối máy chủ. Vui lòng kiểm tra mạng và thử lại.');
  }
}
