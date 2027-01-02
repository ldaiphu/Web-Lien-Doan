import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:presentation/screen/admin/backup_panel.dart';
import 'package:presentation/screen/home/post_widgets.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/contact.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/files.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/head_message.dart' show showCredentialsDialog;
import 'package:presentation/widgets/export_buttons.dart';
import 'package:ui_kit/ui_kit.dart';

// ------------------------------------------------------------------ news

class NewsAdmin extends StatefulWidget {
  const NewsAdmin({super.key});

  @override
  State<NewsAdmin> createState() => _NewsAdminState();
}

class _NewsAdminState extends State<NewsAdmin> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _link = TextEditingController();
  final _summary = TextEditingController();
  final _body = TextEditingController();
  final _eventDate = TextEditingController();
  PostCategory _category = PostCategory.event;
  bool _pinned = false;
  bool _published = true;
  PickedImage? _cover;
  String? _existingCover;
  Post? _editing;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_title, _link, _summary, _body, _eventDate]) {
      c.dispose();
    }
    super.dispose();
  }

  void _reset() {
    for (final c in [_title, _link, _summary, _body, _eventDate]) {
      c.clear();
    }
    setState(() {
      _category = PostCategory.event;
      _pinned = false;
      _published = true;
      _cover = null;
      _existingCover = null;
      _editing = null;
    });
  }

  void _edit(Post p) {
    _title.text = p.title;
    _link.text = p.linkUrl ?? '';
    _summary.text = p.summary ?? '';
    _body.text = p.body ?? '';
    _eventDate.text = p.eventDate == null ? '' : formatDate(p.eventDate);
    setState(() {
      _category = p.category;
      _pinned = p.pinned;
      _published = p.published;
      _cover = null;
      _existingCover = p.coverPath;
      _editing = p;
    });
  }

  Future<void> _pickCover() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 5 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ảnh quá lớn (tối đa 5 MB).')));
      return;
    }
    setState(() => _cover = PickedImage(bytes, file.mimeType ?? 'image/jpeg').fitted(PictureKind.background));
  }

  Post _post({bool? pinned, bool? published, Post? from}) {
    final p = from;
    return Post(
      id: p?.id ?? _editing?.id,
      title: p?.title ?? _title.text,
      summary: p == null ? _summary.text : p.summary,
      body: p == null ? _body.text : p.body,
      category: p?.category ?? _category,
      eventDate: p == null ? parseDate(_eventDate.text) : p.eventDate,
      coverPath: p == null ? _existingCover : p.coverPath,
      pinned: pinned ?? p?.pinned ?? _pinned,
      published: published ?? p?.published ?? _published,
      linkUrl: p == null ? _link.text.trim() : p.linkUrl,
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final editing = _editing != null;
    final removeCover = _editing?.coverPath != null && _existingCover == null && _cover == null;
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).savePost(_post(), cover: _cover, removeCover: removeCover),
      success: editing ? 'Đã cập nhật bản tin.' : 'Đã đăng bản tin.',
    );
    if (ok) _reset();
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _delete(Post p) async {
    final ok = await confirmDialog(context, title: 'Xóa bản tin', message: 'Xóa "${p.title}"?');
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deletePost(p), success: 'Đã xóa bản tin.');
    if (_editing?.id == p.id) _reset();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final Widget preview;
    if (_cover != null) {
      preview = Image.memory(_cover!.bytes, width: 200, height: 120, fit: BoxFit.cover);
    } else if (_existingCover != null) {
      preview = Image.network(state.publicImageUrl(_existingCover!), width: 200, height: 120, fit: BoxFit.cover);
    } else {
      preview = const AppImagePlaceholder(width: 200, height: 120, text: 'Ảnh bìa\n(không bắt buộc)');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppPanel(
        child: Form(
          key: _formKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppSectionHeader(
              title: _editing == null ? 'Đăng bản tin' : 'Chỉnh sửa bản tin',
              note: 'Dán link bài đăng trên Fanpage Facebook: bấm vào tiêu đề ở trang chủ sẽ mở bài viết trên Facebook.',
            ),
            const SizedBox(height: 18),
            AppTextField(
              label: 'Link bài viết Facebook *',
              controller: _link,
              maxLength: 500,
              hint: 'https://www.facebook.com/…/posts/…',
              keyboardType: TextInputType.url,
              validator: (v) {
                final t = v?.trim() ?? '';
                if (t.isEmpty) return 'Dán link bài viết trên Fanpage.';
                return RegExp(r'^https?://', caseSensitive: false).hasMatch(t) ? null : 'Link phải bắt đầu bằng https://';
              },
            ),
            const SizedBox(height: 16),
            FormRow(children: [
              AppTextField(
                label: 'Tiêu đề *',
                controller: _title,
                maxLength: 200,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Không được để trống.' : null,
              ),
              AppDropdown<PostCategory>(
                label: 'Chuyên mục',
                value: _category,
                // An older "Thông báo" post keeps its category listed while it is edited.
                items: [for (final c in {...PostCategory.choices, _category}) (c, c.label)],
                onChanged: (v) => setState(() => _category = v ?? PostCategory.event),
              ),
            ]),
            const SizedBox(height: 16),
            FormRow(children: [
              AppTextField(label: 'Mô tả ngắn (không bắt buộc)', controller: _summary, maxLength: 500),
              DateField(label: 'Ngày diễn ra (nếu là sự kiện)', controller: _eventDate),
            ]),
            const SizedBox(height: 16),
            AppField(
              label: 'Nội dung (không bắt buộc, nội dung chính nằm ở bài Facebook)',
              child: TextFormField(
                controller: _body,
                minLines: 2,
                maxLines: 8,
                maxLength: 20000,
                style: AppTextStyle.input,
                buildCounter: (_, {required currentLength, required isFocused, required maxLength}) => null,
                decoration: appInputDecoration(hint: 'Nội dung chi tiết, lịch trình, yêu cầu hồ sơ…'),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(spacing: 14, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
              ClipRRect(borderRadius: BorderRadius.circular(8), child: preview),
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                AppOutlineButton(
                  label: _cover != null || _existingCover != null ? 'Đổi ảnh bìa' : 'Chọn ảnh bìa',
                  icon: Icons.image_outlined,
                  compact: true,
                  onPressed: _pickCover,
                ),
                if (_cover != null || _existingCover != null) ...[
                  const SizedBox(height: 8),
                  AppOutlineButton(
                    label: 'Bỏ ảnh bìa',
                    icon: Icons.close_rounded,
                    compact: true,
                    danger: true,
                    onPressed: () => setState(() {
                      _cover = null;
                      _existingCover = null;
                    }),
                  ),
                ],
              ]),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 18, children: [
              _Toggle(label: 'Ghim lên đầu', value: _pinned, onChanged: (v) => setState(() => _pinned = v)),
              _Toggle(label: 'Hiển thị công khai', value: _published, onChanged: (v) => setState(() => _published = v)),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: [
              AppButton(
                label: _editing == null ? 'Đăng bản tin' : 'Lưu thay đổi',
                icon: Icons.send_rounded,
                loading: _saving,
                onPressed: _save,
              ),
              if (_editing != null) AppOutlineButton(label: 'Hủy chỉnh sửa', onPressed: _reset),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 18),
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(title: 'Các bản tin', note: '${state.posts.length} bản tin, bản ghim hiển thị trước.'),
          if (state.posts.isEmpty)
            Padding(padding: const EdgeInsets.only(top: 12), child: Text('Chưa có bản tin.', style: AppTextStyle.muted))
          else
            for (final p in state.posts)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(10)),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      ClipRRect(borderRadius: BorderRadius.circular(7), child: PostCover(post: p, width: 72, height: 50)),
                      const SizedBox(width: 12),
                      // Flexible: on phones the title wraps instead of overflowing the card.
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.title, style: AppTextStyle.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
                            Text('${p.category.label} · ${postDate(p)}', style: AppTextStyle.small),
                            if (p.linkUrl != null)
                              Text(p.linkUrl!, style: AppTextStyle.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            Wrap(spacing: 6, children: [
                              if (p.pinned) const AppPill('Đã ghim'),
                              if (!p.published) const AppPill('Bản nháp', red: true),
                            ]),
                          ]),
                        ),
                      ),
                    ]),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      AppOutlineButton(
                        label: p.pinned ? 'Bỏ ghim' : 'Ghim',
                        icon: Icons.push_pin_outlined,
                        compact: true,
                        onPressed: () => runWithFeedback(context, () => state.savePost(_post(from: p, pinned: !p.pinned))),
                      ),
                      AppOutlineButton(label: 'Xem', compact: true, onPressed: () => openPost(context, p)),
                      AppOutlineButton(label: 'Sửa', compact: true, onPressed: () => _edit(p)),
                      AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: () => _delete(p)),
                    ]),
                  ],
                ),
              ),
        ]),
      ),
    ]);
  }
}

class _Toggle extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _Toggle({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Switch(value: value, onChanged: onChanged, activeTrackColor: UIColor.red),
        const SizedBox(width: 6),
        Text(label, style: AppTextStyle.label),
      ]);
}

// ------------------------------------------------------------------ exports

class ExportAdmin extends StatefulWidget {
  const ExportAdmin({super.key});

  @override
  State<ExportAdmin> createState() => _ExportAdminState();
}

class _ExportAdminState extends State<ExportAdmin> {
  String? _athleteClub;
  String? _officialClub;
  final _officialPositions = {MemberPosition.clubHead, MemberPosition.coach, MemberPosition.assistant};
  final _officialFields = OfficialExportField.defaults;
  String? _examId;
  String? _examClub;
  String? _tournamentId;
  String? _tournamentClub;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubItems = <(String?, String)>[(null, 'Tất cả câu lạc bộ'), for (final c in state.pickableClubs(keep: _tournamentClub, tournamentId: _tournamentId)) (c.id, c.label)];
    final exam = state.examById(_examId) ?? state.beltExams.firstOrNull;
    // Tournaments this account may see (masters and the thư ký giải: all; others: granted ones).
    final tournaments = state.tournaments.where((t) => state.canViewTournament(t.id)).toList();
    final tournament = tournaments.where((t) => t.id == _tournamentId).firstOrNull ?? tournaments.firstOrNull;

    // Toggle chip for the club officials card (positions and columns).
    Widget pick(String key, String label, bool on, ValueChanged<bool> onSelected) => FilterChip(
          key: ValueKey(key),
          label: Text(label),
          labelStyle: on ? AppTextStyle.label.copyWith(color: UIColor.white) : AppTextStyle.label,
          selected: on,
          showCheckmark: false,
          selectedColor: UIColor.red,
          backgroundColor: UIColor.white,
          side: BorderSide(color: on ? UIColor.red : UIColor.fieldLine),
          visualDensity: VisualDensity.compact,
          onSelected: (v) => setState(() => onSelected(v)),
        );

    Widget card(IconData icon, String title, String note, List<Widget> fields, int count, Widget? buttons) => AppPanel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              AppIconBadge(icon, red: true, size: 40),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: AppTextStyle.h3)),
            ]),
            const SizedBox(height: 8),
            Text(note, style: AppTextStyle.muted),
            const SizedBox(height: 14),
            for (final f in fields) ...[f, const SizedBox(height: 12)],
            Text('$count dòng', style: AppTextStyle.meta),
            const SizedBox(height: 10),
            buttons ?? Text('Chưa có dữ liệu.', style: AppTextStyle.small),
          ]),
        );

    final cards = [
      card(
        Icons.people_outline_rounded,
        'Danh sách thành viên CLB',
        'Họ tên, chức vụ, năm sinh, cấp đai, số và ngày cấp chứng nhận.',
        [
          AppDropdown<String?>(
            label: 'Câu lạc bộ',
            value: _athleteClub,
            items: clubItems,
            onChanged: (v) => setState(() => _athleteClub = v),
          ),
        ],
        state.athletes.where((a) => _athleteClub == null || a.clubId == _athleteClub).length,
        ExportButtons(
          table: () => athletesExport(state, clubId: _athleteClub),
          fileName: exportFileName(['danh sach thanh vien', _athleteClub == null ? 'tat ca clb' : state.clubName(_athleteClub)]),
        ),
      ),
      card(
        Icons.badge_outlined,
        'Danh sách cán bộ CLB',
        'Trưởng CLB, huấn luyện viên, trợ giảng: chọn chức vụ và các cột cần xuất (STT và họ tên luôn có).',
        [
          AppDropdown<String?>(
            label: 'Câu lạc bộ',
            value: _officialClub,
            items: clubItems,
            onChanged: (v) => setState(() => _officialClub = v),
          ),
          AppField(
            label: 'Chức vụ',
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in kClubOfficialPositions)
                pick('official-position:${p.value}', p.label, _officialPositions.contains(p),
                    (on) => on ? _officialPositions.add(p) : _officialPositions.remove(p)),
            ]),
          ),
          AppField(
            label: 'Cột trong file',
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in OfficialExportField.values)
                // one club's list names the club in its heading, so it has no club column
                if (f != OfficialExportField.club || _officialClub == null)
                  pick('official-field:${f.name}', f.label, _officialFields.contains(f),
                      (on) => on ? _officialFields.add(f) : _officialFields.remove(f)),
            ]),
          ),
        ],
        clubOfficials(state, clubId: _officialClub, positions: _officialPositions).length,
        _officialPositions.isEmpty
            ? Text('Chọn ít nhất một chức vụ.', style: AppTextStyle.small)
            : ExportButtons(
                table: () => clubOfficialsExport(state, clubId: _officialClub, positions: _officialPositions, fields: _officialFields),
                fileName: exportFileName(['danh sach can bo clb', _officialClub == null ? 'tat ca clb' : state.clubName(_officialClub)]),
              ),
      ),
      card(
        Icons.workspace_premium_outlined,
        'Danh sách thi đai',
        'Thí sinh theo kỳ thi: đai hiện tại, đai thi lên, kết quả.',
        [
          AppDropdown<String>(
            label: 'Kỳ thi',
            value: exam?.id,
            hint: 'Chưa có kỳ thi',
            items: [for (final e in state.beltExams) (e.id!, e.name)],
            onChanged: (v) => setState(() => _examId = v),
          ),
          AppDropdown<String?>(label: 'Câu lạc bộ', value: _examClub, items: clubItems, onChanged: (v) => setState(() => _examClub = v)),
        ],
        exam == null ? 0 : state.examEntries.where((e) => e.examId == exam.id && (_examClub == null || e.clubId == _examClub)).length,
        exam == null
            ? null
            : ExportButtons(
                table: () => examExport(state, exam, clubId: _examClub),
                fileName: exportFileName(['danh sach thi dai', exam.name, if (_examClub != null) state.clubName(_examClub)]),
              ),
      ),
      if (tournaments.isNotEmpty)
        card(
          Icons.emoji_events_outlined,
          'Danh sách thi đấu',
          'Vận động viên và huấn luyện viên đăng ký theo giải, sắp theo nội dung thi đấu.',
          [
            AppDropdown<String>(
              label: 'Giải đấu',
              value: tournament?.id,
              hint: 'Chưa có giải đấu',
              items: [for (final t in tournaments) (t.id!, t.name)],
              onChanged: (v) => setState(() => _tournamentId = v),
            ),
            AppDropdown<String?>(
              label: 'Câu lạc bộ',
              value: _tournamentClub,
              items: clubItems,
              onChanged: (v) => setState(() => _tournamentClub = v),
            ),
          ],
          tournament == null
              ? 0
              : state.registrations.where((r) => r.tournamentId == tournament.id && (_tournamentClub == null || r.clubId == _tournamentClub)).length,
          tournament == null
              ? null
              : ExportButtons(
                  table: () => tournamentExport(state, tournament, clubId: _tournamentClub),
                  fileName: exportFileName(['danh sach thi dau', tournament.name, if (_tournamentClub != null) state.clubName(_tournamentClub)]),
                ),
        ),
    ];
    return LayoutBuilder(builder: (context, c) {
      final columns = c.maxWidth >= 1100 ? 3 : (c.maxWidth >= 680 ? 2 : 1);
      final w = (c.maxWidth - (columns - 1) * 16) / columns;
      return Wrap(spacing: 16, runSpacing: 16, children: [
        if (state.canBackup) SizedBox(width: c.maxWidth, child: const BackupPanel()),
        for (final card in cards) SizedBox(width: w, child: card),
      ]);
    });
  }
}

// ------------------------------------------------------------------ passwords

String randomPassword() {
  const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  return List.generate(12, (_) => chars[r.nextInt(chars.length)]).join();
}

/// Master sets a new password for a staff or club account, then sees it once, ready to send to [phone].
Future<void> showResetPasswordDialog(BuildContext context,
    {required String userId, required String login, String? name, String? phone}) async {
  final password = await showDialog<String>(context: context, builder: (_) => _NewPasswordDialog(login: login));
  if (password == null || !context.mounted) return;
  final ok = await runWithFeedback(context, () => AppScope.read(context).resetPassword(userId, password));
  if (ok && context.mounted) await showCredentialsDialog(context, login: login, password: password, name: name, phone: phone);
}

/// Asks for the new password; it owns the field, which must outlive the closing animation.
class _NewPasswordDialog extends StatefulWidget {
  final String login;

  const _NewPasswordDialog({required this.login});

  @override
  State<_NewPasswordDialog> createState() => _NewPasswordDialogState();
}

class _NewPasswordDialogState extends State<_NewPasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController(text: randomPassword());

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Đặt lại mật khẩu',
        subtitle: 'Tài khoản ${widget.login}. Mật khẩu cũ sẽ không dùng được nữa.',
        maxWidth: 480,
        body: Form(
          key: _form,
          child: AppField(
            label: 'Mật khẩu mới (ít nhất 8 ký tự)',
            child: Row(children: [
              Expanded(
                child: AppTextField(
                  controller: _password,
                  maxLength: 72,
                  validator: (v) => (v ?? '').length < 8 ? 'Mật khẩu cần ít nhất 8 ký tự.' : null,
                ),
              ),
              const SizedBox(width: 8),
              AppIconButton(icon: Icons.casino_outlined, tooltip: 'Tạo ngẫu nhiên', onPressed: () => _password.text = randomPassword()),
            ]),
          ),
        ),
        actions: [
          AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
          AppButton(
            label: 'Đặt mật khẩu',
            icon: Icons.key_outlined,
            onPressed: () {
              if (_form.currentState!.validate()) Navigator.of(context).pop(_password.text);
            },
          ),
        ],
      );
}

// ------------------------------------------------------------------ staff accounts (master)

/// At most two masters ("Master 1", "Master 2").
const int kMaxMasters = 2;

class StaffAdmin extends StatefulWidget {
  const StaffAdmin({super.key});

  @override
  State<StaffAdmin> createState() => _StaffAdminState();
}

class _StaffAdminState extends State<StaffAdmin> {
  final _form = GlobalKey<FormState>();
  final _login = TextEditingController();
  final _password = TextEditingController(text: randomPassword());
  final _zalo = TextEditingController();
  StaffRole _role = StaffRole.board;

  /// Tournament a new thư ký giải is bound to (null: every tournament).
  String? _tournamentId;
  bool _saving = false;

  @override
  void dispose() {
    _login.dispose();
    _password.dispose();
    _zalo.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    final login = _login.text.trim().toLowerCase(), password = _password.text;
    final secretary = _role == StaffRole.tournamentSecretary;
    setState(() => _saving = true);
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).createStaff(
        login,
        password,
        _role,
        zalo: _role == StaffRole.master ? null : _zalo.text,
        tournamentId: secretary ? _tournamentId : null,
      ),
      success: 'Đã tạo tài khoản ${_role.label}.',
    );
    if (mounted) setState(() => _saving = false);
    if (!ok || !mounted) return;
    await showCredentialsDialog(context, login: login, password: password, phone: _zalo.text);
    _login.clear();
    _zalo.clear();
    _password.text = randomPassword();
  }

  Future<void> _remove(StaffMember m) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa tài khoản quản trị',
      message: 'Xóa quyền của ${m.login} (${AppScope.read(context).staffLabel(m)})? '
          'Tài khoản sẽ không đăng nhập vào khu quản trị được nữa.',
      confirmLabel: 'Xóa',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).removeStaff(m.userId), success: 'Đã xóa tài khoản.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.session.email;
    final masters = state.staffMembers.where((m) => m.role == StaffRole.master).length;
    final roles = [if (masters < kMaxMasters) StaffRole.master, ...StaffRole.lower];
    if (!roles.contains(_role)) _role = StaffRole.board;
    final members = [...state.staffMembers]..sort((a, b) {
        final r = StaffRole.values.indexOf(a.role).compareTo(StaffRole.values.indexOf(b.role));
        if (r != 0) return r;
        final slot = (a.masterSlot ?? 9).compareTo(b.masterSlot ?? 9);
        return slot != 0 ? slot : compareVi(a.login, b.login);
      });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (state.isMaster) ...[
        AppPanel(
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const AppSectionHeader(
                title: 'Tạo tài khoản quản trị',
                note: 'Chỉ admin Liên đoàn vào được trang này. Admin Liên đoàn đặt tên đăng nhập và mật khẩu cho các tài khoản cấp dưới; '
                    'mật khẩu không được lưu lại, quên thì đặt lại mật khẩu mới.',
              ),
              const SizedBox(height: 18),
              FormRow(children: [
                AppTextField(
                  label: 'Tên đăng nhập *',
                  controller: _login,
                  maxLength: 120,
                  hint: 'VD: ketoan01 (hoặc một email)',
                  validator: (v) {
                    final t = (v ?? '').trim().toLowerCase();
                    if (t.isEmpty) return 'Nhập tên đăng nhập.';
                    if (t.contains('@')) return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'Email không hợp lệ.';
                    return isValidUsername(t) ? null : '3–32 ký tự: chữ không dấu, số, dấu chấm, gạch ngang.';
                  },
                ),
                AppField(
                  label: 'Mật khẩu ban đầu *',
                  child: Row(children: [
                    Expanded(
                      child: AppTextField(
                        controller: _password,
                        maxLength: 72,
                        validator: (v) => (v ?? '').length < 8 ? 'Ít nhất 8 ký tự.' : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppIconButton(
                      icon: Icons.casino_outlined,
                      tooltip: 'Tạo mật khẩu ngẫu nhiên',
                      onPressed: () => _password.text = randomPassword(),
                    ),
                  ]),
                ),
                AppDropdown<StaffRole>(
                  label: 'Vai trò',
                  value: _role,
                  items: [for (final r in roles) (r, r == StaffRole.master ? 'Admin Liên đoàn ${masters + 1}' : r.label)],
                  onChanged: (v) => setState(() => _role = v ?? StaffRole.board),
                ),
              ]),
              const SizedBox(height: 8),
              Text(_role.description, style: AppTextStyle.small),
              if (_role != StaffRole.master) ...[
                const SizedBox(height: 14),
                FormRow(children: [
                  AppTextField(
                    label: 'Số Zalo (nhận thông báo từ Zalo doanh nghiệp)',
                    controller: _zalo,
                    maxLength: 30,
                    keyboardType: TextInputType.phone,
                    hint: 'VD: 0912 345 678',
                    validator: _validZalo,
                  ),
                  if (_role == StaffRole.tournamentSecretary)
                    _TournamentScopeField(value: _tournamentId, onChanged: (v) => setState(() => _tournamentId = v))
                  else
                    const SizedBox.shrink(),
                ]),
              ],
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(label: 'Tạo tài khoản', icon: Icons.person_add_alt_1_outlined, loading: _saving, onPressed: _create),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 18),
      ],
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(
            title: 'Tài khoản quản trị',
            note: '${members.length} tài khoản · $masters/$kMaxMasters admin Liên đoàn',
          ),
          if (masters > kMaxMasters) ...[
            const SizedBox(height: 12),
            AppNotice(
              'Đang có $masters tài khoản admin Liên đoàn, tối đa $kMaxMasters. Hãy chuyển bớt tài khoản sang vai trò khác.',
              error: true,
            ),
          ],
          const SizedBox(height: 4),
          for (final m in members) _StaffRow(member: m, me: m.email == me, masters: masters, onRemove: () => _remove(m)),
        ]),
      ),
    ]);
  }
}

String? _validZalo(String? v) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return null;
  return RegExp(r'^[0-9+ .()-]{6,30}$').hasMatch(t) ? null : 'Số Zalo chỉ gồm chữ số (6–30 ký tự).';
}

/// The one tournament a thư ký giải works on; the account is removed 7 days after it ends.
class _TournamentScopeField extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;

  const _TournamentScopeField({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final tournaments = AppScope.of(context).tournaments;
    return AppDropdown<String?>(
      label: 'Giải đấu được giao',
      value: value,
      items: [
        (null, 'Tất cả giải đấu (không tự xóa)'),
        for (final t in tournaments) (t.id, t.name),
      ],
      onChanged: onChanged,
    );
  }
}

/// Zalo number and (thư ký giải) bound tournament of one staff account.
Future<void> showStaffDetailsDialog(BuildContext context, StaffMember m) =>
    showDialog(context: context, builder: (_) => _StaffDetailsDialog(member: m));

class _StaffDetailsDialog extends StatefulWidget {
  final StaffMember member;

  const _StaffDetailsDialog({required this.member});

  @override
  State<_StaffDetailsDialog> createState() => _StaffDetailsDialogState();
}

class _StaffDetailsDialogState extends State<_StaffDetailsDialog> {
  final _form = GlobalKey<FormState>();
  late final _zalo = TextEditingController(text: widget.member.zalo);
  late String? _tournamentId = widget.member.tournamentId;
  bool _saving = false;

  @override
  void dispose() {
    _zalo.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final secretary = widget.member.role == StaffRole.tournamentSecretary;
    final ok = await runWithFeedback(
      context,
      () => AppScope.read(context).updateStaff(
        widget.member.userId,
        zalo: _zalo.text,
        tournamentId: secretary ? _tournamentId : null,
      ),
      success: 'Đã lưu thông tin của ${widget.member.login}.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final secretary = widget.member.role == StaffRole.tournamentSecretary;
    return AppDialog(
      title: 'Zalo và phạm vi · ${widget.member.login}',
      subtitle: widget.member.role.label,
      maxWidth: 520,
      body: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            label: 'Số Zalo (nhận thông báo từ Zalo doanh nghiệp)',
            controller: _zalo,
            maxLength: 30,
            keyboardType: TextInputType.phone,
            validator: _validZalo,
          ),
          if (secretary) ...[
            const SizedBox(height: 14),
            _TournamentScopeField(value: _tournamentId, onChanged: (v) => setState(() => _tournamentId = v)),
            const SizedBox(height: 6),
            Text(
              'Thư ký giải được giao một giải chỉ quản lý giải đó; tài khoản tự xóa 7 ngày sau khi giải kết thúc.',
              style: AppTextStyle.small,
            ),
          ],
        ]),
      ),
      actions: [
        AppOutlineButton(label: 'Hủy', onPressed: () => Navigator.of(context).pop()),
        AppButton(label: 'Lưu', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
      ],
    );
  }
}

class _StaffRow extends StatefulWidget {
  final StaffMember member;
  final bool me;
  final int masters;
  final VoidCallback onRemove;

  const _StaffRow({required this.member, required this.me, required this.masters, required this.onRemove});

  @override
  State<_StaffRow> createState() => _StaffRowState();
}

class _StaffRowState extends State<_StaffRow> {
  /// Rebuilds the role field, back on the current role when a change is not confirmed.
  int _roleField = 0;

  Future<void> _changeRole(StaffRole r) async {
    final state = AppScope.read(context);
    final m = widget.member;
    final ok = await confirmDialog(
      context,
      title: 'Đổi vai trò của ${m.login}?',
      message: 'Từ: ${m.role.label}\nSang: ${r.label}\n\nQuyền sau khi đổi: ${r.description}.',
      confirmLabel: 'Đổi vai trò',
    );
    if (!mounted) return;
    if (ok) await runWithFeedback(context, () => state.setStaffRole(m.userId, r), success: 'Đã đổi vai trò của ${m.login}.');
    if (mounted) setState(() => _roleField++);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final _StaffRow(member: m, :me, :masters, :onRemove) = widget;
    final master = m.role == StaffRole.master;
    final roles = [if (master || masters < kMaxMasters) StaffRole.master, ...StaffRole.lower];
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: UIColor.line), borderRadius: BorderRadius.circular(9)),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            AppIconBadge(master ? Icons.shield_outlined : Icons.admin_panel_settings_outlined, red: master, size: 36),
            const SizedBox(width: 10),
            // Flexible: on phones the lines wrap instead of overflowing the card.
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('${m.login}${me ? ' (bạn)' : ''}', style: AppTextStyle.bodyStrong),
                  AppPill(state.staffLabel(m), red: master),
                ]),
                Text('Đăng nhập gần nhất ${formatDateTime(m.lastSignInAt)}', style: AppTextStyle.small),
                if (m.zalo != null || m.tournamentId != null)
                  Text(
                    [
                      if (m.zalo != null) 'Zalo ${m.zalo}',
                      if (m.tournamentId != null) 'Giải: ${state.tournamentById(m.tournamentId)?.name ?? 'đã xóa'}',
                    ].join(' · '),
                    style: AppTextStyle.small,
                  ),
              ]),
            ),
          ]),
          if (state.isMaster)
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (!me)
              SizedBox(
                key: ValueKey(_roleField),
                width: 190,
                child: AppDropdown<StaffRole>(
                  value: m.role,
                  items: [for (final r in roles) (r, r.label)],
                  onChanged: (r) {
                    if (r != null && r != m.role) _changeRole(r);
                  },
                ),
              ),
            if (!master)
              AppOutlineButton(
                label: m.zalo == null ? 'Thêm Zalo' : 'Zalo',
                icon: Icons.chat_outlined,
                compact: true,
                onPressed: () => showStaffDetailsDialog(context, m),
              ),
            if (federationZaloUrl(m.zalo) case final url?)
              AppIconButton(icon: Icons.open_in_new_rounded, tooltip: 'Mở Zalo ${m.zalo}', onPressed: () => openUrl(url)),
            AppOutlineButton(
              label: 'Đặt lại mật khẩu',
              icon: Icons.key_outlined,
              compact: true,
              onPressed: () => showResetPasswordDialog(context, userId: m.userId, login: m.login, phone: m.zalo),
            ),
            if (!me) AppOutlineButton(label: 'Xóa', compact: true, danger: true, onPressed: onRemove),
          ]),
        ],
      ),
    );
  }
}
