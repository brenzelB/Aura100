import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/text/server_message.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../../../core/widgets/action_feedback.dart';
import '../../../auth/application/auth_providers.dart';
import '../../application/challenge_providers.dart';
import '../../domain/challenge.dart';
import '../../domain/quest_preview.dart';

/// Shows the quest's join code and copies a ready-made invitation.
class QuestCodeSheet extends ConsumerWidget {
  const QuestCodeSheet({super.key, required this.challenge});

  final Challenge challenge;

  static Future<void> show(BuildContext context, Challenge challenge) =>
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: AppColors.surface,
        shape: AppShapes.sheet,
        constraints: const BoxConstraints(maxWidth: 640),
        builder: (_) => QuestCodeSheet(challenge: challenge),
      );

  Future<void> _copy(BuildContext context, String code) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await Clipboard.setData(ClipboardData(
          text: 'Join my quest "${challenge.title}" on Aura Quest! '
              'Open Quests, tap the key and enter ${JoinCode.pretty(code)}'));
    } on PlatformException {
      // A browser may refuse the clipboard. The code stays on screen and
      // can be selected by hand.
      return;
    }
    navigator.pop();
    showActionFeedback(messenger,
        message: 'Invitation copied. Paste it into any chat.');
  }

  Future<void> _renew(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final ok =
        await ref.read(questJoinCodeProvider(challenge.id).notifier).renew();
    if (ok) return;
    navigator.pop();
    showActionFeedback(messenger,
        error: true, message: 'Could not change the code. Try again.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final code = ref.watch(questJoinCodeProvider(challenge.id));
    final iAmOwner = ref.watch(currentUserProvider)?.id == challenge.creatorId;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bring your people', style: textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              'Anyone with this code can join "${challenge.title}". '
              'No username needed.',
              style: textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            if (code.hasValue)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: AppColors.panelDecoration(
                    accent: AppColors.neonYellow, glow: true),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SelectableText(
                    JoinCode.pretty(code.requireValue),
                    key: const Key('quest-join-code'),
                    // Read out letter by letter, not as a word.
                    semanticsLabel: code.requireValue.split('').join(' '),
                    style: textTheme.headlineMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 4),
                  ),
                ),
              )
            else if (code.hasError)
              Text(
                serverMessage(code.error,
                    'Codes are not available right now. Try again later.'),
                style: textTheme.bodyMedium?.copyWith(color: AppColors.danger),
              )
            else
              Center(
                  child: Padding(
                padding: const EdgeInsets.all(20),
                child: CircularProgressIndicator(color: AppColors.warningText),
              )),
            const SizedBox(height: 20),
            if (code.hasError && !code.hasValue)
              OutlinedButton(
                onPressed: () =>
                    ref.invalidate(questJoinCodeProvider(challenge.id)),
                child: const Text('Try again'),
              )
            else
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: code.hasValue && !code.isLoading
                      ? () => _copy(context, code.requireValue)
                      : null,
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copy invitation'),
                ),
              ),
            if (iAmOwner && code.hasValue) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: code.isLoading ? null : () => _renew(context, ref),
                child: const Text('New code'),
              ),
              Text(
                'A new code makes the old one useless. '
                'Players who already joined stay.',
                style: textTheme.bodySmall
                    ?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
