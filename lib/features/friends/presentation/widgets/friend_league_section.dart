import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../../../core/widgets/aura_avatar.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../../auth/application/auth_providers.dart';
import '../../application/friends_providers.dart';
import '../../domain/league.dart';

/// Who earned the most XP this week, among friends.
///
/// XP is capped per day, so the table rewards showing up rather than
/// running the most quests. Renders nothing without friends, and nothing
/// on a server that does not know the league yet.
class FriendLeagueSection extends ConsumerWidget {
  const FriendLeagueSection({super.key, this.top = AppSpace.section});

  /// Space above the header; 0 when it opens the screen.
  final double top;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final league = ref.watch(friendLeagueProvider).valueOrNull;
    if (league == null || league.isEmpty) return const SizedBox.shrink();

    final textTheme = Theme.of(context).textTheme;
    final myId = ref.watch(currentUserProvider)?.id;
    final me = league.entries.where((e) => e.userId == myId).firstOrNull;
    final champion = league.lastWeekWinner;
    final daysLeft = FriendLeague.daysLeft(DateTime.now());
    final gap = me == null ? null : league.gapToNext(me);

    final status = league.entries.every((e) => e.xp == 0)
        ? 'A fresh week. The first log takes the lead.'
        : gap != null
            ? '$gap XP to the next place.'
            : me != null &&
                    league.entries.where((e) => e.xp == me.xp).length > 1
                ? 'You share the lead.'
                : 'You are in the lead.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'This week',
          top: top,
          trailing: daysLeft == 1 ? 'Last day' : '$daysLeft days left',
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: Text(status,
              style: textTheme.bodySmall
                  ?.copyWith(color: AppColors.textSecondary)),
        ),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 4),
          clipBehavior: Clip.antiAlias,
          decoration: AppColors.panelDecoration(accent: AppColors.outline),
          child: Column(
            children: [
              for (final entry in league.entries)
                _LeagueRow(
                  entry: entry,
                  rank: league.rankOf(entry),
                  isMe: entry.userId == myId,
                  wonLastWeek: entry.userId == champion?.userId,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LeagueRow extends StatelessWidget {
  const _LeagueRow({
    required this.entry,
    required this.rank,
    required this.isMe,
    required this.wonLastWeek,
  });

  final LeagueEntry entry;
  final int rank;
  final bool isMe;
  final bool wonLastWeek;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scored = entry.xp > 0;
    final xp = Text(
      '${entry.xp} XP',
      style: textTheme.titleSmall?.copyWith(
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w800,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    // Large type leaves no room beside the name, so the score moves below.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return MergeSemantics(
      child: Container(
        color: isMe ? AppColors.neonYellow.withValues(alpha: 0.14) : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 30 * MediaQuery.textScalerOf(context).scale(1),
              // A medal has to be earned, even in a quiet week.
              child: Text(
                '$rank',
                semanticsLabel: 'Place $rank',
                style: textTheme.titleSmall?.copyWith(
                    // A podium place has to be earned, even in a quiet week.
                    color: scored && rank <= 3
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w800),
              ),
            ),
            AuraAvatar(
                emoji: entry.avatarEmoji, username: entry.username, size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isMe ? 'You' : '@${entry.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyLarge?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: isMe ? FontWeight.w800 : FontWeight.w600),
                  ),
                  Text(
                    '${entry.activeDays} active '
                    'day${entry.activeDays == 1 ? '' : 's'}'
                    '${wonLastWeek ? ' · won last week' : ''}',
                    style: textTheme.bodySmall
                        ?.copyWith(color: AppColors.textSecondary),
                  ),
                  if (stacked) xp,
                ],
              ),
            ),
            if (!stacked) ...[const SizedBox(width: 8), xp],
          ],
        ),
      ),
    );
  }
}
