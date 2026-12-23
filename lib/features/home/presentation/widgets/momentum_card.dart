import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../application/home_providers.dart';
import '../../domain/momentum.dart';

/// The streak across all quests, with the last seven days under it.
///
/// Renders nothing until there is something to say: before the numbers
/// are in, without a connection, and for a player without a quest.
class MomentumCard extends ConsumerWidget {
  const MomentumCard({super.key});

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  static (String, String) _copy(Momentum m) {
    final restToday = m.week.last.$2 == MomentumDay.rest;
    if (m.current == 0) {
      return m.isEmpty
          ? ('Start your streak', 'Log one thing today and day one is in.')
          : (
              'New streak, same you',
              'Your best is ${_days(m.best)}. Log one '
                  'thing today to start again.'
            );
    }
    final title = '${m.current}-day streak';
    if (m.loggedToday) {
      return (
        title,
        m.isRecord
            ? 'Safe for today. Your longest run yet.'
            : 'Safe for today. Your best is ${_days(m.best)}.'
      );
    }
    return (
      title,
      restToday
          ? 'Nothing is due today, so it stays.'
          : 'Log one thing today to keep it.'
    );
  }

  static String _days(int n) => n == 1 ? '1 day' : '$n days';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(themeProvider);
    final momentum = ref.watch(momentumProvider).valueOrNull;
    if (momentum == null) return const SizedBox.shrink();

    final textTheme = Theme.of(context).textTheme;
    final editorial = AppColors.activeType == AppThemeType.editorial;
    final (title, detail) = _copy(momentum);
    final alive = momentum.current > 0;
    final activeDays =
        momentum.week.where((d) => d.$2 == MomentumDay.active).length;

    return Semantics(
      container: true,
      label: '$title. $detail $activeDays of the last 7 days active.',
      child: ExcludeSemantics(
        child: Container(
          key: const Key('momentum-card'),
          margin: const EdgeInsets.only(bottom: 16),
          padding: editorial
              ? const EdgeInsets.only(bottom: 16)
              : const EdgeInsets.all(14),
          decoration: editorial
              ? BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.outline)))
              : AppColors.panelDecoration(accent: AppColors.neonYellow),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(alive ? '🔥' : '🌱',
                      style: const TextStyle(fontSize: 26)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: textTheme.titleMedium?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w800)),
                        Text(detail,
                            style: textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (day, state) in momentum.week)
                    Expanded(
                      child: _DayMark(
                        letter: _letters[day.weekday - 1],
                        state: state,
                        isToday: day == momentum.week.last.$1,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayMark extends StatelessWidget {
  const _DayMark(
      {required this.letter, required this.state, required this.isToday});

  final String letter;
  final MomentumDay state;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color edge, IconData? icon) = switch (state) {
      MomentumDay.active => (
          AppColors.neonGreen,
          AppColors.neonGreen,
          Icons.check
        ),
      MomentumDay.missed => (
          AppColors.danger.withValues(alpha: 0.12),
          AppColors.danger,
          Icons.close
        ),
      MomentumDay.rest => (AppColors.surfaceLight, Colors.transparent, null),
      MomentumDay.open => (Colors.transparent, AppColors.accentText, null),
    };
    return Column(
      children: [
        Text(
          letter,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color:
                    isToday ? AppColors.textPrimary : AppColors.textSecondary,
                fontWeight: isToday ? FontWeight.w900 : FontWeight.w600,
              ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: Border.all(color: edge, width: 1.5),
          ),
          child: icon == null
              ? null
              : Icon(icon,
                  size: 14,
                  color: state == MomentumDay.active
                      ? readableOn(AppColors.neonGreen)
                      : AppColors.danger),
        ),
      ],
    );
  }
}
