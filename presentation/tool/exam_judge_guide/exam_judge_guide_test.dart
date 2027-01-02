// Renders the picture guide for grading a belt exam with the judges' phones: the club divides the
// candidates into groups and opens one link per judge, each judge marks on their phone (scores picked
// from buttons, then "Đạt" / "Không đạt"), and the club takes the judges' average, shows the results on
// a big screen and sends the sheet. The pages are drawn by tool/guide_kit/guide_kit.dart.
//
//   cd presentation
//   flutter test tool/exam_judge_guide/exam_judge_guide_test.dart --dart-define=EXAM_JUDGE_GUIDE_OUT=<absolute folder>
//
// Without EXAM_JUDGE_GUIDE_OUT the test is skipped. All data is made up: the clubs, judges and candidates.

import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/fake_repository.dart';
import '../guide_kit/guide_kit.dart';

const _out = String.fromEnvironment('EXAM_JUDGE_GUIDE_OUT');

/// `--dart-define=EXAM_JUDGE_GUIDE_TABLET=true` shoots the site on an upright tablet instead of a phone.
const _tablet = bool.fromEnvironment('EXAM_JUDGE_GUIDE_TABLET');
const _device = _tablet ? 'máy tính bảng' : 'điện thoại';
const _deviceCaps = _tablet ? 'MÁY TÍNH BẢNG' : 'ĐIỆN THOẠI';

const _book = GuideBook(
  heading: 'HƯỚNG DẪN DÀNH CHO CÂU LẠC BỘ VÀ GIÁM KHẢO',
  coverTitle: 'HƯỚNG DẪN SỬ DỤNG WEBSITE',
  coverAudience: 'CHẤM THI THĂNG ĐAI BẰNG $_deviceCaps',
  fileName: _tablet ? 'Hướng dẫn chấm thi thăng đai bằng máy tính bảng' : 'Hướng dẫn chấm thi thăng đai bằng điện thoại',
  pdfTitle: 'Hướng dẫn chấm thi thăng đai bằng $_device: chia nhóm, link giám khảo, chiếu kết quả',
  coverNote: 'Ảnh chụp từ website với dữ liệu mẫu: tên câu lạc bộ, giám khảo và thí sinh đều là ví dụ.',
  parts: [
    ('CÂU LẠC BỘ CHUẨN BỊ', 'Mở bảng chấm thi, chia thí sinh thành các nhóm thi và tạo link, mã QR cho từng giám khảo.'),
    ('GIÁM KHẢO CHẤM TRÊN $_deviceCaps', 'Quét mã QR, chấm các phần được giao bằng cách chạm chọn điểm, kết luận tự điền theo điểm, rồi sang nhóm tiếp theo.'),
    ('LẤY ĐIỂM VÀ CHIẾU KẾT QUẢ', 'Lấy điểm trung bình của các giám khảo, lưu bảng chấm, chiếu kết quả lên TV và gửi Liên đoàn.'),
  ],
);

const _people = [
  'Nguyễn Thị Mẫu An', 'Trần Văn Mẫu Bình', 'Lê Thị Mẫu Chi', 'Phạm Văn Mẫu Dũng', 'Hoàng Thị Mẫu Giang', 'Vũ Văn Mẫu Hải', //
  'Đặng Thị Mẫu Khánh', 'Bùi Văn Mẫu Long', 'Đỗ Thị Mẫu Minh', 'Hồ Văn Mẫu Nam', 'Ngô Thị Mẫu Oanh', 'Dương Văn Mẫu Phúc',
];

/// Exam `e2` of the coach's club, twelve candidates, judged by three judges on their own links.
FakeRepository judgeGuideDemo() {
  final repo = FakeRepository();
  for (final (i, c) in repo.clubList.indexed.toList()) {
    if (c.id == 'c1') repo.clubList[i] = const Club(id: 'c1', name: 'CLB Karate Mẫu');
    if (c.id == 'c2') repo.clubList[i] = const Club(id: 'c2', name: 'CLB Karate Mẫu Hai');
  }
  for (final (i, c) in repo.contactList.indexed.toList()) {
    if (c.id == 'c1') repo.contactList[i] = const ClubContact(id: 'c1', name: 'CLB Karate Mẫu');
    if (c.id == 'c2') repo.contactList[i] = const ClubContact(id: 'c2', name: 'CLB Karate Mẫu Hai');
  }
  repo.examList.add(BeltExam(
    id: 'e2',
    name: 'Kỳ thi thăng đai CLB Karate Mẫu (kỳ thi mẫu)',
    // the links opened in the guide last until tonight: the exam is today
    examDate: DateTime.now(),
    examTime: '08:00',
    location: 'Nhà tập mẫu',
    clubId: 'c1',
    guestClubIds: const ['c2'],
    status: ExamStatus.confirmed,
    resultsDue: DateTime.now().add(const Duration(days: 10)),
    judgeLinks: true,
    judges: const [
      ExamJudge(name: 'Nguyễn Văn Mẫu', role: 'Trưởng ban'),
      ExamJudge(salutation: 'Bà', name: 'Trần Thị Thử', role: 'Phó ban'),
      ExamJudge(name: 'Lê Văn Ví Dụ'),
    ],
  ));
  for (final (i, name) in _people.indexed) {
    final (current, target) = i < 7 ? ('Đai trắng', 'Đai vàng') : ('Đai vàng', 'Đai cam');
    repo.entryList.add(BeltExamEntry(
      id: 'g$i',
      examId: 'e2',
      clubId: i % 4 == 3 ? 'c2' : 'c1',
      fullName: name,
      birthYear: 2012 + i % 5,
      gender: i.isEven ? 'Nữ' : 'Nam',
      currentBelt: current,
      targetBelt: target,
      createdAt: DateTime(2026, 12, 1, 8, i),
    ));
  }
  return repo;
}

Finder _k(String key) => find.byKey(ValueKey(key));

/// The first judge cell of [part] on the page, and its candidate's id.
String _firstEntry(String part) {
  final key = find
      .byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('judge-mark:') &&
          (w.key! as ValueKey<String>).value.endsWith('|$part'))
      .evaluate()
      .first
      .widget
      .key! as ValueKey<String>;
  return key.value.substring('judge-mark:'.length, key.value.length - part.length - 1);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_out.isEmpty) return;
    await loadGuideFonts();
  });

  testWidgets('Hướng dẫn chấm thi thăng đai bằng điện thoại', (tester) async {
    final repo = judgeGuideDemo();
    final files = <String, Uint8List>{};
    final g = Guide(tester, repo, _book, files: files, login: FakeRepository.coachEmail, tablet: _tablet);
    debugDisableShadows = false;
    try {
      await useLiveLook(tester, repo, files);
      await g.open();
      await g.signInAs(FakeRepository.coachEmail);
      g.part(0);
      await _prepare(g);
      g.part(1);
      await _judge(g);
      g.part(2);
      await _results(g);
      await g.save(_out);
    } finally {
      debugNetworkImageHttpClientProvider = null;
      debugDisableShadows = true;
    }
  }, skip: _out.isEmpty, timeout: const Timeout(Duration(minutes: 10)));
}

Future<void> _openSheet(Guide<FakeRepository> g) async {
  g.state.openExam('e2');
  await g.settle();
  final open = _k('exam-marks');
  await g.reveal(open, alignment: 0.5);
  await g.tap(open);
}

Future<void> _prepare(Guide<FakeRepository> g) async {
  g.state.openExam('e2');
  await g.settle();
  final open = _k('exam-marks');
  await g.reveal(open, alignment: 0.5);
  await g.shot(
    'Mở bảng chấm thi',
    'Trưởng CLB, HLV hoặc trợ giảng của **câu lạc bộ mở kỳ thi** vào **“Thi thăng đai”**, mở kỳ thi đã được Liên đoàn xác nhận, '
        'rồi bấm **“Bảng chấm thi”**. Bảng này mở được từ khi Liên đoàn đặt **hạn nhận kết quả**.',
    boxes: [g.rect(open)],
  );
  await g.tap(open);
  final groups = _k('mark-groups');
  final links = _k('mark-judge-links');
  await g.reveal(groups, alignment: 0.3);
  await g.shot(
    'Các nút của bảng chấm thi',
    'Có hai cách chấm: **giám khảo chấm trên $_device** (hướng dẫn này) hoặc câu lạc bộ **tự nhập điểm cuối cùng** theo bảng giấy '
        'như trước. Chấm bằng $_device thì làm theo thứ tự: **“Chia nhóm thi”**, rồi **“Link cho giám khảo”**. Nút **“Link cho giám khảo”** '
        'chỉ có khi **admin Liên đoàn đã cho phép** kỳ thi; chưa thấy nút thì nhắn Liên đoàn.',
    boxes: [g.rect(groups), g.rect(links)],
  );

  await g.tap(groups);
  final divide = _k('exam-group-divide');
  await g.shot(
    'Chia nhóm thi',
    'Chọn **mỗi nhóm nhiều nhất** bao nhiêu người và **số sàn thi**, rồi bấm **“Chia nhóm”**. Mỗi nhóm chỉ gồm thí sinh '
        '**cùng cấp đai**, xếp theo **tuổi gần nhau**, và mỗi thí sinh có một **số báo danh**.',
    boxes: [g.union([_k('exam-group-size'), _k('exam-group-mats')]), g.rect(divide)],
  );
  await g.tap(divide);
  final first = _k('exam-group:1');
  await g.reveal(first, alignment: 0.2);
  await g.shot(
    'Xem và sửa các nhóm',
    'Mỗi thẻ là một nhóm: cấp đai, sàn thi và danh sách theo số báo danh. Bấm **mũi tên** để đổi thứ tự, hoặc chuyển một thí sinh '
        '**sang nhóm khác**. Người ghi tên muộn được thêm vào nhóm ít người nhất của cấp đai đó, các nhóm khác giữ nguyên.',
    boxes: [g.rect(first)],
  );
  final save = _k('exam-groups-save');
  await g.reveal(_k('exam-group-print'), alignment: 0.6);
  await g.shot(
    'Lưu và in danh sách nhóm',
    'Bấm **“Lưu”**. Ở **“In danh sách”** chọn một nhóm hoặc tất cả các nhóm để **in**, **tải Word** hoặc **PDF** cho bàn giám khảo '
        'và để gọi thí sinh vào sàn.',
    boxes: [g.rect(_k('exam-group-print')), g.rect(save)],
  );
  await g.tap(save);
  await g.closeDialogs();

  await _openSheet(g);
  await g.tap(_k('mark-judge-links'));
  await g.tap(_k('judge-count:3'));
  await g.shot(
    'Link cho giám khảo',
    'Chọn **số giám khảo** (1 đến 7). Tên giám khảo lấy theo thứ tự **Ban giám khảo** của kỳ thi. Chọn link **dùng trong** '
        '“Hết hôm nay”, “Hết ngày mai” hoặc “3 ngày”, rồi bấm **“Tạo link”**.',
    boxes: [g.rect(_k('judge-count:3')), g.rect(_k('judge-days:1')), g.rect(_k('judge-links-open'))],
  );
  // judge 3 marks Kumite, Kihon and Thể lực only
  for (final p in const ['kata', 'waza']) {
    await g.tap(_k('judge-part:3:$p'));
  }
  final plan = _k('judge-plan:3');
  await g.reveal(plan, alignment: 0.5);
  await g.shot(
    'Phân công chấm',
    'Ở **“Phân công chấm”**, mỗi giám khảo có 5 nút **Kata, Waza, Kumite, Kihon, Thể lực**; mặc định chấm **cả 5 phần**. Bấm để bỏ '
        'hoặc thêm phần; mỗi giám khảo chấm ít nhất một phần. Phần nào chưa giao cho ai, câu lạc bộ **tự nhập điểm** ở bảng chấm thi. '
        'Sau khi tạo link vẫn đổi được trên thẻ của từng giám khảo, không cần link mới.',
    boxes: [g.rect(plan)],
  );
  await g.tap(_k('judge-links-open'));
  final card = _k('judge-link:1');
  await g.reveal(card, alignment: 0.2);
  await g.shot(
    'Mỗi giám khảo một mã QR',
    'Mỗi giám khảo có **một mã QR** và **một link riêng**. Đưa đúng mã cho đúng người: giám khảo quét bằng camera $_device, '
        '**không cần tài khoản**. Bấm **“Sao chép link”** để gửi qua Zalo. Dòng **“Đã chấm …”** cho biết mỗi giám khảo đã chấm bao nhiêu thí sinh.',
    boxes: [g.rect(card)],
  );
  await g.closeDialogs();
}

Future<void> _judge(Guide<FakeRepository> g) async {
  final link = g.repo.judgeLinkList.firstWhere((l) => l.judge == 1);
  await g.open(location: Uri.parse('https://$guideSite/cham-thi/${link.token}'));
  await g.shot(
    'Trang chấm thi của giám khảo',
    'Quét mã là mở trang chấm của mình: tên kỳ thi, **giám khảo số mấy** và số thí sinh **đã chấm** ở góc trên. Trang mở ở '
        '**nhóm đang thi**; đổi nhóm ở ô chọn nhóm, hoặc gõ tên để tìm nhanh. Trang chỉ hiện **các phần được giao** cho giám khảo đó.',
    boxes: [g.rect(_k('judge-page-label')), g.rect(_k('judge-page-count'))],
  );
  final entry = _firstEntry('kata');
  final cell = _k('judge-mark:$entry|kata');
  await g.tap(cell);
  await g.shot(
    'Chạm vào ô rồi chọn điểm',
    'Chạm vào ô của một phần (**Kata, Waza, Kumite, Kihon, Thể lực**): bảng điểm hiện lên từ **10 xuống 0**, bước **0,5**. '
        '**Nút xanh là đạt** (từ 5 điểm), nút đỏ là không đạt. Chạm một nút là xong, **điểm tự lưu**.',
    boxes: [g.rect(_k('judge-score:7,5'))],
  );
  await g.tap(_k('judge-score:7,5'));
  for (final (p, s) in const [('waza', '7'), ('kumite', '6,5'), ('kihon', '8'), ('the_luc', '7')]) {
    final part = ExamPart.values.firstWhere((x) => x.value == p);
    await g.tap(_k('judge-mark:$entry|${part.name}'));
    await g.tap(_k('judge-score:$s'));
  }
  final verdict = _k('judge-verdict:$entry:true');
  await g.reveal(verdict, alignment: 0.4);
  await g.shot(
    'Kết luận tự điền theo điểm',
    'Chấm đủ các phần được giao, **“Kết luận”** tự chọn **Đạt** (mọi phần từ 5 trở lên) hoặc **Không đạt**. '
        'Giám khảo vẫn bấm đổi được nếu đánh giá khác với điểm. Nếu Ban giám khảo chỉ chấm Đạt / Không đạt, chọn **“Cách ghi: Đạt / Không đạt”** ở trên: chạm vào ô '
        'là Đạt, chạm lần nữa là Không đạt, cho mọi phần.',
    boxes: [g.rect(verdict), g.rect(_k('judge-verdict:$entry:false'))],
  );
  await g.shot(
    'Thí sinh đã chấm xong',
    'Thẻ có **dấu tích xanh** khi đủ điểm các phần được giao và kết luận; số **“đã chấm”** ở góc trên tăng lên. Muốn sửa, chạm lại vào ô điểm '
        'hoặc chọn điểm khác, hay bấm **“Xóa điểm”**. Sửa được cho tới khi câu lạc bộ gửi bảng chấm cho Liên đoàn.',
    boxes: [g.rect(_k('judge-entry:$entry'))],
  );
  final next = _k('judge-next-group');
  if (next.evaluate().isNotEmpty) {
    await g.reveal(next, alignment: 0.7);
    await g.shot(
      'Sang nhóm tiếp theo',
      'Chấm xong cả nhóm, bấm **“Sang Nhóm …”** ở cuối trang để chấm nhóm kế tiếp. Mất mạng giữa chừng thì tải lại trang: '
          'điểm đã lưu vẫn còn.',
      boxes: [g.rect(next)],
    );
  }

  // every judge marks every candidate (made-up marks)
  final entries = [for (final e in g.repo.entryList) if (e.examId == 'e2') e.id!];
  for (final l in g.repo.judgeLinkList.where((l) => l.examId == 'e2')) {
    for (final (i, id) in entries.indexed) {
      final low = i == 5;
      await g.repo.saveExamJudgeMarks(
        l.token,
        id,
        {
          for (final (p, part) in ExamPart.values.indexed)
            if (l.parts.contains(part)) part: ExamMark.score(low && p == 2 ? 4 : 6 + (i + p + l.judge) % 5 / 2),
        },
        verdict: !low,
      );
    }
  }
}

Future<void> _results(Guide<FakeRepository> g) async {
  await g.open();
  await g.signInAs(FakeRepository.coachEmail);
  await _openSheet(g);
  final pull = _k('mark-judge-pull');
  await g.reveal(pull, alignment: 0.3);
  await g.shot(
    'Lấy điểm giám khảo',
    'Khi các giám khảo chấm xong (xem **“Đã chấm …”** ở “Link cho giám khảo”), bấm **“Lấy điểm giám khảo”** trong bảng chấm thi.',
    boxes: [g.rect(pull)],
  );
  await g.tap(pull);
  await g.shot(
    'Điểm trung bình, kết luận theo số đông',
    'Điểm mỗi phần là **trung bình** điểm các giám khảo **chấm phần đó**. Kết quả **Đạt / Không đạt** theo **số đông giám khảo** của từng '
        'phần, có phần Không đạt là **Không đạt**; nếu hòa, hoặc chưa ai kết luận, thì tính theo điểm. Bấm **“Lấy điểm”**.',
    boxes: [g.rect(guideButton(find.text('Lấy điểm')))],
  );
  await g.tap(guideButton(find.text('Lấy điểm')));
  final save = _k('mark-save');
  final firstRow = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('mark-result:'));
  await g.reveal(firstRow, alignment: 0.5);
  await g.shot(
    'Xem lại rồi lưu tạm',
    'Bảng chấm đã có điểm và kết quả của từng thí sinh. **Xem lại**, sửa nếu Ban giám khảo quyết định khác (chọn lại kết quả, '
        'Thủ khoa, Á khoa…), rồi bấm **“Lưu tạm”** ở cuối bảng.',
    boxes: [g.rect(firstRow), g.rect(save)],
  );
  await g.tap(save);

  final project = _k('mark-project');
  await g.reveal(project, alignment: 0.3);
  await g.tap(project);
  await g.shot(
    'Chiếu kết quả lên TV',
    'Bấm **“Chiếu kết quả”**, rồi **“Mở màn hình chiếu”** và kéo cửa sổ đó sang TV hoặc máy chiếu. Bật **“Tự động chiếu”**: màn hình '
        'lần lượt chiếu các nhóm đã có đủ kết quả, **nhóm vừa chấm xong tự lên**, không cần bấm từng nhóm. Màn hình chỉ hiện **Đạt**, không hiện điểm.',
    boxes: [g.rect(_k('result-open-screen')), g.rect(_k('result-auto'))],
  );
  final honors = find.text('Công bố cuối kỳ thi');
  if (honors.evaluate().isNotEmpty) {
    await g.reveal(honors, alignment: 0.2);
    await g.shot(
      'Công bố thủ khoa, á khoa',
      'Cuối kỳ thi, Ban giám khảo chọn **thủ khoa**, **á khoa** (danh sách xếp theo điểm trung bình). Bấm lần đầu màn hình chỉ hiện '
          '**danh hiệu**, bấm lần nữa mới hiện **tên**.',
      boxes: [g.rect(honors, pad: 10)],
    );
  }
  await g.closeDialogs();
  await _openSheet(g);
  final send = _k('mark-send');
  await g.reveal(send, alignment: 0.8);
  await g.shot(
    'Gửi Liên đoàn',
    'Cuối cùng bấm **“Gửi Liên đoàn”** và gửi kèm **ảnh chụp bảng giấy có chữ ký giám khảo**. Gửi rồi thì bảng chấm khóa lại, link '
        'giám khảo chỉ còn xem được điểm. Bảng này là **đề xuất**: Liên đoàn đối chiếu rồi mới công nhận kết quả.',
    boxes: [g.rect(send)],
  );
}
