import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/state/app_state.dart';
import 'package:presentation/utils/format.dart';
import 'package:presentation/widgets/paged_table.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Nhật ký" (masters): who changed rights, accounts and records, and when. Read when the tab opens.
class AuditAdmin extends StatefulWidget {
  const AuditAdmin({super.key});

  @override
  State<AuditAdmin> createState() => _AuditAdminState();
}

class _AuditAdminState extends State<AuditAdmin> {
  List<AuditEntry>? _entries;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await AppScope.read(context).auditLog();
      if (mounted) {
        setState(() {
          _entries = list;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  static String _who(AuditEntry e) => e.actor == null ? 'Không rõ' : loginName(e.actor!);

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return AppPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSectionHeader(
          title: 'Nhật ký',
          note: '500 thao tác gần nhất: tài khoản quản trị, mật khẩu, tài khoản câu lạc bộ, VIP, thông báo; đổi tên hoặc xóa câu lạc bộ; '
              'xóa hồ sơ thành viên, giải đấu, kỳ thi; hủy xác nhận lệ phí; sửa hoặc xóa thu chi. Chỉ admin Liên đoàn xem được, '
              'không ai sửa được trên web.',
          trailing: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: AppOutlineButton(key: const ValueKey('audit-reload'), label: 'Tải lại', icon: Icons.refresh_rounded, onPressed: _load),
          ),
        ),
        const SizedBox(height: 14),
        if (_error != null)
          AppNotice(_error!, error: true)
        else if (entries == null)
          const Center(child: CircularProgressIndicator())
        else if (entries.isEmpty)
          Text('Chưa có thao tác nào được ghi.', style: AppTextStyle.muted)
        else
          PagedItems<AuditEntry>(
            id: 'audit',
            unit: 'thao tác',
            searchHint: 'Tìm người làm, thao tác, tên',
            items: entries,
            searchOf: (e) => [_who(e), e.action, e.target, e.detail].nonNulls.join(' '),
            perPage: 15,
            builder: (rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final e in rows)
                Container(
                  key: ValueKey('audit:${e.id}'),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: UIColor.lineSoft))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text([e.action, ?e.target].join(': '), style: AppTextStyle.bodyStrong),
                    if (e.detail != null) Text(e.detail!, style: AppTextStyle.body),
                    Text('${_who(e)} · ${formatDateTime(e.at.toLocal())}', style: AppTextStyle.small),
                  ]),
                ),
            ]),
          ),
      ]),
    );
  }
}
