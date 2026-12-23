import 'dart:async';
import '../../../core/text/server_message.dart';
import '../../../core/text/dates.dart';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/feedback/interaction_feedback.dart';
import '../../../core/offline/offline_check_in_queue.dart';
import '../../../core/offline/offline_sync_service.dart';
import '../../../core/offline/pending_check_in.dart';
import '../../auth/application/auth_providers.dart';
import '../data/challenge_repository.dart';
import '../data/quest_snapshot.dart';
import '../domain/benefit.dart';
import 'saved_or_fresh.dart';
import '../domain/blackout.dart';
import '../domain/challenge.dart';
import '../domain/clock_session.dart';
import '../domain/duel.dart';
import '../domain/progress_entry.dart';
import '../domain/quest_activity.dart';
import '../domain/quest_member.dart';
import '../domain/aura_heist.dart';
import '../domain/settlement.dart';
import '../domain/slip_result.dart';
import '../domain/targeted_roast.dart';
import '../domain/weekly_recap.dart';
import '../../friends/domain/head_to_head.dart';

final challengeRepositoryProvider = Provider<ChallengeRepository>((ref) {
  return ChallengeRepository(Supabase.instance.client);
});

class _ChallengeCache {
  _ChallengeCache(this.store);

  /// The copy that survives closing the app.
  final QuestSnapshotStore store;
  final active = SavedSlot<List<Challenge>>();
  final checkIns = SavedSlot<Map<String, Map<DateTime, DateTime>>>();
  final details = <String, SavedSlot<Map<DateTime, DateTime>>>{};
}

// A request retains its original cache object across awaits. A login change
// creates a new object, so a late response can never repopulate another account.
final _challengeCacheProvider = Provider<_ChallengeCache>((ref) {
  return _ChallengeCache(
      QuestSnapshotStore(userId: ref.watch(currentUserProvider)?.id));
});

/// The logged-in user's ACTIVE challenges (incl. per-challenge aura),
/// newest first. Re-fetches on auth events; empty in skeleton mode.
final myChallengesProvider =
    FutureProvider.autoDispose<List<Challenge>>((ref) async {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider); // rebuild on login/logout

  final currentUserId = ref.watch(currentUserProvider)?.id;
  final cache = ref.watch(_challengeCacheProvider);
  if (currentUserId == null) return const [];

  final repo = ref.watch(challengeRepositoryProvider);
  return freshOrSaved(
    ref,
    cache.active,
    fetch: repo.fetchMyActiveChallenges,
    readSaved: cache.store.loadQuests,
    save: (quests) => unawaited(cache.store.saveQuests(quests)),
    isOffline: _isNetworkError,
  );
});

/// Unacknowledged targeted roasts sent to the user.
final targetedRoastsProvider =
    FutureProvider.autoDispose<List<TargetedRoast>>((ref) {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider);
  return ref
      .watch(challengeRepositoryProvider)
      .fetchUnacknowledgedTargetedRoasts();
});

/// Landed-but-unseen Aura Heists against the user — the "you got robbed"
/// notices.
final robbedNoticesProvider =
    FutureProvider.autoDispose<List<RobbedNotice>>((ref) {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchUnseenRobbedNotices();
});

/// The duel history of ONE quest (family arg = challenge id) — feeds
/// the DUELS section on the detail screen.
final questDuelsProvider = FutureProvider.autoDispose
    .family<List<QuestDuel>, String>((ref, challengeId) {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchQuestDuels(challengeId);
});

/// Free duels waiting for the user's answer (Home inbox).
final incomingDuelsProvider =
    FutureProvider.autoDispose<List<IncomingDuel>>((ref) {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchIncomingDuels();
});

/// Creating and answering free duels. One controller: the flows are
/// modal, so a single busy state is enough.
final duelControllerProvider =
    AsyncNotifierProvider.autoDispose<DuelController, void>(
  DuelController.new,
);

final duelStateProvider =
    FutureProvider.autoDispose.family<DuelResult, String>((ref, id) {
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchDuel(id);
});

class DuelController extends AutoDisposeAsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // Action-only notifier.
  }

  void _refresh({bool finished = false}) {
    // Refresh game state and social history; no currency is changed.
    ref.invalidate(incomingDuelsProvider);
    ref.invalidate(questDuelsProvider);
    ref.invalidate(duelStateProvider);
    if (finished) {
      ref.invalidate(settlementEventsProvider);
      ref.invalidate(questActivityProvider);
    }
  }

  // Sending a duel has no modal listener. Hold every request until its
  // result is handled, even when its initiating widget disappears.
  Future<AsyncValue<T>?> _run<T>(
      Future<T> Function(ChallengeRepository repo) action) async {
    if (state.isLoading) return null;
    final pending = ref.keepAlive();
    var active = true;
    ref.onDispose(() => active = false);
    try {
      final repo = ref.read(challengeRepositoryProvider);
      final auth = ref.read(authRepositoryProvider);
      final owner = auth.currentUser?.id;
      state = const AsyncLoading();
      final result = await AsyncValue.guard(() => action(repo));
      if (!active) return null;
      if (auth.currentUser?.id != owner) {
        state = const AsyncData(null);
        return null;
      }
      state = result.whenData<void>((_) {});
      if (result.hasError) return null;
      final value = result.valueOrNull;
      _refresh(finished: value is DuelResult && value.isFinished);
      return result;
    } finally {
      pending.close();
    }
  }

  /// Returns true when the free invitation went out.
  Future<bool> create({
    required String challengeId,
    required String opponentId,
  }) async {
    final result = await _run((repo) =>
        repo.createDuel(challengeId: challengeId, opponentId: opponentId));
    return result != null;
  }

  /// Accepts the invitation; choices are submitted separately.
  Future<DuelResult?> accept(String duelId) async {
    final result =
        await _run((repo) => repo.respondToDuel(duelId: duelId, accept: true));
    return result?.valueOrNull;
  }

  Future<DuelResult?> play(String duelId, int round, DuelMove move) async {
    final result = await _run(
        (repo) => repo.playDuel(duelId: duelId, round: round, move: move));
    return result?.valueOrNull;
  }

  /// Declines the free invitation. Returns true on success.
  Future<bool> decline(String duelId) async {
    final result =
        await _run((repo) => repo.respondToDuel(duelId: duelId, accept: false));
    return result != null;
  }
}

/// What the settlement engine did recently (penalties, strikes,
/// shields, completions) — shown on Home, later also pushed via FCM.
final settlementEventsProvider =
    FutureProvider.autoDispose<List<SettlementEvent>>((ref) {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchRecentEvents();
});

/// The trophy room: finished quests with their frozen aura.
final trophiesProvider = FutureProvider.autoDispose<List<Trophy>>((ref) {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchTrophies();
});

/// Starts a lobby quest (family arg = challenge id).
final startQuestControllerProvider = AsyncNotifierProvider.autoDispose
    .family<StartQuestController, void, String>(StartQuestController.new);

class StartQuestController
    extends AutoDisposeFamilyAsyncNotifier<void, String> {
  @override
  FutureOr<void> build(String arg) {
    // Action-only notifier; `arg` is the challenge id.
  }

  Future<bool> start() async {
    final repo = ref.read(challengeRepositoryProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => repo.startQuest(arg));
    if (state.hasError) return false;
    ref.invalidate(myChallengesProvider);
    ref.invalidate(questMembersProvider(arg));
    return true;
  }
}

/// Removes single entries from the trophy room.
final trophyControllerProvider =
    AsyncNotifierProvider.autoDispose<TrophyController, void>(
  TrophyController.new,
);

class TrophyController extends AutoDisposeAsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // Action-only notifier.
  }

  /// Returns true when the entry left the room.
  Future<bool> hide(String challengeId) async {
    if (state.isLoading) return false;
    final pending = ref.keepAlive();
    var active = true;
    ref.onDispose(() => active = false);
    try {
      final repo = ref.read(challengeRepositoryProvider);
      final auth = ref.read(authRepositoryProvider);
      final owner = auth.currentUser?.id;
      state = const AsyncLoading();
      final result = await AsyncValue.guard(() => repo.hideTrophy(challengeId));
      if (!active) return false;
      if (auth.currentUser?.id != owner) {
        state = const AsyncData(null);
        return false;
      }
      state = result;
      if (result.hasError) return false;
      ref.invalidate(trophiesProvider);
      // The quest list goes by the same flag now, so dismissing an
      // entry has to clear both or the quest lingers in one of them
      // until something else happens to refresh it.
      ref.invalidate(myChallengesProvider);
      return true;
    } finally {
      pending.close();
    }
  }
}

/// The user's check-ins across ALL active quests, grouped by quest id.
/// One request that feeds the whole Home dashboard. Merges pending
/// offline check-ins so the UI optimistically flips to done immediately.
final myCheckInsProvider =
    FutureProvider.autoDispose<Map<String, Map<DateTime, DateTime>>>(
        (ref) async {
  if (!SupabaseConfig.isConfigured) return const {};
  final cache = ref.watch(_challengeCacheProvider);
  final challenges = await ref.watch(myChallengesProvider.future);
  if (challenges.isEmpty) return const {};

  final repo = ref.watch(challengeRepositoryProvider);
  final serverMap = await freshOrSaved(
    ref,
    cache.checkIns,
    fetch: () =>
        repo.fetchCheckInsForChallenges(challenges.map((c) => c.id).toList()),
    readSaved: cache.store.loadCheckIns,
    // The quests may still be there, so today's check-in stays in reach.
    otherwise: const <String, Map<DateTime, DateTime>>{},
    save: (checkIns) => unawaited(cache.store.saveCheckIns(checkIns)),
    isOffline: _isNetworkError,
  );

  // Merge pending offline check-ins
  final pending = ref.watch(pendingCheckInsProvider);
  if (pending.isEmpty) return serverMap;

  final merged = <String, Map<DateTime, DateTime>>{};
  for (final entry in serverMap.entries) {
    merged[entry.key] = Map<DateTime, DateTime>.from(entry.value);
  }
  for (final p in pending) {
    final questMap = merged.putIfAbsent(p.challengeId, () => {});
    final pDate = DateTime.utc(p.date.year, p.date.month, p.date.day);
    questMap[pDate] = p.timestamp;
  }
  return merged;
});

/// The user's check-in history for ONE challenge (family arg =
/// challenge id): UTC day → check-in timestamp. Fuels the timeline
/// on the detail screen. Merges pending offline check-ins.
final checkInsProvider = FutureProvider.autoDispose
    .family<Map<DateTime, DateTime>, String>((ref, challengeId) async {
  if (!SupabaseConfig.isConfigured) return const {};
  ref.watch(authStateChangesProvider);
  final cache = ref.watch(_challengeCacheProvider);

  final repo = ref.watch(challengeRepositoryProvider);
  final serverMap = await freshOrSaved(
    ref,
    cache.details[challengeId] ??= SavedSlot(),
    fetch: () => repo.fetchCheckIns(challengeId),
    readSaved: () async =>
        cache.checkIns.known?[challengeId] ??
        (await cache.store.loadCheckIns())?[challengeId],
    otherwise: const <DateTime, DateTime>{},
    save: (_) {}, // The list above already saves every quest's history.
    isOffline: _isNetworkError,
  );

  final pending = ref.watch(pendingCheckInsProvider);
  final thisPending = pending.where((p) => p.challengeId == challengeId);
  if (thisPending.isEmpty) return serverMap;

  final merged = Map<DateTime, DateTime>.from(serverMap);
  for (final p in thisPending) {
    final pDate = DateTime.utc(p.date.year, p.date.month, p.date.day);
    merged[pDate] = p.timestamp;
  }
  return merged;
});

/// The shared activity feed of ONE quest (family arg = challenge id):
/// every member's wins and losses inside that quest.
final questActivityProvider = FutureProvider.autoDispose
    .family<List<QuestActivity>, String>((ref, challengeId) async {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider);
  // Re-runs whenever the quest list moves, so a check-in or a logged
  // amount shows up without a manual pull.
  final challenges = await ref.watch(myChallengesProvider.future);
  // A quest that is not in the list still gets its feed; it just goes
  // without the measured spans, which is the honest fallback.
  final isClock =
      challenges.where((c) => c.id == challengeId).firstOrNull?.isClock ??
          false;
  return ref
      .watch(challengeRepositoryProvider)
      .fetchQuestActivity(challengeId, isClock: isClock);
});

/// Every progress entry of ONE quest (family arg = challenge id) —
/// the history shown on the detail screen.
final progressEntriesProvider = FutureProvider.autoDispose
    .family<List<ProgressEntry>, String>((ref, challengeId) {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider);
  return ref
      .watch(challengeRepositoryProvider)
      .fetchProgressEntries(challengeId);
});

/// Logs progress on ONE quest (family arg = challenge id) so each card
/// keeps its own busy state.
final progressControllerProvider = AsyncNotifierProvider.autoDispose
    .family<ProgressController, void, String>(ProgressController.new);

class ProgressController extends AutoDisposeFamilyAsyncNotifier<void, String> {
  @override
  FutureOr<void> build(String arg) {
    // Action-only notifier; `arg` is the challenge id.
  }

  /// Returns the new running total, or null when the server refused.
  Future<ProgressResult?> add(double amount) async {
    final pending = ref.keepAlive();
    try {
      return await _add(amount);
    } finally {
      pending.close();
    }
  }

  Future<ProgressResult?> _add(double amount) async {
    final repo = ref.read(challengeRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    final owner = ref.read(currentUserProvider)?.id;
    state = const AsyncLoading();
    ProgressResult? result;
    state = await AsyncValue.guard(() async {
      result = await repo.addProgress(challengeId: arg, amount: amount);
    });
    if (state.hasError) return null;

    if (owner != null && auth.currentUser?.id == owner && result != null) {
      ref.read(interactionFeedbackProvider).play(
          result!.completed && !result!.overshoot
              ? FeedbackCue.milestone
              : FeedbackCue.progress);
    }
    // The bar, the history and — once the target is met — the aura,
    // timeline and event feed all move.
    _refreshAfterProgress();
    return result;
  }

  /// Corrects a mistyped entry to [amount]. Returns null on refusal.
  Future<ProgressResult?> edit(String entryId, double amount) async {
    final repo = ref.read(challengeRepositoryProvider);
    state = const AsyncLoading();
    ProgressResult? result;
    state = await AsyncValue.guard(() async {
      result = await repo.editProgressEntry(entryId: entryId, amount: amount);
    });
    if (state.hasError) return null;
    _refreshAfterProgress();
    return result;
  }

  /// Deletes an entry from the current period. Returns null on refusal.
  Future<ProgressResult?> remove(String entryId) async {
    final repo = ref.read(challengeRepositoryProvider);
    state = const AsyncLoading();
    ProgressResult? result;
    state = await AsyncValue.guard(() async {
      result = await repo.deleteProgressEntry(entryId: entryId);
    });
    if (state.hasError) return null;
    _refreshAfterProgress();
    return result;
  }

  /// The bar, the history and — when a goal crossing changes — the aura,
  /// timeline and event feed all move.
  void _refreshAfterProgress() {
    ref.invalidate(myChallengesProvider);
    ref.invalidate(progressEntriesProvider(arg));
    ref.invalidate(checkInsProvider(arg));
    ref.invalidate(myCheckInsProvider);
    ref.invalidate(settlementEventsProvider);
    ref.invalidate(activityByDayProvider);
  }
}

/// The clock currently running in ONE quest (family arg = challenge
/// id), or null when none is. The running time is NOT in here — only
/// the start instant is, and the widget ticks against it.
final openClockSessionProvider = FutureProvider.autoDispose
    .family<ClockSession?, String>((ref, challengeId) {
  if (!SupabaseConfig.isConfigured) return null;
  ref.watch(authStateChangesProvider);
  return ref
      .watch(challengeRepositoryProvider)
      .fetchOpenClockSession(challengeId);
});

/// Every session the user logged in ONE quest, newest first — the
/// history and the "longest single" record.
final clockSessionsProvider = FutureProvider.autoDispose
    .family<List<ClockSession>, String>((ref, challengeId) {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchClockSessions(challengeId);
});

/// Starts, stops and discards the clock on ONE quest (family arg =
/// challenge id) so each quest keeps its own busy state.
final clockControllerProvider = AsyncNotifierProvider.autoDispose
    .family<ClockController, void, String>(ClockController.new);

class ClockController extends AutoDisposeFamilyAsyncNotifier<void, String> {
  @override
  FutureOr<void> build(String arg) {
    // Action-only notifier; `arg` is the challenge id.
  }

  /// Starts the clock. Returns the open session, or null on refusal.
  Future<ClockSession?> start() async {
    final pending = ref.keepAlive();
    try {
      final repo = ref.read(challengeRepositoryProvider);
      state = const AsyncLoading();
      ClockSession? session;
      state = await AsyncValue.guard(() async {
        session = await repo.startClock(arg);
      });
      if (state.hasError) return null;
      ref.invalidate(openClockSessionProvider(arg));
      return session;
    } finally {
      pending.close();
    }
  }

  /// Stops the clock and banks the elapsed time. [endedAt] corrects a
  /// clock left running, [startedAt] one that was never started; null
  /// leaves that end alone.
  Future<ClockStopResult?> stop({
    DateTime? endedAt,
    DateTime? startedAt,
  }) async {
    final pending = ref.keepAlive();
    try {
      return await _stop(endedAt, startedAt);
    } finally {
      pending.close();
    }
  }

  Future<ClockStopResult?> _stop(DateTime? endedAt, DateTime? startedAt) async {
    final repo = ref.read(challengeRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    final owner = ref.read(currentUserProvider)?.id;
    state = const AsyncLoading();
    ClockStopResult? result;
    state = await AsyncValue.guard(() async {
      result = await repo.stopClock(
          challengeId: arg, endedAt: endedAt, startedAt: startedAt);
    });
    if (state.hasError) return null;

    if (owner != null && auth.currentUser?.id == owner && result != null) {
      ref.read(interactionFeedbackProvider).play(
          result!.completed && !result!.overshoot
              ? FeedbackCue.milestone
              : FeedbackCue.progress);
    }
    _refreshAfterClock();
    return result;
  }

  /// Drops a clock started by accident. Nothing is scored.
  Future<bool> discard() async {
    final repo = ref.read(challengeRepositoryProvider);
    state = const AsyncLoading();
    var dropped = false;
    state = await AsyncValue.guard(() async {
      dropped = await repo.discardClock(arg);
    });
    if (state.hasError) return false;
    ref.invalidate(openClockSessionProvider(arg));
    return dropped;
  }

  /// Stopping banks real progress, so everything a logged amount moves
  /// has to move here too — plus the session list itself.
  void _refreshAfterClock() {
    ref.invalidate(openClockSessionProvider(arg));
    ref.invalidate(clockSessionsProvider(arg));
    ref.invalidate(myChallengesProvider);
    ref.invalidate(progressEntriesProvider(arg));
    ref.invalidate(checkInsProvider(arg));
    ref.invalidate(myCheckInsProvider);
    ref.invalidate(settlementEventsProvider);
    ref.invalidate(activityByDayProvider);
  }
}

/// Logs / undoes slips on ONE negative quest (family arg = challenge id).
final slipControllerProvider = AsyncNotifierProvider.autoDispose
    .family<SlipController, void, String>(SlipController.new);

class SlipController extends AutoDisposeFamilyAsyncNotifier<void, String> {
  @override
  FutureOr<void> build(String arg) {
    // Action-only notifier; `arg` is the challenge id.
  }

  /// Records a slip. Returns null when the server refused.
  Future<SlipResult?> log() => _run((repo) => repo.logSlip(arg));

  /// Takes the last slip back. Returns null when the server refused.
  Future<SlipResult?> undo() => _run((repo) => repo.undoLastSlip(arg));

  Future<SlipResult?> _run(
      Future<SlipResult> Function(ChallengeRepository repo) action) async {
    final repo = ref.read(challengeRepositoryProvider);
    state = const AsyncLoading();
    SlipResult? result;
    state = await AsyncValue.guard(() async {
      result = await action(repo);
    });
    if (state.hasError) return null;

    // The counter, the aura, the strike board and the feed can all move.
    ref.invalidate(myChallengesProvider);
    ref.invalidate(questMembersProvider(arg));
    ref.invalidate(questActivityProvider(arg));
    ref.invalidate(settlementEventsProvider);
    return result;
  }
}

/// ONE challenge's shop stock (family arg = challenge id).
final benefitsProvider = FutureProvider.autoDispose
    .family<List<Benefit>, String>((ref, challengeId) {
  if (!SupabaseConfig.isConfigured) return const [];
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchBenefits(challengeId);
});

bool _isNetworkError(Object error) {
  if (error is SocketException ||
      error is TimeoutException ||
      error is HttpException) {
    return true;
  }
  final errStr = error.toString().toLowerCase();
  return errStr.contains('socket') ||
      errStr.contains('network') ||
      errStr.contains('connection') ||
      errStr.contains('clientexception') ||
      errStr.contains('failed host lookup') ||
      errStr.contains('handshake') ||
      errStr.contains('timeout') ||
      errStr.contains('unreachable') ||
      errStr.contains('os error');
}

class PendingCheckInsNotifier extends StateNotifier<List<PendingCheckIn>> {
  PendingCheckInsNotifier(this._queue) : super(const []) {
    load();
  }

  final OfflineCheckInQueue _queue;

  Future<void> load() async {
    final list = await _queue.getPending();
    if (mounted) state = list;
  }

  Future<bool> enqueue(PendingCheckIn checkIn) async {
    final success = await _queue.enqueue(checkIn);
    if (success) {
      await load();
    }
    return success;
  }

  Future<void> remove(String challengeId, {DateTime? date}) async {
    await _queue.remove(challengeId, date: date);
    await load();
  }

  Future<void> clear() async {
    await _queue.clear();
    state = const [];
  }
}

final offlineCheckInQueueProvider = Provider<OfflineCheckInQueue>((ref) {
  final user = ref.watch(currentUserProvider);
  return OfflineCheckInQueue(userId: user?.id);
});

final pendingCheckInsProvider =
    StateNotifierProvider<PendingCheckInsNotifier, List<PendingCheckIn>>((ref) {
  final queue = ref.watch(offlineCheckInQueueProvider);
  return PendingCheckInsNotifier(queue);
});

final offlineSyncNoticeProvider = StateProvider<String?>((ref) {
  ref.watch(currentUserProvider);
  return null;
});

final offlineSyncServiceProvider = Provider<OfflineSyncService>((ref) {
  final service = OfflineSyncService(
    queue: ref.watch(offlineCheckInQueueProvider),
    currentUserIdGetter: () => Supabase.instance.client.auth.currentUser?.id,
  );

  service.initialize(
    () async {
      await ref.read(pendingCheckInsProvider.notifier).load();
      ref.invalidate(myChallengesProvider);
      ref.invalidate(myCheckInsProvider);
      ref.invalidate(settlementEventsProvider);
      ref.invalidate(robbedNoticesProvider);
      ref.invalidate(activityByDayProvider);
    },
    () async {
      final result = await service
          .syncPendingCheckIns(ref.read(challengeRepositoryProvider));
      if (result.discardedCount > 0 && !service.isDisposed) {
        ref.read(offlineSyncNoticeProvider.notifier).state =
            '${result.discardedCount} offline check-in(s) could not be applied. '
            'Only check-ins from today (since ${formatDailyReset()}) on active quests can be synced.';
      }
      return result;
    },
  );

  ref.onDispose(service.dispose);
  return service;
});

enum CheckInStatus {
  success,
  queuedOffline,
  failed,
}

class CheckInResult {
  const CheckInResult({
    required this.status,
    this.auraGained,
    this.errorMessage,
  });

  final CheckInStatus status;
  final int? auraGained;
  final String? errorMessage;

  bool get isSuccess => status == CheckInStatus.success;
  bool get isQueuedOffline => status == CheckInStatus.queuedOffline;
}

/// Runs the daily check-in for ONE challenge (family arg = challenge id)
/// so each card has its own loading/error state.
final checkInControllerProvider = AsyncNotifierProvider.autoDispose
    .family<CheckInController, void, String>(CheckInController.new);

class CheckInController extends AutoDisposeFamilyAsyncNotifier<void, String> {
  @override
  FutureOr<void> build(String arg) {
    // Action-only notifier; `arg` is the challenge id.
  }

  /// Runs the daily check-in. If offline, stores the check-in locally and
  /// returns [CheckInResult.queuedOffline] with optimistic UI update.
  Future<CheckInResult> checkIn({String? questTitle}) async {
    // Realtime may move the card to Done before the HTTP response arrives.
    // Keep this notifier alive until its state and result have been delivered.
    final pending = ref.keepAlive();
    try {
      return await _checkIn(questTitle: questTitle);
    } finally {
      pending.close();
    }
  }

  Future<CheckInResult> _checkIn({String? questTitle}) async {
    final repo = ref.read(challengeRepositoryProvider);
    final auth = ref.read(authRepositoryProvider);
    final owner = ref.read(currentUserProvider)?.id;
    final queue = ref.read(offlineCheckInQueueProvider);
    final tappedAt = DateTime.now().toUtc();
    state = const AsyncLoading();
    int? gained;
    Object? caughtError;

    try {
      gained = await repo.logCheckIn(arg);
      state = const AsyncData(null);
    } catch (e, st) {
      caughtError = e;
      state = AsyncError(e, st);
    }

    if (owner == null || auth.currentUser?.id != owner) {
      return const CheckInResult(
          status: CheckInStatus.failed,
          errorMessage: 'Account changed. Please try again.');
    }
    if (caughtError == null && gained != null) {
      ref.read(interactionFeedbackProvider).play(FeedbackCue.checkIn);
      ref.invalidate(myChallengesProvider);
      ref.invalidate(checkInsProvider(arg));
      ref.invalidate(myCheckInsProvider);
      ref.invalidate(settlementEventsProvider);
      ref.invalidate(robbedNoticesProvider);
      ref.invalidate(activityByDayProvider);
      return CheckInResult(status: CheckInStatus.success, auraGained: gained);
    }

    // Check if offline/connection error
    if (caughtError != null && _isNetworkError(caughtError)) {
      final nowUtc = tappedAt;
      final todayDate = DateTime.utc(nowUtc.year, nowUtc.month, nowUtc.day);
      final currentUserId = owner;
      final pending = PendingCheckIn(
        challengeId: arg,
        questTitle: questTitle ?? 'Quest',
        timestamp: nowUtc,
        date: todayDate,
        userId: currentUserId,
      );

      final saved = await queue.enqueue(pending);
      if (!saved) {
        return const CheckInResult(
            status: CheckInStatus.failed,
            errorMessage: 'Could not save your check-in. Please try again.');
      }
      if (auth.currentUser?.id != owner) {
        return const CheckInResult(
            status: CheckInStatus.failed,
            errorMessage:
                'Account changed. Your check-in stays with the original account.');
      }
      await ref.read(pendingCheckInsProvider.notifier).load();
      state = const AsyncData(null);

      // Invalidate to update optimistic UI
      ref.invalidate(myCheckInsProvider);
      ref.invalidate(checkInsProvider(arg));

      return const CheckInResult(status: CheckInStatus.queuedOffline);
    }

    final message = serverMessage(caughtError, 'Check-in failed - try again.');
    return CheckInResult(
      status: CheckInStatus.failed,
      errorMessage: message,
    );
  }
}

/// The quest's party (family arg = challenge id). Watches the quest
/// list, so it refreshes automatically whenever the list does — e.g.
/// right after a check-in.
final questMembersProvider = FutureProvider.autoDispose
    .family<List<QuestMember>, String>((ref, challengeId) async {
  if (!SupabaseConfig.isConfigured) return const [];
  final challenges = await ref.watch(myChallengesProvider.future);
  final challenge = challenges.where((c) => c.id == challengeId).firstOrNull;
  if (challenge == null) return const [];
  return ref.watch(challengeRepositoryProvider).fetchQuestMembers(challenge);
});

/// Tells the server which time zone this device sits in, once per login.
///
/// The Blackout item schedules its two hours in the TARGET's local time,
/// and the server has no other way of knowing what "morning" means for
/// them. Fires and forgets: a failed report costs a mis-timed lockout,
/// never a broken start-up.
final timezoneReporterProvider = Provider<void>((ref) {
  if (!SupabaseConfig.isConfigured) return;
  final user = ref.watch(currentUserProvider);
  if (user == null) return;
  ref.read(challengeRepositoryProvider).reportTimezone();
});

/// Every day the user logged something, for the contribution grid.
final activityByDayProvider =
    FutureProvider.autoDispose<Map<DateTime, int>>((ref) {
  if (!SupabaseConfig.isConfigured) return const {};
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchActivityByDay();
});

/// The last completed week in numbers — feeds the Monday card.
final weeklyRecapProvider = FutureProvider.autoDispose<WeeklyRecap?>((ref) {
  if (!SupabaseConfig.isConfigured) return null;
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchWeeklyRecap();
});

/// The running score against ONE friend (family arg = their user id).
final headToHeadProvider = FutureProvider.autoDispose
    .family<HeadToHead, ({String id, String username, String? emoji})>(
        (ref, who) {
  return ref.watch(challengeRepositoryProvider).fetchHeadToHead(
        friendId: who.id,
        username: who.username,
        avatarEmoji: who.emoji,
      );
});

/// Lockouts that already hit me and that I have not acknowledged yet.
///
/// Feeds the home banner. A player who was offline for the whole window
/// would otherwise never find out why their day went missing.
final unseenBlackoutsProvider =
    FutureProvider.autoDispose<List<Blackout>>((ref) async {
  if (!SupabaseConfig.isConfigured) return const [];
  return ref.watch(challengeRepositoryProvider).fetchUnseenBlackouts();
});

/// The lockout currently running on ME in this quest, or null.
///
/// Only ever returns the caller's own row — RLS keeps a pending Blackout
/// out of everybody else's reach, so nobody can scout one coming.
final myBlackoutProvider = FutureProvider.autoDispose
    .family<Blackout?, String>((ref, challengeId) async {
  if (!SupabaseConfig.isConfigured) return null;
  return ref.watch(challengeRepositoryProvider).fetchMyBlackout(challengeId);
});

/// All of this player's reminders, keyed by quest id.
final questRemindersProvider =
    FutureProvider.autoDispose<Map<String, ({int hour, int minute})>>(
        (ref) async {
  if (!SupabaseConfig.isConfigured) return const {};
  ref.watch(authStateChangesProvider);
  return ref.watch(challengeRepositoryProvider).fetchQuestReminders();
});

/// This player's reminder time for ONE quest (family arg = challenge
/// id), or null when none is set.
final questReminderProvider = FutureProvider.autoDispose
    .family<({int hour, int minute})?, String>((ref, challengeId) async {
  if (!SupabaseConfig.isConfigured) return null;
  return ref.watch(challengeRepositoryProvider).fetchQuestReminder(challengeId);
});

/// The code friends can type to join ONE quest (family arg = challenge
/// id). Created on the server the first time somebody asks for it.
final questJoinCodeProvider = AsyncNotifierProvider.autoDispose
    .family<QuestJoinCodeController, String, String>(
        QuestJoinCodeController.new);

class QuestJoinCodeController
    extends AutoDisposeFamilyAsyncNotifier<String, String> {
  @override
  Future<String> build(String arg) {
    ref.watch(authStateChangesProvider);
    return ref.watch(challengeRepositoryProvider).fetchJoinCode(arg);
  }

  /// Replaces the code. Returns false when that failed; the old code then
  /// still works and stays on screen.
  Future<bool> renew() async {
    final repo = ref.read(challengeRepositoryProvider);
    final before = state;
    state = const AsyncLoading<String>().copyWithPrevious(before);
    final next =
        await AsyncValue.guard(() => repo.fetchJoinCode(arg, renew: true));
    state = next.hasError ? before : next;
    return !next.hasError;
  }
}

/// Invites a player by username into ONE quest (family arg =
/// challenge id).
final inviteControllerProvider = AsyncNotifierProvider.autoDispose
    .family<InviteController, void, String>(InviteController.new);

class InviteController extends AutoDisposeFamilyAsyncNotifier<void, String> {
  @override
  FutureOr<void> build(String arg) {
    // Action-only notifier; `arg` is the challenge id.
  }

  /// Returns true when the invite went out.
  Future<bool> invite(String username) async {
    final repo = ref.read(challengeRepositoryProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => repo.inviteToChallenge(challengeId: arg, username: username),
    );
    return !state.hasError;
  }
}

/// Pokes a quest-mate (family arg = challenge id).
final nudgeControllerProvider = AsyncNotifierProvider.autoDispose
    .family<NudgeController, void, String>(NudgeController.new);

class NudgeController extends AutoDisposeFamilyAsyncNotifier<void, String> {
  @override
  FutureOr<void> build(String arg) {
    // Action-only notifier; `arg` is the challenge id.
  }

  /// Returns true when the poke landed.
  Future<bool> nudge(String userId) async {
    final repo = ref.read(challengeRepositoryProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => repo.nudgeParticipant(challengeId: arg, userId: userId),
    );
    return !state.hasError;
  }
}

/// Abandons ONE quest (family arg = challenge id) with its own
/// loading/error state for the confirmation dialog.
///
/// NOTE: the detail screen must `ref.watch` this provider, not only
/// `read` it. Being autoDispose, an unwatched provider is destroyed
/// mid-`await`, and the `state =` assignment afterwards throws —
/// which silently swallowed the whole abandon flow before.
final abandonControllerProvider = AsyncNotifierProvider.autoDispose
    .family<AbandonController, void, String>(AbandonController.new);

class AbandonController extends AutoDisposeFamilyAsyncNotifier<void, String> {
  @override
  FutureOr<void> build(String arg) {
    // Action-only notifier; `arg` is the challenge id.
  }

  /// Leaves the quest. `ok` is false on failure; `newOwner` carries the
  /// username the ownership passed to (null when there was no handover).
  Future<({bool ok, String? newOwner})> abandon() async {
    final repo = ref.read(challengeRepositoryProvider);
    state = const AsyncLoading();
    String? newOwner;
    state = await AsyncValue.guard(() async {
      newOwner = await repo.leaveChallenge(arg);
    });
    if (state.hasError) return (ok: false, newOwner: null);

    // The quest disappears from the overview.
    ref.invalidate(myChallengesProvider);
    return (ok: true, newOwner: newOwner);
  }
}

/// Buys benefits inside ONE challenge's shop (family arg = challenge id).
final purchaseControllerProvider = AsyncNotifierProvider.autoDispose
    .family<PurchaseController, void, String>(PurchaseController.new);

class PurchaseController extends AutoDisposeFamilyAsyncNotifier<void, String> {
  @override
  FutureOr<void> build(String arg) {
    // Action-only notifier; `arg` is the challenge id.
  }

  /// Returns the new challenge balance, or null on failure.
  Future<int?> purchase(String benefitId) async {
    final repo = ref.read(challengeRepositoryProvider);
    state = const AsyncLoading();
    int? newBalance;
    state = await AsyncValue.guard(() async {
      newBalance = await repo.purchaseBenefit(benefitId);
    });
    if (state.hasError) return null;

    // Shop stock (owned flags) + challenge list (balance) are stale.
    ref.invalidate(benefitsProvider(arg));
    ref.invalidate(myChallengesProvider);
    return newBalance;
  }
}

/// Runs the "create challenge" action and exposes loading / error state
/// to the form (same pattern as AuthController).
final createChallengeControllerProvider =
    AsyncNotifierProvider.autoDispose<CreateChallengeController, void>(
  CreateChallengeController.new,
);

class CreateChallengeController extends AutoDisposeAsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // Action-only notifier.
  }

  /// Usernames whose invitation failed on the last [create], so the
  /// sheet can name them instead of claiming everyone was invited.
  List<String> failedInvites = const [];

  /// Returns true on success; errors land in `state` for the UI.
  Future<bool> create({
    required String title,
    required String description,
    required int durationDays,
    required int auraGain,
    required int auraPenalty,
    required int maxStrikes,
    required DateTime startsOn,
    required CheckinPeriod checkinPeriod,
    required int checkinsPerPeriod,
    QuestMode mode = QuestMode.solo,
    GoalType goalType = GoalType.check,
    QuestTracking tracking = QuestTracking.manual,
    double? targetValue,
    String? unit,
    bool isEndless = false,
    String balancePreset = 'custom',
    bool attacksEnabled = true,
    int dailyAllowance = 0,
    List<int> activeWeekdays = const [1, 2, 3, 4, 5, 6, 7],
    List<String> invitees = const [],
  }) async {
    final repo = ref.read(challengeRepositoryProvider);
    state = const AsyncLoading();
    String? createdId;
    final failed = <String>[];
    failedInvites = const [];
    state = await AsyncValue.guard(() async {
      createdId = await repo.createChallenge(
        balancePreset: balancePreset,
        attacksEnabled: attacksEnabled,
        title: title,
        description: description,
        durationDays: durationDays,
        auraGain: auraGain,
        auraPenalty: auraPenalty,
        maxStrikes: maxStrikes,
        startsOn: startsOn,
        checkinPeriod: checkinPeriod,
        checkinsPerPeriod: checkinsPerPeriod,
        mode: mode,
        goalType: goalType,
        tracking: tracking,
        targetValue: targetValue,
        unit: unit,
        isEndless: isEndless,
        dailyAllowance: dailyAllowance,
        activeWeekdays: activeWeekdays,
      );
      // Fire the invitations right after the quest exists. Best-effort:
      // one bad username should not undo the whole creation, but the
      // ones that failed are reported back by name.
      for (final username in invitees) {
        try {
          await repo.inviteToChallenge(
              challengeId: createdId!, username: username);
        } catch (_) {
          failed.add(username);
        }
      }
    });
    failedInvites = List.unmodifiable(failed);
    if (!state.hasError) {
      // The freshly forged quest appears in the list immediately.
      ref.invalidate(myChallengesProvider);
    }
    return !state.hasError;
  }
}
