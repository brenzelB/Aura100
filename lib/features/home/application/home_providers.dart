import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../challenges/application/challenge_providers.dart';
import '../domain/home_agenda.dart';
import '../domain/momentum.dart';

/// Today's agenda: what's still open, what's done, what's at risk.
///
/// Derived from the quest list + check-ins, so it recomputes only when
/// those actually change (a check-in invalidates both).
final homeAgendaProvider = FutureProvider.autoDispose<HomeAgenda>((ref) async {
  final challenges = await ref.watch(myChallengesProvider.future);
  final checkIns = await ref.watch(myCheckInsProvider.future);
  return HomeAgenda.build(
    challenges: challenges,
    checkInsByQuest: checkIns,
    today: DateTime.now().toUtc(),
  );
});

/// The streak across all quests, for Home and the profile.
///
/// A check-in that is saved on this device but not synced yet counts: the
/// player did the thing, and the rest of Home already shows it as done.
final momentumProvider = FutureProvider.autoDispose<Momentum>((ref) async {
  final challenges = await ref.watch(myChallengesProvider.future);
  final activity = await ref.watch(activityByDayProvider.future);
  final pending = ref.watch(pendingCheckInsProvider);
  return Momentum.build(
    activity: {
      ...activity,
      for (final p in pending)
        DateTime.utc(p.date.year, p.date.month, p.date.day): 1,
    },
    challenges: challenges,
    today: DateTime.now().toUtc(),
  );
});
