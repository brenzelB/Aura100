import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/badges.dart';

/// Milestones on the profile: earned ones first, then the ones closest to
/// being earned. Collapsed to one row's worth until the player asks.
class BadgeShelf extends StatefulWidget {
  const BadgeShelf({super.key, required this.badges});

  final List<PlayerBadge> badges;

  @override
  State<BadgeShelf> createState() => _BadgeShelfState();
}

class _BadgeShelfState extends State<BadgeShelf> {
  static const _folded = 6;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final earned = widget.badges.where((b) => b.earned).toList();
    final open = widget.badges.where((b) => !b.earned).toList()
      ..sort((a, b) => b.ratio.compareTo(a.ratio));
    // Folded, the shelf always keeps room for the next few goals. Showing
    // only what is already done would leave nothing to aim for.
    final shown = _all
        ? [...earned, ...open]
        : [
            ...earned.reversed.take(_folded - open.length.clamp(0, 3)),
            ...open.take(3),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('BADGES',
                  style: textTheme.headlineSmall
                      ?.copyWith(color: AppColors.warningText)),
            ),
            Text('${earned.length} of ${widget.badges.length}',
                style: textTheme.bodySmall
                    ?.copyWith(color: AppColors.textSecondary)),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final columns = box.maxWidth < 300 || scale > 1.3
              ? 2
              : box.maxWidth > 700
                  ? 6
                  : 3;
          const gap = 10.0;
          final width = (box.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final badge in shown)
                // A floor, not a fixed height: larger type may need more.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: width,
                    maxWidth: width,
                    minHeight: 126 * scale.clamp(1.0, 2.0),
                  ),
                  child: _BadgeTile(badge),
                ),
            ],
          );
        }),
        if (widget.badges.length > _folded)
          TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(_all ? 'SHOW LESS' : 'SHOW ALL BADGES'),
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
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: AppColors.panelDecoration(
                accent:
                    earned ? AppColors.neonYellow : AppColors.textSecondary),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Opacity(
                  opacity: earned ? 1 : 0.35,
                  child:
                      Text(badge.emoji, style: const TextStyle(fontSize: 26)),
                ),
                const SizedBox(height: 4),
                Text(
                  badge.title,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: earned
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    height: 1.2,
                  ),
                ),
                if (!earned) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: badge.ratio,
                      minHeight: 4,
                      color: AppColors.neonPurple,
                      backgroundColor: AppColors.surfaceLight,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text('${badge.value}/${badge.goal}',
                      style: textTheme.labelSmall
                          ?.copyWith(color: AppColors.textSecondary)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
