import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/design_tokens.dart';

/// Small shared building blocks for the calm layout: one section title,
/// one card, one list row, one stat row and one main action. Screens use
/// these instead of styling each block by hand, so gaps and type sizes
/// stay the same everywhere.

/// A section title in sentence case with an optional count on the right
/// and an optional text action.
class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.trailing,
    this.actionLabel,
    this.onAction,
    this.actions = const [],
    this.top = AppSpace.section,
  });

  /// Icon buttons at the right end, e.g. invite and share.
  final List<Widget> actions;

  final String title;
  final String? trailing;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Space above the title. The first section of a screen passes less.
  final double top;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(
          top: actions.isEmpty ? top : top - AppSpace.sm,
          bottom: actions.isEmpty ? AppSpace.md : AppSpace.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: textTheme.titleLarge),
            ),
          ),
          if (trailing != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(trailing!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600)),
            ),
          if (actionLabel != null) ...[
            if (trailing != null) const SizedBox(width: AppSpace.xs),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                foregroundColor: AppColors.textPrimary,
              ),
              child: Text(actionLabel!),
            ),
          ],
          ...actions,
        ],
      ),
    );
  }
}

/// The one card surface: flat fill, hairline edge, radius 16.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = AppSpace.card,
    this.onTap,
    this.fill,
    this.danger = false,
    this.margin = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// A tint laid over the card surface, e.g. for a request banner.
  final Color? fill;
  final bool danger;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    // AppColors is global state; depending on the theme makes even a
    // const card repaint when the player switches look or mode.
    Theme.of(context);
    final decoration = AppColors.panelDecoration(
        accent: AppColors.textPrimary, fill: fill, isDanger: danger);
    final radius = BorderRadius.circular(AppShapes.cardRadius);
    return Padding(
      padding: margin,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: decoration,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Several rows in one card, split by hairlines.
class GroupedCard extends StatelessWidget {
  const GroupedCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final visible = children.toList();
    return AppCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppShapes.cardRadius),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < visible.length; i++) ...[
              if (i > 0)
                Divider(
                    height: 1,
                    thickness: 1,
                    color: AppShapes.hairline.withValues(
                        alpha: AppShapes.hairline.a * .6)),
              visible[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// One row of a grouped card: leading, title, subtitle, trailing.
class AppListRow extends StatelessWidget {
  const AppListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.value,
    this.onTap,
    this.chevron = false,
    this.titleColor,
  });

  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  /// A short value on the right, e.g. "On" or "3 of 3".
  final String? value;
  final VoidCallback? onTap;
  final bool chevron;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final mq = MediaQuery.of(context);
    // Large text on a narrow phone: the trailing control moves under the
    // text instead of squeezing it to nothing.
    final stack = trailing != null &&
        mq.textScaler.scale(1) > 1.3 &&
        mq.size.width < 480;
    final valueText = value == null
        ? null
        : Text(value!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary));

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: AppSpace.row,
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: AppSpace.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title,
                        style: textTheme.titleMedium
                            ?.copyWith(color: titleColor)),
                    if (subtitle != null)
                      Text(subtitle!,
                          style: textTheme.bodySmall
                              ?.copyWith(color: AppColors.textSecondary)),
                    if (stack) ...[
                      const SizedBox(height: AppSpace.sm),
                      trailing!,
                    ],
                  ],
                ),
              ),
              if (valueText != null) ...[
                const SizedBox(width: AppSpace.sm),
                Flexible(child: valueText),
              ],
              if (trailing != null && !stack) ...[
                const SizedBox(width: AppSpace.sm),
                trailing!,
              ],
              if (chevron) ...[
                const SizedBox(width: AppSpace.xs),
                Icon(Icons.chevron_right,
                    size: 20, color: AppColors.textSecondary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The rounded square that carries a quest's line icon.
class QuestIconBox extends StatelessWidget {
  const QuestIconBox(this.icon, {super.key, this.size = 40, this.muted = false});

  final IconData icon;
  final double size;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    Theme.of(context); // repaint on a theme switch, see AppCard
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surfaceLight.withValues(alpha: .7),
          borderRadius: BorderRadius.circular(size * .3),
        ),
        child: Icon(icon,
            size: size * .52,
            color: muted ? AppColors.textSecondary : AppColors.textPrimary),
      ),
    );
  }
}

/// Aura as a bolt icon plus the number, never an emoji.
class AuraAmount extends StatelessWidget {
  const AuraAmount(this.amount,
      {super.key, this.prefix = '', this.style, this.color});

  final int amount;
  final String prefix;
  final TextStyle? style;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.titleSmall!;
    final tint = color ?? AuraAmount.ink;
    final size = (base.fontSize ?? 14) * 1.05;
    return Semantics(
      label: '$prefix$amount Aura',
      child: ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.bolt, size: size, color: tint),
          Flexible(
            child: Text('$prefix$amount',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
                style: base.copyWith(color: tint)),
          ),
        ]),
      ),
    );
  }

  /// The one Aura colour, readable on every surface.
  static Color get ink =>
      AppColors.activeType == AppThemeType.editorial
          ? AppColors.accentText
          : AppColors.neonPurple;
}

/// Up to four numbers side by side in one card.
class StatRow extends StatelessWidget {
  const StatRow({super.key, required this.stats});

  final List<StatItem> stats;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < stats.length; i++) ...[
              if (i > 0)
                VerticalDivider(
                    width: 1,
                    thickness: 1,
                    indent: AppSpace.md,
                    endIndent: AppSpace.md,
                    color: AppShapes.hairline),
              Expanded(
                child: Semantics(
                  label: '${stats[i].semanticValue ?? stats[i].value} '
                      '${stats[i].label}',
                  child: ExcludeSemantics(
                    child: InkWell(
                      onTap: stats[i].onTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: AppSpace.lg, horizontal: AppSpace.xs),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            stats[i].valueWidget ??
                                Text(stats[i].value,
                                    maxLines: 1,
                                    style: textTheme.headlineSmall),
                            const SizedBox(height: AppSpace.xs),
                            Text(stats[i].label,
                                textAlign: TextAlign.center,
                                style: textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class StatItem {
  const StatItem(this.value, this.label,
      {this.valueWidget, this.onTap, this.semanticValue});

  final String value;
  final String label;
  final Widget? valueWidget;
  final VoidCallback? onTap;
  final String? semanticValue;
}

/// The one loud button of a screen. In Neo-Brutalist it keeps the ink
/// frame and hard offset shadow; everything else on the screen is calm.
class MainActionButton extends StatelessWidget {
  const MainActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final neo = AppColors.activeType == AppThemeType.neoBrutalist;
    final fill = color ??
        (AppColors.activeType == AppThemeType.editorial
            ? AppColors.neonPink
            : AppColors.neonCyan);
    final enabled = onPressed != null && !busy;
    final ink = readableOn(fill);
    final child = busy
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: ink))
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: enabled ? ink : null),
              const SizedBox(width: AppSpace.sm),
            ],
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ]);
    final button = SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: enabled ? onPressed : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: fill,
          foregroundColor: ink,
          textStyle: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: neo
                ? BorderSide(color: AppColors.outline, width: 2)
                : BorderSide.none,
          ),
        ),
        child: child,
      ),
    );
    if (!neo || !enabled) return button;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: AppColors.shadow, offset: const Offset(3, 3)),
        ],
      ),
      child: button,
    );
  }
}

/// The one style for a quest's action in a list row: same height, same
/// shape and same colour for check in, add and start. [quiet] is for an
/// action that is not progress, like owning up to a slip.
ButtonStyle rowActionStyle({bool quiet = false, Color? color}) {
  final neo = AppColors.activeType == AppThemeType.neoBrutalist;
  final fill = color ??
      (AppColors.activeType == AppThemeType.editorial
          ? AppColors.neonPink
          : AppColors.neonCyan);
  const textStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w800);
  const padding = EdgeInsets.symmetric(horizontal: AppSpace.md + 2);
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppShapes.radius),
    side: quiet
        ? BorderSide(color: (color ?? AppColors.textSecondary).withValues(alpha: .45))
        : neo
            ? BorderSide(color: AppColors.outline, width: 1.5)
            : BorderSide.none,
  );
  if (quiet) {
    return OutlinedButton.styleFrom(
      foregroundColor: color ?? AppColors.textSecondary,
      backgroundColor: Colors.transparent,
      minimumSize: const Size(0, 40),
      padding: padding,
      textStyle: textStyle,
      shape: shape,
      side: shape.side,
    );
  }
  return ElevatedButton.styleFrom(
    backgroundColor: fill,
    foregroundColor: readableOn(fill),
    disabledBackgroundColor: AppColors.surfaceLight,
    disabledForegroundColor: AppColors.textSecondary,
    minimumSize: const Size(0, 40),
    padding: padding,
    textStyle: textStyle,
    elevation: 0,
    shape: shape,
  );
}
