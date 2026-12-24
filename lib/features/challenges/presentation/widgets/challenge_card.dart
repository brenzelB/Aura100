import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../application/challenge_providers.dart';
import '../../domain/challenge.dart';
import '../../domain/quest_symbol.dart';

/// One quest in the Quests overview: symbol, title, one line of facts
/// and the quest's Aura. Actions live on Home and in the quest itself,
/// so this list stays a calm overview.
class ChallengeCard extends ConsumerWidget {
  const ChallengeCard({super.key, required this.challenge});

  final Challenge challenge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    // A running lockout is worth knowing before opening the quest.
    final running = ref.watch(myBlackoutProvider(challenge.id)).valueOrNull;
    final blackout = running != null && running.isRunning ? running : null;
    final savedOffline = ref.watch(pendingCheckInsProvider).any((p) =>
        p.challengeId == challenge.id &&
        DateUtils.isSameDay(p.date, DateTime.now().toUtc()));

    final status = _status(challenge, blackout?.remainingLabel, savedOffline);
    final facts = <String>[
      if (challenge.mode == QuestMode.coop) 'Co-op',
      if (challenge.mode == QuestMode.versus)
        challenge.myTeam == 'blue' ? 'Team blue' : 'Team red',
      if (!challenge.isOver) _timeLeft(challenge),
      if (challenge.memberCount > 1) '${challenge.memberCount} players',
      if (challenge.checkinPeriod != CheckinPeriod.daily)
        '${challenge.checkinsPerPeriod}× a '
            '${challenge.checkinPeriod == CheckinPeriod.weekly ? 'week' : 'month'}',
      if (challenge.strikesUsed > 0)
        '${challenge.strikesUsed}/${challenge.maxStrikes} strikes',
    ];

    return InkWell(
      onTap: () => context.push('${AppRoutes.challenges}/${challenge.id}'),
      child: Padding(
        padding: AppSpace.row,
        child: Row(
          children: [
            QuestIconBox(QuestSymbol.of(challenge), muted: challenge.isOver),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    challenge.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                        color: challenge.isOver
                            ? AppColors.textSecondary
                            : AppColors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    facts.join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall
                        ?.copyWith(color: AppColors.textSecondary),
                  ),
                  if (status != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    _StatusPill(status),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            AuraAmount(challenge.myAura),
            Icon(Icons.chevron_right, size: 20, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

String _timeLeft(Challenge c) {
  if (c.isLobby) return 'In the lobby';
  if (c.isEndless) return 'Day ${c.runningDays}';
  if (!c.hasStarted) {
    final hours = c.startsOn.difference(DateTime.now().toUtc()).inHours;
    final days = hours <= 0 ? 1 : (hours / 24).ceil();
    return 'Starts in $days ${days == 1 ? 'day' : 'days'}';
  }
  return c.daysLeft <= 1
      ? 'Ends today'
      : '${c.daysLeft} days left';
}

/// The one state worth a label. Null for a normal running quest.
_Status? _status(Challenge c, String? lockedFor, bool savedOffline) {
  if (c.isWon) return _Status('Won', Icons.emoji_events_outlined, _Tone.good);
  if (c.amIOut) return _Status('Out', Icons.close, _Tone.bad);
  if (c.isFinished) return _Status('Finished', Icons.flag_outlined, _Tone.quiet);
  if (lockedFor != null) {
    return _Status('Locked · $lockedFor', Icons.lock_clock, _Tone.bad);
  }
  if (c.isLobby) return _Status('Lobby', Icons.hourglass_empty, _Tone.quiet);
  if (!c.hasStarted) return _Status('Soon', Icons.schedule, _Tone.quiet);
  if (!c.runsToday) return _Status('Rest day', Icons.weekend_outlined, _Tone.quiet);
  if (savedOffline) {
    return _Status('Saved · waiting to sync', Icons.cloud_upload_outlined,
        _Tone.quiet);
  }
  if (c.checkedInToday && !c.isAvoid) {
    return _Status('Done today', Icons.check, _Tone.good);
  }
  return null;
}

enum _Tone { good, bad, quiet }

class _Status {
  const _Status(this.label, this.icon, this.tone);
  final String label;
  final IconData icon;
  final _Tone tone;
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);

  final _Status status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status.tone) {
      _Tone.good => AppColors.successText,
      _Tone.bad => AppColors.danger,
      _Tone.quiet => AppColors.textSecondary,
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(status.icon, size: 14, color: color),
      const SizedBox(width: AppSpace.xs),
      Text(status.label,
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(color: color)),
    ]);
  }
}
