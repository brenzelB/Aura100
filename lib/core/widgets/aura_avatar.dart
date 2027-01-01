import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The one avatar of the app: a calm tinted disc with either the
/// player's chosen line icon or the first letter of their name.
///
/// Emojis are not shown anywhere in the app. Older profiles may still
/// store one; they fall back to the initial. A chosen icon is stored as
/// `❖<name>` in `profiles.avatar_emoji`, which the column already allows.
class AuraAvatar extends StatelessWidget {
  const AuraAvatar({
    super.key,
    required this.emoji,
    required this.username,
    this.size = 40,
    this.color,
    this.glow = false,
    this.borderWidth = 1.5,
  });

  /// The stored avatar value (`❖<icon>`); anything else → initial.
  final String? emoji;

  final String username;
  final double size;

  /// Optional ring, e.g. gold for a quest owner. No ring when null.
  final Color? color;

  /// Kept for callers; a hero avatar gets an ink ring instead of a halo.
  final bool glow;

  final double borderWidth;

  /// The icons a player can pick, by their stored name.
  static const iconNames = [
    'face',
    'game',
    'rocket',
    'trophy',
    'fire',
    'shield',
    'pets',
    'run',
    'gym',
    'heart',
    'star',
    'bolt',
    'brain',
    'shapes',
    'puzzle',
    'leaf',
  ];

  static IconData? iconFor(String name) => switch (name) {
        'face' => Icons.face_outlined,
        'game' => Icons.sports_esports_outlined,
        'rocket' => Icons.rocket_launch_outlined,
        'trophy' => Icons.emoji_events_outlined,
        'fire' => Icons.local_fire_department_outlined,
        'shield' => Icons.shield_outlined,
        'pets' => Icons.pets,
        'run' => Icons.directions_run,
        'gym' => Icons.fitness_center,
        'heart' => Icons.favorite_border,
        'star' => Icons.star_border,
        'bolt' => Icons.bolt,
        'user' => Icons.person_outline,
        'brain' => Icons.psychology_outlined,
        'shapes' => Icons.category_outlined,
        'puzzle' => Icons.extension_outlined,
        'leaf' => Icons.eco_outlined,
        _ => null,
      };

  /// A stable soft tint per player, so a list of friends is easy to scan.
  static Color tintFor(String username) {
    const light = [
      Color(0xFFFFE59A),
      Color(0xFFBFE6D3),
      Color(0xFFDCD0F3),
      Color(0xFFFFD3C2),
      Color(0xFFC7DDF5),
      Color(0xFFF2D6E6),
    ];
    const dark = [
      Color(0xFF5A4A16),
      Color(0xFF234A3A),
      Color(0xFF3E3460),
      Color(0xFF5A3426),
      Color(0xFF263F5A),
      Color(0xFF55304A),
    ];
    final palette = AppColors.isDark ? dark : light;
    var hash = 0;
    for (final unit in username.toLowerCase().codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return palette[hash % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final stored = emoji ?? '';
    final icon = stored.startsWith('❖') ? iconFor(stored.substring(1)) : null;
    final ink = AppColors.isDark ? Colors.white : const Color(0xFF191919);

    final content = icon != null
        ? Icon(icon, size: size * 0.5, color: ink)
        : Text(
            username.isEmpty ? '?' : username.characters.first.toUpperCase(),
            style: TextStyle(
              color: ink,
              fontSize: size * 0.42,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          );

    final ring = color ?? (glow ? AppColors.textPrimary : null);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tintFor(username),
        border: ring == null ? null : Border.all(color: ring, width: borderWidth),
      ),
      child: content,
    );
  }
}
