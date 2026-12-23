/// One row of the weekly league: the player or one of their friends.
class LeagueEntry {
  const LeagueEntry({
    required this.userId,
    required this.username,
    required this.xp,
    required this.activeDays,
    required this.lastWeekXp,
    this.avatarEmoji,
  });

  factory LeagueEntry.fromJson(Map<String, dynamic> json) => LeagueEntry(
        userId: json['user_id'] as String,
        username: json['username'] as String,
        avatarEmoji: json['avatar_emoji'] as String?,
        xp: json['xp'] as int,
        activeDays: json['active_days'] as int,
        lastWeekXp: json['last_week_xp'] as int,
      );

  final String userId;
  final String username;
  final String? avatarEmoji;

  /// Earned since Monday, UTC.
  final int xp;
  final int activeDays;
  final int lastWeekXp;
}

/// This week's table, in the order the server ranked it.
class FriendLeague {
  const FriendLeague(this.entries);

  final List<LeagueEntry> entries;

  /// A table of one is not a league.
  bool get isEmpty => entries.length < 2;

  /// Equal XP shares a place: 1, 2, 2, 4.
  int rankOf(LeagueEntry entry) =>
      1 + entries.where((e) => e.xp > entry.xp).length;

  /// Who won last week; null when nobody scored or it was a tie.
  LeagueEntry? get lastWeekWinner {
    if (entries.isEmpty) return null;
    final top =
        entries.map((e) => e.lastWeekXp).reduce((a, b) => a > b ? a : b);
    final winners = entries.where((e) => e.lastWeekXp == top).toList();
    return top > 0 && winners.length == 1 ? winners.single : null;
  }

  /// What it takes to climb one place; null for the leader.
  int? gapToNext(LeagueEntry entry) {
    final ahead = entries.where((e) => e.xp > entry.xp).map((e) => e.xp);
    if (ahead.isEmpty) return null;
    return ahead.reduce((a, b) => a < b ? a : b) - entry.xp;
  }

  /// Days left in this week, today included.
  static int daysLeft(DateTime now) => 8 - now.toUtc().weekday;
}
