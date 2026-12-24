import 'package:aura_quest/core/widgets/app_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, PostgrestException;
import '../../../../core/widgets/theme_components.dart';

import '../../../../core/config/supabase_config.dart';
import '../../../../core/content/community_content_filter.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../../../core/widgets/aura_avatar.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../../home/presentation/widgets/weekly_recap_card.dart';
import '../../../auth/application/auth_providers.dart';
import '../../../challenges/application/challenge_providers.dart';
import '../../../challenges/domain/settlement.dart';
import '../../application/profile_providers.dart';
import '../../../home/application/home_providers.dart';
import '../../domain/badges.dart';
import '../../domain/profile.dart';
import '../widgets/badge_shelf.dart';
import '../widgets/activity_heatmap.dart';
import '../widgets/emoji_picker_sheet.dart';
import '../widgets/notification_settings_section.dart';
import '../widgets/feedback_settings_section.dart';
import '../../../../core/text/dates.dart';

/// Profile tab: identity, lifetime stats and account settings.
///
/// (This slot used to be the Shop — the shop is per-quest now and
/// lives on the challenge cards.)
/// The account actions both the profile and its settings screen use.
mixin _ProfileActions {

  /// Tap the avatar → pick an emoji from the phone keyboard.
  Future<void> _pickAvatar(
    BuildContext context,
    WidgetRef ref,
    Profile profile,
  ) async {
    final picked = await EmojiPickerSheet.show(
      context,
      initialEmoji: profile.avatarEmoji,
      username: profile.username,
    );
    if (picked == null || !context.mounted) return; // cancelled

    final clearing = picked == EmojiPickerSheet.clear;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref
        .read(profileControllerProvider.notifier)
        .setAvatarEmoji(clearing ? null : picked);
    if (!context.mounted) return;

    messenger.showSnackBar(AppSnackBar(
      content: Text(ok
          ? (clearing ? 'Avatar removed.' : 'Avatar set to $picked')
          : 'Could not save the avatar - try again.'),
      backgroundColor: ok ? AppColors.neonGreen : AppColors.danger,
    ));
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    Profile profile,
  ) async {
    final controller = TextEditingController(text: profile.username);
    final formKey = GlobalKey<FormState>();

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AppDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.neonCyan.withValues(alpha: 0.5)),
        ),
        title: Text(
          'Change username',
          style: Theme.of(dialogContext)
              .textTheme
              .headlineSmall
              ?.copyWith(color: AppColors.accentText),
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            maxLength: 24,
            decoration: const InputDecoration(
              hintText: 'Username',
              counterText: '',
            ),
            // Mirrors the DB constraint (3-24 chars) so the round trip
            // is only spent on real problems like a taken name.
            validator: (value) {
              final name = value?.trim() ?? '';
              if (name.length < 3) return 'At least 3 characters';
              if (name.length > 24) return 'At most 24 characters';
              if (CommunityContentFilter.containsBlockedWord(name)) {
                return 'Choose a username that follows the community rules';
              }
              return null;
            },
            onFieldSubmitted: (_) {
              if (formKey.currentState!.validate()) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text('Cancel',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName == null || newName == profile.username || !context.mounted) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final ok =
        await ref.read(profileControllerProvider.notifier).rename(newName);
    if (!context.mounted) return;

    if (ok) {
      messenger.showSnackBar(AppSnackBar(
        content: Text('You are now @$newName.'),
        backgroundColor: AppColors.neonGreen,
      ));
    } else {
      final error = ref.read(profileControllerProvider).error;
      // 23505 = unique violation, i.e. the name is already taken.
      final taken = error is PostgrestException && error.code == '23505';
      final blocked = error is PostgrestException && error.code == 'P0001';
      messenger.showSnackBar(AppSnackBar(
        content: Text(
          taken
              ? '"$newName" is already taken - pick another one.'
              : blocked
                  ? 'Choose a username that follows the community rules.'
                  : 'Could not rename - try again.',
        ),
        backgroundColor: AppColors.danger,
      ));
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    if (!SupabaseConfig.isConfigured) {
      context.go(AppRoutes.login); // skeleton mode: nothing to sign out of
      return;
    }
    // The router's auth listener navigates to /login automatically.
    await ref.read(authControllerProvider.notifier).signOut();
  }

  /// Reset player stats flow with confirmation dialog.
  Future<void> _resetStats(
    BuildContext context,
    WidgetRef ref,
    Profile profile,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
              AppColors.activeType == AppThemeType.editorial ? 24 : 20),
          side: BorderSide(
            color: AppColors.danger.withValues(alpha: 0.6),
            width: 1.0,
          ),
        ),
        title: Text(
          'Reset life stats?',
          style: Theme.of(dialogContext).textTheme.headlineSmall?.copyWith(
                color: AppColors.danger,
                fontSize: 20,
              ),
        ),
        content: Text(
          'First finish or leave all active quests and settle any pending duels.\n\nThis will permanently wipe your check-in history, benefit purchases, and reset your Aura balance to 0 in all quests.\n\nAll your XP will be deleted and your level will return to 0. Are you sure you want to reset?',
          style: Theme.of(dialogContext)
              .textTheme
              .bodyMedium
              ?.copyWith(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(color: AppColors.accentText),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Theme.of(context).colorScheme.onError,
              minimumSize: const Size(0, 48),
              shape: AppColors.activeType == AppThemeType.editorial
                  ? RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))
                  : null,
            ),
            child: const Text('Reset stats'),
          ),
        ],
      ),
    );

    if (!context.mounted) return;
    if (confirmed != true) return;

    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref.read(profileControllerProvider.notifier).resetStats();
    if (!context.mounted) return;

    final error = ref.read(profileControllerProvider).error;
    // P0001 is an intentional rejection by the RPC, with an actionable reason.
    final reason = error is PostgrestException && error.code == 'P0001'
        ? error.message
        : 'Could not reset stats. Check your connection and try again.';
    messenger.showSnackBar(AppSnackBar(
      content: Text(ok ? 'Stats reset successfully.' : reason),
      duration: Duration(seconds: ok ? 4 : 8),
      backgroundColor: ok ? AppColors.surfaceLight : AppColors.danger,
    ));
  }

  /// Account deletion is irreversible, so it asks twice: a warning
  /// dialog, then typing the username to confirm.
  Future<void> _deleteAccount(
    BuildContext context,
    WidgetRef ref,
    Profile profile,
  ) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.danger.withValues(alpha: 0.6)),
        ),
        title: Text(
          'Delete account?',
          style: Theme.of(dialogContext)
              .textTheme
              .headlineSmall
              ?.copyWith(color: AppColors.danger),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Everything goes: your quests, aura, gear, check-ins and '
              'friends. Quests you own are handed to another member; '
              'quests nobody else is in are deleted.\n\n'
              'Type your username to confirm.',
              style: Theme.of(dialogContext)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(hintText: profile.username),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('Keep my account',
                style: TextStyle(color: AppColors.accentText)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(
                controller.text.trim().toLowerCase() ==
                    profile.username.toLowerCase()),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Theme.of(context).colorScheme.onError,
              minimumSize: const Size(0, 48),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;

    if (confirmed == false) return; // cancelled, or the name didn't match
    if (confirmed == null) return; // dismissed

    final messenger = ScaffoldMessenger.of(context);
    final ok =
        await ref.read(profileControllerProvider.notifier).deleteAccount();
    if (!context.mounted) return;

    final error = ref.read(profileControllerProvider).error;
    final failureMessage = error is AuthException
        ? error.message
        : 'Could not delete the account - try again.';

    messenger.showSnackBar(AppSnackBar(
      content: Text(ok
          ? 'Your account was deleted. Farewell, @${profile.username}.'
          : failureMessage),
      backgroundColor: ok ? AppColors.surfaceLight : AppColors.danger,
    ));
    // On success the session is gone and the router sends us to /login.
  }

}

class ProfileScreen extends ConsumerWidget with _ProfileActions {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final profileAsync = ref.watch(currentProfileProvider);
    final statsAsync = ref.watch(myStatsProvider);
    // Watched (not just read) so the controller survives its awaits.
    final busy = ref.watch(profileControllerProvider).isLoading;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            key: const ValueKey('profile-settings'),
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(AppRoutes.settings),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.neonCyan,
        backgroundColor: AppColors.surface,
        onRefresh: () {
          ref.invalidate(myStatsProvider);
          ref.invalidate(trophiesProvider);
          ref.invalidate(activityByDayProvider);
          return ref.refresh(currentProfileProvider.future);
        },
        child: profileAsync.when(
          loading: () => Center(
            child: CircularProgressIndicator(color: AppColors.accentText),
          ),
          error: (error, _) => ListView(
            padding: AppSpace.page,
            children: [
              AppStatePanel(
                  title: 'Profile unavailable',
                  message: 'Check your connection and try again.',
                  icon: Icons.cloud_off,
                  actionLabel: 'Try again',
                  onAction: () => ref.invalidate(currentProfileProvider)),
            ],
          ),
          data: (profile) {
            if (profile == null) {
              return ListView(
                padding: AppSpace.page,
                children: [
                  Text(
                    'Offline skeleton mode - no profile to show.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium
                        ?.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              );
            }
            final stats = statsAsync.valueOrNull;

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: AppSpace.page,
              children: [
                _IdentityCard(
                  profile: profile,
                  stats: stats,
                  busy: busy,
                  onPickAvatar: () => _pickAvatar(context, ref, profile),
                ),
                if (stats != null) ...[
                  const SizedBox(height: AppSpace.md),
                  StatRow(stats: [
                    StatItem('', 'Aura',
                        valueWidget: AuraAmount(stats.totalAura,
                            style: textTheme.titleLarge),
                        semanticValue: '${stats.totalAura}'),
                    StatItem('${stats.totalCheckins}', 'Check-ins'),
                    StatItem(
                        '${ref.watch(momentumProvider).valueOrNull?.best ?? 0}',
                        'Best streak'),
                  ]),
                  BadgeShelf(
                    badges: PlayerBadge.build(
                      stats: stats,
                      trophies:
                          ref.watch(trophiesProvider).valueOrNull ?? const [],
                      bestStreak:
                          ref.watch(momentumProvider).valueOrNull?.best ?? 0,
                    ),
                  ),
                ] else if (statsAsync.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.md),
                    child: Text(
                      'Could not load stats. Pull to try again.',
                      style: textTheme.bodySmall
                          ?.copyWith(color: AppColors.danger),
                    ),
                  ),

                // Last week's numbers moved here from Home.
                const SizedBox(height: AppSpace.section),
                const WeeklyRecapCard(alwaysShow: true),

                // ── A year of habit, one square per day ──────
                const SizedBox(height: AppSpace.lg),
                const ActivityHeatmap(),

                // ── Trophy room (collapsed by default) ───────
                Builder(builder: (context) {
                  final trophies =
                      ref.watch(trophiesProvider).valueOrNull ?? const [];
                  if (trophies.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: AppSpace.section),
                    child: _TrophyRoom(trophies: trophies),
                  );
                }),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Everything that is set once and rarely touched again: look, sound,
/// notifications and the account. Lives behind the gear on the profile.
class SettingsScreen extends ConsumerWidget with _ProfileActions {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final busy = ref.watch(profileControllerProvider).isLoading;
    final email = ref.watch(profileRepositoryProvider).currentEmail;
    final theme = ref.watch(themeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: AppSpace.page,
        children: [
          // ── Look ─────────────────────────────────────────
          const SectionHeader('Look', top: 0),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ThemeSelectorRow(
                  currentTheme: theme.type,
                  currentMode: theme.mode,
                  onThemeChanged: (themeType) =>
                      ref.read(themeProvider.notifier).setTheme(themeType),
                ),
                const SizedBox(height: AppSpace.md),
                Divider(color: AppColors.outline, height: 1),
                const SizedBox(height: AppSpace.md),
                Text('Background', style: textTheme.titleSmall),
                const SizedBox(height: AppSpace.sm),
                _ModeSelectorRow(
                  currentMode: theme.mode,
                  currentTheme: theme.type,
                  onModeChanged: (mode) =>
                      ref.read(themeProvider.notifier).setMode(mode),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.section),
          const FeedbackSettingsSection(),
          const SizedBox(height: AppSpace.section),
          const NotificationSettingsSection(),

          // ── Account ──────────────────────────────────────
          const SectionHeader('Account'),
          GroupedCard(children: [
            if (profile != null)
              AppListRow(
                leading: Icon(Icons.alternate_email,
                    color: AppColors.textSecondary),
                title: 'Username',
                value: '@${profile.username}',
                chevron: true,
                onTap: busy ? null : () => _rename(context, ref, profile),
              ),
            AppListRow(
              leading: Icon(Icons.mail_outline, color: AppColors.textSecondary),
              title: 'Email',
              value: email ?? '-',
            ),
            if (profile != null)
              AppListRow(
                leading:
                    Icon(Icons.cake_outlined, color: AppColors.textSecondary),
                title: 'Member since',
                value: formatDate(profile.createdAt),
              ),
            AppListRow(
              leading: Icon(Icons.logout, color: AppColors.textSecondary),
              title: 'Sign out',
              onTap: busy ? null : () => _signOut(context, ref),
            ),
          ]),

          // ── Legal ────────────────────────────────────────
          // Pflicht, sobald die App an Dritte geht - und ohne
          // Verlinkung aus der App nuetzt die Seite wenig.
          const SectionHeader('About'),
          GroupedCard(children: [
            _LegalLink(
              icon: Icons.privacy_tip_outlined,
              label: 'Privacy policy',
              url: '$_legalBaseUrl#datenschutz',
            ),
            _LegalLink(
              icon: Icons.gavel_outlined,
              label: 'Legal notice',
              url: '$_legalBaseUrl#impressum',
            ),
            _LegalLink(
              icon: Icons.groups_2_outlined,
              label: 'Community guidelines',
              url: '$_legalBaseUrl#community',
            ),
          ]),

          // ── Danger zone ──────────────────────────────────
          if (profile != null) ...[
            const SectionHeader('Danger zone'),
            GroupedCard(children: [
              AppListRow(
                key: const ValueKey('settings-reset-stats'),
                leading: Icon(Icons.refresh, color: AppColors.danger),
                title: 'Reset life stats',
                titleColor: AppColors.danger,
                subtitle: 'Clears check-ins, purchases, Aura and all XP. '
                    'Finish or leave active quests first.',
                onTap: busy ? null : () => _resetStats(context, ref, profile),
              ),
              AppListRow(
                key: const ValueKey('settings-delete-account'),
                leading: Icon(Icons.delete_outline, color: AppColors.danger),
                title: 'Delete account',
                titleColor: AppColors.danger,
                subtitle: 'Removes every quest, check-in and friendship '
                    'for good.',
                onTap:
                    busy ? null : () => _deleteAccount(context, ref, profile),
              ),
            ]),
          ],
        ],
      ),
    );
  }
}

/// Avatar + name + rename button.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({
    required this.profile,
    required this.stats,
    required this.busy,
    required this.onPickAvatar,
  });

  final Profile profile;
  final PlayerStats? stats;
  final bool busy;
  final VoidCallback onPickAvatar;

  void _explainXp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: const Text('How XP works'),
        content: Text(
          '100 XP per confirmed unit, up to 500 per day. The day resets at '
          '${formatDailyReset()} your time. Your XP stays when you spend '
          'Aura or leave a quest. Every 500 XP is a new level.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final stats = this.stats;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Tap the avatar to change it; the pen badge says so.
              Semantics(
                button: true,
                label: 'Change avatar',
                child: InkWell(
                  onTap: busy ? null : onPickAvatar,
                  customBorder: const CircleBorder(),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AuraAvatar(
                        emoji: profile.avatarEmoji,
                        username: profile.username,
                        size: 56,
                      ),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.outline),
                          ),
                          child: Icon(Icons.edit,
                              size: 12, color: AppColors.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '@${profile.username}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.headlineSmall,
                    ),
                    if (stats != null)
                      Text(
                        'Level ${stats.level} · ${stats.lifetimeXp} XP',
                        style: textTheme.bodyMedium
                            ?.copyWith(color: AppColors.textSecondary),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (stats != null) ...[
            const SizedBox(height: AppSpace.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: stats.xpInLevel / 500,
                minHeight: 8,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${500 - stats.xpInLevel} XP to level ${stats.level + 1}',
                    style: textTheme.bodySmall
                        ?.copyWith(color: AppColors.textSecondary),
                  ),
                ),
                SizedBox(
                  height: 32,
                  width: 32,
                  child: IconButton(
                    key: const ValueKey('profile-xp-info'),
                    tooltip: 'How XP works',
                    padding: EdgeInsets.zero,
                    iconSize: 18,
                    onPressed: () => _explainXp(context),
                    icon: Icon(Icons.info_outline,
                        color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One finished quest: golden for completed, grey for failed.
/// Perfect runs (zero missed periods) get the sparkle.
/// The trophy room, folded away by default so a long history does not
/// dominate the profile. The header alone summarises it; tapping opens
/// the list, where each entry can be removed.
class _TrophyRoom extends ConsumerStatefulWidget {
  const _TrophyRoom({required this.trophies});

  final List<Trophy> trophies;

  @override
  ConsumerState<_TrophyRoom> createState() => _TrophyRoomState();
}

class _TrophyRoomState extends ConsumerState<_TrophyRoom> {
  bool _open = false;

  Future<void> _remove(Trophy trophy) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.outline),
        ),
        title: Text(
          'Remove from room?',
          style: Theme.of(dialogContext)
              .textTheme
              .headlineSmall
              ?.copyWith(color: AppColors.textPrimary),
        ),
        content: Text(
          '"${trophy.questTitle}" leaves your trophies AND your quest list. '
          'Your stats stay as they are.',
          style: Theme.of(dialogContext)
              .textTheme
              .bodyMedium
              ?.copyWith(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child:
                Text('Keep', style: TextStyle(color: AppColors.textSecondary)),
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
    if (confirmed != true || !mounted) return;

    final ok = await ref
        .read(trophyControllerProvider.notifier)
        .hide(trophy.challengeId);
    if (!mounted) return;
    messenger.showSnackBar(AppSnackBar(
      content: Text(ok
          ? '"${trophy.questTitle}" removed from your trophies.'
          : 'Could not remove that one - try again.'),
      backgroundColor: ok ? AppColors.surfaceLight : AppColors.danger,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final trophies = widget.trophies;
    final removing = ref.watch(trophyControllerProvider).isLoading;
    final won = trophies.where((t) => t.completed).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header doubles as the toggle.
        InkWell(
          onTap: () => setState(() => _open = !_open),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Text(
                  'Trophies',
                  style: textTheme.headlineSmall
                      ?.copyWith(color: AppColors.warningText),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${trophies.length} finished · $won won',
                    style: textTheme.bodySmall
                        ?.copyWith(color: AppColors.textSecondary),
                  ),
                ),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(Icons.expand_more,
                      color: AppColors.textSecondary, size: 22),
                ),
              ],
            ),
          ),
        ),
        AnimatedCrossFade(
          firstChild: const SizedBox(width: double.infinity),
          secondChild: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: [
                for (final trophy in trophies)
                  _TrophyTile(trophy,
                      onRemove: removing ? null : () => _remove(trophy)),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Swipe an entry aside, or use the close button, to clear it out.',
                    style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          crossFadeState:
              _open ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
        ),
      ],
    );
  }
}

class _TrophyTile extends StatelessWidget {
  const _TrophyTile(this.trophy, {this.onRemove});

  final Trophy trophy;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color =
        trophy.completed ? AppColors.neonYellow : AppColors.textSecondary;

    final tile = Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: AppColors.panelDecoration(accent: color),
      child: Row(
        children: [
          ThemeIcon(
            icon: trophy.completed ? Icons.emoji_events : Icons.heart_broken,
            matrixChar: trophy.completed ? '[T]' : '[X]',
            color: color,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        trophy.questTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (trophy.perfect) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.auto_awesome, size: 12, color: AppColors.warningText),
                    ],
                  ],
                ),
                Text(
                  trophy.completed
                      ? (trophy.perfect ? 'Perfect run!' : 'Completed')
                      : 'Failed - scars still count',
                  style: textTheme.bodySmall
                      ?.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          ThemeIcon(
            icon: Icons.bolt,
            matrixChar: '[A]',
            color: AppColors.neonPurple,
            size: 15,
          ),
          Text(
            '${trophy.finalAura}',
            style: textTheme.bodyLarge?.copyWith(
              color: AppColors.neonPurple,
              fontWeight: FontWeight.w700,
              // Trophies stack, so these numbers form a column.
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove from trophies',
              onPressed: onRemove,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: Icon(Icons.close, size: 16, color: AppColors.textSecondary),
            ),
        ],
      ),
    );

    if (onRemove == null) return tile;

    // Swiping an entry aside clears it — the ✕ does the same for
    // anyone who does not think to swipe.
    return Dismissible(
      key: ValueKey('trophy-${trophy.challengeId}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        onRemove!();
        return false; // the dialog owns the outcome; list refreshes itself
      },
      background: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: AppColors.danger.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.delete_outline, color: AppColors.danger),
        ),
      ),
      child: tile,
    );
  }
}

/// Where the legal pages live. Same host family as the API, served from
/// the same NAS through the same tunnel.
const _legalBaseUrl = 'https://legal.brenzel.uk/aura-quest/';

/// A row that opens a legal page in the system browser.
///
/// Deliberately NOT an in-app web view: these pages must be readable
/// even when the app is broken or the account is gone, and a page the
/// user can share the URL of is worth more than one trapped in a modal.
class _LegalLink extends StatelessWidget {
  const _LegalLink({
    required this.icon,
    required this.label,
    required this.url,
  });

  final IconData icon;
  final String label;
  final String url;

  Future<void> _open(BuildContext context) async {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (ok || !context.mounted) return;
    // No browser, or the launch was refused: show the address so it can
    // still be reached by hand. Silence would look like a dead button.
    ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(
      content: Text('Could not open the browser. Visit $url'),
      backgroundColor: AppColors.surfaceLight,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AppListRow(
      leading: Icon(icon, color: AppColors.textSecondary),
      title: label,
      trailing:
          Icon(Icons.open_in_new, size: 16, color: AppColors.textSecondary),
      onTap: () => _open(context),
    );
  }
}

class _ThemeSelectorRow extends StatelessWidget {
  const _ThemeSelectorRow({
    required this.currentTheme,
    required this.currentMode,
    required this.onThemeChanged,
  });

  final AppThemeType currentTheme;

  /// Previews are painted in the active mode, so what you see in the
  /// swatch is what you get.
  final AppThemeMode currentMode;
  final ValueChanged<AppThemeType> onThemeChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final type in AppThemeType.values) ...[
          if (type != AppThemeType.values.first) const SizedBox(width: 8),
          Expanded(
            child: _ThemeOptionCard(
              type: type,
              isSelected: currentTheme == type,
              onTap: () => onThemeChanged(type),
              colors: paletteFor(type, currentMode),
            ),
          ),
        ],
      ],
    );
  }
}

/// The universal light/dark switch. Independent of the design system —
/// pick a universe above, pick its lighting here.
class _ModeSelectorRow extends StatelessWidget {
  const _ModeSelectorRow({
    required this.currentMode,
    required this.currentTheme,
    required this.onModeChanged,
  });

  final AppThemeMode currentMode;
  final AppThemeType currentTheme;
  final ValueChanged<AppThemeMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final mode in AppThemeMode.values) ...[
          if (mode != AppThemeMode.values.first) const SizedBox(width: 8),
          Expanded(
            child: _ModeOptionCard(
              mode: mode,
              isSelected: currentMode == mode,
              onTap: () => onModeChanged(mode),
              colors: paletteFor(currentTheme, mode),
            ),
          ),
        ],
      ],
    );
  }
}

class _ModeOptionCard extends StatelessWidget {
  const _ModeOptionCard({
    required this.mode,
    required this.isSelected,
    required this.onTap,
    required this.colors,
  });

  final AppThemeMode mode;
  final bool isSelected;
  final VoidCallback onTap;

  /// The palette this option would produce — the card previews itself.
  final AppThemeColors colors;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(AppShapes.radius),
          border: Border.all(
            color: isSelected ? colors.neonPurple : colors.outline,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              mode.icon,
              size: 20,
              color: isSelected ? colors.neonPurple : colors.textSecondary,
            ),
            const SizedBox(height: 6),
            Text(
              mode.displayName.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: isSelected ? colors.neonPurple : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeOptionCard extends StatelessWidget {
  const _ThemeOptionCard({
    required this.type,
    required this.isSelected,
    required this.onTap,
    required this.colors,
  });

  final AppThemeType type;
  final bool isSelected;
  final VoidCallback onTap;
  final AppThemeColors colors;

  @override
  Widget build(BuildContext context) {
    final textStyle = switch (type) {
      AppThemeType.neoBrutalist => GoogleFonts.hankenGrotesk(
          fontSize: 12, fontWeight: FontWeight.w900, color: colors.textPrimary),
      // Bundled as an app font, not through google_fonts, which would go
      // looking for it and fail.
      AppThemeType.editorial => TextStyle(
          fontFamily: 'Editorial Body',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: colors.textPrimary),
      AppThemeType.auralis => GoogleFonts.inter(
          fontSize: 12, fontWeight: FontWeight.w700, color: colors.textPrimary),
    };

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppShapes.radius),
          border: Border.all(
            color: isSelected ? colors.neonPurple : colors.outline,
            width: isSelected ? 3 : AppShapes.stroke,
          ),
        ),
        child: Column(
          children: [
            Text(
              type.displayName,
              textAlign: TextAlign.center,
              style: textStyle,
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _PaletteDot(color: colors.neonCyan),
                const SizedBox(width: 4),
                _PaletteDot(color: colors.neonPink),
                const SizedBox(width: 4),
                _PaletteDot(color: colors.neonPurple),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PaletteDot extends StatelessWidget {
  const _PaletteDot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
    );
  }
}
