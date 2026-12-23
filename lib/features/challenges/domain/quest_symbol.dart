import 'challenge.dart';

/// The emoji a quest wears in lists.
///
/// Every quest used to carry the same trophy, so a list of five looked
/// like the same quest five times. The symbol is read from the title,
/// which needs no extra column, no picker and no migration, and works
/// for quests that already exist.
///
/// Pure logic. German words sit next to the English ones because that is
/// what players actually type.
abstract class QuestSymbol {
  /// Ordered: the first match wins, so narrow meanings come before broad
  /// ones ("cold shower" before "water").
  static const _rules = <(String, List<String>)>[
    ('🚿', ['shower', 'dusche', 'duschen']),
    ('🍔', ['junk*', 'fast food', 'burger']),
    ('🍽️', ['fasting', 'fast', 'fasten', 'intervallfasten']),
    ('🧘', ['meditat*', 'yoga', 'mindful*', 'breath*', 'achtsam*', 'atem*']),
    (
      '📵',
      [
        'doomscroll*',
        'scrolling',
        'screen*',
        'social media',
        'handy*',
        'phone',
        'tiktok',
        'instagram',
        'bildschirm*'
      ]
    ),
    ('🚭', ['smok*', 'cigarett*', 'vape', 'vaping', 'rauch*', 'zigarett*']),
    ('💧', ['water', 'hydrat*', 'wasser', 'litre*', 'liter*']),
    (
      '🍺',
      [
        'alcohol',
        'beer',
        'wine',
        'drinking',
        'sober',
        'alkohol*',
        'bier',
        'wein'
      ]
    ),
    ('🍬', ['sugar', 'sweets', 'candy', 'snack*', 'zucker*', 'süß*']),
    ('☕', ['coffee', 'caffeine', 'kaffee', 'koffein']),
    (
      '🥗',
      [
        'salad',
        'vegetable*',
        'veggie*',
        'healthy',
        'gemüse',
        'salat',
        'gesund*',
        'protein',
        'cook',
        'cooking',
        'kochen'
      ]
    ),
    ('😴', ['sleep*', 'bed', 'bedtime', 'schlaf*', 'bett']),
    ('🚴', ['bike', 'cycl*', 'fahrrad*', 'radfahren', 'rad']),
    ('🏊', ['swim*', 'schwimm*']),
    ('🏃', ['run', 'running', 'jog*', 'lauf*', 'marathon', '5k', '10k run']),
    ('🚶', ['walk*', 'steps', 'schritte', 'spazier*', 'gehen']),
    (
      '🏋️',
      [
        'gym',
        'workout*',
        'lift*',
        'training',
        'train',
        'fitness*',
        'krafttraining',
        'sport',
        'exercise*'
      ]
    ),
    (
      '💪',
      [
        'push-up*',
        'pushup*',
        'push',
        'pull-up*',
        'pullup*',
        'squat*',
        'plank*',
        'liegestütz*',
        'kniebeug*',
        'klimmz*',
        'sit-up*'
      ]
    ),
    ('🤸', ['stretch*', 'mobility', 'dehn*']),
    (
      '📚',
      ['read', 'reading', 'book*', 'pages', 'lesen', 'buch', 'bücher', 'seiten']
    ),
    ('✍️', ['journal*', 'diary', 'writ*', 'tagebuch', 'schreib*']),
    (
      '🗣️',
      [
        'language*',
        'spanish',
        'english',
        'german',
        'french',
        'duolingo',
        'vocab*',
        'vokabel*',
        'sprache*',
        'englisch',
        'spanisch'
      ]
    ),
    ('💻', ['code', 'coding', 'program*', 'leetcode']),
    ('🎓', ['study*', 'learn*', 'lern*', 'homework', 'hausaufgabe*', 'uni']),
    (
      '🎸',
      [
        'guitar',
        'piano',
        'music',
        'instrument',
        'gitarre',
        'klavier',
        'musik',
        'practice'
      ]
    ),
    ('🎨', ['draw*', 'paint*', 'sketch*', 'zeichn*', 'malen']),
    ('⏰', ['wake*', 'early', 'aufsteh*', 'morning', 'morgen*']),
    ('🧹', ['clean*', 'tidy*', 'putz*', 'aufräum*', 'haushalt', 'chore*']),
    ('💰', ['save', 'saving', 'money', 'budget', 'sparen', 'geld', 'spend*']),
    ('🐶', ['dog', 'hund', 'gassi']),
    ('🦷', ['floss*', 'teeth', 'zähne', 'zahnseide']),
    ('🎯', ['focus', 'fokus', 'deep work', 'konzentr*']),
  ];

  static final _compiled = [
    for (final (emoji, words) in _rules)
      (
        emoji,
        RegExp(
          // \b does not know umlauts, so word edges are spelled out.
          '(?:^|[^a-z0-9äöüß])(?:'
          '${words.map((w) => w.endsWith('*') ? '${RegExp.escape(w.substring(0, w.length - 1))}[a-z0-9äöüß-]*' : RegExp.escape(w)).join('|')}'
          r')(?=$|[^a-z0-9äöüß])',
        )
      ),
  ];

  /// The symbol for [challenge]; falls back to one per quest type.
  static String of(Challenge challenge) =>
      fromTitle(challenge.title) ??
      switch (challenge.goalType) {
        GoalType.avoid => '🛡️',
        GoalType.progress => challenge.isClock ? '⏱️' : '📈',
        GoalType.check => '🏆',
      };

  /// Null when the title says nothing recognisable.
  static String? fromTitle(String title) {
    final text = title.toLowerCase();
    for (final (emoji, pattern) in _compiled) {
      if (pattern.hasMatch(text)) return emoji;
    }
    return null;
  }
}
