import 'package:aura_quest/core/widgets/app_states.dart';
import '../../../../core/text/server_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/aura_avatar.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../../../core/text/poke_reactions.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../../challenges/presentation/widgets/join_by_code_sheet.dart';
import '../widgets/friend_league_section.dart';
import '../widgets/head_to_head_sheet.dart';
import '../widgets/user_safety_sheet.dart';
import '../../application/friends_providers.dart';
import '../../domain/social_models.dart';

/// Friends tab: your friends list, incoming friend requests, pending
/// quest invites and recent pokes from quest-mates.
class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  /// Ask for a username and send a friend request.
  Future<void> _addFriend(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AppDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
              AppColors.activeType == AppThemeType.auralis ? 24 : 20),
          side: BorderSide(
            color: AppColors.activeType == AppThemeType.auralis
                ? AppColors.outline
                : AppColors.neonCyan.withValues(alpha: 0.5),
            width: 1.0,
          ),
        ),
        title: Text(
          'Add friend',
          style: Theme.of(dialogContext)
              .textTheme
              .headlineSmall
              ?.copyWith(color: AppColors.accentText),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Username'),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text('Cancel',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (username == null || username.isEmpty || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final status = await ref
        .read(friendshipControllerProvider.notifier)
        .sendRequest(username);
    if (status == null) return; // error → ref.listen

    messenger.showSnackBar(AppSnackBar(
      content: Text(status == 'accepted'
          // They had already asked us — asking back seals it instantly.
          ? 'You and @$username are now friends.'
          : 'Friend request sent to @$username.'),
      backgroundColor:
          status == 'accepted' ? AppColors.neonGreen : AppColors.surfaceLight,
    ));
  }

  Future<void> _confirmRemove(
    BuildContext context,
    WidgetRef ref,
    Friend friend,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
              AppColors.activeType == AppThemeType.auralis ? 24 : 20),
          side: BorderSide(
            color: AppColors.activeType == AppThemeType.auralis
                ? AppColors.outline
                : AppColors.danger.withValues(alpha: 0.5),
            width: 1.0,
          ),
        ),
        title: Text(
          'Remove friend?',
          style: Theme.of(dialogContext)
              .textTheme
              .headlineSmall
              ?.copyWith(color: AppColors.danger),
        ),
        content: Text(
          '@${friend.username} will be removed from your friends. '
          'Shared quests are not affected.',
          style: Theme.of(dialogContext)
              .textTheme
              .bodyMedium
              ?.copyWith(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child:
                Text('Cancel', style: TextStyle(color: AppColors.accentText)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Theme.of(context).colorScheme.onError,
              minimumSize: const Size(0, 48),
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref
        .read(friendshipControllerProvider.notifier)
        .remove(friend.userId);
    if (!ok) return;

    messenger.showSnackBar(AppSnackBar(
      content: Text('@${friend.username} removed.'),
      backgroundColor: AppColors.surfaceLight,
    ));
  }

  Future<void> _respondRequest(
    BuildContext context,
    WidgetRef ref,
    FriendRequest request,
    bool accept,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref
        .read(friendshipControllerProvider.notifier)
        .respond(friendshipId: request.id, accept: accept);
    if (!ok) return;

    messenger.showSnackBar(AppSnackBar(
      content: Text(accept
          ? 'You and @${request.fromName} are now friends.'
          : 'Request from @${request.fromName} declined.'),
      backgroundColor: accept ? AppColors.neonGreen : AppColors.surfaceLight,
    ));
  }

  Future<void> _respond(
    BuildContext context,
    WidgetRef ref,
    QuestInvite invite,
    bool accept,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final success = await ref
        .read(respondInviteControllerProvider.notifier)
        .respond(inviteId: invite.id, accept: accept);
    if (!success) return; // error → ref.listen below

    messenger.showSnackBar(AppSnackBar(
      content: Text(accept
          ? 'You joined "${invite.questTitle}".'
          : 'Invite to "${invite.questTitle}" declined.'),
      backgroundColor: accept ? AppColors.neonGreen : AppColors.surfaceLight,
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final friendsAsync = ref.watch(myFriendsProvider);
    final requestsAsync = ref.watch(friendRequestsProvider);
    final invitesAsync = ref.watch(myInvitesProvider);
    final nudgesAsync = ref.watch(myNudgesProvider);
    final responding = ref.watch(respondInviteControllerProvider).isLoading;
    final friendBusy = ref.watch(friendshipControllerProvider).isLoading;

    // Both controllers surface server rejections the same way.
    for (final provider in [
      respondInviteControllerProvider,
      friendshipControllerProvider,
    ]) {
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

    final invites = invitesAsync.valueOrNull ?? const <QuestInvite>[];
    final requests = requestsAsync.valueOrNull ?? const <FriendRequest>[];
    final nudges = nudgesAsync.valueOrNull ?? const <Nudge>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
        actions: [
          IconButton(
            key: const ValueKey('friends-join-code'),
            tooltip: 'Join a quest with a code',
            icon: const Icon(Icons.key_outlined),
            onPressed: () => JoinByCodeSheet.show(context),
          ),
          IconButton(
            tooltip: 'Add friend',
            icon: const Icon(Icons.person_add_alt),
            onPressed: friendBusy ? null : () => _addFriend(context, ref),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.socialText,
        backgroundColor: AppColors.surface,
        onRefresh: () {
          ref.invalidate(myNudgesProvider);
          ref.invalidate(unseenNudgesProvider);
          ref.invalidate(pokeBacksProvider);
          ref.invalidate(myFriendsProvider);
          ref.invalidate(friendLeagueProvider);
          ref.invalidate(friendRequestsProvider);
          return ref.refresh(myInvitesProvider.future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: AppSpace.page,
          children: [
            // Someone waiting on an answer goes first. Empty sections
            // are left out entirely instead of saying "nothing here".
            if (requests.isNotEmpty) ...[
              SectionHeader('Friend requests',
                  top: 0, trailing: '${requests.length}'),
              GroupedCard(children: [
                for (final request in requests)
                  _RequestTile(
                    request: request,
                    busy: friendBusy,
                    onAccept: () =>
                        _respondRequest(context, ref, request, true),
                    onDecline: () =>
                        _respondRequest(context, ref, request, false),
                  ),
              ]),
            ],
            if (invites.isNotEmpty) ...[
              SectionHeader('Quest invites',
                  top: requests.isEmpty ? 0 : AppSpace.section,
                  trailing: '${invites.length}'),
              GroupedCard(children: [
                for (final invite in invites)
                  _InviteTile(
                    invite: invite,
                    busy: responding,
                    onAccept: () => _respond(context, ref, invite, true),
                    onDecline: () => _respond(context, ref, invite, false),
                  ),
              ]),
            ],
            if (invitesAsync.hasError)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.md),
                child: Text(
                  'Could not load invites. Pull to try again.',
                  style:
                      textTheme.bodySmall?.copyWith(color: AppColors.danger),
                ),
              ),

            FriendLeagueSection(
                top: requests.isEmpty && invites.isEmpty ? 0 : AppSpace.section),

            // ── Friends ───────────────────────────────────────
            SectionHeader(
              'Your friends',
              trailing: friendsAsync.valueOrNull?.isNotEmpty == true
                  ? '${friendsAsync.valueOrNull!.length}'
                  : null,
            ),
            friendsAsync.when(
              data: (friends) => friends.isEmpty
                  ? AppStatePanel(
                      title: 'Good habits. Better company.',
                      message:
                          'Add a friend by username, then invite them to a quest.',
                      icon: Icons.group_add_outlined,
                      actionLabel: 'Add a friend',
                      onAction:
                          friendBusy ? null : () => _addFriend(context, ref))
                  : GroupedCard(
                      children: [
                        for (final friend in friends)
                          _FriendTile(
                            friend: friend,
                            busy: friendBusy,
                            onRemove: () =>
                                _confirmRemove(context, ref, friend),
                          ),
                      ],
                    ),
              loading: () => Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.accentText),
                ),
              ),
              error: (error, _) => AppStatePanel(
                  title: 'Friends could not load',
                  message: 'Check your connection and try again.',
                  icon: Icons.cloud_off,
                  actionLabel: 'Try again',
                  onAction: () => ref.invalidate(myFriendsProvider)),
            ),

            // ── Pokes (only when there are any) ───────────────
            if (nudges.isNotEmpty) ...[
              const SectionHeader('Pokes'),
              GroupedCard(children: [
                for (final nudge in nudges.take(5)) _NudgeTile(nudge),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

class _FriendTile extends ConsumerWidget {
  const _FriendTile({
    required this.friend,
    required this.busy,
    required this.onRemove,
  });

  final Friend friend;
  final bool busy;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void headToHead() => showHeadToHeadSheet(
          context,
          ref,
          userId: friend.userId,
          username: friend.username,
          avatarEmoji: friend.avatarEmoji,
        );

    // One menu per friend instead of a row of icons.
    return AppListRow(
      onTap: headToHead,
      leading: AuraAvatar(
        emoji: friend.avatarEmoji,
        username: friend.username,
        size: 40,
      ),
      title: '@${friend.username}',
      subtitle: 'Tap for your head-to-head',
      trailing: PopupMenuButton<String>(
        tooltip: 'More for @${friend.username}',
        enabled: !busy,
        icon: Icon(Icons.more_horiz, color: AppColors.textSecondary),
        onSelected: (value) {
          switch (value) {
            case 'score':
              headToHead();
            case 'remove':
              onRemove();
            case 'safety':
              showUserSafetySheet(
                context,
                ref,
                userId: friend.userId,
                username: friend.username,
              );
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'score', child: Text('Head-to-head')),
          PopupMenuItem(value: 'remove', child: Text('Remove friend')),
          PopupMenuItem(value: 'safety', child: Text('Report or block')),
        ],
      ),
    );
  }
}

/// Decline (quiet) and accept (yellow) as one compact pair.
class _AnswerButtons extends StatelessWidget {
  const _AnswerButtons({
    required this.busy,
    required this.acceptLabel,
    required this.onAccept,
    required this.onDecline,
  });

  final bool busy;
  final String acceptLabel;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Decline',
          onPressed: busy ? null : onDecline,
          icon: Icon(Icons.close, color: AppColors.textSecondary),
        ),
        ElevatedButton(
          onPressed: busy ? null : onAccept,
          style: rowActionStyle(),
          child: Text(acceptLabel),
        ),
      ],
    );
  }
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({
    required this.request,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
  });

  final FriendRequest request;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    return AppListRow(
      leading: AuraAvatar(
        emoji: request.fromAvatarEmoji,
        username: request.fromName,
        size: 40,
      ),
      title: '@${request.fromName}',
      subtitle: 'wants to be friends',
      trailing: _AnswerButtons(
        busy: busy,
        acceptLabel: 'Accept',
        onAccept: onAccept,
        onDecline: onDecline,
      ),
    );
  }
}

class _InviteTile extends StatelessWidget {
  const _InviteTile({
    required this.invite,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
  });

  final QuestInvite invite;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    return AppListRow(
      leading: const QuestIconBox(Icons.flag_outlined),
      title: invite.questTitle,
      subtitle: [
        'from @${invite.inviterName}',
        if (invite.rules != null) invite.rules!,
      ].join(' · '),
      trailing: _AnswerButtons(
        busy: busy,
        acceptLabel: 'Join',
        onAccept: onAccept,
        onDecline: onDecline,
      ),
    );
  }
}

class _NudgeTile extends StatelessWidget {
  const _NudgeTile(this.nudge);

  final Nudge nudge;

  @override
  Widget build(BuildContext context) {
    final reaction =
        nudge.reaction == null ? null : PokeReactions.of(nudge.reaction!);
    return AppListRow(
      leading: QuestIconBox(Icons.touch_app_outlined, size: 36, muted: true),
      title: '@${nudge.fromName} poked you',
      subtitle: [
        nudge.questTitle,
        if (reaction != null) 'you: ${reaction.$2}',
      ].join(' · '),
      value: nudge.timeAgo(DateTime.now()),
    );
  }
}
