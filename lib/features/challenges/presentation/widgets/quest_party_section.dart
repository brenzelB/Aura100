import 'package:aura_quest/core/widgets/app_states.dart';
import '../../../../core/text/server_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/text/dates.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../../../core/theme/motion.dart';
import '../../../../core/widgets/aura_avatar.dart';
import '../../../friends/application/friends_providers.dart';
import '../../../friends/presentation/widgets/user_safety_sheet.dart';
import '../../application/challenge_providers.dart';
import '../../domain/benefit.dart';
import '../../domain/challenge.dart';
import '../quest_amount.dart';
import '../../domain/quest_member.dart';
import 'benefit_chip.dart';
import 'quest_code_sheet.dart';
import 'roast_duel.dart';

/// The PARTY block on the quest detail screen: every member with
/// owner crown, current check-in status, quest aura, owned gear and a
/// poke button — plus the invite entry point.
class QuestPartySection extends ConsumerStatefulWidget {
  const QuestPartySection({super.key, required this.challenge});

  final Challenge challenge;

  @override
  ConsumerState<QuestPartySection> createState() => _QuestPartySectionState();
}

class _QuestPartySectionState extends ConsumerState<QuestPartySection> {
  /// Which member is currently being poked (their button spins).
  String? _nudgingUserId;

  Future<void> _nudge(QuestMember member) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _nudgingUserId = member.userId);

    final success = await ref
        .read(nudgeControllerProvider(widget.challenge.id).notifier)
        .nudge(member.userId);

    if (mounted) setState(() => _nudgingUserId = null);
    if (!success) return; // error → surfaced by ref.listen below

    messenger.showSnackBar(AppSnackBar(
      content: Text('@${member.username} got poked.'),
      backgroundColor: AppColors.neonPink,
    ));
  }

  Future<void> _showInviteDialog(List<QuestMember> members) async {
    // Friends already in the quest can't be invited again — the picker
    // greys them out instead of letting the server reject the tap.
    final memberNames = members.map((m) => m.username.toLowerCase()).toSet();

    final username = await showDialog<String>(
      context: context,
      builder: (_) => _InviteDialog(memberNames: memberNames),
    );
    if (username == null || username.isEmpty || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final success = await ref
        .read(inviteControllerProvider(widget.challenge.id).notifier)
        .invite(username);
    if (!success) return; // error → ref.listen

    messenger.showSnackBar(AppSnackBar(
      content: Text('Invite sent to @$username.'),
      backgroundColor: AppColors.neonGreen,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final membersAsync = ref.watch(questMembersProvider(widget.challenge.id));
    final duelBusy = ref.watch(duelControllerProvider).isLoading;

    // Server rejections from poking or inviting → red SnackBars.
    void listenErrors(ProviderListenable<AsyncValue<void>> provider) {
      ref.listen(provider, (_, next) {
        final error = next.error;
        if (error == null) return;
        final message =
            serverMessage(error, 'Something went wrong - try again.');
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
              content: Text(message), backgroundColor: AppColors.danger),
        );
      });
    }

    listenErrors(nudgeControllerProvider(widget.challenge.id));
    listenErrors(inviteControllerProvider(widget.challenge.id));

    final canShareCode = !widget.challenge.isOver &&
        !(widget.challenge.isLastManStanding && !widget.challenge.isLobby) &&
        !widget.challenge.isPastEnd;
    final memberCount = membersAsync.valueOrNull?.length ??
        widget.challenge.memberCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'Party',
          trailing: memberCount > 1 ? '$memberCount players' : null,
          actions: [
            IconButton(
              tooltip: 'Invite a friend',
              // Out of the running: no bringing in reinforcements either.
              onPressed: widget.challenge.amIOut
                  ? null
                  : () =>
                      _showInviteDialog(membersAsync.valueOrNull ?? const []),
              icon: const Icon(Icons.person_add_alt_outlined, size: 22),
            ),
            // Nobody has to know a username for this one. Closed for the
            // same quests the server would refuse a code for.
            if (canShareCode)
              IconButton(
                tooltip: 'Share join code',
                onPressed: () => QuestCodeSheet.show(context, widget.challenge),
                icon: const Icon(Icons.key_outlined, size: 22),
              ),
          ],
        ),
        // Say what the order means. A numbered list with no stated
        // measure invites everyone to assume it is the one they care
        // about, and then to call the standings broken.
        if (widget.challenge.isClock && memberCount > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: Text(
              'Ranked by this week',
              style: textTheme.bodySmall
                  ?.copyWith(color: AppColors.textSecondary),
            ),
          ),
        membersAsync.when(
          // Keep the party on screen through the 8s auto-refresh.
          skipLoadingOnReload: true,
          data: (rawMembers) {
            // "Whoever held out longer is in front" is the whole point
            // of a clock quest, so its party is a ranking rather than a
            // roster. Every other mode keeps the order it arrived in.
            //
            // Ranked by the WEEK, not by the current period. A daily
            // quest's period empties at midnight, which made the
            // standings meaningless every morning and handed first
            // place to whoever logged first. A week is long enough to
            // be a race and short enough to still be in reach.
            final members = widget.challenge.isClock
                ? ([...rawMembers]..sort((a, b) {
                    final byWeek =
                        b.progressThisWeek.compareTo(a.progressThisWeek);
                    if (byWeek != 0) return byWeek;
                    // A fresh week starts everyone at zero; the period
                    // then decides who is ahead today.
                    final byPeriod =
                        b.progressInPeriod.compareTo(a.progressInPeriod);
                    if (byPeriod != 0) return byPeriod;
                    return a.username
                        .toLowerCase()
                        .compareTo(b.username.toLowerCase());
                  }))
                : rawMembers;

            Widget tile(QuestMember member, {Color? teamColor}) => _MemberTile(
                  member: member,
                  challenge: widget.challenge,
                  rank: widget.challenge.isClock
                      ? members.indexOf(member) + 1
                      : null,
                  teamColor: teamColor,
                  isNudging: _nudgingUserId == member.userId,
                  onNudge: () => _nudge(member),
                  onDuel: duelBusy || !widget.challenge.attacksEnabled
                      ? null
                      : () => startDuelFlow(
                            context,
                            ref,
                            challenge: widget.challenge,
                            opponent: member,
                          ),
                );

            if (widget.challenge.mode == QuestMode.versus) {
              final red = members.where((m) => m.team == 'red').toList();
              final blue = members.where((m) => m.team == 'blue').toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _VersusScoreboard(red: red, blue: blue),
                  const SizedBox(height: AppSpace.lg),
                  _TeamLabel('Team red', color: AppColors.danger),
                  const SizedBox(height: AppSpace.sm),
                  GroupedCard(children: [
                    for (final member in red)
                      tile(member, teamColor: AppColors.danger),
                  ]),
                  const SizedBox(height: AppSpace.lg),
                  _TeamLabel('Team blue', color: AppColors.neonCyan),
                  const SizedBox(height: AppSpace.sm),
                  GroupedCard(children: [
                    for (final member in blue)
                      tile(member, teamColor: AppColors.neonCyan),
                  ]),
                ],
              );
            }

            // Alone in the quest: no roster of one, just the way to
            // bring someone in.
            if (members.length <= 1 &&
                members.every((m) => m.isMe) &&
                !widget.challenge.isLobby) {
              return AppCard(
                child: Text(
                  'Just you so far. Invite a friend or share the join code '
                  'to make it a party.',
                  style: textTheme.bodyMedium
                      ?.copyWith(color: AppColors.textSecondary),
                ),
              );
            }
            return Column(
              children: [
                if (widget.challenge.mode == QuestMode.coop)
                  const _CoopBanner(),
                GroupedCard(children: [
                  for (final member in members) tile(member),
                ]),
              ],
            );
          },
          loading: () => Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.socialText),
            ),
          ),
          error: (error, _) => Text(
            'Could not load the party. Please try again.',
            style: textTheme.bodyMedium?.copyWith(color: AppColors.danger),
          ),
        ),
      ],
    );
  }
}

/// The co-op covenant, spelled out where the party can see it.
class _CoopBanner extends StatelessWidget {
  const _CoopBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: AppColors.panelDecoration(accent: AppColors.neonPurple),
      child: Row(
        children: [
          Icon(Icons.handshake, size: 18, color: AppColors.neonPurple),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'One for all: if anyone misses, the whole party pays. '
              'A Streak Shield saves everyone. If one falls, all fall.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// RED vs BLUE tally: total check-ins and the per-member average that
/// actually decides the match (mirrors the server's scoring).
class _VersusScoreboard extends StatelessWidget {
  const _VersusScoreboard({required this.red, required this.blue});

  final List<QuestMember> red;
  final List<QuestMember> blue;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final redTotal = red.fold<int>(0, (sum, m) => sum + m.totalCheckins);
    final blueTotal = blue.fold<int>(0, (sum, m) => sum + m.totalCheckins);
    final redAvg = red.isEmpty ? 0.0 : redTotal / red.length;
    final blueAvg = blue.isEmpty ? 0.0 : blueTotal / blue.length;

    Widget side(String name, Color color, int total, double avg,
        int memberCount, bool leading, CrossAxisAlignment align) {
      return Column(
        crossAxisAlignment: align,
        children: [
          Text(
            name,
            style: textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$total',
            style: textTheme.headlineSmall?.copyWith(
              color: leading ? color : AppColors.textSecondary,
            ),
          ),
          Text(
            memberCount == 0
                ? 'no players'
                : '${avg.toStringAsFixed(1)} / member',
            style: textTheme.bodySmall
                ?.copyWith(color: AppColors.textSecondary, fontSize: 12),
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: AppColors.panelDecoration(accent: AppColors.neonYellow),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          side('RED', AppColors.danger, redTotal, redAvg, red.length,
              redAvg >= blueAvg, CrossAxisAlignment.start),
          Text(
            'VS',
            style: textTheme.bodyLarge?.copyWith(
              color: AppColors.warningText,
              fontWeight: FontWeight.w800,
            ),
          ),
          side('BLUE', AppColors.neonCyan, blueTotal, blueAvg, blue.length,
              blueAvg >= redAvg, CrossAxisAlignment.end),
        ],
      ),
    );
  }
}

class _TeamLabel extends StatelessWidget {
  const _TeamLabel(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 1.1,
              ),
        ),
      ],
    );
  }
}

/// Slim bar under a party member's name — their share of this
/// period's target.
class _MemberProgressBar extends StatelessWidget {
  const _MemberProgressBar({required this.value, required this.done});

  final double value;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: AppDurations.slow,
      curve: AppCurves.emphasizedOut,
      builder: (context, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: v,
          minHeight: 5,
          color: done ? AppColors.neonGreen : AppColors.neonPurple,
          backgroundColor: AppColors.surfaceLight,
        ),
      ),
    );
  }
}

/// Invite picker: tap a friend, or type any username for non-friends.
/// Pops the chosen username.
class _InviteDialog extends ConsumerStatefulWidget {
  const _InviteDialog({required this.memberNames});

  /// Lowercased usernames already in the quest.
  final Set<String> memberNames;

  @override
  ConsumerState<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends ConsumerState<_InviteDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final friendsAsync = ref.watch(myFriendsProvider);

    return AppDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.neonYellow.withValues(alpha: 0.5)),
      ),
      title: Text(
        'Invite a friend',
        style: textTheme.headlineSmall?.copyWith(color: AppColors.warningText),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            friendsAsync.when(
              data: (friends) => friends.isEmpty
                  ? Text(
                      'No friends yet - add them on the Friends tab, '
                      'or type a username below.',
                      style: textTheme.bodySmall
                          ?.copyWith(color: AppColors.textSecondary),
                    )
                  : SizedBox(
                      // AlertDialog measures its content intrinsically before
                      // laying it out. A shrink-wrapped ListView cannot answer
                      // that query, so give the list a bounded viewport. This
                      // also keeps large friend lists inside the dialog.
                      height:
                          (friends.length * 64.0).clamp(64.0, 240.0).toDouble(),
                      child: ListView(
                        children: [
                          for (final friend in friends)
                            _FriendPickTile(
                              username: friend.username,
                              avatarEmoji: friend.avatarEmoji,
                              alreadyIn: widget.memberNames
                                  .contains(friend.username.toLowerCase()),
                              onTap: () =>
                                  Navigator.of(context).pop(friend.username),
                            ),
                        ],
                      ),
                    ),
              loading: () => Padding(
                padding: EdgeInsets.all(16),
                child: Center(
                  child:
                      CircularProgressIndicator(color: AppColors.warningText),
                ),
              ),
              error: (_, __) => Text(
                'Could not load friends - type a username below.',
                style: textTheme.bodySmall
                    ?.copyWith(color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(height: 16),
            Divider(color: AppColors.surfaceLight),
            const SizedBox(height: 8),
            Text(
              'Or by username',
              style: textTheme.bodySmall
                  ?.copyWith(color: AppColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              decoration: const InputDecoration(hintText: 'Username'),
              onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child:
              Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Invite'),
        ),
      ],
    );
  }
}

class _FriendPickTile extends StatelessWidget {
  const _FriendPickTile({
    required this.username,
    required this.avatarEmoji,
    required this.alreadyIn,
    required this.onTap,
  });

  final String username;
  final String? avatarEmoji;
  final bool alreadyIn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = alreadyIn ? AppColors.textSecondary : AppColors.textPrimary;

    return InkWell(
      onTap: alreadyIn ? null : onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            AuraAvatar(
              emoji: avatarEmoji,
              username: username,
              size: 32,
              color: color,
              borderWidth: 1,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '@$username',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium?.copyWith(color: color),
              ),
            ),
            if (alreadyIn)
              Text(
                'in quest',
                style: textTheme.bodySmall
                    ?.copyWith(color: AppColors.textSecondary, fontSize: 12),
              )
            else
              Icon(Icons.add_circle_outline,
                  size: 18, color: AppColors.warningText),
          ],
        ),
      ),
    );
  }
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile({
    required this.member,
    required this.challenge,
    required this.isNudging,
    required this.onNudge,
    required this.onDuel,
    this.rank,
    this.teamColor,
  });

  final QuestMember member;
  final Challenge challenge;

  /// Position in the standings, 1-based. Null where the party is not
  /// a ranking.
  final int? rank;
  final bool isNudging;
  final VoidCallback onNudge;
  final VoidCallback? onDuel;

  /// Versus quests colour the avatar ring by team.
  final Color? teamColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final statusColor =
        member.doneThisPeriod ? AppColors.successText : AppColors.textSecondary;
    final canAct = !member.isMe &&
        !member.isOut &&
        !member.isWinner &&
        !challenge.amIOut;

    final status = challenge.isProgress
        ? challenge.progressLabel(
            member.progressInPeriod, challenge.targetValue ?? 0)
        : member.doneThisPeriod
            ? 'Checked in'
            : '${member.checkinsThisPeriod} this '
                '${challenge.checkinPeriod == CheckinPeriod.daily ? 'day' : challenge.checkinPeriod == CheckinPeriod.weekly ? 'week' : 'month'}';

    final tile = Padding(
      padding: AppSpace.row,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (rank != null) ...[
                SizedBox(
                  width: 20,
                  child: Text('$rank',
                      textAlign: TextAlign.center,
                      style: textTheme.titleSmall?.copyWith(
                          color: rank == 1
                              ? AppColors.textPrimary
                              : AppColors.textSecondary)),
                ),
                const SizedBox(width: AppSpace.sm),
              ],
              AuraAvatar(
                emoji: member.avatarEmoji,
                username: member.username,
                size: 40,
                color: teamColor,
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text('@${member.username}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium),
                      ),
                      if (member.isOwner) ...[
                        const SizedBox(width: AppSpace.xs),
                        Tooltip(
                          message: 'Quest owner',
                          child: Icon(Icons.workspace_premium_outlined,
                              size: 16, color: AppColors.warningText),
                        ),
                      ],
                      for (final title in Benefit.ownedTitles(member.gear)) ...[
                        const SizedBox(width: AppSpace.xs),
                        TitleEmblem(title: title, dense: true),
                      ],
                      if (member.isMe) ...[
                        const SizedBox(width: AppSpace.xs),
                        Text('· you',
                            style: textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary)),
                      ],
                      if (member.isOut) ...[
                        const SizedBox(width: AppSpace.sm),
                        Text('Out',
                            style: textTheme.labelMedium
                                ?.copyWith(color: AppColors.danger)),
                      ],
                      if (member.isWinner) ...[
                        const SizedBox(width: AppSpace.xs),
                        Icon(Icons.emoji_events_outlined,
                            size: 16, color: AppColors.warningText),
                      ],
                    ]),
                    Text(
                      '$status · ${formatLastActivity(member.lastActivityAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(color: statusColor),
                    ),
                    // Clock quests: day, week and month, the numbers the
                    // party argues over. The week drives the ranking.
                    if (challenge.isClock)
                      Text.rich(
                        TextSpan(
                          style: textTheme.bodySmall
                              ?.copyWith(color: AppColors.textSecondary),
                          children: [
                            TextSpan(
                                text:
                                    'today ${challenge.amount(member.progressToday)} · week '),
                            TextSpan(
                              text: challenge.amount(member.progressThisWeek),
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w700),
                            ),
                            TextSpan(
                                text:
                                    ' · month ${challenge.amount(member.progressThisMonth)}'),
                          ],
                        ),
                        maxLines: 2,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              AuraAmount(member.questAura),
              if (isNudging)
                const Padding(
                  padding: EdgeInsets.all(AppSpace.lg),
                  child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else if (!member.isMe)
                PopupMenuButton<String>(
                  tooltip: 'Actions for @${member.username}',
                  icon: Icon(Icons.more_horiz, color: AppColors.textSecondary),
                  onSelected: (value) {
                    switch (value) {
                      case 'poke':
                        onNudge();
                      case 'duel':
                        onDuel?.call();
                      case 'safety':
                        showUserSafetySheet(
                          context,
                          ref,
                          userId: member.userId,
                          username: member.username,
                          challengeId: challenge.id,
                        );
                    }
                  },
                  itemBuilder: (context) => [
                    if (canAct)
                      PopupMenuItem(
                        value: 'poke',
                        child: Row(children: [
                          const Icon(Icons.notifications_active_outlined,
                              size: 20),
                          const SizedBox(width: AppSpace.md),
                          Text('Poke @${member.username}'),
                        ]),
                      ),
                    if (canAct)
                      PopupMenuItem(
                        value: 'duel',
                        enabled: onDuel != null,
                        child: const Row(children: [
                          Icon(Icons.back_hand_outlined, size: 20),
                          SizedBox(width: AppSpace.md),
                          Text('Ego duel'),
                        ]),
                      ),
                    const PopupMenuItem(
                      value: 'safety',
                      child: Row(children: [
                        Icon(Icons.flag_outlined, size: 20),
                        SizedBox(width: AppSpace.md),
                        Text('Report or block'),
                      ]),
                    ),
                  ],
                ),
            ],
          ),
          // Day, week and month for clock quests: the numbers the party
          // argues over.
          if (challenge.isClock)
            Padding(
              padding: const EdgeInsets.only(left: 52, top: AppSpace.xs),
              child: Text(
                'Today ${challenge.amount(member.progressToday)} · '
                'week ${challenge.amount(member.progressThisWeek)} · '
                'month ${challenge.amount(member.progressThisMonth)}',
                style: textTheme.bodySmall
                    ?.copyWith(color: AppColors.textSecondary),
              ),
            ),
          if (challenge.isProgress) ...[
            const SizedBox(height: AppSpace.sm),
            Padding(
              padding: const EdgeInsets.only(left: 52),
              child: _MemberProgressBar(
                value:
                    challenge.targetValue == null || challenge.targetValue! <= 0
                        ? 0
                        : (member.progressInPeriod / challenge.targetValue!)
                            .clamp(0.0, 1.0),
                done: member.doneThisPeriod,
              ),
            ),
          ],
        ],
      ),
    );

    return member.isOut ? Opacity(opacity: 0.5, child: tile) : tile;
  }
}
