import 'package:aura_quest/features/challenges/domain/challenge.dart';
import 'package:aura_quest/features/challenges/domain/quest_member.dart';
import 'package:aura_quest/features/challenges/domain/quest_symbol.dart';
import 'package:aura_quest/features/challenges/domain/settlement.dart';
import 'package:aura_quest/features/home/domain/home_agenda.dart';
import 'package:aura_quest/features/home/domain/momentum.dart';
import 'package:aura_quest/features/profile/domain/badges.dart';
import 'package:aura_quest/features/profile/domain/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

// Wednesday.
final _today = DateTime.utc(2026, 12, 23);
DateTime _ago(int days) => _today.subtract(Duration(days: days));

Challenge _quest({
  String title = 'Quest',
  int startedAgo = 30,
  int days = 60,
  bool endless = false,
  String status = 'active',
  QuestMode mode = QuestMode.solo,
  CheckinPeriod period = CheckinPeriod.daily,
  GoalType goal = GoalType.check,
  List<int> weekdays = const [1, 2, 3, 4, 5, 6, 7],
}) =>
    Challenge(
      id: 'q',
      creatorId: 'u',
      title: title,
      description: '',
      durationDays: days,
      auraGain: 100,
      auraPenalty: 25,
      maxStrikes: 3,
      startsOn: _ago(startedAgo),
      createdAt: _ago(startedAgo),
      isEndless: endless,
      myStatus: status,
      mode: mode,
      checkinPeriod: period,
      goalType: goal,
      activeWeekdays: weekdays,
    );

Momentum _momentum(List<int> activeAgo, List<Challenge> quests) =>
    Momentum.build(
      activity: {for (final d in activeAgo) _ago(d): 1},
      challenges: quests,
      today: _today,
    );

void main() {
  group('the streak across all quests', () {
    test('today still open does not break it', () {
      final m = _momentum([3, 2, 1], [_quest()]);
      expect(m.current, 3);
      expect(m.loggedToday, isFalse);
      expect(m.week.last.$2, MomentumDay.open);
    });

    test('a missed due day ends it, and the best run is remembered', () {
      final m = _momentum([6, 5, 4, 3, 1, 0], [_quest()]);
      expect(m.current, 2);
      expect(m.best, 4);
      expect(m.isRecord, isFalse);
      expect(m.week.map((d) => d.$2), [
        MomentumDay.active,
        MomentumDay.active,
        MomentumDay.active,
        MomentumDay.active,
        MomentumDay.missed,
        MomentumDay.active,
        MomentumDay.active,
      ]);
    });

    test('days off never break it', () {
      // Monday to Friday; the weekend was two, three and four days ago.
      final m = _momentum([
        5,
        2,
        1
      ], [
        _quest(weekdays: [1, 2, 3, 4, 5])
      ]);
      expect(m.current, 3);
      expect(
          _momentum([6, 2], [_quest(period: CheckinPeriod.weekly)]).current, 2);
    });

    test('a finished quest still vouches for the days it covered', () {
      final m = _momentum([
        6,
        2,
        1
      ], [
        _quest(period: CheckinPeriod.weekly, days: 30, status: 'completed'),
      ]);
      expect(m.current, 3);
    });

    test('idle time without any quest ends it', () {
      expect(_momentum([10, 9, 8], []).current, 0);
      expect(_momentum([10, 9, 8], []).best, 3);
      expect(_momentum([], []).isEmpty, isTrue);
    });
  });

  group('home agenda', () {
    test('a won endless quest asks for nothing any more', () {
      final agenda = HomeAgenda.build(
        challenges: [
          _quest(
              status: 'completed',
              endless: true,
              mode: QuestMode.lastManStanding)
        ],
        checkInsByQuest: const {},
        today: _today,
      );
      expect(agenda.hasAnyQuest, isFalse);
    });
  });

  group('who inherits a quest', () {
    QuestMember member(String name, int joinedAgo,
            {String status = 'active', bool me = false, int aura = 0}) =>
        QuestMember(
          userId: name,
          username: name,
          questAura: aura,
          isOwner: me,
          isMe: me,
          checkedToday: false,
          doneThisPeriod: false,
          checkinsThisPeriod: 0,
          gear: const [],
          status: status,
          joinedAt: _ago(joinedAgo),
        );

    test('the longest-standing player, not the richest', () {
      expect(
          QuestMember.successorOf([
            member('rich', 1, aura: 900),
            member('me', 9, me: true),
            member('lost', 8, status: 'failed'),
            member('veteran', 5),
          ])?.username,
          'veteran');
    });

    test('nobody, when nobody is still playing', () {
      expect(
          QuestMember.successorOf([
            member('me', 9, me: true),
            member('lost', 8, status: 'failed'),
          ]),
          isNull);
    });
  });

  test('quest symbols read the title, then the kind of goal', () {
    expect(QuestSymbol.fromTitle('100 push-ups'), Icons.sports_gymnastics);
    expect(QuestSymbol.fromTitle('Jeden Tag lesen'), Icons.menu_book_outlined);
    expect(QuestSymbol.of(_quest(title: 'Xyz')), Icons.flag_outlined);
    expect(QuestSymbol.of(_quest(title: 'Xyz', goal: GoalType.avoid)),
        Icons.shield_outlined);
  });

  test('badges follow the numbers on the profile', () {
    const stats = PlayerStats(
        questsJoined: 3,
        activeQuests: 1,
        totalCheckins: 100,
        totalAura: 0,
        gearOwned: 0,
        friends: 1);
    final badges = PlayerBadge.build(
        stats: stats,
        trophies: [
          Trophy(
              challengeId: 'q',
              questTitle: 'Lost',
              finalAura: 0,
              completed: false,
              perfect: false,
              finishedAt: _today),
        ],
        bestStreak: 6);
    final earned = {
      for (final b in badges)
        if (b.earned) b.title
    };
    expect(earned, {'First step', 'Better together', 'Centurion'});
    expect(badges.firstWhere((b) => b.title == 'On fire').ratio,
        closeTo(6 / 7, .001));
  });
}
