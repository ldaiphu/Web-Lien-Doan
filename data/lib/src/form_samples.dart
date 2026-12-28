/// The site's papers filled with made-up data, for the office to read a form and try new wording.
library;

import 'dart:typed_data';

import 'exam_decision.dart';
import 'federation_models.dart';
import 'form_wording.dart';
import 'tournament_report.dart';

class FormSample {
  final Future<Uint8List> Function(DecisionFonts fonts) toPdf;
  final Uint8List Function() toDocx;

  const FormSample(this.toPdf, this.toDocx);
}

const _clubs = ['CLB Karate Mẫu Một', 'CLB Karate Mẫu Hai'];
const _tournament = 'Giải Karate Mẫu mở rộng';
const _judges = [
  ExamJudge(name: 'Nguyễn Văn Mẫu', position: 'Phó Chủ tịch Liên đoàn', role: 'Trưởng ban'),
  ExamJudge(name: 'Trần Văn Mẫu', position: 'Ủy viên Ban chấp hành', role: 'Phó ban'),
  ExamJudge(salutation: 'Bà', name: 'Lê Thị Mẫu', position: 'Huấn luyện viên', role: 'Ủy viên'),
];

/// [form] with made-up names, printed with [wording].
FormSample formSample(OfficialForm form, FormWording wording, {String signerTitle = '', String signerName = '', DateTime? at}) {
  final now = at ?? DateTime.now();
  final day = DateTime(now.year, now.month, now.day).add(const Duration(days: 14));
  FormSample letter(OfficialLetter l) => FormSample(l.toPdf, l.toDocx);
  switch (form) {
    case OfficialForm.examRequest:
      final r = ExamRequest(
        clubName: _clubs.first,
        commune: 'Xã Mẫu',
        location: 'Nhà văn hóa xã Mẫu',
        examDate: day,
        examTime: '08:00',
        serial: 1,
        headName: 'Phạm Văn Mẫu',
        wording: wording,
        createdAt: now,
        rows: [
          for (final (i, level) in const ['Đai vàng', 'Đai cam', 'Đai cam'].indexed)
            ExamRequestRow(
                name: 'Võ Sinh Mẫu ${i + 1}', birthYear: now.year - 12, gender: i == 1 ? 'Nữ' : 'Nam', club: _clubs.first, currentBelt: 'Đai trắng', level: level),
        ],
      );
      return FormSample(r.toPdf, r.toDocx);
    case OfficialForm.examBoard:
      final d = ExamBoardDecision(
        examDate: day,
        examTime: '08:00',
        commune: 'Xã Mẫu',
        location: 'Nhà văn hóa xã Mẫu',
        clubs: _clubs,
        requestSerial: 1,
        requestDate: now,
        judges: _judges,
        signerTitle: signerTitle,
        signerName: signerName,
        wording: wording,
        createdAt: now,
      );
      return FormSample(d.toPdf, d.toDocx);
    case OfficialForm.examResult:
      final d = ExamDecision(
        examDate: day,
        place: 'xã Mẫu, tỉnh Lâm Đồng',
        clubs: _clubs,
        signerTitle: signerTitle,
        signerName: signerName,
        wording: wording,
        createdAt: now,
        rows: ExamDecision.sortRows([
          for (final (i, (level, honor)) in const [('Đai cam', 'Thủ khoa'), ('Đai cam', ''), ('Đai vàng', 'Á khoa'), ('Đai vàng', '')].indexed)
            ExamDecisionRow(name: 'Võ Sinh Mẫu ${i + 1}', birthYear: now.year - 12, club: _clubs[i % 2], level: level, passed: true, honor: honor),
        ]),
      );
      return FormSample(d.toPdf, d.toDocx);
    case OfficialForm.tournamentRequest:
      return letter(tournamentRequestLetter(
        clubName: _clubs.first,
        tournamentName: _tournament,
        startDate: day,
        days: 2,
        location: 'Nhà thi đấu xã Mẫu',
        commune: 'Xã Mẫu',
        expectedAthletes: 200,
        categories: 'Kata cá nhân, đồng đội\nKumite cá nhân, đồng đội',
        headName: 'Phạm Văn Mẫu',
        wording: wording,
        createdAt: now,
      ));
    case OfficialForm.tournamentApproval:
      return letter(tournamentApprovalDecision(
        clubName: _clubs.first,
        tournamentName: _tournament,
        startDate: day,
        days: 2,
        location: 'Nhà thi đấu xã Mẫu',
        commune: 'Xã Mẫu',
        requestDate: now,
        signerTitle: signerTitle,
        signerName: signerName,
        wording: wording,
        createdAt: now,
      ));
    case OfficialForm.tournamentPlan:
      return letter(tournamentPlanDecision(
        tournamentName: _tournament,
        startDate: day,
        days: 2,
        location: 'Nhà thi đấu xã Mẫu',
        signerTitle: signerTitle,
        signerName: signerName,
        wording: wording,
        createdAt: now,
      ));
    case OfficialForm.tournamentCommittee:
      return letter(tournamentCommitteeDecision(
        tournamentName: _tournament,
        members: _judges,
        planNumber: '1',
        planDate: now,
        signerTitle: signerTitle,
        signerName: signerName,
        wording: wording,
        createdAt: now,
      ));
    case OfficialForm.tournamentReport:
      return letter(tournamentReportLetter(
        ReportContent(
          organizer: 'Ban tổ chức giải',
          tournamentName: _tournament,
          time: '02 ngày',
          location: 'Nhà thi đấu xã Mẫu',
          committee: '- Trưởng ban: Ông Nguyễn Văn Mẫu.',
          referees: '- Tổng số: 12 trọng tài.',
          units: '- Tổng số: 10 đoàn, 200 vận động viên.',
          categories: '- Kata và Kumite, cá nhân và đồng đội.',
          results: '- Giải Nhất: CLB Karate Mẫu Một.',
          signerTitle: 'TM. BAN TỔ CHỨC\nTRƯỞNG BAN',
          signerName: 'Nguyễn Văn Mẫu',
          tally: const [ReportMedalRow(rank: 1, name: 'CLB Karate Mẫu Một', gold: 5, silver: 3, bronze: 4)],
        ),
        wording: wording,
        createdAt: now,
      ));
    case OfficialForm.entryList:
      final l = TournamentEntryList(
        tournamentName: _tournament,
        unitName: _clubs.first,
        leaderName: 'Trần Văn Mẫu',
        leaderPhone: '0123 456 789',
        signerName: 'Phạm Văn Mẫu',
        wording: wording,
        createdAt: now,
        sections: [
          EntryListSection('DANH SÁCH NAM', [
            EntryListGroup('Từ 11 đến 15 tuổi', [
              EntryListRow('Kata cá nhân nam', [(name: 'Võ Sinh Mẫu 1', year: now.year - 12, gender: 'Nam')]),
            ]),
          ]),
          EntryListSection('DANH SÁCH NỮ', [
            EntryListGroup('Từ 11 đến 15 tuổi', [
              EntryListRow('Kata cá nhân nữ', [(name: 'Võ Sinh Mẫu 2', year: now.year - 12, gender: 'Nữ')]),
            ]),
          ]),
        ],
      );
      return FormSample(l.toPdf, l.toDocx);
  }
}
