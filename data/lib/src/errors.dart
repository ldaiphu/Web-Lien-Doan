import 'package:data/src/contact_models.dart' show kMaxHeroPhotos;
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
      if (m.contains('weigh_link_closed')) return const AppException('Link cân đã đóng hoặc hết hạn. Xin thư ký giải link mới.');
      if (m.contains('weigh_entry_changed')) return const AppException('Nội dung của VĐV vừa được thay đổi. Chờ danh sách cập nhật rồi cân lại.');
      if (m.contains('weigh_unit_confirmed')) return const AppException('Đơn vị đã ký xác nhận. Cần sửa: báo thư ký giải.');
      if (m.contains('weigh_signer_card')) return const AppException('Thẻ không phải của trưởng đoàn hay huấn luyện viên đơn vị này.');
      if (m.contains('weigh_weight_invalid')) return const AppException('Số ký không hợp lệ: nhập từ 10 đến 250.');
      if (m.contains('invalid login')) return const AppException('Tên đăng nhập / email hoặc mật khẩu không đúng.');
      if (m.contains('same') && m.contains('password')) {
        return const AppException('Mật khẩu mới phải khác mật khẩu cũ.');
      }
      if (m.contains('password') && (m.contains('least') || m.contains('weak') || m.contains('short'))) {
        return const AppException('Mật khẩu cần ít nhất 8 ký tự.');
      }
      if (m.contains('rate limit') || m.contains('too many')) {
        return const AppException('Bạn thao tác quá nhiều lần. Vui lòng thử lại sau ít phút.');
      }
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
      if (m.contains('athlete_not_in_club')) {
        return const AppException('Hồ sơ không thuộc câu lạc bộ này. Võ sinh của CLB khác cần phiếu mượn VĐV đã được đồng ý.');
      }
      // athlete loans
      if (m.contains('athlete_of_other_club')) {
        final club = error.details is String && (error.details as String).isNotEmpty ? ' ${error.details}' : ' khác';
        return AppException('Võ sinh này có hồ sơ ở CLB$club. Hãy bấm "Xin mượn VĐV" ở mục Mượn VĐV và chờ CLB đó đồng ý.');
      }
      if (m.contains('athlete_on_loan')) return const AppException('Võ sinh này đã được cho CLB khác mượn trong giải này.');
      if (m.contains('athlete_already_registered')) {
        return const AppException('Võ sinh này đã được đăng ký trong giải; hãy xóa đăng ký đó trước khi cho mượn.');
      }
      if (m.contains('athlete_in_own_club')) return const AppException('Võ sinh này thuộc chính câu lạc bộ của bạn.');
      if (m.contains('athlete_loans_one_active')) {
        return const AppException('Đã có phiếu mượn võ sinh này trong giải (đang chờ hoặc đã đồng ý).');
      }
      if (m.contains('loan_not_found')) return const AppException('Phiếu mượn không còn tồn tại.');
      if (m.contains('loan_decided')) return const AppException('Phiếu mượn này đã được xử lý.');
      if (m.contains('loan_in_use')) {
        return const AppException('CLB mượn đã đăng ký võ sinh này; hãy xóa các đăng ký đó trước khi hủy phiếu mượn.');
      }
      if (m.contains('series_not_set')) {
        return const AppException(
            'Chưa có số tiếp theo của sổ cấp giấy chứng nhận năm này: bấm "Đặt số tiếp theo" và nhập số kế tiếp trong sổ của liên đoàn.');
      }
      if (m.contains('series_taken')) {
        final used = error.details is String && (error.details as String).isNotEmpty ? ' (số lớn nhất đã cấp: ${error.details})' : '';
        return AppException('Số này đã được dùng trong năm$used: số tiếp theo phải lớn hơn.');
      }
      if (m.contains('decision_number_taken')) {
        return const AppException('Số quyết định này đã được dùng trong năm: chọn số khác.');
      }
      if (m.contains('decision_not_found')) return const AppException('Không tìm thấy số quyết định này.');
      if (m.contains('request_decided')) return const AppException('Tờ trình này đã được liên đoàn xử lý, không sửa được nữa.');
      if (m.contains('request_not_found')) return const AppException('Không tìm thấy tờ trình này (có thể đã bị xóa).');
      if (m.contains('athlete_not_found')) return const AppException('Không tìm thấy hồ sơ võ sinh.');
      if (m.contains('tournament_closed')) return const AppException('Giải đấu này chưa mở hoặc đã hết hạn đăng ký.');
      if (m.contains('result_admin_only')) return const AppException('Chỉ liên đoàn mới được nhập kết quả thi.');
      if (m.contains('last_master')) return const AppException('Phải còn ít nhất một tài khoản admin Liên đoàn.');
      if (m.contains('not_master')) return const AppException('Chỉ tài khoản admin Liên đoàn mới thực hiện được thao tác này.');
      if (m.contains('not_allowed_contact')) {
        return const AppException('Bạn chỉ sửa được thông tin liên hệ của câu lạc bộ mình.');
      }
      if (m.contains('notice_invalid')) return const AppException('Thông báo cần tiêu đề (tối đa 200 ký tự), nội dung tối đa 500 ký tự.');
      if (m.contains('notice_no_clubs')) return const AppException('Chưa có câu lạc bộ nào để gửi thông báo.');
      if (m.contains('club_not_found')) return const AppException('Không tìm thấy câu lạc bộ.');
      if (m.contains('invalid_unit_name') || m.contains('tournament_units_name_valid')) {
        return const AppException('Tên đơn vị cần 2–120 ký tự (để trống để dùng tên câu lạc bộ).');
      }
      if (m.contains('athletes_official_fields_valid')) {
        return const AppException('Thông tin cán bộ quá dài, hoặc có hơn 5 tệp trình độ chuyên môn.');
      }
      final people = _clubPeopleMessage(m);
      if (people != null) return AppException(people);
      if (m.contains('invalid_logo_path') || m.contains('clubs_logo_path_valid')) {
        return const AppException('Không lưu được logo. Hãy tải lại trang rồi chọn ảnh lần nữa.');
      }
      if (m.contains('invalid_background_path') || m.contains('clubs_contact_bg_path_valid')) {
        return const AppException('Không lưu được ảnh nền. Hãy tải lại trang rồi chọn ảnh lần nữa.');
      }
      if (m.contains('federation_info_slogan_valid')) return const AppException('Câu slogan quá dài, hãy rút gọn lại.');
      if (m.contains('federation_info_hero_paths_valid')) {
        return const AppException('Trang chủ có tối đa $kMaxHeroPhotos ảnh. Hãy tải lại trang rồi thử lần nữa.');
      }
      if (m.contains('federation_info_home_clip_path_valid')) {
        return const AppException('Không lưu được clip. Hãy tải lại trang rồi chọn tệp lần nữa.');
      }
      if (m.contains('athletes_federation_cert_valid')) {
        return const AppException('Số giấy chứng nhận Liên đoàn tối đa 60 ký tự.');
      }
      // federation_info_<colour column>_valid, one check per colour
      if (m.contains('federation_info_') && m.contains('_color_valid')) {
        return const AppException('Mã màu chưa đúng: dùng dạng #RRGGBB, ví dụ #1D3A40.');
      }
      if (m.contains('guide_videos_url_valid')) {
        return const AppException('Đường dẫn cần bắt đầu bằng http:// hoặc https:// và không có khoảng trắng.');
      }
      if (m.contains('guide_videos_one_source')) {
        return const AppException('Mỗi tài liệu cần đúng một nguồn: một tệp tải lên hoặc một đường dẫn.');
      }
      if (m.contains('form_texts_')) return const AppException('Nội dung biểu mẫu chưa đúng: không để trống và không quá 1500 ký tự.');
      if (m.contains('sponsors_link_valid')) return const AppException('Đường dẫn của nhà tài trợ chưa đúng.');
      if (m.contains('sponsors_dates_valid')) return const AppException('Ngày kết thúc phải sau ngày bắt đầu.');
      if (m.contains('sponsors_') && m.contains('_valid')) {
        return const AppException('Thông tin nhà tài trợ chưa đúng. Hãy kiểm tra lại rồi lưu.');
      }
      if (m.contains('guide_videos_title_valid')) return const AppException('Tên tài liệu cần 1–200 ký tự.');
      if (m.contains('guide_videos_path_valid')) {
        return const AppException('Không lưu được tệp. Hãy tải lại trang rồi chọn tệp lần nữa.');
      }
      if (m.contains('tournaments_logo_path_valid')) {
        return const AppException('Không lưu được logo giải. Hãy tải lại trang rồi chọn ảnh lần nữa.');
      }
      if (m.contains('invalid_schedule') || m.contains('clubs_schedule_slots_valid')) {
        return const AppException('Lịch tập chưa đúng: mỗi khung giờ cần ít nhất một thứ và giờ kết thúc sau giờ bắt đầu.');
      }
      if (m.contains('max_masters')) return const AppException('Chỉ được có tối đa 2 tài khoản admin Liên đoàn (Admin Liên đoàn 1 và 2).');
      if (m.contains('code_taken')) return const AppException('Mã này đang được dùng (mã CLB hoặc mã giải đấu khác).');
      if (m.contains('exam_marks_sent')) {
        return const AppException('Câu lạc bộ đã gửi bảng chấm thi, không bổ sung thí sinh được nữa. Nhờ Văn phòng Liên đoàn mở lại bảng chấm.');
      }
      if (m.contains('exam_marks_missing')) return const AppException('Còn thí sinh chưa có điểm hoặc kết quả.');
      if (m.contains('exam_judge_link_closed')) return const AppException('Link chấm thi đã đóng hoặc hết hạn. Xin câu lạc bộ link mới.');
      if (m.contains('exam_judge_sheet_closed')) {
        return const AppException('Bảng chấm đã gửi Liên đoàn hoặc đã hết hạn nhận kết quả: không chấm thêm được.');
      }
      if (m.contains('exam_judges_count')) return const AppException('Mỗi kỳ thi có từ 1 đến 7 giám khảo.');
      if (m.contains('exam_judge_links_off')) {
        return const AppException('Kỳ thi này chưa được admin Liên đoàn cho phép chấm bằng link giám khảo.');
      }
      if (m.contains('exam_judge_parts_invalid')) return const AppException('Mỗi giám khảo chấm ít nhất một phần thi.');
      if (m.contains('exam_judge_part_not_given')) {
        return const AppException('Phần này đã được giao cho giám khảo khác. Tải lại trang để thấy các phần của bạn.');
      }
      if (m.contains('exam_marks_invalid')) return const AppException('Điểm chưa đúng: nhập số từ 0 đến 10, ví dụ 7 hoặc 7,5.');
      if (m.contains('exam_paper_sheet_missing')) {
        return const AppException('Hãy gửi kèm ảnh chụp hoặc bản quét bảng giấy có chữ ký giám khảo.');
      }
      if (m.contains('exam_not_confirmed')) return const AppException('Kỳ thi không ở bước chấm kết quả.');
      if (m.contains('exam_results_closed')) {
        return const AppException('Đã hết thời hạn gửi file kết quả thi (hoặc kỳ thi chưa được xác nhận).');
      }
      if (m.contains('tournament_scope_only')) {
        return const AppException('Tài khoản giải đấu chỉ gửi được danh sách thi đấu.');
      }
      if (m.contains('exam_not_found')) return const AppException('Kỳ thi không còn tồn tại.');
      if (m.contains('exam_guest_clubs_too_many')) {
        return const AppException('Mời tối đa 30 câu lạc bộ cùng tham gia một kỳ thi.');
      }
      if (m.contains('exam_guest_club_invalid')) {
        return const AppException('Có câu lạc bộ được mời không còn trong liên đoàn. Bỏ câu lạc bộ đó rồi lưu lại.');
      }
      if (m.contains('results_not_published')) {
        return const AppException('Kết quả giải chưa được cập nhật vào hồ sơ, không có gì để hủy.');
      }
      if (m.contains('exam_not_completed')) {
        return const AppException('Kỳ thi chưa được cập nhật vào hồ sơ, không có gì để hủy.');
      }
      if (m.contains('team_full')) {
        return const AppException('Đội đã đủ số người tối đa của nội dung đồng đội này. Hãy tạo đội mới.');
      }
      if (m.contains('invalid_vip_months')) return const AppException('Số tháng VIP phải từ 0 đến 12.');
      if (m.contains('invalid_vip_plan')) return const AppException('Chọn Gói 1 hoặc Gói 2.');
      if (m.contains('web_sales_off')) {
        return const AppException('Chức năng này đang tắt. Nếu đã chuyển khoản, gửi ảnh bill cho admin Liên đoàn qua Zalo.');
      }
      if (m.contains('web_fee_athletes')) return const AppException('Nhập số VĐV dự kiến để tính phí web.');
      if (m.contains('web_bill_missing')) return const AppException('Chưa nhận được ảnh bill. Vui lòng chọn lại ảnh.');
      if (m.contains('web_plan_change')) return const AppException('Muốn đổi gói khi VIP còn hạn: liên hệ admin Liên đoàn.');
      if (m.contains('web_payment_exists')) return const AppException('Bill của khoản này đã được gửi, không cần gửi lại.');
      if (m.contains('web_payment_waiting')) {
        return const AppException('Câu lạc bộ đã gửi bill hoặc đã đóng khoản này: xem ở tab "VIP & phí web".');
      }
      if (m.contains('web_payment_request')) {
        return const AppException('Tờ trình không còn, không được duyệt, hoặc không chọn sử dụng web Liên đoàn.');
      }
      if (m.contains('web_payment_decided')) return const AppException('Khoản này đã được xử lý. Vui lòng tải lại trang.');
      if (m.contains('web_payment_reason')) return const AppException('Nhập lý do để câu lạc bộ biết.');
      if (m.contains('invalid_web_amount')) return const AppException('Số tiền không hợp lệ.');
      if (m.contains('vip_not_head')) return const AppException('Chỉ tài khoản Trưởng CLB mới được kích hoạt VIP.');
      if (m.contains('fees_owner_only')) {
        return const AppException('Chỉ admin Liên đoàn và thư ký giải mới thay đổi được lệ phí của giải đấu.');
      }
      if (m.contains('access_not_grantable')) {
        return const AppException('Tài khoản admin Liên đoàn và thư ký giải đã có quyền với giải đấu, không cần cấp thêm.');
      }
      if (m.contains('invalid_access_level')) return const AppException('Mức quyền không hợp lệ.');
      if (m.contains('staff_not_found')) return const AppException('Không tìm thấy tài khoản quản trị.');
      if (m.contains('club_photos_denied')) {
        return const AppException('Tài khoản không có quyền với kho ảnh của câu lạc bộ này.');
      }
      if (error.code == '42501' && RegExp('attendance_|tuition_|student_terms').hasMatch(m)) {
        return const AppException(
          'Câu lạc bộ chưa được kích hoạt VIP hoặc đã hết hạn VIP, hoặc tài khoản không có quyền với mục này.',
        );
      }
      final bracket = _bracketMessage(m);
      if (bracket != null) return AppException(bracket);
      final head = _headClubMessage(m);
      if (head != null) return AppException(head);
      // units added by the organisers of a tournament
      if (m.contains('unit_is_federation_club') || m.contains('unit_in_tournament')) {
        final name = error.details is String && (error.details as String).isNotEmpty ? ' "${error.details}"' : ' này';
        return AppException(m.contains('unit_in_tournament')
            ? 'Giải đã có đơn vị$name: hãy chọn đơn vị đó ở thanh "đang xem" phía trên.'
            : 'Đã có câu lạc bộ$name của liên đoàn: hãy chọn câu lạc bộ đó ở thanh "đang xem" phía trên.');
      }
      if (m.contains('unit_name_invalid')) return const AppException('Tên đơn vị cần 2–120 ký tự.');
      if (m.contains('not_allowed')) return const AppException('Bạn không có quyền thực hiện thao tác này.');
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
          if (m.contains('tournament_results')) {
            return const AppException('Vị trí huy chương này đã có người. Hãy sửa dòng đã có.');
          }
          if (m.contains('clubs_tournament_code_key')) {
            return const AppException('Mã này đang được dùng bởi câu lạc bộ khác.');
          }
          if (m.contains('club_members_one_per_position')) {
            return const AppException('Câu lạc bộ đã có tài khoản cho chức vụ này.');
          }
          if (m.contains('club_head_links_one_head')) return const AppException('Câu lạc bộ này đã có Trưởng CLB khác.');
          if (m.contains('club_head_links_one_request')) {
            return const AppException('Bạn đã gửi đề nghị cho câu lạc bộ này, đang chờ xác thực.');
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

/// Errors of the functions for Trưởng CLB accounts with several clubs.
String? _headClubMessage(String m) {
  if (m.contains('not_club_head')) return 'Chỉ tài khoản Trưởng CLB mới khai báo được nhiều câu lạc bộ.';
  if (m.contains('invalid_club_name')) return 'Tên câu lạc bộ cần 2–120 ký tự.';
  if (m.contains('invalid_decision_file')) return 'Ảnh quyết định thành lập CLB không hợp lệ. Vui lòng tải lại ảnh.';
  if (m.contains('already_linked')) return 'Câu lạc bộ này đã có trong tài khoản.';
  if (m.contains('already_requested')) return 'Bạn đã gửi đề nghị cho câu lạc bộ này, đang chờ xác thực.';
  if (m.contains('too_many_requests')) return 'Bạn đang có 10 câu lạc bộ chờ xác thực. Vui lòng chờ liên đoàn xử lý.';
  if (m.contains('head_link_not_found')) return 'Không tìm thấy câu lạc bộ này trong tài khoản (có thể đã bị gỡ).';
  if (m.contains('head_current_club')) return 'Không bỏ được câu lạc bộ đang làm việc. Hãy chuyển sang câu lạc bộ khác trước.';
  if (m.contains('head_club_not_approved')) return 'Câu lạc bộ này chưa được admin Liên đoàn hoặc Văn phòng Liên đoàn xác thực.';
  if (m.contains('already_reviewed')) return 'Đề nghị này đã được xử lý. Hãy tải lại trang.';
  if (m.contains('club_has_head')) return 'Câu lạc bộ này đã có Trưởng CLB khác.';
  return null;
}

/// Errors of the club accounts' own profiles and the Trưởng CLB codes.
String? _clubPeopleMessage(String m) {
  if (m.contains('head_profile_first')) return 'Hãy xác thực hồ sơ Trưởng CLB trước, rồi xác thực câu lạc bộ.';
  if (m.contains('profile_not_approved')) {
    return 'Hãy gửi hồ sơ Trưởng CLB trước khi thêm câu lạc bộ.';
  }
  if (m.contains('profile_incomplete')) {
    return 'Hồ sơ Trưởng CLB cần đủ ảnh CCCD hai mặt, đơn thành lập và quyết định thành lập CLB (hoặc báo thất lạc).';
  }
  if (m.contains('invalid_profile_file')) return 'Tệp của hồ sơ không hợp lệ. Hãy chọn lại tệp.';
  if (m.contains('invalid_profile') || (m.contains('account_profiles_') && m.contains('_valid'))) {
    return 'Thông tin hồ sơ chưa hợp lệ: họ tên 1–120 ký tự, năm sinh từ 1900, các trường không quá dài, '
        'tối đa 5 tệp trình độ chuyên môn.';
  }
  if (m.contains('not_club_account')) return 'Chỉ tài khoản Trưởng CLB, HLV và trợ giảng mới có hồ sơ này.';
  if (m.contains('profile_not_found')) return 'Tài khoản này chưa nộp hồ sơ.';
  if (m.contains('decision_missing')) return 'Câu lạc bộ chưa nộp quyết định thành lập.';
  if (m.contains('invite_not_found')) return 'Không tìm thấy hồ sơ Trưởng CLB này (có thể đã bị xóa).';
  if (m.contains('invite_used')) return 'Hồ sơ này đã được dùng để tạo tài khoản Trưởng CLB.';
  // Trưởng CLB records found by name and phone (request of 2026-12-14)
  if (m.contains('head_not_found')) return _headNotFound;
  if (m.contains('head_already_registered')) return _headAlreadyRegistered;
  if (m.contains('head_record_exists')) {
    return 'Danh sách đã có hồ sơ Trưởng CLB chưa đăng ký với họ tên và số điện thoại này.';
  }
  if (m.contains('invalid_phone')) return 'Vui lòng nhập số điện thoại hợp lệ (8–12 chữ số).';
  if (m.contains('invite_expired')) return 'Mã Trưởng CLB này đã hết hạn. Hãy nhờ liên đoàn gia hạn.';
  if (m.contains('club_code_retired')) {
    return 'Mã câu lạc bộ không còn dùng để tạo tài khoản. Trưởng CLB đăng ký bằng họ tên và số điện thoại liên đoàn '
        'đã ghi; tài khoản HLV và trợ giảng do Trưởng CLB tạo trong "Câu lạc bộ của tôi".';
  }
  if (m.contains('invalid_invite') || m.contains('head_invites_')) {
    return 'Họ tên Trưởng CLB cần 2–120 ký tự, số điện thoại 8–12 chữ số, ghi chú tối đa 500 ký tự.';
  }
  return null;
}

const _headNotFound = 'Không tìm thấy Trưởng CLB có họ tên và số điện thoại này trong danh sách của liên đoàn. '
    'Hãy kiểm tra lại (đúng số đã báo cho liên đoàn), hoặc nhắn Zalo admin để liên đoàn thêm hồ sơ.';
const _headAlreadyRegistered = 'Họ tên và số điện thoại này đã được dùng để tạo tài khoản Trưởng CLB. Hãy đăng nhập; '
    'nếu không phải bạn tạo, hãy báo liên đoàn qua Zalo admin.';

/// Error codes returned by the register-coach / manage-staff / club-staff Edge Functions.
String _functionMessage(FunctionException e) {
  final details = e.details;
  final code = details is Map ? details['error'] as String? : null;
  return switch (code) {
    'invalid_code' => 'Mã không đúng hoặc đã hết hạn. Hãy liên hệ liên đoàn để nhận mã giải đấu.',
    'club_code_retired' => 'Mã câu lạc bộ không còn dùng để tạo tài khoản. Trưởng CLB đăng ký bằng họ tên và số điện thoại '
        'liên đoàn đã ghi; tài khoản HLV và trợ giảng do Trưởng CLB tạo trong "Câu lạc bộ của tôi".',
    'head_not_found' => _headNotFound,
    'head_already_registered' => _headAlreadyRegistered,
    'invalid_position' => 'Vui lòng chọn chức vụ: Huấn luyện viên hoặc Trợ giảng.',
    'mat_taken' => 'Sàn này đã có tài khoản thư ký sàn.',
    'invalid_mat' => 'Số sàn phải từ 1 đến 12.',
    'position_taken' => 'Câu lạc bộ đã có tài khoản cho chức vụ này (mỗi câu lạc bộ 1 HLV và 1 trợ giảng).',
    'club_not_yours' => 'Câu lạc bộ này chưa được liên đoàn xác thực cho tài khoản Trưởng CLB của bạn.',
    'not_club_staff' => 'Tài khoản này không phải HLV hoặc trợ giảng của câu lạc bộ bạn.',
    'invalid_login' => 'Tên đăng nhập 3–32 ký tự (chữ không dấu, số, dấu chấm, gạch) hoặc một email hợp lệ.',
    'max_masters' => 'Chỉ được có tối đa 2 tài khoản admin Liên đoàn (Admin Liên đoàn 1 và 2).',
    'cannot_demote_self' => 'Không thể tự hạ quyền của chính mình.',
    'is_club_account' => 'Email này là tài khoản câu lạc bộ, không dùng làm tài khoản quản trị.',
    'email_exists' => 'Email này đã có tài khoản. Hãy đăng nhập hoặc dùng email khác.',
    'username_taken' => 'Tên tài khoản này đã có người dùng. Hãy chọn tên khác.',
    'invalid_username' => 'Tên tài khoản 3–32 ký tự: chữ không dấu, số, dấu chấm, gạch ngang hoặc gạch dưới.',
    'invalid_email' => 'Email không hợp lệ.',
    'weak_password' => 'Mật khẩu cần ít nhất 8 ký tự.',
    'invalid_name' => 'Vui lòng nhập họ và tên.',
    'invalid_role' => 'Vai trò không hợp lệ.',
    'not_master' => 'Chỉ tài khoản admin Liên đoàn mới thực hiện được thao tác này.',
    'not_allowed' => 'Bạn không có quyền với tài khoản này (chỉ admin Liên đoàn và thư ký của giải đó).',
    'not_authenticated' => 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
    'last_master' => 'Phải còn ít nhất một tài khoản admin Liên đoàn.',
    'cannot_remove_self' => 'Không thể tự gỡ quyền của chính mình.',
    'not_found' => 'Không tìm thấy tài khoản.',
    'invalid_phone' => 'Vui lòng nhập số điện thoại hợp lệ (8–12 chữ số).',
    'invalid_field' => 'Số Zalo hoặc giải đấu được chọn không hợp lệ.',
    'invalid_tournament' => 'Vui lòng chọn giải đấu đang mở đăng ký.',
    'tournament_closed' => 'Giải đấu này chưa mở hoặc đã hết hạn đăng ký.',
    'invalid_unit' => 'Tên đơn vị cần 2–120 ký tự.',
    'unit_is_club' =>
      'Đơn vị này là câu lạc bộ thuộc liên đoàn: hãy đăng ký bằng mã câu lạc bộ hoặc mã giải đấu do liên đoàn cấp.',
    'unit_taken' => 'Đơn vị này đã có tài khoản cho giải đấu. Hãy đăng nhập bằng tài khoản đã tạo hoặc liên hệ liên đoàn.',
    'too_many_units' => 'Giải đấu đã đủ số đơn vị đăng ký không cần mã. Hãy liên hệ liên đoàn.',
    _ => 'Máy chủ chưa xử lý được yêu cầu. Vui lòng thử lại.',
  };
}

/// Errors of the draws and brackets.
String? _bracketMessage(String m) {
  if (m.contains('bracket_no_entrants')) return 'Nội dung này chưa có VĐV nào đăng ký, chưa bốc thăm được.';
  if (m.contains('bracket_too_large')) return 'Nội dung này có hơn 512 VĐV, quá lớn cho một sơ đồ.';
  if (m.contains('bracket_has_results')) {
    return 'Sơ đồ đã có kết quả trận đấu: chỉ Master mới bốc thăm lại được.';
  }
  if (m.contains('bracket_unchanged')) {
    return 'Danh sách VĐV không đổi từ lần bốc thăm trước: chỉ Master mới bốc thăm lại được.';
  }
  if (m.contains('set_draw_mismatch')) {
    return 'Sơ đồ của SET không khớp với danh sách đăng ký trên web: sửa cho khớp, xuất lại từ SET rồi nhập lại.';
  }
  if (m.contains('bracket_not_found')) return 'Sơ đồ không còn tồn tại. Hãy tải lại trang.';
  if (m.contains('invalid_bracket_mode')) return 'Cách trao huy chương đồng không hợp lệ.';
  if (m.contains('invalid_bracket_slots')) {
    return 'Sắp xếp chưa hợp lệ: mỗi VĐV đúng một vị trí và không có cặp hai vị trí miễn đấu.';
  }
  if (m.contains('invalid_bracket_bout')) return 'Kết quả trận không hợp lệ. Hãy tải lại sơ đồ rồi ghi lại.';
  if (m.contains('invalid_bracket_score')) return 'Tỉ số hoặc ghi chú của trận tối đa 40 ký tự.';
  return null;
}
