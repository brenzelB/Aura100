import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/text/server_message.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/design_tokens.dart';
import '../../../friends/application/friends_providers.dart';
import '../../application/challenge_providers.dart';
import '../../domain/challenge.dart';
import '../../domain/quest_preview.dart';
import '../../domain/quest_symbol.dart';
import '../quest_amount.dart';

/// Enter a code, see what it leads to, then decide. A quest costs aura
/// when it is missed, so nobody joins one unseen.
class JoinByCodeSheet extends ConsumerStatefulWidget {
  const JoinByCodeSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: AppColors.surface,
        shape: AppShapes.sheet,
        constraints: const BoxConstraints(maxWidth: 640),
        builder: (_) => const JoinByCodeSheet(),
      );

  @override
  ConsumerState<JoinByCodeSheet> createState() => _JoinByCodeSheetState();
}

class _JoinByCodeSheetState extends ConsumerState<JoinByCodeSheet> {
  final _controller = TextEditingController();
  QuestPreview? _preview;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _code => JoinCode.normalize(_controller.text);

  Future<void> _run(Future<void> Function() action, String fallback) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = serverMessage(e, fallback));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _find() => _run(() async {
        final code = _code;
        final preview = await ref
            .read(challengeRepositoryProvider)
            .previewQuestByCode(code);
        // Edited while the answer was on its way: it belongs to a code
        // that is no longer in the field.
        if (mounted && code == _code) setState(() => _preview = preview);
      }, 'Could not look up this code. Try again.');

  Future<void> _join() => _run(() async {
        final id =
            await ref.read(challengeRepositoryProvider).joinQuestByCode(_code);
        ref.invalidate(myInvitesProvider);
        ref.invalidate(myChallengesProvider);
        // The quest page reads the list, so it has to be in there first.
        try {
          await ref.read(myChallengesProvider.future);
        } catch (_) {}
        _open(id);
      }, 'Could not join this quest. Try again.');

  void _open(String id) {
    if (!mounted) return;
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push('${AppRoutes.challenges}/$id');
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final preview = _preview;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Join with a code', style: textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              'Ask a friend for the code of their quest.',
              style: textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('join-code-field'),
              controller: _controller,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.go,
              inputFormatters: [LengthLimitingTextInputFormatter(16)],
              decoration: const InputDecoration(hintText: 'ABCD-EFGH'),
              onChanged: (_) => setState(() {
                _preview = null;
                _error = null;
              }),
              onSubmitted: (_) {
                if (JoinCode.isComplete(_code)) _find();
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(_error!,
                    style: textTheme.bodyMedium
                        ?.copyWith(color: AppColors.danger)),
              ),
            ],
            if (preview != null) ...[
              const SizedBox(height: 16),
              _PreviewCard(preview),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _busy
                    ? null
                    : preview == null
                        ? (JoinCode.isComplete(_code) ? _find : null)
                        : preview.alreadyJoined
                            ? () => _open(preview.quest.id)
                            : preview.canJoin
                                ? _join
                                : null,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(preview == null
                        ? 'FIND QUEST'
                        : preview.alreadyJoined
                            ? 'OPEN QUEST'
                            : 'JOIN QUEST'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard(this.preview);

  final QuestPreview preview;

  static String _demand(Challenge q) {
    final per = switch (q.checkinPeriod) {
      CheckinPeriod.daily => 'day',
      CheckinPeriod.weekly => 'week',
      CheckinPeriod.monthly => 'month',
    };
    final days = q.hasRestDays ? ' · ${q.weekdayLabel}' : '';
    if (q.isProgress) {
      return '${q.amountWithUnit(q.targetValue ?? 0)} per $per$days';
    }
    if (q.isAvoid) {
      return q.dailyAllowance == 0
          ? 'Avoid it completely$days'
          : 'At most ${q.dailyAllowance} per $per$days';
    }
    return q.checkinPeriod == CheckinPeriod.daily
        ? q.weekdayLabel
        : '${q.checkinsPerPeriod}x per $per$days';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final quest = preview.quest;
    final mode = switch (quest.mode) {
      QuestMode.solo => 'Free for all',
      QuestMode.coop => 'Co-op · one miss hits everyone',
      QuestMode.versus => 'Team battle',
      QuestMode.lastManStanding => 'Last Man Standing',
    };
    final note = preview.alreadyJoined
        ? 'You are already in this quest.'
        : preview.refusal;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: AppColors.panelDecoration(accent: AppColors.neonCyan),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            ExcludeSemantics(
                child: Text(QuestSymbol.of(quest),
                    style: const TextStyle(fontSize: 26))),
            const SizedBox(width: 12),
            Expanded(
                child: Text(quest.title,
                    style: textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800))),
          ]),
          if (quest.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(quest.description,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium),
          ],
          const SizedBox(height: 12),
          for (final line in [
            '${preview.owner == null ? '' : 'By @${preview.owner} · '}'
                '${preview.members} player${preview.members == 1 ? '' : 's'}',
            '${_demand(quest)} · $mode',
            '+${quest.auraGain} Aura when done, '
                '−${quest.auraPenalty} when missed, '
                '${quest.maxStrikes} strike${quest.maxStrikes == 1 ? '' : 's'} allowed',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(line,
                  style: textTheme.bodySmall
                      ?.copyWith(color: AppColors.textSecondary)),
            ),
          if (note != null) ...[
            const SizedBox(height: 8),
            Text(note,
                style: textTheme.bodyMedium
                    ?.copyWith(color: AppColors.warningText)),
          ],
        ],
      ),
    );
  }
}
