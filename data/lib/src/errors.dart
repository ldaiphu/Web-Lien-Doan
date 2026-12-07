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
      if (m.contains('result_admin_only')) return const AppException('Chỉ liên đoàn mới được nhập kết quả thi.');
      if (m.contains('last_master')) return const AppException('Phải còn ít nhất một tài khoản quản trị tối cao.');
      if (m.contains('not_master')) return const AppException('Chỉ quản trị tối cao mới thực hiện được thao tác này.');
      if (m.contains('not_allowed_contact')) {
        return const AppException('Bạn chỉ sửa được thông tin liên hệ của câu lạc bộ mình.');
      }
      if (m.contains('club_not_found')) return const AppException('Không tìm thấy câu lạc bộ.');
      switch (error.code) {
        case '23505':
          if (m.contains('registrations_unique_entry')) {
            return const AppException('Vận động viên này đã đăng ký nội dung đó.');
          }
          if (m.contains('clubs_name_ci')) return const AppException('Tên câu lạc bộ đã tồn tại.');
          if (m.contains('clubs_access_code_key')) {
            return const AppException('Mã này đang được dùng bởi câu lạc bộ khác.');
          }
          if (m.contains('belt_exam_entries_unique')) {
            return const AppException('Võ sinh này đã có trong danh sách kỳ thi.');
          }
          return const AppException('Dữ liệu bị trùng.');
        case '23503':
          return const AppException('Không thể xóa vì còn hồ sơ hoặc đăng ký liên quan.');
        case '23514':
          return const AppException('Dữ liệu không hợp lệ. Vui lòng kiểm tra lại các trường.');
        case '42501':
          return const AppException(
            'Bạn không có quyền thực hiện thao tác này (hoặc đã hết hạn đăng ký).',
          );
      }
      return AppException('Lỗi máy chủ: $m');
    }
    if (error is FunctionException) return AppException(_functionMessage(error));
    if (error is StorageException) {
      final m = error.message.toLowerCase();
      if (m.contains('mime') || m.contains('type')) {
        return const AppException('Định dạng tệp không được hỗ trợ (PDF, ảnh, Word hoặc Excel).');
      }
      if (m.contains('size') || m.contains('large')) return const AppException('Tệp quá lớn.');
      return AppException('Lỗi tải tệp: ${error.message}');
    }
    return const AppException('Không thể kết nối máy chủ. Vui lòng kiểm tra mạng và thử lại.');
  }
}

/// Error codes returned by the register-coach / manage-staff Edge Functions.
String _functionMessage(FunctionException e) {
  final details = e.details;
  final code = details is Map ? details['error'] as String? : null;
  return switch (code) {
    'invalid_code' => 'Mã câu lạc bộ không đúng hoặc đã hết hạn. Hãy liên hệ liên đoàn để nhận mã.',
    'email_exists' => 'Email này đã có tài khoản. Hãy đăng nhập hoặc dùng email khác.',
    'invalid_email' => 'Email không hợp lệ.',
    'weak_password' => 'Mật khẩu cần ít nhất 8 ký tự.',
    'invalid_name' => 'Vui lòng nhập họ và tên.',
    'invalid_role' => 'Vai trò không hợp lệ.',
    'not_master' => 'Chỉ quản trị tối cao mới thực hiện được thao tác này.',
    'not_authenticated' => 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
    'last_master' => 'Phải còn ít nhất một tài khoản quản trị tối cao.',
    'cannot_remove_self' => 'Không thể tự gỡ quyền của chính mình.',
    'not_found' => 'Không tìm thấy tài khoản.',
    _ => 'Máy chủ chưa xử lý được yêu cầu. Vui lòng thử lại.',
  };
}
