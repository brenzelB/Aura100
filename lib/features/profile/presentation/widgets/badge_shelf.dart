import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../domain/badges.dart';

/// Milestones on the profile: one row with the latest earned badges and
/// the next goal. "All" opens the full shelf in place.
class BadgeShelf extends StatefulWidget {
  const BadgeShelf({super.key, required this.badges});

  final List<PlayerBadge> badges;

  @override
  State<BadgeShelf> createState() => _BadgeShelfState();
}

class _BadgeShelfState extends State<BadgeShelf> {
  static const _folded = 4;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final earned = widget.badges.where((b) => b.earned).toList();
    final open = widget.badges.where((b) => !b.earned).toList()
      ..sort((a, b) => b.ratio.compareTo(a.ratio));
    // Folded, the row always keeps the next goal in view.
    final shown = _all
        ? [...earned, ...open]
        : [
            ...earned.reversed.take(_folded - (open.isEmpty ? 0 : 1)),
            ...open.take(1),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'Badges',
          trailing: '${earned.length} of ${widget.badges.length}',
          actionLabel: widget.badges.length > _folded
              ? (_all ? 'Less' : 'All')
              : null,
          onAction: () => setState(() => _all = !_all),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm, vertical: AppSpace.lg),
          child: LayoutBuilder(builder: (context, box) {
            final columns = MediaQuery.textScalerOf(context).scale(1) > 1.3
                ? 3
                : 4;
            final width = box.maxWidth / columns;
            return Wrap(
              runSpacing: AppSpace.lg,
              children: [
                for (final badge in shown)
                  SizedBox(width: width, child: _BadgeTile(badge)),
              ],
            );
          }),
        ),
      ],
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile(this.badge);

  final PlayerBadge badge;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final earned = badge.earned;

    return Semantics(
      container: true,
      label: '${badge.title}. ${badge.hint}. '
          '${earned ? 'Earned' : '${badge.value} of ${badge.goal}'}',
      child: ExcludeSemantics(
        child: Tooltip(
          message: badge.hint,
          triggerMode: TooltipTriggerMode.tap,
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: earned
                      ? AppColors.neonYellow.withValues(alpha: .28)
                      : AppColors.surfaceLight,
                ),
                child: Icon(badge.icon,
                    size: 26,
                    color: earned
                        ? AppColors.textPrimary
                        : AppColors.textSecondary.withValues(alpha: .55)),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                earned ? badge.title : '${badge.value}/${badge.goal}',
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(
                  color:
                      earned ? AppColors.textPrimary : AppColors.textSecondary,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
