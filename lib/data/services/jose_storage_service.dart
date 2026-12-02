import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/jose_models.dart';

/// Persists Jose's settings, reminders, voice notes, and conversation memory locally.
class JoseStorageService {
  JoseStorageService({SharedPreferences? prefs}) : _prefs = prefs;

  static const _keySettings = 'jose_settings_v1';
  static const _keyReminders = 'jose_reminders_v1';
  static const _keyTranscript = 'jose_transcript_v1';
  static const _keyMemorySummary = 'jose_memory_summary_v1';

  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  JoseSettings loadSettings() {
    final prefs = _prefs;
    if (prefs == null) return const JoseSettings();
    final raw = prefs.getString(_keySettings);
    if (raw == null || raw.isEmpty) return const JoseSettings();
    final loaded =
        JoseSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    if (loaded.geminiApiKey.trim().isEmpty) {
      return loaded.copyWith(geminiApiKey: JoseConstants.defaultGeminiApiKey);
    }
    return loaded;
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
    return list
        .map((e) => JoseConversationMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveTranscript(List<JoseConversationMessage> messages) async {
    final trimmed = messages.length > 120
        ? messages.sublist(messages.length - 120)
        : messages;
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
