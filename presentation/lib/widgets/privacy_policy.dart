import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

/// The site's privacy policy (the user, 2026-12-29: simple, and accepted by making an account).
/// Every line describes what the site really does: change it together with the access rules.
const privacyPolicyUpdated = '02/01/2027';
const privacyPolicy = <(String, List<String>)>[
  ('1. Thông tin web lưu', [
    'Tài khoản: tên đăng nhập, họ tên, số điện thoại, email nếu có.',
    'Hồ sơ cá nhân và hồ sơ thành viên: họ tên, ngày hoặc năm sinh, giới tính, ảnh, số điện thoại, cấp đai, chứng nhận, '
        'thành tích, giấy tờ và các mục khác do bạn hoặc câu lạc bộ nhập.',
    'Thông tin câu lạc bộ, đăng ký thi đấu, thi thăng đai, lệ phí; điểm danh, học phí, lệ phí thi đai của từng võ sinh và ảnh nếu câu lạc bộ dùng các mục này.',
  ]),
  ('2. Dùng để làm gì', [
    'Quản lý thành viên, tổ chức giải đấu và thi thăng đai, cấp thẻ và giấy chứng nhận, liên lạc khi cần.',
    'Không bán thông tin và không dùng để quảng cáo.',
  ]),
  ('3. Ai xem được', [
    'Mọi người vào web: họ tên, câu lạc bộ, chức vụ, cấp đai, thành tích, kết quả giải; ảnh và năm sinh của người đạt giải; nội dung giấy '
        'chứng nhận và thẻ khi quét mã QR; thông tin câu lạc bộ đăng trong danh bạ.',
    'Tài khoản đã đăng nhập: khi tra cứu thấy thêm ảnh, năm sinh và, tùy loại tài khoản, số điện thoại.',
    'Câu lạc bộ: hồ sơ và dữ liệu của câu lạc bộ mình.',
    'Tổ cân của giải, qua link riêng có thời hạn: họ tên, giới tính, năm sinh, ảnh và hạng cân của vận động viên cần cân; họ tên, chức vụ và ảnh '
        'của người đi cùng đoàn, để đối chiếu thẻ.',
    'Người quản trị web và cán bộ liên đoàn: theo quyền được giao, để xác thực, hỗ trợ và vận hành web.',
  ]),
  ('4. Thông tin của trẻ em', [
    'Câu lạc bộ chỉ nhập thông tin và ảnh của võ sinh dưới 18 tuổi khi cha mẹ hoặc người giám hộ đã đồng ý.',
  ]),
  ('5. Lưu trữ và bảo vệ', [
    'Dữ liệu được lưu bằng dịch vụ của Supabase và Cloudflare; máy chủ có thể đặt ngoài Việt Nam.',
    'Đường truyền được mã hóa, mỗi tài khoản chỉ mở được phần theo quyền của mình, mật khẩu không ai đọc được. '
        'Web tự đăng xuất sau 30 phút không thao tác.',
    'Hồ sơ của đơn vị ngoài liên đoàn được xóa 7 ngày sau khi giải kết thúc, ảnh kèm theo được dọn sau đó; '
        'kết quả, giấy chứng nhận và đăng ký đã nộp lệ phí vẫn được giữ. '
        'Các hồ sơ khác được giữ trong thời gian tham gia, đến khi được yêu cầu xóa.',
  ]),
  ('6. Quyền của bạn', [
    'Xem, sửa thông tin của mình, hoặc yêu cầu sửa, xóa, ngừng sử dụng. Võ sinh và phụ huynh có thể yêu cầu qua câu lạc bộ '
        'hoặc liên hệ liên đoàn ở trang Liên hệ.',
    'Thông tin cần cho kết quả giải và giấy chứng nhận đã cấp có thể vẫn được giữ để tra cứu.',
  ]),
  ('7. Đồng ý và thay đổi', [
    'Khi tạo tài khoản, bạn đồng ý với chính sách này. Khi nội dung thay đổi, bản mới được đăng tại đây cùng ngày cập nhật.',
  ]),
];

Future<void> showPrivacyPolicy(BuildContext context) => showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        key: const ValueKey('privacy-policy'),
        title: 'Chính sách bảo mật',
        subtitle: 'Cập nhật ngày $privacyPolicyUpdated',
        maxWidth: 640,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (title, lines) in privacyPolicy) ...[
            Text(title, style: AppTextStyle.h3),
            const SizedBox(height: 4),
            for (final line in lines)
              Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $line', style: AppTextStyle.body)),
            const SizedBox(height: 12),
          ],
        ]),
        actions: [AppButton(label: 'Đã hiểu', onPressed: () => Navigator.of(ctx).pop())],
      ),
    );

/// "[before] Chính sách bảo mật.", the policy a tap away.
class PrivacyConsentLine extends StatelessWidget {
  final String before;

  const PrivacyConsentLine(this.before, {super.key});

  @override
  Widget build(BuildContext context) => Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('$before ', style: AppTextStyle.small),
        TextButton(
          key: const ValueKey('privacy-policy-open'),
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6), minimumSize: Size.zero),
          onPressed: () => showPrivacyPolicy(context),
          child: Text('Chính sách bảo mật', style: AppTextStyle.label.copyWith(color: UIColor.redText)),
        ),
      ]);
}
