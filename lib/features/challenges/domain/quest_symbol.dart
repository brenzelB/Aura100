import 'package:flutter/material.dart';

import 'challenge.dart';

/// The line icon a quest wears in lists.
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
  static const _rules = <(IconData, List<String>)>[
    (Icons.shower_outlined, ['shower', 'dusche', 'duschen']),
    (Icons.fastfood_outlined, ['junk*', 'fast food', 'burger']),
    (Icons.restaurant_outlined, ['fasting', 'fast', 'fasten', 'intervallfasten']),
    (Icons.self_improvement, ['meditat*', 'yoga', 'mindful*', 'breath*', 'achtsam*', 'atem*']),
    (
      Icons.mobile_off_outlined,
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
    (Icons.smoke_free, ['smok*', 'cigarett*', 'vape', 'vaping', 'rauch*', 'zigarett*']),
    (Icons.water_drop_outlined, ['water', 'hydrat*', 'wasser', 'litre*', 'liter*']),
    (
      Icons.no_drinks_outlined,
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
    (Icons.cake_outlined, ['sugar', 'sweets', 'candy', 'snack*', 'zucker*', 'süß*']),
    (Icons.coffee_outlined, ['coffee', 'caffeine', 'kaffee', 'koffein']),
    (
      Icons.eco_outlined,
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
    (Icons.bedtime_outlined, ['sleep*', 'bed', 'bedtime', 'schlaf*', 'bett']),
    (Icons.directions_bike, ['bike', 'cycl*', 'fahrrad*', 'radfahren', 'rad']),
    (Icons.pool, ['swim*', 'schwimm*']),
    (Icons.directions_run, ['run', 'running', 'jog*', 'lauf*', 'marathon', '5k', '10k run']),
    (Icons.directions_walk, ['walk*', 'steps', 'schritte', 'spazier*', 'gehen']),
    (
      Icons.fitness_center,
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
      Icons.sports_gymnastics,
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
    (Icons.accessibility_new, ['stretch*', 'mobility', 'dehn*']),
    (
      Icons.menu_book_outlined,
      ['read', 'reading', 'book*', 'pages', 'lesen', 'buch', 'bücher', 'seiten']
    ),
    (Icons.edit_note, ['journal*', 'diary', 'writ*', 'tagebuch', 'schreib*']),
    (
      Icons.translate,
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
    (Icons.code, ['code', 'coding', 'program*', 'leetcode']),
    (Icons.school_outlined, ['study*', 'learn*', 'lern*', 'homework', 'hausaufgabe*', 'uni']),
    (
      Icons.music_note_outlined,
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
    (Icons.palette_outlined, ['draw*', 'paint*', 'sketch*', 'zeichn*', 'malen']),
    (Icons.alarm, ['wake*', 'early', 'aufsteh*', 'morning', 'morgen*']),
    (Icons.cleaning_services_outlined, ['clean*', 'tidy*', 'putz*', 'aufräum*', 'haushalt', 'chore*']),
    (Icons.savings_outlined, ['save', 'saving', 'money', 'budget', 'sparen', 'geld', 'spend*']),
    (Icons.pets, ['dog', 'hund', 'gassi']),
    (Icons.clean_hands_outlined, ['floss*', 'teeth', 'zähne', 'zahnseide']),
    (Icons.center_focus_strong_outlined, ['focus', 'fokus', 'deep work', 'konzentr*']),
  ];

  static final _compiled = [
    for (final (icon, words) in _rules)
      (
        icon,
        RegExp(
          // \b does not know umlauts, so word edges are spelled out.
          '(?:^|[^a-z0-9äöüß])(?:'
          '${words.map((w) => w.endsWith('*') ? '${RegExp.escape(w.substring(0, w.length - 1))}[a-z0-9äöüß-]*' : RegExp.escape(w)).join('|')}'
          r')(?=$|[^a-z0-9äöüß])',
        )
      ),
  ];

  /// The symbol for [challenge]; falls back to one per quest type.
  static IconData of(Challenge challenge) =>
      fromTitle(challenge.title) ??
      switch (challenge.goalType) {
        GoalType.avoid => Icons.shield_outlined,
        GoalType.progress =>
          challenge.isClock ? Icons.timer_outlined : Icons.trending_up,
        GoalType.check => Icons.flag_outlined,
      };

  /// Null when the title says nothing recognisable.
  static IconData? fromTitle(String title) {
    final text = title.toLowerCase();
    for (final (icon, pattern) in _compiled) {
      if (pattern.hasMatch(text)) return icon;
    }
    return null;
  }
}
