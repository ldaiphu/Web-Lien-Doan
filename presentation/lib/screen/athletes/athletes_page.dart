import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/athletes/athlete_dialogs.dart';
import 'package:presentation/screen/athletes/management_page.dart';
import 'package:presentation/screen/athletes/member_import_dialog.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/exports.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/athlete_widgets.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/web_payments.dart';
import 'package:presentation/widgets/officials_export_dialog.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:presentation/widgets/preview_dialog.dart';
import 'package:ui_kit/ui_kit.dart';

/// Club member profiles ("Hồ sơ thành viên"): trưởng CLB, HLV, trợ giảng, võ sinh in that order
/// (club account required; federation staff with viewing rights see every club).
/// What a profile lacks for tournaments, cards and exams.
enum _Gap {
  gender('thiếu giới tính'),
  portrait('thiếu ảnh'),
  belt('chưa ghi cấp đai');

  final String label;
  const _Gap(this.label);

  bool of(Athlete a) => switch (this) {
        gender => a.gender == null,
        portrait => a.portraitPath == null,
        belt => a.beltRank == null && a.position == MemberPosition.student,
      };
}

class AthletesPage extends StatefulWidget {
  const AthletesPage({super.key});

  @override
  State<AthletesPage> createState() => _AthletesPageState();
}

class _AthletesPageState extends State<AthletesPage> with KeepOnBack {
  final _search = TextEditingController();
  String? _belt;
  MemberPosition? _position;
  _Gap? _gap;
  PersonSort _sort = PersonSort.beltDown;

  /// Profile cards with portraits (default) or the Canva-style table / phone list.
  bool _cards = true;

  /// Profiles on a page: every column count of the cards divides it, except 5 and 7.
  static const _perPage = 48;

  /// The page of the list, for the filters it was picked with; other filters start on page 1.
  String? _pageFilters;
  int _pageNo = 0;
  final _listKey = GlobalKey();

  /// Account that opened "Quản lý" (attendance and tuition) instead of the profiles; another
  /// sign-in comes back to the profiles.
  String? _manageFor;

  @override
  Map<String, Object?> keepOnBack() => {
        'athletes-search': _search.text,
        'athletes-belt': _belt,
        'athletes-position': _position,
        'athletes-gap': _gap,
        'athletes-sort': _sort,
        'athletes-cards': _cards,
        'athletes-manage': _manageFor,
        'athletes-page-filters': _pageFilters,
        'athletes-page': _pageNo,
      };

  @override
  void restoreOnBack(Map<String, Object?> kept) {
    if (kept['athletes-search'] case final String text) _search.text = text;
    _belt = kept['athletes-belt'] as String?;
    _position = kept['athletes-position'] as MemberPosition?;
    _gap = kept['athletes-gap'] as _Gap?;
    if (kept['athletes-sort'] case final PersonSort sort) _sort = sort;
    if (kept['athletes-cards'] case final bool cards) _cards = cards;
    _manageFor = kept['athletes-manage'] as String?;
    _pageFilters = kept['athletes-page-filters'] as String?;
    _pageNo = kept['athletes-page'] as int? ?? 0;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _delete(Athlete a) async {
    final ok = await confirmDialog(
      context,
      title: 'Xác nhận xóa',
      message: 'Xóa hồ sơ gốc của ${a.fullName}? Các lượt đăng ký giải đã lưu vẫn được giữ. Thao tác không thể hoàn tác.',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(context, () => AppScope.read(context).deleteAthlete(a), success: 'Đã xóa hồ sơ.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.restoring) return const Center(child: CircularProgressIndicator());
    if (!state.hasDataAccess) {
      return const PageBody(children: [
        AppPageHeader(eyebrow: 'Liên đoàn Karate tỉnh Lâm Đồng', title: 'Hồ sơ thành viên'),
        SizedBox(height: 24),
        AccessGate(
          message: 'Tài khoản câu lạc bộ đăng nhập để xem và cập nhật hồ sơ thành viên.',
        ),
      ]);
    }

    if (_manageFor != null && _manageFor == (state.session.email ?? '') && (state.canOpenManagement || state.canOpenPhotos)) {
      return ClubManagementView(onBack: () => setState(() => _manageFor = null));
    }

    final all = state.visibleAthletes;
    final belts = [for (final b in kBeltRanks) if (all.any((a) => a.beltRank == b)) b];
    final query = _search.text;
    final filters = '${state.adminClubId}|$_belt|${_position?.name}|${_gap?.name}|${_sort.name}|$query';
    final gaps = {for (final g in _Gap.values) g: all.where(g.of).length};
    // the last one filled in ends the filter
    final gap = (gaps[_gap] ?? 0) == 0 ? null : _gap;
    final items = all.where((a) {
      if (_belt != null && a.beltRank != _belt) return false;
      if (_position != null && a.position != _position) return false;
      if (gap != null && !gap.of(a)) return false;
      final text = [
        a.fullName,
        '${a.birthYear}',
        a.phone,
        a.beltRank,
        a.gender,
        state.clubName(a.clubId),
        a.beltCertificateNo,
        a.positionLabel,
      ]
          .whereType<String>()
          .join(' ');
      return searchMatches(text, query);
    }).toList()
      ..sort((a, b) => compareMembers(a, b, compareVi, sort: _sort));
    final showClub = state.isStaff && state.adminClubId == null;
    final canEdit = state.canEditAthletesOf(state.activeClubId);
    // a unit outside the federation: profiles for its tournament only
    final guest = state.isGuestUnitAccount;
    // the club's own accounts and staff who read the profiles (brief "điều chỉnh lần 5")
    final canExportOfficials = state.clubFullAccess || state.canViewProfiles;
    final phone = isPhone(context);

    return PageBody(children: [
      AppPageHeader(
        eyebrow: 'Liên đoàn Karate tỉnh Lâm Đồng',
        title: 'Hồ sơ thành viên',
        subtitle: guest
            ? 'Vận động viên và cán bộ của đơn vị: nhập trước để đăng ký thi đấu nhanh hơn.'
            : 'Trưởng CLB, HLV, trợ giảng và võ sinh: ảnh, chức vụ, cấp đai, giấy chứng nhận và thành tích.',
        trailing: canEdit || canExportOfficials
            ? Wrap(spacing: 10, runSpacing: 10, children: [
                // masters and VIP clubs; a Trưởng CLB without VIP learns how to get it
                if (canEdit && state.canOpenManagement)
                  AppOutlineButton(label: 'Quản lý', icon: Icons.fact_check_outlined, onPressed: () => setState(() => _manageFor = state.session.email ?? ''))
                else if (canEdit && state.isClubHead)
                  AppOutlineButton(label: 'Quản lý · VIP', icon: Icons.lock_outline_rounded, onPressed: () => showVipOrderDialog(context)),
                // VIP ended, photos left
                if (!state.canOpenManagement && state.canOpenPhotos)
                  AppOutlineButton(
                    key: const ValueKey('club-photos-open'),
                    label: 'Kho ảnh',
                    icon: Icons.photo_library_outlined,
                    onPressed: () => setState(() => _manageFor = state.session.email ?? ''),
                  ),
                // the members of the club picked in the bar above (staff with none picked: every club)
                if (canExportOfficials)
                  AppOutlineButton(
                    key: const ValueKey('members-export'),
                    label: 'Xuất danh sách thành viên',
                    icon: Icons.download_outlined,
                    onPressed: () {
                      final clubId = state.isStaff ? state.adminClubId : state.activeClubId;
                      showExportPreview(
                        context,
                        table: athletesExport(state, clubId: clubId),
                        fileName: exportFileName(['danh sach thanh vien', clubId == null ? 'tat ca clb' : state.clubName(clubId)]),
                      );
                    },
                  ),
                if (canExportOfficials)
                  AppOutlineButton(
                    key: const ValueKey('officials-export'),
                    label: 'Xuất danh sách cán bộ',
                    icon: Icons.badge_outlined,
                    onPressed: () => showOfficialsExportDialog(context, clubId: state.isStaff ? state.adminClubId : null),
                  ),
                // many profiles at once from a club's own list: masters only, once they picked the club
                if (state.isMaster && canEdit && state.activeClubId != null)
                  AppOutlineButton(
                    key: const ValueKey('member-import-open'),
                    label: 'Nhập từ Excel',
                    icon: Icons.upload_file_rounded,
                    onPressed: () => showMemberImportDialog(context, state.activeClubId!),
                  ),
                if (canEdit) AppButton(label: 'Thêm hồ sơ', icon: Icons.add_rounded, onPressed: () => showAthleteForm(context)),
              ])
            : null,
      ),
      if (guest) ...[
        const SizedBox(height: 16),
        const AppNotice(
          key: ValueKey('guest-profiles-note'),
          'Hồ sơ của đơn vị ngoài liên đoàn chỉ dùng cho giải đấu: chọn hồ sơ có sẵn khi đăng ký vận động viên, cán bộ đơn vị '
          'hoặc "Đăng ký theo bảng". Tất cả hồ sơ được xóa 7 ngày sau khi giải kết thúc.',
        ),
      ],
      const SizedBox(height: 20),
      const ClubBar(),
      const SizedBox(height: 20),
      AppStatRow(stats: [
        AppStatCard(label: 'Tổng hồ sơ', value: '${all.length}', icon: Icons.people_outline_rounded),
        // one club: the club bar above already names it on phones
        if (showClub || !phone)
          AppStatCard(
            label: 'Câu lạc bộ',
            value: showClub ? '${{for (final a in all) a.clubId}.length}' : state.clubName(state.activeClubId),
            textValue: !showClub,
            icon: Icons.apartment_outlined,
          ),
        if (!guest)
        AppStatCard(
          label: 'Có chứng nhận cấp đai',
          value: '${all.where((a) => a.isCertified).length}',
          icon: Icons.workspace_premium_outlined,
          red: true,
        ),
      ]),
      const SizedBox(height: 26),
      AppPanel(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.all(18),
            child: Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(
                width: phone ? double.infinity : 320,
                child: AppTextField(
                  controller: _search,
                  hint: 'Tìm theo tên, năm sinh, số điện thoại…',
                  prefixIcon: Icons.search_rounded,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SizedBox(
                width: phone ? double.infinity : 180,
                child: AppDropdown<MemberPosition?>(
                  value: _position,
                  hint: 'Tất cả chức vụ',
                  items: [(null, 'Tất cả chức vụ'), for (final p in MemberPosition.values) (p, p.label)],
                  onChanged: (v) => setState(() => _position = v),
                ),
              ),
              SizedBox(
                width: phone ? double.infinity : 200,
                child: AppDropdown<String?>(
                  value: _belt,
                  hint: 'Tất cả cấp đai',
                  items: [(null, 'Tất cả cấp đai'), for (final b in belts) (b, b)],
                  onChanged: (v) => setState(() => _belt = v),
                ),
              ),
              SizedBox(
                width: phone ? double.infinity : 250,
                child: PersonSortDropdown(key: const ValueKey('athletes-sort'), value: _sort, onChanged: (v) => setState(() => _sort = v)),
              ),
              Text('${items.length} / ${all.length} hồ sơ', style: AppTextStyle.small),
              _ViewToggle(cards: _cards, listLabel: phone ? 'Danh sách' : 'Bảng', onChanged: (v) => setState(() => _cards = v)),
            ]),
          ),
          if (canEdit && gaps.values.any((n) => n > 0))
            Padding(
              key: const ValueKey('athletes-gaps'),
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                decoration: BoxDecoration(
                  color: UIColor.deadlineBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: UIColor.deadlineLine),
                ),
                child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('Hồ sơ cần bổ sung:', style: AppTextStyle.bodyStrong.copyWith(color: UIColor.deadlineText)),
                  for (final MapEntry(key: g, value: n) in gaps.entries)
                    if (n > 0)
                      ChoiceChip(
                        key: ValueKey('athletes-gap:${g.name}'),
                        label: Text('$n ${g.label}', style: AppTextStyle.label.copyWith(color: g == gap ? UIColor.white : UIColor.ink)),
                        selected: g == gap,
                        showCheckmark: false,
                        selectedColor: UIColor.deadlineText,
                        backgroundColor: UIColor.white,
                        side: const BorderSide(color: UIColor.deadlineLine),
                        onSelected: (on) => setState(() => _gap = on ? g : null),
                      ),
                  if (gap != null) Text('Bấm vào từng người để bổ sung.', style: AppTextStyle.small),
                ]),
              ),
            ),
          Divider(key: _listKey, height: 1, color: UIColor.line),
          if (items.isEmpty)
            AppEmptyState(
              icon: Icons.person_search_outlined,
              title: all.isEmpty ? 'Chưa có hồ sơ' : 'Không tìm thấy hồ sơ',
              message: all.isEmpty ? 'Nhấn “Thêm hồ sơ” để bắt đầu.' : 'Thử thay đổi từ khóa hoặc bộ lọc.',
            )
          else
            PagedItems<Athlete>(
              key: ValueKey('athletes|$filters'),
              id: 'athletes',
              unit: 'hồ sơ',
              items: items,
              perPage: _perPage,
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              initialPage: _pageFilters == filters ? _pageNo : 0,
              onPage: (page) {
                _pageFilters = filters;
                _pageNo = page;
                // the next page starts at its top, not where the page numbers were
                if (_listKey.currentContext case final list?) Scrollable.ensureVisible(list);
              },
              builder: (shown) => _cards
                  ? Padding(
              padding: EdgeInsets.all(phone ? 12 : 18),
              child: LayoutBuilder(builder: (context, c) {
                final spacing = phone ? 10.0 : 15.0;
                final columns = (c.maxWidth / (phone ? 165 : 200)).floor().clamp(2, 8);
                final width = ((c.maxWidth - spacing * (columns - 1)) / columns).floorToDouble();
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final a in shown)
                      AthleteProfileCard(
                        athlete: a,
                        width: width,
                        showClub: showClub,
                        onOpen: () => showAthleteDetail(context, a),
                        onEdit: canEdit ? () => showAthleteForm(context, athlete: a) : null,
                        onDelete: canEdit ? () => _delete(a) : null,
                      ),
                  ],
                );
              }),
            )
                  : phone
                  ? Column(children: [for (final a in shown) _AthleteTile(athlete: a, showClub: showClub, onDelete: canEdit ? _delete : null)])
                  : AppTable(
              minWidth: 1100,
              columnWidths: const {0: FixedColumnWidth(76), 11: FixedColumnWidth(140)},
              columns: [
                'Ảnh',
                'Họ và tên',
                'Chức vụ',
                'Năm sinh',
                'Số điện thoại',
                'Câu lạc bộ',
                'Giới tính',
                'Cấp đai',
                'Ảnh chứng nhận',
                'Chứng nhận cấp đai',
                'GCN Liên đoàn',
                'Thao tác',
              ],
              rows: [
                for (final a in shown)
                  [
                    StorageImage(path: a.portraitPath, width: 36, height: 48, radius: 4),
                    Text(a.fullName, style: AppTextStyle.bodyStrong),
                    Text(a.positionLabel),
                    Text('${a.birthYear}'),
                    Text(a.phone ?? '—'),
                    Text(state.clubName(a.clubId)),
                    Text(a.gender ?? '—'),
                    Align(alignment: Alignment.centerLeft, child: BeltBadge(a.beltRank)),
                    a.certificatePaths.isEmpty
                        ? const Text('—')
                        : Row(mainAxisSize: MainAxisSize.min, children: [
                            StorageImage(path: a.certificatePaths.first, width: 56, height: 40, fit: BoxFit.contain, radius: 2),
                            if (a.certificatePaths.length > 1) Text('  +${a.certificatePaths.length - 1}', style: AppTextStyle.small),
                          ]),
                    Text(_certText(a)),
                    Text(_federationCertText(a)),
                    _RowActions(athlete: a, onDelete: canEdit ? _delete : null),
                  ],
              ],
            ),
            ),
        ]),
      ),
    ]);
  }
}

/// "Giấy chứng nhận Liên đoàn": number and date of issue, or "Có ảnh" with only the photo.
String _federationCertText(Athlete a) {
  final parts = [
    if (a.federationCertNo?.trim().isNotEmpty ?? false) a.federationCertNo!.trim(),
    if (a.federationCertDate != null) formatDate(a.federationCertDate),
  ];
  return parts.isNotEmpty ? parts.join(' · ') : (a.federationCertPath != null ? 'Có ảnh' : '—');
}

String _certText(Athlete a) {
  final parts = [
    if (a.beltCertificateNo?.trim().isNotEmpty ?? false) a.beltCertificateNo!.trim(),
    if (a.beltCertificateDate != null) formatDate(a.beltCertificateDate),
  ];
  return parts.isEmpty ? '—' : parts.join(' · ');
}

class _RowActions extends StatelessWidget {
  final Athlete athlete;

  /// Null for read-only roles.
  final ValueChanged<Athlete>? onDelete;

  const _RowActions({required this.athlete, required this.onDelete});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        AppIconButton(icon: Icons.visibility_outlined, tooltip: 'Xem chi tiết', onPressed: () => showAthleteDetail(context, athlete)),
        if (onDelete != null) ...[
          AppIconButton(icon: Icons.edit_outlined, tooltip: 'Chỉnh sửa', onPressed: () => showAthleteForm(context, athlete: athlete)),
          AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Xóa', onPressed: () => onDelete!(athlete)),
        ],
      ]);
}

/// Phone layout: one card-like row per athlete.
class _AthleteTile extends StatelessWidget {
  final Athlete athlete;
  final bool showClub;
  final ValueChanged<Athlete>? onDelete;

  const _AthleteTile({required this.athlete, required this.showClub, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final a = athlete;
    final sub = [
      a.positionLabel,
      '${a.birthYear}',
      ?a.gender,
      if (showClub) state.clubName(a.clubId),
      ?a.phone,
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: UIColor.lineSoft))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        StorageImage(path: a.portraitPath, width: 48, height: 64, radius: 5),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.fullName, style: AppTextStyle.bodyStrong),
            const SizedBox(height: 3),
            Text(sub, style: AppTextStyle.small),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              BeltBadge(a.beltRank),
              if (a.isCertified) const AppPill('Có chứng nhận', red: true),
              if (a.hasFederationCert) const AppPill('GCN Liên đoàn'),
            ]),
          ]),
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded, size: 20, color: UIColor.iconMuted),
          onSelected: (v) => switch (v) {
            'view' => showAthleteDetail(context, a),
            'edit' => showAthleteForm(context, athlete: a),
            _ => onDelete?.call(a),
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'view', child: Text('Xem chi tiết')),
            if (onDelete != null) ...const [
              PopupMenuItem(value: 'edit', child: Text('Chỉnh sửa')),
              PopupMenuItem(value: 'delete', child: Text('Xóa')),
            ],
          ],
        ),
      ]),
    );
  }
}

/// "Thẻ | Bảng" switch above the athlete list.
class _ViewToggle extends StatelessWidget {
  final bool cards;
  final String listLabel;
  final ValueChanged<bool> onChanged;

  const _ViewToggle({required this.cards, required this.listLabel, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget option(bool value, IconData icon, String label) {
      final selected = cards == value;
      return Material(
        color: selected ? UIColor.white : UIColor.transparent,
        borderRadius: BorderRadius.circular(7),
        elevation: selected ? 1 : 0,
        shadowColor: UIColor.shadow,
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: () => onChanged(value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: selected ? UIColor.red : UIColor.iconMuted),
              const SizedBox(width: 6),
              Text(label, style: AppTextStyle.label.copyWith(color: selected ? UIColor.ink : UIColor.textMuted)),
            ]),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: UIColor.iconBg, borderRadius: BorderRadius.circular(9)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        option(true, Icons.grid_view_rounded, 'Thẻ'),
        option(false, Icons.table_rows_outlined, listLabel),
      ]),
    );
  }
}
