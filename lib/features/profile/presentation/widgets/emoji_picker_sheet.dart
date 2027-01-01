import 'package:aura_quest/core/theme/design_tokens.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/aura_avatar.dart';

/// Lets the player pick an avatar: their initial or one line icon.
///
/// Pops the chosen value, or the sentinel [EmojiPickerSheet.clear] when
/// they want the plain initial back. Popping null = cancelled.
class EmojiPickerSheet extends StatefulWidget {
  const EmojiPickerSheet({
    super.key,
    required this.initialEmoji,
    required this.username,
  });

  final String? initialEmoji;
  final String username;

  /// Distinguishes "remove my avatar" from "cancelled" on pop.
  static const String clear = '__clear__';

  static Future<String?> show(
    BuildContext context, {
    required String? initialEmoji,
    required String username,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: AppShapes.sheet,
      builder: (_) => EmojiPickerSheet(
        initialEmoji: initialEmoji,
        username: username,
      ),
    );
  }

  @override
  State<EmojiPickerSheet> createState() => _EmojiPickerSheetState();
}

class _EmojiPickerSheetState extends State<EmojiPickerSheet> {
  String? _preview;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialEmoji;
    // Only icons are avatars now; an old emoji shows as the initial.
    _preview = initial != null && initial.startsWith('❖') ? initial : null;
  }

  Widget _option({required String? value, required Widget child, required String label}) {
    final selected = _preview == value;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: InkWell(
        onTap: () => setState(() => _preview = value),
        borderRadius: BorderRadius.circular(AppShapes.radius),
        child: Container(
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.neonCyan : AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(AppShapes.radius),
          ),
          child: ExcludeSemantics(child: child),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hadValue = widget.initialEmoji != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.xl, AppSpace.sm, AppSpace.xl, AppSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Your avatar', style: textTheme.titleLarge),
          const SizedBox(height: AppSpace.lg),
          AuraAvatar(
            emoji: _preview,
            username: widget.username,
            size: 84,
          ),
          const SizedBox(height: AppSpace.xl),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            alignment: WrapAlignment.center,
            children: [
              _option(
                value: null,
                label: 'Initial',
                child: Text(
                  widget.username.isEmpty
                      ? '?'
                      : widget.username.characters.first.toUpperCase(),
                  style: textTheme.titleMedium,
                ),
              ),
              for (final name in AuraAvatar.iconNames)
                _option(
                  value: '❖$name',
                  label: '$name avatar',
                  child: Icon(AuraAvatar.iconFor(name) ?? Icons.face_outlined,
                      size: 24, color: AppColors.textPrimary),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.xl),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(
                  _preview ?? (hadValue ? EmojiPickerSheet.clear : null)),
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}
