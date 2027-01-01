import 'package:flutter/material.dart';

/// Poke reactions as the app shows them: a line icon and a word.
///
/// The server still stores the five original reaction codes (a check
/// constraint on `nudges.reaction`), so they stay the wire format and
/// are only translated for display here. No emoji reaches the screen.
abstract class PokeReactions {
  static const codes = ['💪', '🔥', '👍', '😤', '🙏'];

  static (IconData, String) of(String code) => switch (code) {
        '💪' => (Icons.fitness_center, 'On it'),
        '🔥' => (Icons.local_fire_department_outlined, 'Fired up'),
        '👍' => (Icons.thumb_up_outlined, 'Thanks'),
        '😤' => (Icons.bolt, 'Game on'),
        '🙏' => (Icons.favorite_border, 'Cheers'),
        _ => (Icons.check, 'Seen'),
      };
}
