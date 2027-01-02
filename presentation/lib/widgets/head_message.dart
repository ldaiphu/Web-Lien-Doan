import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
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
Future<void> showHeadMessageDialog(BuildContext context, ClubPerson head, List<HeadClub> clubs) =>
    showMessageDialog(context, name: head.name, phone: head.phone, text: headMessage(head, clubs));

/// [text] for [name], sent by hand through Zalo as [showHeadMessageDialog] does. With a [note] the
/// text cannot be had again, so a tap outside does not close it.
Future<void> showMessageDialog(BuildContext context, {required String name, String? phone, required String text, String? note}) =>
    showDialog(
      context: context,
      barrierDismissible: note == null,
      builder: (_) => _HeadMessageDialog(name: name, phone: phone, text: text, note: note),
    );

/// A login with its new password, shown once (nothing is stored) and ready to send.
Future<void> showCredentialsDialog(BuildContext context,
        {required String login, required String password, String? name, String? phone}) =>
    showMessageDialog(
      context,
      name: name ?? login,
      phone: phone,
      note: 'Mật khẩu chỉ hiển thị một lần: sao chép trước khi đóng.',
      text: 'Chào ${name ?? 'anh/chị'}, Liên đoàn Karate tỉnh Lâm Đồng gửi thông tin đăng nhập karatelamdong.com:\n'
          'Tên đăng nhập: $login\nMật khẩu: $password\n'
          'Anh/chị đừng chuyển tin nhắn này cho người khác.',
    );

/// Asks the club holding [exam] for what is missing: its candidates before the exam, the results after it.
Future<void> showExamReminder(BuildContext context, BeltExam exam, {required bool results}) {
  final state = AppScope.read(context);
  final club = exam.clubId;
  final link = state.headClubRequests.where((h) => h.approved && h.clubId == club).firstOrNull;
  final head = state.personById(link?.userId);
  final contact = state.directory.where((c) => c.id == club).firstOrNull;
  final name = head?.name ?? contact?.shownPerson ?? state.clubName(club);
  return showMessageDialog(
    context,
    name: name,
    phone: head?.phone ?? contact?.shownPhone,
    text: examReminder(name, exam, results: results, now: state.clock()),
  );
}

String examReminder(String name, BeltExam exam, {required bool results, required DateTime now}) {
  final hello = 'Chào $name, Liên đoàn Karate tỉnh Lâm Đồng xin nhắc:\n${exam.name}, ngày thi ${formatDate(exam.examDate)}';
  if (!results) {
    // the club may still add its members itself
    if (exam.lateOpenAt(exam.clubId, now)) {
      return '$hello chưa có võ sinh nào trong danh sách dự thi. Anh/chị đăng nhập karatelamdong.com, mở "Thi thăng đai" '
          'và thêm võ sinh từ hồ sơ (thêm được tới hết ngày thi), hoặc gửi danh sách (họ tên, năm sinh, đai hiện tại, '
          'cấp đai thi) cho Văn phòng Liên đoàn.';
    }
    return '$hello chưa có võ sinh nào trong danh sách dự thi. Anh/chị gửi danh sách (họ tên, năm sinh, đai hiện tại, '
        'cấp đai thi) cho Văn phòng Liên đoàn để kịp lập hồ sơ kỳ thi.';
  }
  final due = exam.resultsDue;
  final until = due == null
      ? ''
      : exam.resultsOpenAt(now)
          ? ' Hạn gửi: hết ngày ${formatDate(due.toLocal())}.'
          : ' Hạn gửi đã hết ngày ${formatDate(due.toLocal())}: anh/chị báo Văn phòng Liên đoàn để được gia hạn.';
  return '$hello đã thi xong nhưng Liên đoàn chưa nhận được kết quả. Anh/chị đăng nhập karatelamdong.com, mở "Thi thăng đai", '
      'nhập bảng chấm và gửi file kết quả ở mục 3.$until';
}

class _HeadMessageDialog extends StatefulWidget {
  final String name;
  final String? phone;
  final String text;
  final String? note;

  const _HeadMessageDialog({required this.name, required this.phone, required this.text, this.note});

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
    final phone = phoneNumbers(widget.phone).firstOrNull;
    final zalo = phone == null ? null : zaloUrl(phone);
    return AppDialog(
      key: const ValueKey('head-message-dialog'),
      title: 'Báo cho ${widget.name}',
      subtitle: phone == null ? 'Chưa có số điện thoại.' : 'Số điện thoại: ${formatPhone(phone)}',
      maxWidth: 520,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.note case final note?) ...[AppNotice(note), const SizedBox(height: 12)],
        AppTextField(label: 'Tin nhắn (sửa được)', controller: _text, maxLines: 9),
      ]),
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
