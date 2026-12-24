import 'package:flutter/material.dart';
import 'app_colors.dart';

/// The only gaps the app uses. Pick from this scale instead of typing a
/// number: an 8-point rhythm with 4 and 12 for tight spots.
abstract class AppSpace {
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32;
  static const double touch = 48;

  /// Side gutter of every screen.
  static const double gutter = 20;
  static const page = EdgeInsets.fromLTRB(gutter, 8, gutter, 32);

  /// Space between two sections of a screen, above a section title.
  static const double section = 32;

  /// Inner padding of a card.
  static const card = EdgeInsets.all(lg);

  /// One row inside a grouped card.
  static const row = EdgeInsets.symmetric(horizontal: lg, vertical: md);
}

abstract class AppShapes {
  /// Controls: buttons, chips, inputs.
  static double get radius =>
      AppColors.activeType == AppThemeType.neoBrutalist ? 12 : 16;

  /// Cards and sheets.
  static const double cardRadius = 16;
  static double get stroke =>
      AppColors.activeType == AppThemeType.neoBrutalist ? 1.5 : 1;

  /// The quiet edge of a card: a hairline, not an ink frame.
  static Color get hairline => AppColors.outline.withValues(
      alpha: AppColors.activeType == AppThemeType.neoBrutalist
          ? (AppColors.isDark ? .22 : .14)
          : 1);
  static RoundedRectangleBorder get card => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cardRadius),
        side: BorderSide(color: hairline, width: 1),
      );
  static RoundedRectangleBorder get panel => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: AppColors.outline, width: stroke),
      );
  static RoundedRectangleBorder get dialog => card;
  static RoundedRectangleBorder get sheet => RoundedRectangleBorder(
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(cardRadius + 8)),
        side: BorderSide(color: hairline, width: 1),
      );
}

/// Select foreground from the actual fill, including status colours.
Color readableOn(Color background) {
  final l = background.computeLuminance();
  return (l + .05) / .05 >= 1.05 / (l + .05) ? Colors.black : Colors.white;
}
