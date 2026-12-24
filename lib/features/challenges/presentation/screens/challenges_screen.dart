import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/widgets/app_states.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../../../core/theme/motion.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../application/challenge_providers.dart';
import '../../domain/challenge.dart';
import '../widgets/challenge_card.dart';
import '../widgets/create_challenge_sheet.dart';
import '../widgets/join_by_code_sheet.dart';

/// My Challenges tab: the user's active quests.
class ChallengesScreen extends ConsumerWidget {
  const ChallengesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challengesAsync = ref.watch(myChallengesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Quests'), actions: [
        IconButton(
          tooltip: 'Join with a code',
          icon: const Icon(Icons.key_outlined),
          onPressed: () => JoinByCodeSheet.show(context),
        ),
        IconButton(
          tooltip: 'Create a quest',
          icon: const Icon(Icons.add),
          onPressed: () => CreateChallengeSheet.show(context),
        ),
      ]),
      body: RefreshIndicator(
        color: AppColors.neonYellow,
        backgroundColor: AppColors.surface,
        onRefresh: () => ref.refresh(myChallengesProvider.future),
        child: challengesAsync.when(
          // Refreshing keeps the list on screen (no spinner flash, and
          // the entrance stagger doesn't replay every pull).
          skipLoadingOnReload: true,
          // ── Data: the quest list (or a hero empty state) ──────
          data: (challenges) => challenges.isEmpty
              ? const _EmptyState()
              : _GroupedQuestList(challenges: challenges),

          // ── Loading ───────────────────────────────────────────
          loading: () => const AppLoadingState(label: 'Loading your quests…'),

          // ── Error with retry ──────────────────────────────────
          error: (error, _) => _ErrorState(
            error: error,
            onRetry: () => ref.invalidate(myChallengesProvider),
          ),
        ),
      ),
    );
  }
}

/// Shown when the user has no active quests yet.
/// Wrapped in a ListView so pull-to-refresh keeps working.
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: AppSpace.page,
      children: [
        AppStatePanel(
            title: 'Your next chapter starts here.',
            message:
                'Train, learn or break a habit. Start solo, or bring your friends along.',
            icon: Icons.flag_outlined,
            actionLabel: 'New quest',
            onAction: () => CreateChallengeSheet.show(context)),
        const SizedBox(height: AppSpace.md),
        TextButton.icon(
          onPressed: () => JoinByCodeSheet.show(context),
          icon: const Icon(Icons.key_outlined, size: 18),
          label: const Text('Join a friend with a code'),
        ),
      ],
    );
  }
}

/// Load failure with a retry button. Also scrollable for pull-to-refresh.
class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.2),
        Icon(Icons.cloud_off, size: 48, color: AppColors.danger),
        const SizedBox(height: 16),
        Text(
          'Could not load your quests. Check your connection and try again.',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: AppColors.danger),
        ),
        const SizedBox(height: 16),
        Center(
          child: OutlinedButton(
            onPressed: onRetry,
            child: const Text('Try again'),
          ),
        ),
      ],
    );
  }
}

/// The three questions a quest list answers: what am I playing, what is
/// about to start, and what is over. One mixed list sorted by age made
/// a won quest from last month sit between two that are due today.
class _GroupedQuestList extends StatelessWidget {
  const _GroupedQuestList({required this.challenges});

  final List<Challenge> challenges;

  @override
  Widget build(BuildContext context) {
    final active = <Challenge>[];
    final waiting = <Challenge>[];
    final finished = <Challenge>[];
    for (final c in challenges) {
      if (c.isOver) {
        finished.add(c);
      } else if (c.isLobby || !c.hasStarted) {
        waiting.add(c);
      } else {
        active.add(c);
      }
    }
    final sections = [
      ('Active', active),
      ('Waiting to start', waiting),
      ('Finished', finished),
    ].where((s) => s.$2.isNotEmpty).toList();

    final children = <Widget>[];
    var index = 0;
    for (final (title, quests) in sections) {
      children.add(SectionHeader(title,
          trailing: '${quests.length}',
          top: children.isEmpty ? AppSpace.sm : AppSpace.section));
      children.add(StaggeredEntrance(
        delay: StaggeredEntrance.forIndex(index++),
        child: GroupedCard(children: [
          for (final quest in quests) ChallengeCard(challenge: quest),
        ]),
      ));
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: AppSpace.page,
      children: children,
    );
  }
}
