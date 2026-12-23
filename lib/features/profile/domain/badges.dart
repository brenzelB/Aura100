import '../../challenges/domain/settlement.dart';
import 'profile.dart';

/// One milestone on the profile, earned or still ahead.
class PlayerBadge {
  const PlayerBadge({
    required this.emoji,
    required this.title,
    required this.hint,
    required this.value,
    required this.goal,
  });

  final String emoji;
  final String title;

  /// What it takes, in one line.
  final String hint;

  final int value;
  final int goal;

  bool get earned => value >= goal;
  double get ratio => goal <= 0 ? 1 : (value / goal).clamp(0.0, 1.0);

  /// Every badge, computed from numbers the server already reports.
  ///
  /// Nothing is stored, so a badge can never disagree with the stats next
  /// to it. The flip side is deliberate too: "Reset stats" also clears
  /// the shelf.
  static List<PlayerBadge> build({
    required PlayerStats stats,
    required List<Trophy> trophies,
    required int bestStreak,
  }) {
    final won = trophies.where((t) => t.completed).length;
    final perfect = trophies.where((t) => t.perfect).length;
    return [
      PlayerBadge(
          emoji: '🌱',
          title: 'First step',
          hint: 'Log your first check-in',
          value: stats.totalCheckins,
          goal: 1),
      PlayerBadge(
          emoji: '🔥',
          title: 'On fire',
          hint: 'Reach a 7-day streak',
          value: bestStreak,
          goal: 7),
      PlayerBadge(
          emoji: '🤝',
          title: 'Better together',
          hint: 'Add your first friend',
          value: stats.friends,
          goal: 1),
      PlayerBadge(
          emoji: '🏆',
          title: 'Finisher',
          hint: 'Complete a quest',
          value: won,
          goal: 1),
      PlayerBadge(
          emoji: '💯',
          title: 'Centurion',
          hint: 'Log 100 check-ins',
          value: stats.totalCheckins,
          goal: 100),
      PlayerBadge(
          emoji: '✨',
          title: 'Flawless',
          hint: 'Complete a quest without a miss',
          value: perfect,
          goal: 1),
      PlayerBadge(
          emoji: '🌋',
          title: 'Unstoppable',
          hint: 'Reach a 30-day streak',
          value: bestStreak,
          goal: 30),
      PlayerBadge(
          emoji: '👥',
          title: 'Squad',
          hint: 'Have 5 friends',
          value: stats.friends,
          goal: 5),
      PlayerBadge(
          emoji: '⚡',
          title: 'Level 10',
          hint: 'Reach level 10',
          value: stats.level,
          goal: 10),
      PlayerBadge(
          emoji: '👑',
          title: 'Collector',
          hint: 'Complete 10 quests',
          value: won,
          goal: 10),
      PlayerBadge(
          emoji: '🪐',
          title: 'Orbit',
          hint: 'Reach a 100-day streak',
          value: bestStreak,
          goal: 100),
      PlayerBadge(
          emoji: '🗿',
          title: 'Monument',
          hint: 'Log 1000 check-ins',
          value: stats.totalCheckins,
          goal: 1000),
    ];
  }
}
