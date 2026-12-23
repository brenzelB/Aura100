import 'dart:async';

import 'package:aura_quest/features/challenges/application/saved_or_fresh.dart';
import 'package:aura_quest/features/challenges/data/quest_snapshot.dart';
import 'package:aura_quest/features/challenges/domain/challenge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _quest = Challenge(
  id: 'q',
  creatorId: 'u',
  title: 'Gym',
  description: 'Three times a week',
  durationDays: 60,
  auraGain: 100,
  auraPenalty: 25,
  maxStrikes: 3,
  startsOn: DateTime.utc(2026, 12, 7),
  createdAt: DateTime.utc(2026, 12, 7, 9),
  checkinPeriod: CheckinPeriod.weekly,
  checkinsPerPeriod: 3,
  mode: QuestMode.lastManStanding,
  goalType: GoalType.progress,
  tracking: QuestTracking.clock,
  targetValue: 90,
  unit: 'min',
  activeWeekdays: const [1, 3, 5],
  isEndless: true,
  startedAt: DateTime.utc(2026, 12, 7, 10),
  checkedInToday: true,
  checkInsInPeriod: 2,
  progressInPeriod: 45.5,
  myAura: 300,
  strikesUsed: 1,
  periodsMissed: 2,
  memberCount: 4,
  joinedOn: DateTime.utc(2026, 12, 8),
  ownedBenefits: const ['Title Badge'],
  myTeam: 'red',
  attacksEnabled: false,
  comebackNeeded: true,
);

class _Offline implements Exception {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const store = QuestSnapshotStore(userId: 'u', backendUrl: 'https://a');
  final saved = DateTime.utc(2026, 12, 23, 20);

  group('the copy on this device', () {
    test('brings a quest back unchanged on the same day', () async {
      await store.saveQuests([_quest], now: saved);
      final back = (await store.loadQuests(now: saved))!.single;
      expect(back.toSnapshot(), _quest.toSnapshot());
    });

    test('a new day reopens today, a new period clears its totals', () async {
      await store.saveQuests([_quest], now: saved);
      final tomorrow =
          (await store.loadQuests(now: DateTime.utc(2026, 12, 24)))!.single;
      expect(tomorrow.checkedInToday, isFalse);
      expect(tomorrow.progressInPeriod, 45.5);
      final nextWeek =
          (await store.loadQuests(now: DateTime.utc(2026, 12, 28)))!.single;
      expect(nextWeek.progressInPeriod, 0);
      expect(nextWeek.checkInsInPeriod, 0);
      expect(nextWeek.myAura, 300);
    });

    test('never crosses accounts or servers, and goes at sign-out', () async {
      await store.saveQuests([_quest]);
      expect(
          await const QuestSnapshotStore(userId: 'v', backendUrl: 'https://a')
              .loadQuests(),
          isNull);
      expect(
          await const QuestSnapshotStore(userId: 'u', backendUrl: 'https://b')
              .loadQuests(),
          isNull);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pending_checkins_v2_x', 'keep');
      await QuestSnapshotStore.clearAll();
      expect(await store.loadQuests(), isNull);
      expect(prefs.getString('pending_checkins_v2_x'), 'keep');
    });

    test('keeps check-ins, and shrugs off a broken file', () async {
      final day = DateTime.utc(2026, 12, 22);
      await store.saveCheckIns({
        'q': {day: day.add(const Duration(hours: 9))}
      });
      expect((await store.loadCheckIns())!['q']!.keys.single, day);

      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys().toList()) {
        await prefs.setString(key, '{broken');
      }
      expect(await store.loadCheckIns(), isNull);
    });
  });

  group('server first, saved copy second', () {
    late SavedSlot<String> slot;
    late Future<String> Function() fetch;
    String? onDisk;
    String? written;

    late AutoDisposeFutureProvider<String> provider;
    setUp(() {
      slot = SavedSlot();
      onDisk = null;
      written = null;
      provider = FutureProvider.autoDispose((ref) => freshOrSaved(
            ref,
            slot,
            fetch: () => fetch(),
            readSaved: () async => onDisk,
            save: (v) => written = v,
            isOffline: (e) => e is _Offline,
            patience: const Duration(milliseconds: 20),
          ));
    });

    ProviderContainer listen() {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.listen(provider, (_, __) {}, onError: (_, __) {});
      return container;
    }

    test('a quick answer wins and is saved', () async {
      onDisk = 'old';
      fetch = () async => 'new';
      expect(await listen().read(provider.future), 'new');
      expect(written, 'new');
    });

    test('offline shows the saved copy', () async {
      onDisk = 'old';
      fetch = () async => throw _Offline();
      expect(await listen().read(provider.future), 'old');
    });

    test('offline with nothing saved is an error, not an empty list', () {
      fetch = () async => throw _Offline();
      expect(listen().read(provider.future), throwsA(isA<_Offline>()));
    });

    test('a refusal by the server is never papered over', () {
      onDisk = 'old';
      fetch = () async => throw StateError('refused');
      expect(listen().read(provider.future), throwsStateError);
    });

    test('a slow answer replaces the saved copy, asking only once', () async {
      onDisk = 'old';
      final answer = Completer<String>();
      var calls = 0;
      fetch = () {
        calls++;
        return answer.future;
      };
      final container = listen();
      expect(await container.read(provider.future), 'old');
      answer.complete('new');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(await container.read(provider.future), 'new');
      expect(calls, 1);
    });
  });
}
