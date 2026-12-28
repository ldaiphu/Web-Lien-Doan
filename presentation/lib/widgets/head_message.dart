import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/files.dart';
import 'package:ui_kit/ui_kit.dart';

/// What the federation tells a Trưởng CLB to do next. The web's bell only reaches those who open
/// the site, so the office sends this by Zalo or SMS.
String headMessage(ClubPerson head, List<HeadClub> clubs) {
  final hello = 'Chào ${head.name}, Liên đoàn Karate tỉnh Lâm Đồng xin thông báo:';
  const site = 'karatelamdong.com';
  final login = 'Đăng nhập $site bằng tài khoản "${loginName(head.account.email)}"';
  final note = head.profile?.reviewNote;
  final approved = [for (final h in clubs) if (h.approved) h.clubName];
  final refused = [for (final h in clubs) if (h.status == HeadClubStatus.rejected) h];
  final next = switch (head.profileState) {
    ProfileState.approved when approved.isNotEmpty =>
      'Hồ sơ của anh/chị và ${approved.join(', ')} đã được xác thực. $login, mở "Hồ sơ thành viên" để nhập võ sinh.',
    ProfileState.approved when clubs.any((h) => h.pending) =>
      'Hồ sơ của anh/chị đã được xác thực, câu lạc bộ đang chờ liên đoàn đối chiếu.',
    ProfileState.approved when refused.isNotEmpty =>
      'Câu lạc bộ ${refused.last.clubName} chưa được xác thực${refused.last.reviewNote == null ? '' : ': ${refused.last.reviewNote}'}. '
          '$login để gửi lại.',
    ProfileState.approved => 'Hồ sơ của anh/chị đã được xác thực. $login rồi thêm câu lạc bộ của mình để bắt đầu sử dụng.',
    ProfileState.rejected => 'Hồ sơ Trưởng CLB chưa được xác thực${note == null ? '' : ': $note'}. $login, sửa hồ sơ và gửi lại.',
    ProfileState.pending => 'Liên đoàn đã nhận hồ sơ Trưởng CLB của anh/chị và đang đối chiếu giấy tờ.',
    _ => 'Tài khoản của anh/chị chưa gửi hồ sơ Trưởng CLB. $login, mở "Hồ sơ của tôi", điền thông tin và tải ảnh chân dung, '
        'ảnh CCCD hai mặt, đơn và quyết định thành lập CLB (giấy nào không còn thì bấm "Báo thất lạc").',
  };
  return '$hello\n$next';
}

/// The message to a Trưởng CLB, to change if needed, then copied with Zalo opened on their number
/// (Zalo takes no text from a link: it is pasted there).
Future<void> showHeadMessageDialog(BuildContext context, ClubPerson head, List<HeadClub> clubs) => showDialog(
      context: context,
      builder: (_) => _HeadMessageDialog(head: head, text: headMessage(head, clubs)),
    );

class _HeadMessageDialog extends StatefulWidget {
  final ClubPerson head;
  final String text;

  const _HeadMessageDialog({required this.head, required this.text});

  @override
  State<_HeadMessageDialog> createState() => _HeadMessageDialogState();
}

class _HeadMessageDialogState extends State<_HeadMessageDialog> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _copy({String? open}) {
    Clipboard.setData(ClipboardData(text: _text.text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(open == null ? 'Đã sao chép tin nhắn.' : 'Đã sao chép. Dán tin nhắn vào khung chat Zalo rồi gửi.'),
    ));
    if (open != null) openUrl(open);
  }

  @override
  Widget build(BuildContext context) {
    final phone = phoneNumbers(widget.head.phone).firstOrNull;
    final zalo = phone == null ? null : zaloUrl(phone);
    return AppDialog(
      key: const ValueKey('head-message-dialog'),
      title: 'Báo cho ${widget.head.name}',
      subtitle: phone == null ? 'Chưa có số điện thoại.' : 'Số điện thoại: ${formatPhone(phone)}',
      maxWidth: 520,
      body: AppTextField(label: 'Tin nhắn (sửa được)', controller: _text, maxLines: 9),
      actions: [
        AppOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
        AppOutlineButton(label: 'Sao chép', icon: Icons.copy_rounded, onPressed: _copy),
        if (zalo != null)
          AppButton(
            key: const ValueKey('head-message-zalo'),
            label: 'Sao chép & mở Zalo',
            icon: Icons.chat_outlined,
            onPressed: () => _copy(open: zalo),
          ),
      ],
    );
  }
}
