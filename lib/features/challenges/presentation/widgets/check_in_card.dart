import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/text/dates.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/action_feedback.dart';
import '../../../home/presentation/widgets/robbed_notice_gate.dart';
import '../../application/challenge_providers.dart';
import '../../domain/challenge.dart';

/// Checks in for today and says what came of it. The quest card and the
/// quest page share this, so one action never reads two ways.
Future<void> checkInAndReport(
    BuildContext context, WidgetRef ref, Challenge challenge) async {
  // Captured BEFORE the await: the widget may be rebuilt (list
  // invalidation) by the time the snackbar is shown.
  final messenger = ScaffoldMessenger.of(context);
  final bonus = challenge.bonusCheckInAvailable;

  final result = await ref
      .read(checkInControllerProvider(challenge.id).notifier)
      .checkIn(questTitle: challenge.title);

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

  // A heist may have swiped this payout — reveal it and skip the reward
  // toast (the gain is 0 when robbed).
  if (context.mounted) {
    final robbed = await revealRobbedIfAny(context, ref, challenge.id);
    if (robbed != null) return;
  }
  showActionFeedback(messenger,
      message: '${challenge.title} · '
          '${bonus ? 'Bonus recorded' : 'check-in confirmed'}',
      confirmedAura: result.auraGained ?? 0);
}

/// Today's action on the page of a tick-off quest.
///
/// Counting quests have their bar and avoid quests their slip meter. This
/// is the counterpart for the plain ones, which used to offer nothing but
/// a small cell in the timeline far below.
class QuestCheckInCard extends ConsumerWidget {
  const QuestCheckInCard({
    super.key,
    required this.challenge,
    required this.doneToday,
  });

  final Challenge challenge;

  /// Includes a check-in that is saved on this device but not synced yet.
  final bool doneToday;

  /// Whether there is anything to say here at all.
  static bool appliesTo(Challenge c) =>
      c.goalType == GoalType.check && !c.isLobby && !c.isOver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final editorial = AppColors.activeType == AppThemeType.editorial;
    final now = DateTime.now().toUtc();
    final busy = ref.watch(checkInControllerProvider(challenge.id)).isLoading;
    final running = ref.watch(myBlackoutProvider(challenge.id)).valueOrNull;
    final blackout = (running != null && running.isRunning) ? running : null;
    final waitingToSync = ref.watch(pendingCheckInsProvider).any((p) =>
        p.challengeId == challenge.id && DateUtils.isSameDay(p.date, now));

    final bonus = challenge.bonusCheckInAvailable;
    final target = challenge.periodTargetFor(now);
    final perPeriod = challenge.checkinPeriod != CheckinPeriod.daily;
    final count = challenge.checkInsInPeriod +
        (doneToday && !challenge.checkedInToday ? 1 : 0);
    final next = challenge.nextComebackDate(now);
    final canCheckIn = !doneToday &&
        !challenge.isPastEnd &&
        challenge.hasStarted &&
        challenge.runsToday &&
        blackout == null;

    final (String title, String detail) = switch (challenge) {
      _ when challenge.isPastEnd => (
          'The last day is over',
          'The final result is on its way.'
        ),
      _ when !challenge.hasStarted => (
          'Not started yet',
          'Your first check-in opens on ${formatDate(challenge.startsOn)}.'
        ),
      _ when waitingToSync => (
          'Saved on this device',
          'It counts as soon as you are back online.'
        ),
      _ when doneToday => (
          'Done for today',
          perPeriod
              ? '${count.clamp(0, target)} of $target this '
                  '${challenge.checkinPeriod == CheckinPeriod.weekly ? 'week' : 'month'}'
                  '${count > target ? ' · +${count - target} bonus' : ''}'
              : 'The next check-in opens at ${formatDailyReset()}.'
        ),
      _ when !challenge.runsToday => (
          'Rest day',
          next == null
              ? 'Nothing is due today.'
              : 'Nothing is due today. Next up: ${formatWeekdayDate(next)}.'
        ),
      _ when blackout != null => (
          'Blacked out',
          'You can check in again in ${blackout.remainingLabel}.'
        ),
      _ when bonus => (
          'Goal reached',
          'Extra days are optional and add no Aura or XP.'
        ),
      _ => (
          'Did you do it today?',
          perPeriod
              ? '$count of $target this '
                  '${challenge.checkinPeriod == CheckinPeriod.weekly ? 'week' : 'month'}'
              : 'Check in before ${formatDailyReset()}.'
        ),
    };

    final accent = waitingToSync
        ? AppColors.neonYellow
        : doneToday || bonus
            ? AppColors.neonGreen
            : canCheckIn
                ? AppColors.neonCyan
                : AppColors.textSecondary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: AppColors.panelDecoration(accent: accent, glow: canCheckIn),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                waitingToSync
                    ? Icons.cloud_upload_outlined
                    : doneToday
                        ? Icons.check_circle
                        : canCheckIn
                            ? Icons.radio_button_unchecked
                            : Icons.schedule,
                size: 20,
                color: waitingToSync
                    ? AppColors.warningText
                    : doneToday
                        ? AppColors.successText
                        : AppColors.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: textTheme.titleMedium?.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(detail,
                        style: textTheme.bodySmall
                            ?.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          if (canCheckIn) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: const Key('quest-check-in'),
                onPressed: busy
                    ? null
                    : () => checkInAndReport(context, ref, challenge),
                style: ElevatedButton.styleFrom(
                  backgroundColor: editorial
                      ? AppColors.neonPink
                      : bonus
                          ? AppColors.neonPurple
                          : AppColors.neonGreen,
                  foregroundColor:
                      editorial ? AppColors.onAccent : AppColors.background,
                  minimumSize: const Size(0, 52),
                ),
                icon: busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppColors.background),
                      )
                    : const Icon(Icons.bolt),
                label: Text(
                    bonus ? 'LOG BONUS' : 'CHECK IN  +${challenge.auraGain}'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
