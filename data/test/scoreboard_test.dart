import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('KumiteBout', () {
    test('scores add up by technique, and the first score of the bout brings SENSHU', () {
      final b = const KumiteBout().score(Side.ao, 1).score(Side.aka, 3).score(Side.aka, 2);
      expect((b.aka.points, b.aka.ippon, b.aka.wazaAri, b.aka.yuko), (5, 1, 1, 0));
      expect((b.ao.points, b.ao.yuko), (1, 1));
      expect(b.senshu, Side.ao);
      expect(b.finished, isFalse);
    });

    test('a lead of eight points ends the bout', () {
      var b = const KumiteBout().score(Side.ao, 3);
      for (final v in [3, 3, 3, 3]) {
        b = b.score(Side.aka, v);
      }
      expect(b.aka.points - b.ao.points, 9);
      expect((b.winner, b.win), (Side.aka, KumiteWin.lead));
      expect(b.score(Side.ao, 3).ao.points, 3, reason: 'nothing changes after the end');
    });

    test('at time-up: more points, then SENSHU, then more IPPON, then more WAZA-ARI, then HANTEI', () {
      expect(const KumiteBout().score(Side.aka, 2).score(Side.ao, 1).timeUp().win, KumiteWin.points);
      final senshu = const KumiteBout().score(Side.ao, 1).score(Side.aka, 1).timeUp();
      expect((senshu.winner, senshu.win), (Side.ao, KumiteWin.senshu));
      // SENSHU withdrawn early: the IPPON decides between 3–3
      final ippon = const KumiteBout().score(Side.aka, 1).withdrawSenshu(lastSeconds: false).score(Side.aka, 2).score(Side.ao, 3).timeUp();
      expect((ippon.winner, ippon.win), (Side.ao, KumiteWin.ippon));
      final none = const KumiteBout().timeUp();
      expect(none.awaitingHantei, isTrue);
      expect(none.finished, isFalse);
      expect(none.score(Side.aka, 1).aka.points, 0, reason: 'no scoring while the panel votes');
      expect((none.hantei(Side.aka).winner, none.hantei(Side.aka).win), (Side.aka, KumiteWin.hantei));
      expect(const KumiteBout().setAllowDraw(true).timeUp().win, KumiteWin.draw);
    });

    test('SENSHU withdrawn in the last 15 seconds can no longer be given', () {
      final b = const KumiteBout().score(Side.aka, 1).withdrawSenshu(lastSeconds: true);
      expect(b.senshu, isNull);
      expect(b.giveSenshu(Side.ao).senshu, isNull);
      final early = const KumiteBout().score(Side.aka, 1).withdrawSenshu(lastSeconds: false);
      expect(early.giveSenshu(Side.ao).senshu, Side.ao);
    });

    test('warnings go up to HANSOKU, which loses the bout; SHIKKAKU and KIKEN too', () {
      var b = const KumiteBout().penalize(Side.aka, 3).penalize(Side.aka, 4);
      expect(b.aka.penalty, 4);
      expect(b.finished, isFalse);
      b = b.penalize(Side.aka, 5);
      expect((b.winner, b.win), (Side.ao, KumiteWin.hansoku));
      expect((const KumiteBout().disqualify(Side.ao).winner, const KumiteBout().disqualify(Side.ao).win), (Side.aka, KumiteWin.shikkaku));
      expect(const KumiteBout().disqualify(Side.ao, kiken: true).win, KumiteWin.kiken);
    });

    test('a score given by mistake is taken back by its technique, and only one that was given', () {
      final b = const KumiteBout().score(Side.aka, 2).score(Side.aka, 1);
      final c = b.cancel(Side.aka, 2);
      expect((c.aka.points, c.aka.wazaAri, c.aka.yuko, c.senshu), (1, 0, 1, Side.aka));
      expect(identical(c.cancel(Side.aka, 3), c), isTrue);
      expect(identical(c.cancel(Side.ao, 1), c), isTrue);
    });

    test('round-trips through JSON', () {
      final b = const KumiteBout().score(Side.aka, 3).penalize(Side.ao, 2).setAllowDraw(true);
      final back = KumiteBout.fromJson(b.toJson());
      expect((back.aka.points, back.aka.ippon, back.ao.penalty, back.senshu, back.allowDraw), (3, 1, 2, Side.aka, true));
    });
  });

  group('KataBout', () {
    test('the majority of flags wins; a disqualified side loses', () {
      const b = KataBout();
      expect(b.winner, isNull);
      expect(b.announce().announced, isFalse, reason: 'nothing to announce yet');
      expect((b.setFlags(3).winner, b.setFlags(3).aoFlags), (Side.aka, 2));
      expect(b.setFlags(2).winner, Side.ao);
      expect(b.setJudges(7).setFlags(4).winner, Side.aka);
      expect(b.disqualify(Side.aka).winner, Side.ao);
      final back = KataBout.fromJson(b.setFlags(1).announce().toJson());
      expect((back.akaFlags, back.announced, back.winner), (1, true, Side.ao));
    });
  });

  group('BoutClock', () {
    test('counts down while running and stops at zero', () {
      final t0 = DateTime(2026, 12, 14, 9);
      final c = const BoutClock(durationMs: 90000).start(t0);
      expect(c.left(t0.add(const Duration(seconds: 10))), 80000);
      final stopped = c.stop(t0.add(const Duration(seconds: 30)));
      expect((stopped.running, stopped.left(t0.add(const Duration(hours: 1)))), (false, 60000));
      expect(c.left(t0.add(const Duration(minutes: 5))), 0);
      expect(formatBoutTime(60000), '1:00');
      expect(formatBoutTime(14200), '0:15');
      expect(formatBoutTime(0), '0:00');
      expect(formatBoutTimeFine(14237), ('0:14', '.23'));
      expect(formatBoutTimeFine(120000), ('2:00', '.00'));
      expect(formatBoutTimeFine(-5), ('0:00', '.00'));
      expect(parseBoutTime('1:23'), 83000);
      expect(parseBoutTime(' 1:23.45 '), 83450);
      expect(parseBoutTime('0:14,5'), 14500);
      expect(parseBoutTime('45'), 45000);
      expect(parseBoutTime('90'), 90000);
      expect(parseBoutTime('1:75'), isNull);
      expect(parseBoutTime('21:00'), isNull);
      expect(parseBoutTime('abc'), isNull);
      expect(parseBoutTime(''), isNull);
    });

    test('a big screen keeps counting from when the control window sent the time', () {
      final t0 = DateTime(2026, 12, 14, 9);
      final sent = const BoutClock(durationMs: 120000).start(t0).toJson(t0.add(const Duration(seconds: 20)));
      final screen = BoutClock.fromJson(sent);
      expect(screen.left(t0.add(const Duration(seconds: 25))), 95000);
      final frame = ScoreboardFrame.fromJson(ScoreboardFrame(title: 'Giải', aka: const BoardCompetitor(name: 'A'), clock: screen).toJson(t0));
      expect((frame.title, frame.aka.name, frame.kata), ('Giải', 'A', false));
    });  });

  group('TeamMatch', () {
    KumiteBout won(Side s, int points) => const KumiteBout().score(s, points).timeUp();

    test('more bouts won wins, and the match ends once the other team cannot catch up', () {
      var m = const TeamMatch(bouts: 5);
      m = m.record(TeamBout.of(won(Side.aka, 3), akaMember: 'A1', aoMember: 'B1'));
      m = m.record(TeamBout.of(won(Side.aka, 2)));
      expect((m.winner, m.nextBout, m.remaining), (null, 3, 3));
      m = m.record(TeamBout.of(won(Side.aka, 1)));
      expect((m.winner, m.reason, m.nextBout), (Side.aka, 'Thắng sớm 3–0 trận', 0));
    });

    test('equal bouts: more points across won and lost bouts; still equal: an extra bout by HANTEI', () {
      const draw = KumiteBout(allowDraw: true);
      var m = const TeamMatch(bouts: 3)
          .record(TeamBout.of(won(Side.aka, 3)))
          .record(TeamBout.of(won(Side.ao, 2)))
          .record(TeamBout.of(draw.timeUp()));
      expect((m.wins(Side.aka), m.wins(Side.ao), m.points(Side.aka), m.points(Side.ao)), (1, 1, 3, 2));
      expect((m.winner, m.reason), (Side.aka, 'Bằng 1–1 trận, hơn điểm 3–2'));

      m = const TeamMatch(bouts: 2).record(TeamBout.of(won(Side.aka, 2))).record(TeamBout.of(won(Side.ao, 2)));
      expect((m.winner, m.needsExtra), (null, true));
      m = m.record(TeamBout.of(const KumiteBout().timeUp().hantei(Side.ao), extra: true));
      expect((m.winner, m.reason, m.finished), (Side.ao, 'Thắng trận phụ', true));
    });

    test('a member out by KIKEN, HANSOKU or SHIKKAKU counts 0 to 8', () {
      final b = TeamBout.of(const KumiteBout().score(Side.aka, 3).score(Side.ao, 1).penalize(Side.aka, 5));
      expect((b.akaPoints, b.aoPoints, b.winner, b.win), (0, 8, Side.ao, KumiteWin.hansoku));
    });

    test('round-trips through JSON inside the frame, and goes away with copyWith(team: null)', () {
      final m = const TeamMatch(bouts: 3).record(TeamBout.of(won(Side.ao, 2), akaMember: 'A', aoMember: 'B'));
      final f = ScoreboardFrame.fromJson(ScoreboardFrame(team: m).toJson(DateTime(2026)));
      expect((f.team!.bouts, f.team!.results.single.aoMember, f.team!.wins(Side.ao)), (3, 'B', 1));
      expect(f.copyWith(team: null).team, isNull);
      expect(f.copyWith(round: 'x').team, isNotNull);
    });
  });

  group('KataRule', () {
    test('WKF: a new kata each round for the first five rounds, never twice in a row, never three times', () {
      const rule = KataRule();
      final four = ['Unsu', 'Jion', 'Seipai', 'Anan'];
      expect(rule.check(four, '099 Unsu'), contains('5 vòng đầu'));
      expect(rule.check(four, 'Kanku Dai'), isNull);
      final five = [...four, 'Kanku Dai'];
      expect(rule.check(five, 'Unsu'), isNull); // round 6
      expect(rule.check(five, 'Kanku Dai'), contains('hai vòng liền nhau'));
      expect(rule.check([...five, 'Unsu', 'Jion'], 'Unsu'), contains('2 lần'));
      // under 14: four different kata, then repeats
      expect(rule.check(four, 'Unsu', under14: true), isNull);
      // the medal round takes any kata not yet performed twice
      expect(rule.check(['Unsu'], 'Unsu', medalRound: true), isNull);
      expect(rule.check(['Unsu', 'Jion', 'Unsu'], 'Unsu', medalRound: true), contains('2 lần'));
    });

    test('a tournament may forbid every repeat, or allow them all', () {
      expect(const KataRule(repeat: KataRepeat.never).check(['A', 'B', 'C', 'D', 'E', 'F'], 'a'), isNotNull);
      expect(const KataRule(repeat: KataRepeat.free).check(['Unsu'], 'Unsu'), isNull);
      final r = KataRule.fromJson(const KataRule(repeat: KataRepeat.never, distinctRounds: 3).toJson());
      expect((r.repeat, r.distinctRounds, r.distinctRoundsUnder14), (KataRepeat.never, 3, 4));
    });

    test('the WKF list has its 102 kata in order, and names compare without the number', () {
      expect(kWkfKata.length, 102);
      expect((kWkfKataLabels.first, wkfKataLabel(67), kWkfKataLabels.last), ('001 Anan', '068 Papuren', '102 Wanshu'));
      expect(kataKey('099 Unsu'), kataKey('unsu'));
      expect(kataKey('Seienchin (Seiyunchin)'), isNot(kataKey('Seichin')));
    });
  });
}
