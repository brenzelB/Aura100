import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/supabase_config.dart';
import '../domain/challenge.dart';

/// The last quest list and check-ins this device has seen, per account
/// and backend.
///
/// Without it, opening the app without a connection ends on an error page,
/// and the offline check-in behind that page is out of reach. It is a
/// fallback for reading only: every successful load replaces it.
class QuestSnapshotStore {
  const QuestSnapshotStore({
    required this.userId,
    this.backendUrl = SupabaseConfig.url,
  });

  final String? userId;
  final String backendUrl;

  static const _prefix = 'quest_snapshot_v1_';

  String _key(String part) => '$_prefix${part}_'
      '${base64Url.encode(utf8.encode(jsonEncode([backendUrl, userId])))}';

  Future<void> _write(String part, Object value) async {
    if (userId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(part), jsonEncode(value));
    } catch (e) {
      // Losing the fallback must never cost the live data.
      debugPrint('Quest snapshot not saved: $e');
    }
  }

  Future<T?> _read<T>(String part, T Function(dynamic json) parse) async {
    if (userId == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(part));
      return raw == null ? null : parse(jsonDecode(raw));
    } catch (e) {
      debugPrint('Quest snapshot not readable: $e');
      return null;
    }
  }

  Future<void> saveQuests(List<Challenge> quests, {DateTime? now}) =>
      _write('quests', {
        'saved_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
        'quests': [for (final q in quests) q.toSnapshot()],
      });

  /// Null when nothing usable is stored.
  Future<List<Challenge>?> loadQuests({DateTime? now}) =>
      _read('quests', (json) {
        final savedAt = DateTime.parse(json['saved_at'] as String);
        final today = (now ?? DateTime.now()).toUtc();
        return [
          for (final q in json['quests'] as List)
            Challenge.fromSnapshot(q as Map<String, dynamic>)
                .carriedOver(from: savedAt, to: today),
        ];
      });

  Future<void> saveCheckIns(Map<String, Map<DateTime, DateTime>> checkIns) =>
      _write('checkins', {
        for (final quest in checkIns.entries)
          quest.key: {
            for (final day in quest.value.entries)
              day.key.toIso8601String(): day.value.toIso8601String(),
          },
      });

  Future<Map<String, Map<DateTime, DateTime>>?> loadCheckIns() => _read(
      'checkins',
      (json) => {
            for (final quest in (json as Map<String, dynamic>).entries)
              quest.key: {
                for (final day in (quest.value as Map<String, dynamic>).entries)
                  DateTime.parse(day.key): DateTime.parse(day.value as String),
              },
          });

  /// Signing out leaves nothing readable behind on a shared phone. The
  /// queue of unsynced check-ins is separate and stays.
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      await prefs.remove(key);
    }
  }
}
