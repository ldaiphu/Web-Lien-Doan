import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:presentation/screen/home/post_widgets.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/common.dart';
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
  final _summary = TextEditingController();
  final _body = TextEditingController();
  final _eventDate = TextEditingController();
  PostCategory _category = PostCategory.announcement;
  bool _pinned = false;
  bool _published = true;
  PickedImage? _cover;
  String? _existingCover;
  Post? _editing;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_title, _summary, _body, _eventDate]) {
      c.dispose();
    }
    super.dispose();
  }

  void _reset() {
    for (final c in [_title, _summary, _body, _eventDate]) {
      c.clear();
    }
    setState(() {
      _category = PostCategory.announcement;
      _pinned = false;
      _published = true;
      _cover = null;
      _existingCover = null;
      _editing = null;
    });
  }

  void _edit(Post p) {
    _title.text = p.title;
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
    setState(() => _cover = PickedImage(bytes, file.mimeType ?? 'image/jpeg'));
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
              note: 'Hiển thị ở trang chủ: thông báo nhanh, sự kiện hằng tháng, bài viết về kỳ thi thăng đai và giải đấu.',
            ),
            const SizedBox(height: 18),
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
                items: [for (final c in PostCategory.values) (c, c.label)],
                onChanged: (v) => setState(() => _category = v ?? PostCategory.announcement),
              ),
            ]),
            const SizedBox(height: 16),
            FormRow(children: [
              AppTextField(label: 'Tóm tắt (hiện trên thẻ tin)', controller: _summary, maxLength: 500),
              DateField(label: 'Ngày diễn ra (nếu là sự kiện)', controller: _eventDate),
            ]),
            const SizedBox(height: 16),
            AppField(
              label: 'Nội dung',
              child: TextFormField(
                controller: _body,
                minLines: 5,
                maxLines: 14,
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
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.title, style: AppTextStyle.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
                          Text('${p.category.label} · ${postDate(p)}', style: AppTextStyle.small),
                          const SizedBox(height: 4),
                          Wrap(spacing: 6, children: [
                            if (p.pinned) const AppPill('Đã ghim'),
                            if (!p.published) const AppPill('Bản nháp', red: true),
                          ]),
                        ]),
                      ),
                    ]),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      AppOutlineButton(
                        label: p.pinned ? 'Bỏ ghim' : 'Ghim',
                        icon: Icons.push_pin_outlined,
                        compact: true,
                        onPressed: () => runWithFeedback(context, () => state.savePost(_post(from: p, pinned: !p.pinned))),
                      ),
                      AppOutlineButton(label: 'Xem', compact: true, onPressed: () => showPostDialog(context, p)),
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
  String? _examId;
  String? _examClub;
  String? _tournamentId;
  String? _tournamentClub;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final clubItems = <(String?, String)>[(null, 'Tất cả câu lạc bộ'), for (final c in state.clubs) (c.id, c.name)];
    final exam = state.examById(_examId) ?? state.beltExams.firstOrNull;
    final tournament = state.tournamentById(_tournamentId) ?? state.tournaments.firstOrNull;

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
        'Danh sách võ sinh CLB',
        'Họ tên, năm sinh, cấp đai, số và ngày cấp chứng nhận.',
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
          fileName: exportFileName(['danh sach vo sinh', _athleteClub == null ? 'tat ca clb' : state.clubName(_athleteClub)]),
        ),
      ),
      card(
        Icons.workspace_premium_outlined,
        'Danh sách thi đai',
        'Võ sinh dự thi theo kỳ thi: đai hiện tại, đai dự thi, kết quả.',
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
      card(
        Icons.emoji_events_outlined,
        'Danh sách thi đấu',
        'Vận động viên đăng ký theo giải, sắp theo nội dung thi đấu.',
        [
          AppDropdown<String>(
            label: 'Giải đấu',
            value: tournament?.id,
            hint: 'Chưa có giải đấu',
            items: [for (final t in state.tournaments) (t.id!, t.name)],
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
      return Wrap(spacing: 16, runSpacing: 16, children: [for (final card in cards) SizedBox(width: w, child: card)]);
    });
  }
}

// ------------------------------------------------------------------ staff accounts (master)

String _randomPassword() {
  const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  return List.generate(12, (_) => chars[r.nextInt(chars.length)]).join();
}

class StaffAdmin extends StatefulWidget {
  const StaffAdmin({super.key});

  @override
  State<StaffAdmin> createState() => _StaffAdminState();
}

class _StaffAdminState extends State<StaffAdmin> {
  final _email = TextEditingController();
  final _password = TextEditingController(text: _randomPassword());
  StaffRole _role = StaffRole.admin;
  bool _saving = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _showCredentials(String email, String password) => showDialog(
        context: context,
        builder: (ctx) => AppDialog(
          title: 'Thông tin đăng nhập',
          subtitle: 'Gửi riêng cho người dùng; họ nên đổi mật khẩu sau lần đăng nhập đầu.',
          maxWidth: 460,
          body: SelectableText('Email: $email\nMật khẩu: $password', style: AppTextStyle.bodyStrong.copyWith(fontSize: 15)),
          actions: [AppButton(label: 'Đã ghi lại', onPressed: () => Navigator.of(ctx).pop())],
        ),
      );

  Future<void> _create() async {
    final email = _email.text.trim(), password = _password.text;
    if (!email.contains('@') || password.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nhập email hợp lệ và mật khẩu ít nhất 8 ký tự.'), backgroundColor: UIColor.redText),
      );
      return;
    }
    setState(() => _saving = true);
    final ok = await runWithFeedback(context, () => AppScope.read(context).createStaff(email, password, _role));
    if (mounted) setState(() => _saving = false);
    if (!ok || !mounted) return;
    await _showCredentials(email, password);
    _email.clear();
    _password.text = _randomPassword();
  }

  Future<void> _resetPassword(StaffMember m) async {
    final password = _randomPassword();
    final ok = await confirmDialog(
      context,
      title: 'Đặt lại mật khẩu',
      message: 'Tạo mật khẩu mới cho ${m.email}? Mật khẩu cũ sẽ không dùng được nữa.',
      confirmLabel: 'Đặt lại',
    );
    if (!ok || !mounted) return;
    final done = await runWithFeedback(context, () => AppScope.read(context).resetStaffPassword(m.userId, password));
    if (done && mounted) await _showCredentials(m.email, password);
  }

  Future<void> _remove(StaffMember m) async {
    final ok = await confirmDialog(
      context,
      title: 'Gỡ quyền quản trị',
      message: 'Gỡ quyền của ${m.email}? Tài khoản sẽ không vào được trang quản trị nữa.',
      confirmLabel: 'Gỡ quyền',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).removeStaff(m.userId), success: 'Đã gỡ quyền.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.session.email;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const AppSectionHeader(
            title: 'Thêm tài khoản quản trị',
            note: 'Chỉ quản trị tối cao (master) tạo, đổi vai trò hoặc gỡ quyền. Email đã có tài khoản sẽ được cấp vai trò mới.',
          ),
          const SizedBox(height: 18),
          FormRow(children: [
            AppTextField(label: 'Email', controller: _email, keyboardType: TextInputType.emailAddress),
            AppField(
              label: 'Mật khẩu ban đầu',
              child: Row(children: [
                Expanded(child: AppTextField(controller: _password, maxLength: 72)),
                const SizedBox(width: 8),
                Tooltip(
                  message: 'Tạo mật khẩu ngẫu nhiên',
                  child: AppOutlineButton(label: '', icon: Icons.casino_outlined, onPressed: () => _password.text = _randomPassword()),
                ),
              ]),
            ),
            AppDropdown<StaffRole>(
              label: 'Vai trò',
              value: _role,
              items: [for (final r in StaffRole.values) (r, r.label)],
              onChanged: (v) => setState(() => _role = v ?? StaffRole.admin),
            ),
          ]),
          const SizedBox(height: 8),
          Text(_role.description, style: AppTextStyle.small),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(label: 'Tạo tài khoản', icon: Icons.person_add_alt_1_outlined, loading: _saving, onPressed: _create),
          ),
        ]),
      ),
      const SizedBox(height: 18),
      AppPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppSectionHeader(title: 'Cán bộ liên đoàn', note: '${state.staffMembers.length} tài khoản'),
          for (final m in state.staffMembers)
            Container(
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
                    AppIconBadge(
                      m.role == StaffRole.master ? Icons.shield_outlined : Icons.admin_panel_settings_outlined,
                      red: m.role == StaffRole.master,
                      size: 36,
                    ),
                    const SizedBox(width: 10),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${m.email}${m.email == me ? ' (bạn)' : ''}', style: AppTextStyle.bodyStrong),
                      Text('Đăng nhập gần nhất ${formatDateTime(m.lastSignInAt)}', style: AppTextStyle.small),
                    ]),
                  ]),
                  Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    SizedBox(
                      width: 190,
                      child: AppDropdown<StaffRole>(
                        value: m.role,
                        items: [for (final r in StaffRole.values) (r, r.label)],
                        onChanged: m.email == me
                            ? null
                            : (r) => runWithFeedback(
                                  context,
                                  () => state.setStaffRole(m.userId, r!),
                                  success: 'Đã đổi vai trò của ${m.email}.',
                                ),
                      ),
                    ),
                    AppOutlineButton(label: 'Đặt lại mật khẩu', compact: true, onPressed: () => _resetPassword(m)),
                    if (m.email != me) AppOutlineButton(label: 'Gỡ quyền', compact: true, danger: true, onPressed: () => _remove(m)),
                  ]),
                ],
              ),
            ),
        ]),
      ),
    ]);
  }
}
