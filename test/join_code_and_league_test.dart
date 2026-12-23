import 'package:aura_quest/features/challenges/data/challenge_repository.dart';
import 'package:aura_quest/features/challenges/domain/quest_preview.dart';
import 'package:aura_quest/features/friends/domain/league.dart';
import 'package:flutter_test/flutter_test.dart';

LeagueEntry _entry(String id, int xp, {int last = 0}) => LeagueEntry(
    userId: id, username: id, xp: xp, activeDays: 1, lastWeekXp: last);

void main() {
  group('join codes', () {
    test('survive the way people pass them on', () {
      expect(JoinCode.normalize(' abcd - efgh '), 'ABCDEFGH');
      expect(JoinCode.isComplete('abcd-efgh'), isTrue);
      expect(JoinCode.isComplete('abcd-efg'), isFalse);
      expect(JoinCode.pretty('ABCDEFGH'), 'ABCD-EFGH');
    });

    test('a preview reads the quest the way the quest list does', () {
      final preview = QuestPreview.fromJson({
        'quest': {
          'id': 'q',
          'creator_id': 'u',
          'title': 'Gym',
          'description': null,
          'duration_days': 30,
          'aura_gain': 100,
          'aura_penalty': 25,
          'max_strikes': 3,
          'starts_on': '2026-12-20',
          'checkin_period': 'weekly',
          'checkins_per_period': 3,
          'created_at': '2026-12-20T08:00:00Z',
        },
        'owner': 'mila',
        'members': 2,
        'already_joined': false,
        'refusal': null,
      });
      expect(preview.quest.checkinsPerPeriod, 3);
      expect(preview.canJoin, isTrue);
    });
  });

  group('the weekly league', () {
    final league = FriendLeague([
      _entry('a', 500, last: 300),
      _entry('b', 200, last: 700),
      _entry('c', 200),
      _entry('d', 0),
    ]);

    test('equal XP shares a place', () {
      expect(league.entries.map(league.rankOf), [1, 2, 2, 4]);
    });

    test('names the gap to the next place up', () {
      expect(league.gapToNext(league.entries[0]), isNull);
      expect(league.gapToNext(league.entries[1]), 300);
      expect(league.gapToNext(league.entries[3]), 200);
    });

    test('crowns last week only when somebody clearly won it', () {
      expect(league.lastWeekWinner?.userId, 'b');
      expect(FriendLeague([_entry('a', 1), _entry('b', 2)]).lastWeekWinner,
          isNull);
      expect(
          FriendLeague([_entry('a', 1, last: 5), _entry('b', 2, last: 5)])
              .lastWeekWinner,
          isNull);
    });

    test('needs company', () {
      expect(FriendLeague([_entry('a', 1)]).isEmpty, isTrue);
      expect(league.isEmpty, isFalse);
    });

    test('ends on Sunday, UTC', () {
      expect(FriendLeague.daysLeft(DateTime.utc(2026, 12, 21)), 7);
      expect(FriendLeague.daysLeft(DateTime.utc(2026, 12, 27, 23)), 1);
    });
  });

  test('the check-in a counting quest adds by itself is not an action', () {
    bool own(String? type) => ChallengeRepository.isOwnCheckIn({
          'checked_on': '2026-12-23',
          'challenges': type == null ? null : {'goal_type': type},
        });
    expect(own('check'), isTrue);
    expect(own('avoid'), isTrue);
    expect(own('progress'), isFalse);
    expect(own(null), isTrue);
  });
}
