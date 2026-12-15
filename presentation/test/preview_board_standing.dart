// Local preview of "Ban Thường vụ" for board members on made-up demo data: no Supabase, nothing
// leaves the browser. It starts signed in as the master on "Tổng quan".
//   cd presentation && flutter run -d web-server --web-port 5601 -t test/preview_board_standing.dart
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:ui_kit/ui_kit.dart';

import 'fake_repository.dart';

const _accounts = 'BẢN XEM TRƯỚC · dữ liệu mẫu · mật khẩu ${FakeRepository.password}\n'
    'Đã đăng nhập Master trên "Tổng quan": "Quản lý BCH" → "Sửa" một thành viên → "Thuộc Ban Thường vụ".\n'
    'Bấm tên thành viên trong Ban chấp hành để xem cửa sổ thông tin. Thoát ra để xem như khách.';

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final repo = FakeRepository();
  repo.boardList
    ..clear()
    ..addAll(const [
      BoardMember(
        id: 'b1',
        fullName: 'Nguyễn Văn Mẫu',
        title: 'Chủ tịch Liên đoàn',
        workplace: 'Đơn vị mẫu',
        birthYear: 1970,
        sortOrder: 1,
        standingCommittee: true,
      ),
      BoardMember(
        id: 'b2',
        fullName: 'Trần Văn Thử',
        title: 'Phó Chủ tịch Liên đoàn',
        workplace: 'Đơn vị mẫu',
        birthYear: 1974,
        sortOrder: 2,
        standingCommittee: true,
      ),
      BoardMember(id: 'b3', fullName: 'Lê Thị Ví Dụ', title: 'Phó Chủ tịch Liên đoàn', workplace: 'Đơn vị mẫu', birthYear: 1979, sortOrder: 3),
      BoardMember(
        id: 'b4',
        fullName: 'Phạm Văn Minh Họa',
        title: 'Tổng thư ký Liên đoàn',
        workplace: 'Đơn vị mẫu',
        birthYear: 1981,
        sortOrder: 4,
        standingCommittee: true,
      ),
      BoardMember(id: 'b5', fullName: 'Hoàng Thị Tham Khảo', title: 'Kế toán', workplace: 'Đơn vị mẫu', birthYear: 1985, sortOrder: 5),
      BoardMember(id: 'b6', fullName: 'Vũ Văn Giả Định', title: 'Trưởng ban Kiểm tra', workplace: 'Đơn vị mẫu', birthYear: 1976, sortOrder: 6),
      BoardMember(id: 'b7', fullName: 'Đặng Văn Mô Phỏng', title: 'Ủy viên Ban chấp hành', workplace: 'Đơn vị mẫu', birthYear: 1983, sortOrder: 7),
    ]);

  final state = AppState(repo);
  runApp(Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(children: [
      LienDoanApp(state: state, location: Uri.base),
      Positioned(
        left: 8,
        bottom: 8,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: UIColor.overlay, borderRadius: BorderRadius.circular(8)),
            child: Text(_accounts, style: AppTextStyle.small.copyWith(color: UIColor.onDark)),
          ),
        ),
      ),
    ]),
  ));
  await state.init();
  await state.signIn(FakeRepository.masterEmail, FakeRepository.password);
  state.go(AppPage.overview);
}
