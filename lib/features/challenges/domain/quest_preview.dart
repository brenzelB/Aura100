import 'challenge.dart';

/// A quest as a stranger to it sees it: enough to decide whether to join.
class QuestPreview {
  const QuestPreview({
    required this.quest,
    required this.owner,
    required this.members,
    required this.alreadyJoined,
    this.refusal,
  });

  factory QuestPreview.fromJson(Map<String, dynamic> json) => QuestPreview(
        quest: Challenge.fromJson(json['quest'] as Map<String, dynamic>),
        owner: json['owner'] as String?,
        members: json['members'] as int,
        alreadyJoined: json['already_joined'] as bool,
        refusal: json['refusal'] as String?,
      );

  final Challenge quest;
  final String? owner;
  final int members;
  final bool alreadyJoined;

  /// Why the quest cannot be joined, in the server's words.
  final String? refusal;

  bool get canJoin => !alreadyJoined && refusal == null;
}

/// Join codes: eight characters, shown as `ABCD-EFGH`.
abstract final class JoinCode {
  static const length = 8;

  /// Strips what people add around a code when they pass it on.
  static String normalize(String raw) =>
      raw.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

  static bool isComplete(String raw) => normalize(raw).length == length;

  static String pretty(String code) => code.length == length
      ? '${code.substring(0, 4)}-${code.substring(4)}'
      : code;
}
