import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/jose_models.dart';

/// Persists Jose's settings, reminders, voice notes, and conversation memory locally.
/// Chat box transcript history automatically expires after 24 hours.
class JoseStorageService {
  JoseStorageService({
    SharedPreferences? prefs,
    DateTime Function()? clock,
  })  : _prefs = prefs,
        _clock = clock ?? DateTime.now;

  static const _keySettings = 'jose_settings_v1';
  static const _keyReminders = 'jose_reminders_v1';
  static const _keyTranscript = 'jose_transcript_v1';
  static const _keyMemorySummary = 'jose_memory_summary_v1';
  static const Duration chatHistoryRetention = Duration(hours: 24);

  SharedPreferences? _prefs;
  final DateTime Function() _clock;

  /// Filters out chat messages older than [chatHistoryRetention] (24 hours).
  List<JoseConversationMessage> filterFreshTranscript(
    List<JoseConversationMessage> messages, {
    DateTime? now,
  }) {
    final current = now ?? _clock();
    return messages
        .where((m) => current.difference(m.timestamp) < chatHistoryRetention)
        .toList();
  }

  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  JoseSettings loadSettings() {
    final prefs = _prefs;
    if (prefs == null) return const JoseSettings();
    final raw = prefs.getString(_keySettings);
    if (raw == null || raw.isEmpty) return const JoseSettings();
    return JoseSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveSettings(JoseSettings settings) async {
    await _prefs?.setString(_keySettings, jsonEncode(settings.toJson()));
  }

  List<JoseReminderItem> loadReminders() {
    final prefs = _prefs;
    if (prefs == null) return [];
    final raw = prefs.getString(_keyReminders);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => JoseReminderItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveReminders(List<JoseReminderItem> items) async {
    await _prefs?.setString(
      _keyReminders,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  List<JoseConversationMessage> loadTranscript() {
    final prefs = _prefs;
    if (prefs == null) return [];
    final raw = prefs.getString(_keyTranscript);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    final parsed = list
        .map((e) => JoseConversationMessage.fromJson(e as Map<String, dynamic>))
        .toList();
    final fresh = filterFreshTranscript(parsed);
    if (fresh.length != parsed.length) {
      saveTranscript(fresh);
    }
    return fresh;
  }

  Future<void> saveTranscript(List<JoseConversationMessage> messages) async {
    final fresh = filterFreshTranscript(messages);
    final trimmed =
        fresh.length > 120 ? fresh.sublist(fresh.length - 120) : fresh;
    await _prefs?.setString(
      _keyTranscript,
      jsonEncode(trimmed.map((e) => e.toJson()).toList()),
    );
  }

  String loadMemorySummary() => _prefs?.getString(_keyMemorySummary) ?? '';

  Future<void> saveMemorySummary(String summary) async {
    await _prefs?.setString(_keyMemorySummary, summary);
  }

  Future<void> clearConversationMemory() async {
    await _prefs?.remove(_keyTranscript);
    await _prefs?.remove(_keyMemorySummary);
  }
}
