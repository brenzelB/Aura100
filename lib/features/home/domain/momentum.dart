import '../../challenges/domain/challenge.dart';

/// How a single day reads in the week strip.
enum MomentumDay {
  /// Something was logged.
  active,

  /// A daily quest was due and nothing was logged.
  missed,

  /// Nothing was due. Never breaks a streak.
  rest,

  /// Today, nothing logged so far.
  open,
}

/// The player's streak ACROSS all quests.
///
/// Per-quest streaks live on the detail screen. This is the number that
/// answers "am I still going?" at a glance. Pure logic; `today` is
/// injected so tests are deterministic.
class Momentum {
  const Momentum({
    required this.current,
    required this.best,
    required this.week,
    required this.loggedToday,
  });

  /// Active days in a row, today included once something is logged.
  final int current;

  /// The longest run inside the activity window (one year).
  final int best;

  /// The last seven days, oldest first; the final entry is today.
  final List<(DateTime, MomentumDay)> week;

  final bool loggedToday;

  /// Nothing to show before the first logged day.
  bool get isEmpty => best == 0;

  /// The current run is the longest one so far.
  bool get isRecord => current >= 3 && current == best;

  static const _day = Duration(days: 1);

  /// [activity] maps UTC days to the number of things logged.
  ///
  /// A day without activity is forgiven only if a quest was running that
  /// day and none of them asked for a daily check-in (a rest day, or a
  /// weekly quest between two sessions). A day with no quest at all ends
  /// the run, otherwise a month off would read as an unbroken streak.
  static Momentum build({
    required Map<DateTime, int> activity,
    required List<Challenge> challenges,
    required DateTime today,
  }) {
    final now = DateTime.utc(today.year, today.month, today.day);
    bool active(DateTime d) => (activity[d] ?? 0) > 0;

    // An endless quest that is over has no known last day, so it cannot
    // vouch for anything.
    final known = [
      for (final c in challenges)
        if (!c.isLobby && !(c.isOver && c.isEndless)) c
    ];
    bool covers(Challenge c, DateTime d) {
      final joined = c.joinedOn;
      if (d.isBefore(c.startsOn)) return false;
      if (joined != null &&
          d.isBefore(DateTime.utc(joined.year, joined.month, joined.day))) {
        return false;
      }
      return c.isEndless || d.isBefore(c.endsAt);
    }

    bool wantsDay(Challenge c, DateTime d) =>
        !c.isAvoid && c.checkinPeriod == CheckinPeriod.daily && c.runsOn(d);
    // A lost quest stopped asking at some point this device doesn't know,
    // so its later days are neither due nor a free pass.
    bool due(DateTime d) =>
        known.any((c) => !c.amIOut && covers(c, d) && wantsDay(c, d));
    bool forgiven(DateTime d) =>
        !due(d) && known.any((c) => covers(c, d) && !wantsDay(c, d));

    final days = [
      for (final d in activity.keys)
        if (active(d) && !d.isAfter(now)) d
    ]..sort();

    var run = 0;
    var best = 0;
    if (days.isNotEmpty) {
      for (var d = days.first; !d.isAfter(now); d = d.add(_day)) {
        if (active(d)) {
          run++;
          if (run > best) best = run;
        } else if (d != now && !forgiven(d)) {
          run = 0;
        }
      }
    }

    final firstDay = days.isEmpty ? now : days.first;
    final week = [
      for (var i = 6; i >= 0; i--)
        () {
          final d = now.subtract(Duration(days: i));
          if (active(d)) return (d, MomentumDay.active);
          if (d == now) {
            return (d, forgiven(d) ? MomentumDay.rest : MomentumDay.open);
          }
          // Days before the player ever logged anything are not misses.
          return (
            d,
            due(d) && !d.isBefore(firstDay)
                ? MomentumDay.missed
                : MomentumDay.rest
          );
        }(),
    ];

    return Momentum(
      current: run,
      best: best,
      week: week,
      loggedToday: active(now),
    );
  }
}
