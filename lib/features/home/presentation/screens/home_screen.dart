import 'package:flutter/material.dart';
import '../../../../core/widgets/editorial_marks.dart';
import '../../../../core/widgets/app_states.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../../../core/theme/motion.dart';
import '../../../../core/widgets/action_feedback.dart';
import '../../../challenges/presentation/widgets/create_challenge_sheet.dart';
import '../../../../core/text/dates.dart';
import '../../../../core/text/poke_reactions.dart';
import '../../../../core/text/roasts.dart';
import '../../../challenges/application/challenge_providers.dart';
import '../../../challenges/domain/challenge.dart';
import '../../../challenges/domain/quest_symbol.dart';
import '../../../challenges/domain/settlement.dart';
import '../../../challenges/presentation/widgets/roast_duel.dart';
import '../../../../core/text/game_roasts.dart';
import '../../../challenges/presentation/widgets/clock_controls.dart';
import '../../../challenges/presentation/widgets/progress_widgets.dart';
import '../../../challenges/presentation/widgets/quick_progress_actions.dart';
import '../../../challenges/presentation/widgets/slip_widgets.dart';
import '../../../friends/application/friends_providers.dart';
import '../../../friends/domain/social_models.dart';
import '../../../profile/application/profile_providers.dart';
import '../../../auth/application/auth_providers.dart';
import '../../application/home_providers.dart';
import '../../application/activity_summary.dart';
import '../../domain/home_agenda.dart';
import '../widgets/celebration_gate.dart';
import '../widgets/momentum_card.dart';
import '../widgets/blackout_notice_gate.dart';
import '../widgets/push_permission_card.dart';
import '../widgets/robbed_notice_gate.dart';
import '../widgets/targeted_roast_gate.dart';
import '../../../../core/widgets/theme_components.dart';
import '../../../../core/widgets/ui_kit.dart';

/// Home tab — the daily cockpit. It answers three questions at a
/// glance: what's due today, what is about to be lost, and who wants
/// something from me.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(activitySummaryProvider);
    final agendaAsync = ref.watch(homeAgendaProvider);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final comebacks =
        (ref.watch(myChallengesProvider).valueOrNull ?? <Challenge>[])
            .where((c) => c.comebackNeeded && !c.isFinished)
            .toList();
    final syncNotice = ref.watch(offlineSyncNoticeProvider);
    final pendingIds = ref
        .watch(pendingCheckInsProvider)
        .where((p) => DateUtils.isSameDay(p.date, DateTime.now().toUtc()))
        .map((p) => p.challengeId)
        .toSet();

    return Scaffold(
      appBar: AppBar(title: const Text('Today'), actions: [
        IconButton(
            key: const ValueKey('home-activity-shortcut'),
            tooltip: activity.count > 0
                ? '${activity.count} new in Activity'
                : 'Activity',
            icon: Badge(
                key: activity.count > 0
                    ? const ValueKey('activity-unread-badge')
                    : null,
                isLabelVisible: activity.count > 0,
                label: Text(activity.count > 99 ? '99+' : '${activity.count}'),
                backgroundColor: AppColors.danger,
                textColor: readableOn(AppColors.danger),
                child: Icon(activity.count > 0
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_none)),
            onPressed: () => context.push(AppRoutes.activity)),
        IconButton(
            tooltip: 'Create a quest',
            icon: const Icon(Icons.add),
            onPressed: () => CreateChallengeSheet.show(context)),
      ]),
      body: RefreshIndicator(
        color: AppColors.neonCyan,
        backgroundColor: AppColors.surface,
        onRefresh: () async {
          final owner = ref.read(currentUserProvider)?.id;
          // Trigger offline sync if any pending check-ins exist
          final result = await ref
              .read(offlineSyncServiceProvider)
              .syncPendingCheckIns(ref.read(challengeRepositoryProvider));
          if (!context.mounted || ref.read(currentUserProvider)?.id != owner) {
            return;
          }
          if (result.discardedCount > 0) {
            ref.read(offlineSyncNoticeProvider.notifier).state =
                '${result.discardedCount} saved check-in(s) could not be applied. Open the quest to review its status.';
          }
          await ref.read(pendingCheckInsProvider.notifier).load();
          ref.invalidate(myInvitesProvider);
          ref.invalidate(friendRequestsProvider);
          ref.invalidate(robbedNoticesProvider);
          ref.invalidate(unseenBlackoutsProvider);
          ref.invalidate(myNudgesProvider);
          ref.invalidate(myCheckInsProvider);
          ref.invalidate(settlementEventsProvider);
          ref.invalidate(incomingDuelsProvider);
          ref.invalidate(targetedRoastsProvider);
          ref.invalidate(unseenNudgesProvider);
          ref.invalidate(pokeBacksProvider);
          return ref.refresh(myChallengesProvider.future);
        },
        child: agendaAsync.when(
          // Pull-to-refresh reloads the agenda; keep it on screen so it
          // updates in place instead of blanking to a spinner.
          skipLoadingOnReload: true,
          skipError: true,
          loading: () => const AppLoadingState(label: 'Loading your day…'),
          error: (error, _) => ListView(
            padding: const EdgeInsets.all(24),
            children: [
              AppStatePanel(
                  title: 'Your day is taking a moment',
                  message: 'Check your connection, then try again.',
                  icon: Icons.cloud_off_outlined,
                  actionLabel: 'Try again',
                  onAction: () => ref.invalidate(myChallengesProvider)),
            ],
          ),
          data: (loadedAgenda) {
            final agenda = loadedAgenda.withPendingCheckIns(pendingIds);
            final pendingCount = agenda.done
                .where((i) => pendingIds.contains(i.challenge.id))
                .length;
            final openItems =
                agenda.open.where((i) => !i.isDoomed).toList(growable: false);
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: AppSpace.page,
              children: [
                const TargetedRoastRefresher(),
                // One hero: the streak with today's tally under it. A
                // player without a quest gets the greeting instead.
                // Editorial keeps its masthead with the day's marks.
                if (agenda.hasAnyQuest &&
                    AppColors.activeType != AppThemeType.editorial &&
                    ref.watch(momentumProvider).valueOrNull != null)
                  MomentumCard(today: _todayTally(agenda, pendingCount))
                else
                  _TodayHeader(
                      agenda: agenda,
                      username: profile?.username,
                      pendingCount: pendingCount),
                if (agenda.hasAnyQuest &&
                    AppColors.activeType == AppThemeType.editorial) ...[
                  const SizedBox(height: AppSpace.md),
                  const MomentumCard(),
                ],
                if (syncNotice != null) ...[
                  const SizedBox(height: AppSpace.md),
                  AppCard(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpace.lg, AppSpace.xs, AppSpace.xs, AppSpace.xs),
                    child: Row(children: [
                      const Icon(Icons.info_outline, size: 20),
                      const SizedBox(width: AppSpace.md),
                      Expanded(child: Text(syncNotice)),
                      IconButton(
                        tooltip: 'Dismiss',
                        icon: const Icon(Icons.close),
                        onPressed: () => ref
                            .read(offlineSyncNoticeProvider.notifier)
                            .state = null,
                      ),
                    ]),
                  ),
                ],
                // ── Comeback ──────────────────────────────────
                if (comebacks.isNotEmpty) ...[
                  const SectionHeader('Comeback'),
                  GroupedCard(children: [
                    for (final quest in comebacks)
                      AppListRow(
                        leading: const Icon(Icons.replay),
                        title: quest.title,
                        subtitle: _comebackMessage(quest),
                        chevron: true,
                        onTap: () => context
                            .push('${AppRoutes.challenges}/${quest.id}'),
                      ),
                  ]),
                ],
                // ── To do ─────────────────────────────────────
                SectionHeader('To do',
                    trailing: openItems.isEmpty
                        ? null
                        : '${openItems.length} '
                            '${openItems.length == 1 ? 'quest' : 'quests'}'),
                if (openItems.isEmpty)
                  _AllDoneCard(
                      hasQuests: agenda.totalRunning > 0,
                      restingCount: agenda.resting.length,
                      upcomingCount: agenda.upcoming.length,
                      hasLostQuests: agenda.doomed.isNotEmpty,
                      waitingForSync: pendingCount > 0)
                else
                  GroupedCard(children: [
                    for (final item in openItems)
                      if (item.isCritical)
                        _RiskCard(key: ValueKey(item.challenge.id), item: item)
                      else
                        _AgendaCard(
                            key: ValueKey(item.challenge.id), item: item),
                  ]),

                const PushPermissionCard(),

                // ── Done ──────────────────────────────────────
                if (agenda.done.isNotEmpty) ...[
                  SectionHeader('Done today',
                      trailing: '${agenda.done.length}'),
                  GroupedCard(children: [
                    for (final item in agenda.done) _DoneRow(item: item),
                  ]),
                ],

                if (agenda.doomed.isNotEmpty) ...[
                  const SectionHeader('Lost'),
                  GroupedCard(children: [
                    for (final item in agenda.doomed) _DoomedCard(item: item),
                  ]),
                ],

                // ── Upcoming ──────────────────────────────────
                if (agenda.upcoming.isNotEmpty) ...[
                  const SectionHeader('Coming up'),
                  GroupedCard(children: [
                    for (final challenge in agenda.upcoming)
                      AppListRow(
                        leading: QuestIconBox(QuestSymbol.of(challenge),
                            size: 32, muted: true),
                        title: challenge.title,
                        value: challenge.timeLeftLabel,
                        onTap: () => context.push(
                            '${AppRoutes.challenges}/${challenge.id}'),
                      ),
                  ]),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// "1 of 4 quests done", the line under the streak.
String? _todayTally(HomeAgenda agenda, int pendingCount) {
  final avoiding = [...agenda.open, ...agenda.done]
      .where((i) => i.challenge.isAvoid)
      .length;
  final total = agenda.totalRunning - avoiding;
  if (pendingCount > 0) return '$pendingCount saved, waiting to sync';
  if (total <= 0) {
    return agenda.totalRunning > 0 ? 'Nothing to tick off today' : null;
  }
  final done = (agenda.done.where((i) => !i.challenge.isAvoid).length -
          pendingCount)
      .clamp(0, total);
  if (done == total) return 'All $total done today';
  return '$done of $total ${total == 1 ? 'quest' : 'quests'} done';
}

String _comebackMessage(Challenge quest) {
  if (quest.amIOut) {
    return 'This run has ended. Start a new quest — your XP stays.';
  }
  final next = quest.nextComebackDate(DateTime.now().toUtc());
  if (next == null) {
    return 'Start a new quest for your comeback. Your XP stays.';
  }
  final today = DateTime.now().toUtc();
  final when = DateUtils.isSameDay(next, today) ? 'today' : formatDate(next);
  return quest.isAvoid
      ? 'Comeback goal: finish the next planned period within your allowance · $when'
      : 'Comeback goal: complete the next planned unit · $when';
}

/// "You got roasted" alert — always visible on Home while a roast is
/// pending, no matter which section the quest sits in. Tapping it faces
/// the roast (countdown lock), which is also unavoidable when checking
/// in or opening that quest.
class _RoastAlertSection extends ConsumerWidget {
  const _RoastAlertSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roasts = ref.watch(targetedRoastsProvider).valueOrNull ?? [];
    if (roasts.isEmpty) return const SizedBox.shrink();

    final textTheme = Theme.of(context).textTheme;
    final challenges = ref.watch(myChallengesProvider).valueOrNull ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final roast in roasts)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              onTap: () => showTargetedRoastLockDialog(context, ref, roast),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: AppColors.panelDecoration(
                  accent: AppColors.neonPurple,
                  glow: true,
                ),
                child: Row(
                  children: [
                    Icon(Icons.local_fire_department_outlined,
                        size: 26, color: AppColors.neonPurple),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Roast incoming',
                            style: textTheme.titleMedium
                                ?.copyWith(color: AppColors.neonPurple),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '@${roast.senderUsername} roasted you in '
                            '"${challenges.where((c) => c.id == roast.challengeId).firstOrNull?.title ?? 'a quest'}"'
                            ' — tap to face it (${roast.durationSeconds}s lock).',
                            style: textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right,
                        size: 20, color: AppColors.neonPurple),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => SectionHeader(text, top: AppSpace.sm);
}

/// Progress ring + greeting.
class _TodayHeader extends StatelessWidget {
  const _TodayHeader(
      {required this.agenda,
      required this.username,
      required this.pendingCount});

  final HomeAgenda agenda;
  final String? username;
  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final confirmed =
        (agenda.done.length - pendingCount).clamp(0, agenda.totalRunning);
    final allDone = agenda.totalRunning > 0 && confirmed == agenda.totalRunning;
    final accent = allDone ? AppColors.neonGreen : AppColors.neonCyan;

    if (AppColors.activeType == AppThemeType.editorial) {
      final activeItems = [...agenda.open, ...agenda.done];
      final avoidItems = activeItems
          .where((item) => item.challenge.isAvoid)
          .toList(growable: false);
      final actionTotal = agenda.totalRunning - avoidItems.length;
      final actionDone =
          (agenda.done.where((item) => !item.challenge.isAvoid).length -
                  pendingCount)
              .clamp(0, actionTotal);
      final avoidOnly = avoidItems.isNotEmpty && actionTotal == 0;
      final heading = agenda.totalRunning == 0
          ? agenda.hasAnyQuest
              ? 'A quiet day'
              : 'Ready when you are'
          : avoidItems.isEmpty
              ? '$confirmed of ${agenda.totalRunning} complete'
              : avoidOnly
                  ? '${avoidItems.length} avoid '
                      '${avoidItems.length == 1 ? 'goal' : 'goals'} in progress'
                  : '$actionDone of $actionTotal action quests complete';
      final subtitle = pendingCount > 0
          ? avoidItems.isNotEmpty
              ? '$pendingCount saved on this device · ${_avoidHomeSummary(avoidItems)}'
              : '$pendingCount saved on this device · waiting to sync'
          : avoidItems.isNotEmpty
              ? _avoidHomeSummary(avoidItems)
              : agenda.totalRunning == 0
                  ? agenda.resting.isNotEmpty
                      ? 'Rest day. Nothing is due today.'
                      : agenda.upcoming.isNotEmpty
                          ? 'Nothing due yet. Your quests start soon.'
                          : 'Your next chapter starts with a quest.'
                  : allDone
                      ? 'Everything done today. Legend.'
                      : confirmed == 0
                          ? 'One small thing gets it rolling.'
                          : "Nice start. Don't get smug.";
      final copy =
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(heading,
            style: textTheme.titleLarge?.copyWith(
                fontFamily: 'Editorial Body',
                fontWeight: FontWeight.w800,
                color: AppColors.isDark
                    ? AppColors.successText
                    : AppColors.textPrimary)),
        const SizedBox(height: 4),
        Text(subtitle,
            style:
                textTheme.bodySmall?.copyWith(color: AppColors.textSecondary)),
      ]);
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.outline))),
        child: LayoutBuilder(builder: (context, box) {
          final markWidth = avoidItems.isEmpty
              ? 138.0
              : actionTotal > 2
                  ? 104.0
                  : 88.0;
          final marks = Row(mainAxisSize: MainAxisSize.min, children: [
            if (actionTotal > 0)
              EditorialMarks(
                completed: avoidItems.isEmpty ? confirmed : actionDone,
                total: avoidItems.isEmpty ? agenda.totalRunning : actionTotal,
                width: markWidth,
                semanticsLabel: avoidItems.isEmpty
                    ? null
                    : '$actionDone of $actionTotal action quests confirmed today',
              ),
            if (avoidItems.isNotEmpty) ...[
              if (actionTotal > 0) const SizedBox(width: 8),
              _EditorialAvoidMark(quests: avoidItems),
            ],
          ]);
          if (box.maxWidth < 380 ||
              MediaQuery.textScalerOf(context).scale(1) > 1.3) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [copy, const SizedBox(height: 8), marks]);
          }
          return Row(children: [
            Expanded(child: copy),
            const SizedBox(width: 8),
            marks
          ]);
        }),
      );
    }

    // An avoid quest is won by the end of its period, never by a tap, so
    // it counts neither as a task nor as something still "waiting".
    final openActions =
        agenda.open.where((i) => !i.challenge.isAvoid && !i.isDoomed).length;
    final avoiding = agenda.open.where((i) => i.challenge.isAvoid).length;
    final ringTotal = agenda.totalRunning - avoiding;
    final completion = ringTotal == 0 ? null : confirmed / ringTotal;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppColors.panelDecoration(accent: accent),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: Semantics(
              label: '$confirmed of $ringTotal quests confirmed today',
              child: Stack(alignment: Alignment.center, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: completion ?? 0),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : AppDurations.base,
                  curve: AppCurves.emphasizedOut,
                  builder: (context, value, _) => SizedBox.expand(
                      child: CircularProgressIndicator(
                    value: value,
                    strokeWidth: 4,
                    color:
                        allDone ? AppColors.successText : AppColors.accentText,
                    backgroundColor: AppColors.surfaceLight,
                  )),
                ),
                ExcludeSemantics(
                    child: Text(
                        ringTotal == 0 && avoiding > 0
                            ? '–'
                            : '$confirmed/$ringTotal',
                        style: textTheme.labelSmall
                            ?.copyWith(fontWeight: FontWeight.w700))),
              ]),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The day's anchor — a real hero greeting, not an eyebrow.
                Text(
                  username == null ? 'Hey' : 'Hey @$username',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleLarge?.copyWith(
                    color:
                        allDone ? AppColors.successText : AppColors.textPrimary,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  pendingCount > 0
                      ? '$pendingCount saved on this device · waiting to sync'
                      : switch (agenda) {
                          _
                              when agenda.totalRunning == 0 &&
                                  agenda.resting.isNotEmpty =>
                            'Rest day. Nothing is due today.',
                          _
                              when agenda.totalRunning == 0 &&
                                  agenda.upcoming.isNotEmpty =>
                            'Nothing due yet. Your quests start soon.',
                          _ when agenda.totalRunning == 0 =>
                            'No running quests. Time to forge one.',
                          _ when agenda.open.isEmpty =>
                            'Everything done today. Legend.',
                          _ when agenda.open.every((i) => i.isDoomed) =>
                            'No actions left today. Review your finished quests.',
                          _ when openActions == 0 =>
                            'Nothing to tick off. Just stay clean today.',
                          _ => '$openActions quest'
                              '${openActions == 1 ? '' : 's'} waiting for you.',
                        },
                  style: textTheme.bodyMedium
                      ?.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A direct route to the same inbox actions used on Home, without scrolling
/// through every quest. All actions keep their existing providers and handlers.
class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(themeProvider);
    final count = ref.watch(activitySummaryProvider).count;
    final events = ref.watch(settlementEventsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Activity')),
      body: ListView(
        padding: AppSpace.page,
        children: [
          const _InboxSection(),
          const RobbedAlertSection(),
          const BlackoutAlertSection(),
          const _RoastAlertSection(),
          const _PokeBackBanner(),
          const _EventsSection(),
          if (count == 0 && (events.valueOrNull?.isEmpty ?? true))
            const AppStatePanel(
                title: 'All caught up',
                message: 'Nothing waiting. Your next move is on Today.',
                icon: Icons.notifications_none),
        ],
      ),
    );
  }
}

/// Pending invites + fresh pokes. Without push notifications this is
/// the only place these ever surface, so they live on Home.
class _InboxSection extends ConsumerWidget {
  const _InboxSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invites = ref.watch(myInvitesProvider).valueOrNull ?? const [];
    final unseen = ref.watch(unseenNudgesProvider).valueOrNull ?? const [];
    final duels = ref.watch(incomingDuelsProvider).valueOrNull ?? const [];
    // Friend requests belong here for the same reason quest invites do:
    // somebody is waiting on an answer. Living only in the Friends tab
    // meant they went unnoticed until that tab happened to be opened.
    final requests = ref.watch(friendRequestsProvider).valueOrNull ?? const [];
    // Unseen pokes, one card per quest — they drop off the moment you
    // dismiss, react, or check in on that quest.
    final pokeGroups = PokeGroup.group(unseen);

    if (invites.isEmpty &&
        pokeGroups.isEmpty &&
        duels.isEmpty &&
        requests.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle('Waiting for you'),
        // Invitations and accepted free games stay reachable from Home.
        for (final duel in duels)
          _InboxRow(
            icon: Icons.back_hand_outlined,
            color: AppColors.socialText,
            text: duel.status == 'active'
                ? 'Ego Duel with @${duel.challengerName} · continue playing'
                : '@${duel.challengerName} challenges your ego',
            detail: '${duel.questTitle} · free rock, paper, scissors',
            onTap: () => DuelSheet.show(context, duel),
          ),
        if (invites.isNotEmpty)
          _InboxRow(
            icon: Icons.mail,
            color: AppColors.neonYellow,
            text: '${invites.length} quest invite'
                '${invites.length == 1 ? '' : 's'} waiting',
            detail: invites.first.questTitle,
            onTap: () => context.go(AppRoutes.friends),
          ),
        // Named while there is one name to name — "@bra wants to be quest
        // mates" is answerable at a glance; "2 friend requests" needs a
        // trip to the Friends tab before you even know who is asking.
        if (requests.isNotEmpty)
          _InboxRow(
            icon: Icons.person_add_alt_1,
            color: AppColors.neonCyan,
            text: requests.length == 1
                ? '@${requests.first.fromName} wants to be quest mates'
                : '${requests.length} friend requests waiting',
            detail: requests.length == 1
                ? 'Tap to accept or decline'
                : 'From @${requests.map((r) => r.fromName).join(', @')}',
            onTap: () => context.go(AppRoutes.friends),
          ),
        for (final group in pokeGroups) _PokeInboxCard(group: group),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// One quest's unseen pokes: who poked you, plus a one-tap emoji to fire
/// back at all of them and a plain dismiss. Both clear the card; neither
/// creates a new notification for anyone (no ping-pong).
class _PokeInboxCard extends ConsumerStatefulWidget {
  const _PokeInboxCard({required this.group});

  final PokeGroup group;

  @override
  ConsumerState<_PokeInboxCard> createState() => _PokeInboxCardState();
}

class _PokeInboxCardState extends ConsumerState<_PokeInboxCard> {
  static const _reactions = PokeReactions.codes;
  bool _busy = false;

  Future<void> _dismiss() async {
    await _run((repo) => repo.dismissQuestPokes(widget.group.challengeId));
  }

  Future<void> _react(String emoji) async {
    await _run(
        (repo) => repo.reactToQuestPokes(widget.group.challengeId, emoji));
  }

  Future<void> _run(Future<void> Function(dynamic repo) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action(ref.read(friendsRepositoryProvider));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(
            content:
                const Text('Could not save your response. Please try again.'),
            backgroundColor: AppColors.danger));
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ref.invalidate(unseenNudgesProvider);
    ref.invalidate(myNudgesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final group = widget.group;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: AppColors.panelDecoration(accent: AppColors.neonPink),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.notifications_active,
                  size: 18, color: AppColors.socialText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${group.who} poked you',
                  style: textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(
                onPressed: _busy ? null : _dismiss,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 48),
                ),
                child: const Text('Got it'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'in ${group.questTitle} — time to move.',
            style:
                textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          // One tap fires this emoji back to every poker (and clears).
          // Wraps on narrow phones and with large text instead of
          // overflowing the card.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final emoji in _reactions)
                Semantics(
                  button: true,
                  label: 'React: ${PokeReactions.of(emoji).$2}',
                  child: ExcludeSemantics(
                    child: _ReactionButton(
                      emoji: emoji,
                      enabled: !_busy,
                      onTap: () => _react(emoji),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReactionButton extends StatelessWidget {
  const _ReactionButton({
    required this.emoji,
    required this.enabled,
    required this.onTap,
  });

  final String emoji;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = PokeReactions.of(emoji);
    return Pressable(
      onTap: enabled ? onTap : null,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(AppShapes.radius),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: AppColors.textPrimary),
          const SizedBox(width: AppSpace.xs),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ]),
      ),
    );
  }
}

/// Passive feed: reactions to pokes you sent. Informational, dismissible,
/// never actionable — tapping just marks them seen.
class _PokeBackBanner extends ConsumerWidget {
  const _PokeBackBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backs = ref.watch(pokeBacksProvider).valueOrNull ?? const [];
    if (backs.isEmpty) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;

    Future<void> ack() async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await ref.read(friendsRepositoryProvider).ackPokeBacks();
        ref.invalidate(pokeBacksProvider);
      } catch (_) {
        showActionFeedback(messenger,
            error: true, message: 'Could not clear that. Try again.');
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: InkWell(
        onTap: ack,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: AppColors.panelDecoration(accent: AppColors.neonCyan),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(PokeReactions.of(backs.first.reaction).$1,
                  size: 22, color: AppColors.textPrimary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  backs.length == 1
                      ? '@${backs.first.reactorName} reacted to your poke '
                          'in ${backs.first.questTitle}'
                      : '@${backs.first.reactorName} and ${backs.length - 1} '
                          'other${backs.length - 1 == 1 ? '' : 's'} reacted '
                          'to your pokes',
                  style: textTheme.bodySmall
                      ?.copyWith(color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.close, size: 16, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({
    required this.icon,
    required this.color,
    required this.text,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {

    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: AppListRow(
        leading: Icon(icon, color: color, size: 22),
        title: text,
        subtitle: detail,
        chevron: true,
      ),
    );
  }
}

/// What the settlement engine did while the player was away —
/// penalties, strikes, shield saves, completions. The same rows the
/// future FCM pushes will be built from.
class _EventsSection extends ConsumerWidget {
  const _EventsSection();

  void _openEvent(BuildContext context, SettlementEvent event) {
    if (event.kind == 'completed' || event.kind == 'milestone') {
      CelebrationGate.show(context, event);
      return;
    }
    final (icon, color, text) = _describe(event);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
          child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: color, size: 32),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
          if (event.kind == 'failed') ...[
            const SizedBox(height: 12),
            Text(Roasts.random(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontStyle: FontStyle.italic)),
          ],
          const SizedBox(height: 16),
          if (event.canOpenQuest)
            TextButton(
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  context.push('${AppRoutes.challenges}/${event.challengeId}');
                },
                child: const Text('Open quest'))
          else
            const Text('This quest is no longer available to you.',
                textAlign: TextAlign.center),
        ]),
      )),
    );
  }

  (IconData, Color, String) _describe(SettlementEvent event) {
    return switch (event.kind) {
      'penalty' => (
          Icons.heart_broken,
          AppColors.danger,
          '${event.amount} aura · ${event.questTitle}',
        ),
      'strike' => (
          Icons.close,
          AppColors.danger,
          'Strike ${event.amount} · ${event.questTitle}',
        ),
      'shield_saved' => (
          Icons.security,
          AppColors.neonPurple,
          'Streak Shield saved you · ${event.questTitle}',
        ),
      'failed' => (
          Icons.flag,
          AppColors.danger,
          'Quest failed · ${event.questTitle} '
              '(${event.amount} aura salvaged)',
        ),
      'bonus' => (
          Icons.stars,
          AppColors.neonYellow,
          '+${event.amount} completion bonus · ${event.questTitle}',
        ),
      'completed' => (
          Icons.emoji_events,
          AppColors.neonGreen,
          'Quest completed · ${event.questTitle} '
              '(${event.amount} aura banked)',
        ),
      'duel_won' => (
          Icons.back_hand_outlined,
          AppColors.neonGreen,
          event.amount == 0
              ? 'Ego Duel won · ${event.questTitle}'
              : 'Past duel won · ${event.questTitle}',
        ),
      'duel_lost' => (
          Icons.back_hand_outlined,
          AppColors.danger,
          event.roastKey != null
              ? '${GameRoasts.line(event.roastKey!)} · ${event.questTitle}'
              : 'Past duel lost · ${event.questTitle}',
        ),
      'versus_won' => (
          Icons.sports_kabaddi,
          AppColors.neonGreen,
          'Your team won: +${event.amount} tribute · '
              '${event.questTitle}',
        ),
      'versus_lost' => (
          Icons.sports_kabaddi,
          AppColors.danger,
          'Your team lost: ${event.amount} tribute · '
              '${event.questTitle}',
        ),
      'milestone' => (
          Icons.local_fire_department,
          AppColors.neonYellow,
          '${event.amount}-day streak · ${event.questTitle}',
        ),
      'strike_repaired' => (
          Icons.build,
          AppColors.neonGreen,
          'Strike repaired · ${event.questTitle}',
        ),
      'eliminated' => (
          Icons.dangerous,
          AppColors.danger,
          'Eliminated · ${event.questTitle}',
        ),
      'lms_finished' => (
          Icons.flag,
          AppColors.textSecondary,
          'Last Man Standing over · ${event.questTitle}',
        ),
      'heist_robbed' => (
          Icons.money_off,
          AppColors.danger,
          'Robbed: ${event.amount} aura · ${event.questTitle}',
        ),
      'heist_blocked' => (
          Icons.shield,
          AppColors.neonGreen,
          'Aura Ward blocked a heist · ${event.questTitle}'
        ),
      'heist_expired' => (
          Icons.timer_off,
          AppColors.textSecondary,
          'Heist ended without a payout · ${event.questTitle}'
        ),
      'heist_hit' => (
          Icons.savings,
          AppColors.neonGreen,
          'Heist paid off: +${event.amount} · ${event.questTitle}',
        ),
      'avoided' => (
          Icons.shield_moon,
          AppColors.neonGreen,
          'Stayed clean: +${event.amount} · ${event.questTitle}',
        ),
      'slip_over' => (
          Icons.block,
          AppColors.danger,
          'Slipped past the limit · ${event.questTitle}',
        ),
      _ => (Icons.info_outline, AppColors.textSecondary, event.questTitle),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(settlementEventsProvider).valueOrNull ?? const [];
    if (events.isEmpty) return const SizedBox.shrink();


    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle('Latest'),
        GroupedCard(children: [
          for (final event in events.take(5))
            Builder(builder: (context) {
              final (icon, color, text) = _describe(event);
              return AppListRow(
                leading: Icon(icon, color: color, size: 20),
                title: text,
                chevron: true,
                onTap: () => _openEvent(context, event),
              );
            }),
        ]),
        const SizedBox(height: AppSpace.xl),
      ],
    );
  }
}

/// Shared check-in button used by the agenda + risk cards.
class _CheckInButton extends ConsumerStatefulWidget {
  const _CheckInButton({required this.item});

  final AgendaItem item;

  @override
  ConsumerState<_CheckInButton> createState() => _CheckInButtonState();
}

class _CheckInButtonState extends ConsumerState<_CheckInButton> {
  bool _submitting = false;
  AgendaItem get item => widget.item;

  Future<void> _checkIn(BuildContext context, WidgetRef ref) async {
    if (_submitting ||
        ref.read(checkInControllerProvider(item.challenge.id)).isLoading) {
      return;
    }
    final owner = ref.read(currentUserProvider)?.id;
    setState(() => _submitting = true);
    try {
      await _performCheckIn(context, ref);
    } catch (error, stack) {
      debugPrint('Home check-in action failed: $error');
      debugPrintStack(stackTrace: stack);
      if (context.mounted && ref.read(currentUserProvider)?.id == owner) {
        showActionFeedback(ScaffoldMessenger.of(context),
            error: true,
            message: 'Could not complete this check-in. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _performCheckIn(BuildContext context, WidgetRef ref) async {
    final owner = ref.read(currentUserProvider)?.id;
    if (owner == null) return;
    final roasts = ref.read(targetedRoastsProvider).valueOrNull ?? [];
    final pendingRoast =
        roasts.where((r) => r.challengeId == item.challenge.id).firstOrNull;

    if (pendingRoast != null) {
      await showTargetedRoastLockDialog(context, ref, pendingRoast);
      if (!context.mounted) return;
    }
    if (ref.read(currentUserProvider)?.id != owner) return;

    final messenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(checkInControllerProvider(item.challenge.id).notifier)
        .checkIn(questTitle: item.challenge.title);
    if (!context.mounted || ref.read(currentUserProvider)?.id != owner) return;

    if (result.isQueuedOffline) {
      showActionFeedback(messenger,
          pending: true, message: 'Saved on this device · waiting to sync');
      return;
    }

    if (!result.isSuccess) {
      showActionFeedback(messenger,
          error: true,
          message: result.errorMessage ?? 'Check-in failed. Try again.');
      return;
    }

    final gained = result.auraGained ?? 0;

    // Checking in clears this quest's pokes (server-side trigger) —
    // refresh the inbox so they drop off Home immediately.
    ref.invalidate(unseenNudgesProvider);

    // No extra round trip or blocking reveal before confirming the user's action.
    // Heist details remain available in Activity; zero payout displays no reward.
    showActionFeedback(messenger,
        message:
            '${item.challenge.title} · ${item.canLogBonus ? 'Bonus recorded' : 'check-in confirmed'}',
        confirmedAura: gained);
  }

  @override
  Widget build(BuildContext context) {
    // A running lockout reaches the agenda too. Without this the button
    // here still invites a tap the server is going to refuse.
    final running =
        ref.watch(myBlackoutProvider(item.challenge.id)).valueOrNull;
    if (running != null && running.isRunning) {
      return OutlinedButton.icon(
        onPressed: null,
        style: rowActionStyle(quiet: true, color: AppColors.neonPurple),
        icon: const Icon(Icons.lock_clock, size: 16),
        label: Text(running.remainingLabel),
      );
    }

    // A clock quest's only action is its stopwatch, and the button
    // shows the running time so the clock is visible from Home.
    if (item.challenge.isClock) {
      return ClockQuickButton(challenge: item.challenge);
    }

    // Progress quests are never ticked off — they collect amounts.
    if (item.challenge.isProgress) {
      final progressBusy =
          ref.watch(progressControllerProvider(item.challenge.id)).isLoading;
      return ElevatedButton.icon(
        onPressed: progressBusy
            ? null
            : () async {
                final roasts =
                    ref.read(targetedRoastsProvider).valueOrNull ?? [];
                final pendingRoast = roasts
                    .where((r) => r.challengeId == item.challenge.id)
                    .firstOrNull;
                if (pendingRoast != null) {
                  await showTargetedRoastLockDialog(context, ref, pendingRoast);
                }
                if (context.mounted) {
                  showAddProgressSheet(context, ref, item.challenge);
                }
              },
        style: rowActionStyle(),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Add'),
      );
    }

    // Negative quests are won by inaction — nothing to tick off, only a
    // slip to own up to.
    if (item.challenge.isAvoid) {
      return SlipButton(
        challenge: item.challenge,
        compact: true,
        busy: ref.watch(slipControllerProvider(item.challenge.id)).isLoading,
        onPressed: () => logSlipAndReveal(context, ref, item.challenge),
      );
    }

    final isLoading = _submitting ||
        ref.watch(checkInControllerProvider(item.challenge.id)).isLoading;

    final style = rowActionStyle();
    return ElevatedButton.icon(
      onPressed: isLoading ? null : () => _checkIn(context, ref),
      style: style,
      icon: isLoading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(item.canLogBonus ? Icons.add : Icons.check, size: 18),
      label: Text(item.canLogBonus ? 'Bonus' : 'Check in'),
    );
  }
}

String _avoidHomeSummary(List<AgendaItem> quests) {
  if (quests.length == 1) {
    final item = quests.single;
    final challenge = item.challenge;
    if (challenge.slipLimitBroken) {
      return 'Limit exceeded · the next period is a fresh start.';
    }
    final slipCount = challenge.dailyAllowance == 0
        ? '${challenge.slipsInPeriod} slips so far'
        : '${challenge.slipsInPeriod}/${challenge.dailyAllowance} slips this period';
    if (item.previousAvoidPeriodProtected) {
      return 'Last period protected · current period: $slipCount';
    }
    return 'Avoid goal in progress · $slipCount';
  }

  final protected =
      quests.where((item) => item.previousAvoidPeriodProtected).length;
  final overLimit =
      quests.where((item) => item.challenge.slipLimitBroken).length;
  final onTrack = quests.length - overLimit;
  final details = <String>[
    '$onTrack on track',
    if (protected > 0) '$protected last period protected',
    if (overLimit > 0) '$overLimit over limit',
  ];
  return '${quests.length} avoid goals tracked separately · ${details.join(' · ')}';
}

class _EditorialAvoidMark extends StatelessWidget {
  const _EditorialAvoidMark({required this.quests});

  final List<AgendaItem> quests;

  @override
  Widget build(BuildContext context) {
    final protected =
        quests.where((item) => item.previousAvoidPeriodProtected).length;
    final overLimit =
        quests.where((item) => item.challenge.slipLimitBroken).length;
    final allProtected = protected == quests.length;
    final color = overLimit > 0
        ? AppColors.danger
        : allProtected
            ? AppColors.successText
            : AppColors.accentText;
    final icon = overLimit > 0
        ? Icons.gpp_bad_outlined
        : allProtected
            ? Icons.verified_user_outlined
            : Icons.shield_outlined;
    final label = _avoidHomeSummary(quests);

    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        image: true,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: color.withValues(alpha: 0.7), width: 1.5),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 23, color: color),
              if (quests.length > 1)
                Positioned(
                  right: 1,
                  top: 1,
                  child: Container(
                    constraints:
                        const BoxConstraints(minWidth: 15, minHeight: 15),
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${quests.length}',
                      style: TextStyle(
                        color: AppColors.background,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A quest that still needs a check-in in the current period: one row
/// with its symbol, title, one line of facts and its action.
class _AgendaCard extends ConsumerWidget {
  const _AgendaCard({super.key, required this.item, this.critical = false});

  final AgendaItem item;

  /// One more miss loses the quest: the facts line says so in red.
  final bool critical;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final mq = MediaQuery.of(context);
    final stackAction =
        mq.textScaler.scale(1) > 1.3 && mq.size.width < 480;
    final challenge = item.challenge;
    final roasts = ref.watch(targetedRoastsProvider).valueOrNull ?? [];
    final pendingRoast =
        roasts.where((r) => r.challengeId == challenge.id).firstOrNull;

    final (String facts, Color factsColor) = critical
        ? (
            item.deadlineToday
                ? 'Last chance: miss today and it is lost'
                : 'Last chance: ${item.demandLabel}',
            AppColors.danger
          )
        : challenge.isAvoid
            ? (_avoidFacts(item), _avoidColor(challenge))
            : challenge.isProgress
                ? (challenge.checkinPeriod == CheckinPeriod.daily
                    ? 'Today'
                    : item.demandLabel, AppColors.textSecondary)
                : (_checkFacts(item), AppColors.textSecondary);

    Future<void> openQuest() async {
      if (pendingRoast != null) {
        await showTargetedRoastLockDialog(context, ref, pendingRoast);
      }
      if (context.mounted) {
        context.push('${AppRoutes.challenges}/${challenge.id}');
      }
    }

    return InkWell(
      onTap: openQuest,
      child: Padding(
        padding: AppSpace.row,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (pendingRoast != null) ...[
              InkWell(
                onTap: () =>
                    showTargetedRoastLockDialog(context, ref, pendingRoast),
                borderRadius: BorderRadius.circular(AppShapes.radius),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.md, vertical: AppSpace.sm),
                  decoration: BoxDecoration(
                    color: AppColors.neonPurple.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppShapes.radius),
                  ),
                  child: Row(children: [
                    Icon(Icons.lock_clock,
                        color: AppColors.neonPurple, size: 18),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        'Roast from @${pendingRoast.senderUsername} · '
                        'tap to face it (${pendingRoast.durationSeconds}s)',
                        style: textTheme.labelMedium
                            ?.copyWith(color: AppColors.neonPurple),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
            ],
            Row(
              children: [
                QuestIconBox(critical
                    ? Icons.warning_amber_rounded
                    : QuestSymbol.of(challenge)),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        button: true,
                        hint: 'Opens the quest',
                        child: Text(
                          challenge.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(facts,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              textTheme.bodySmall?.copyWith(color: factsColor)),
                    ],
                  ),
                ),
                if (!stackAction) ...[
                  const SizedBox(width: AppSpace.md),
                  _CheckInButton(item: item),
                ],
              ],
            ),
            // Large text on a narrow phone: the button goes below the
            // title instead of squeezing it.
            if (stackAction)
              Padding(
                padding: const EdgeInsets.only(
                    left: 40 + AppSpace.md, top: AppSpace.sm),
                child: Align(
                    alignment: Alignment.centerLeft,
                    child: _CheckInButton(item: item)),
              ),
            if (challenge.isProgress) ...[
              const SizedBox(height: AppSpace.sm),
              Padding(
                padding: const EdgeInsets.only(left: 40 + AppSpace.md),
                child: QuestProgressBar(challenge: challenge, compact: true),
              ),
              // One-tap amounts, so a set of reps is logged without a sheet.
              if (!challenge.isClock)
                Padding(
                  padding: const EdgeInsets.only(left: 40 + AppSpace.md),
                  child: QuickProgressActions(challenge: challenge),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

String _checkFacts(AgendaItem item) {
  final c = item.challenge;
  final parts = <String>[
    if (c.checkinPeriod != CheckinPeriod.daily) item.demandLabel else 'Daily',
  ];
  return parts.join(' · ');
}

String _avoidFacts(AgendaItem item) {
  final c = item.challenge;
  if (c.slipLimitBroken) return 'Limit passed · next period starts fresh';
  final slips = c.dailyAllowance == 0
      ? '${c.slipsInPeriod} slips'
      : '${c.slipsInPeriod}/${c.dailyAllowance} slips';
  return item.previousAvoidPeriodProtected
      ? 'Safe so far · $slips'
      : 'In progress · $slips';
}

Color _avoidColor(Challenge c) => c.slipLimitBroken
    ? AppColors.danger
    : c.slipNearLimit
        ? AppColors.warningText
        : AppColors.textSecondary;

/// A quest that dies on the next miss — the same row, with the risk in red.
class _RiskCard extends StatelessWidget {
  const _RiskCard({super.key, required this.item});

  final AgendaItem item;

  @override
  Widget build(BuildContext context) =>
      _AgendaCard(item: item, critical: true);
}

/// A quest whose strike budget is spent: it's over, the server just
/// hasn't been asked yet. No check-in button — it would only error.
class _DoomedCard extends StatelessWidget {
  const _DoomedCard({required this.item});

  final AgendaItem item;

  @override
  Widget build(BuildContext context) {
    return AppListRow(
      leading:
          const QuestIconBox(Icons.heart_broken_outlined, size: 40, muted: true),
      title: item.challenge.title,
      titleColor: AppColors.textSecondary,
      subtitle: 'Lost · ${item.strikesUsed} missed, '
          'only ${item.challenge.maxStrikes} allowed',
      chevron: true,
      onTap: () => context.push('${AppRoutes.challenges}/${item.challenge.id}'),
    );
  }
}

/// One line per quest already satisfied this period.
class _DoneRow extends ConsumerWidget {
  const _DoneRow({required this.item});

  final AgendaItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPending = ref.watch(pendingCheckInsProvider).any((p) =>
        p.challengeId == item.challenge.id &&
        DateUtils.isSameDay(p.date, DateTime.now().toUtc()));
    final detail = isPending
        ? 'Waiting to sync'
        : item.challenge.checkinPeriod != CheckinPeriod.daily
            ? '${item.doneInPeriod.clamp(0, item.target)}/${item.target}'
                '${item.bonusCount > 0 ? ' · +${item.bonusCount} Bonus' : ''}'
            : null;

    return AppListRow(
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isPending
              ? AppColors.surfaceLight
              : AppColors.successText.withValues(alpha: .14),
        ),
        child: Icon(isPending ? Icons.cloud_upload_outlined : Icons.check,
            size: 20,
            color: isPending ? AppColors.warningText : AppColors.successText),
      ),
      title: item.challenge.title,
      titleColor: AppColors.textSecondary,
      subtitle: detail,
      onTap: () => context.push('${AppRoutes.challenges}/${item.challenge.id}'),
      trailing: !isPending && item.challenge.isClock
          ? ClockQuickButton(challenge: item.challenge)
          : !isPending && item.canLogBonus
              ? _CheckInButton(item: item)
              : null,
    );
  }
}

/// Nothing open: either everything is checked in, or there are no
/// quests at all.
class _AllDoneCard extends StatelessWidget {
  const _AllDoneCard(
      {required this.hasQuests,
      this.restingCount = 0,
      this.upcomingCount = 0,
      this.waitingForSync = false,
      this.hasLostQuests = false});

  final bool hasQuests;
  final int restingCount;
  final int upcomingCount;
  final bool waitingForSync;
  final bool hasLostQuests;

  @override
  Widget build(BuildContext context) {
    if (!hasQuests && !waitingForSync && !hasLostQuests) {
      // Quests exist, they just ask nothing today.
      if (restingCount > 0 || upcomingCount > 0) {
        return AppStatePanel(
            title: restingCount > 0 ? 'Rest day.' : 'Nothing due yet.',
            message: restingCount > 0
                ? '$restingCount quest${restingCount == 1 ? '' : 's'} '
                    'take${restingCount == 1 ? 's' : ''} today off. Nothing '
                    'is due and no strike can land.'
                : 'Your quests have not started yet. They are listed under '
                    'Upcoming.',
            icon: Icons.self_improvement);
      }
      return AppStatePanel(
          title: 'Small habit. Big energy.',
          message:
              'Pick something you want to do more often. Make it your first quest.',
          actionLabel: 'Create a quest',
          onAction: () => CreateChallengeSheet.show(context));
    }
    final textTheme = Theme.of(context).textTheme;
    final color = waitingForSync || hasLostQuests || !hasQuests
        ? AppColors.warningText
        : AppColors.successText;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppColors.panelDecoration(accent: color),
      child: Row(
        children: [
          ThemeIcon(
            icon: waitingForSync
                ? Icons.cloud_upload_outlined
                : hasLostQuests
                    ? Icons.info_outline
                    : hasQuests
                        ? Icons.emoji_events
                        : Icons.add_circle_outline,
            matrixChar: hasQuests ? '[*]' : '[+]',
            size: 28,
            color: color,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              waitingForSync
                  ? 'Saved on this device. We will sync when you are back online.'
                  : hasLostQuests
                      ? 'No check-ins available. Review your finished quests below.'
                      : hasQuests
                          ? 'All check-ins done. Come back tomorrow.'
                          : 'No running quests — head to Quests and '
                              'forge your first one.',
              style: textTheme.bodyMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
