import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/jose_models.dart';
import '../repositories/ecosystem_repository.dart';
import 'jose_audio_io_service.dart';
import 'jose_gemini_live_service.dart';
import 'jose_storage_service.dart';
import 'jose_tool_executor.dart';

enum JoseAssistantPhase {
  standby,
  connecting,
  listeningContinuous,
  joseSpeaking,
}

/// Central coordinator for Jose's Gemini Live voice & text conversation,
/// integrated directly with WeCare's [EcosystemRepository] and actions.
class JoseAssistantController extends ChangeNotifier {
  JoseAssistantController({
    required this.repository,
    required this.storage,
    required this.audioIo,
    required this.geminiLive,
    required this.toolExecutor,
    this.enablePlatformPermissions = true,
    this.enableLiveConnection = true,
  }) {
    _wireGeminiCallbacks();
    audioIo.onPlaybackFinished = () {
      if (_phase == JoseAssistantPhase.joseSpeaking) {
        _phase = JoseAssistantPhase.listeningContinuous;
        notifyListeners();
      }
    };
    repository.addListener(_onRepositoryChanged);
  }

  final EcosystemRepository repository;
  final JoseStorageService storage;
  final JoseAudioIoService audioIo;
  final JoseGeminiLiveService geminiLive;
  final JoseToolExecutor toolExecutor;
  final bool enablePlatformPermissions;
  final bool enableLiveConnection;

  static const _uuid = Uuid();

  JoseSettings _settings = const JoseSettings();
  List<JoseReminderItem> _reminders = [];
  List<JoseConversationMessage> _messages = [];
  String _memorySummary = '';

  JoseAssistantPhase _phase = JoseAssistantPhase.standby;
  String _liveInputCaption = '';
  String _liveOutputCaption = '';
  String? _statusBanner;
  bool _initialized = false;
  bool _disposed = false;

  JoseSettings get settings => _settings;
  List<JoseReminderItem> get reminders => List.unmodifiable(_reminders);
  List<JoseConversationMessage> get messages => List.unmodifiable(_messages);
  String get memorySummary => _memorySummary;
  JoseAssistantPhase get phase => _phase;
  String get liveInputCaption => _liveInputCaption;
  String get liveOutputCaption => _liveOutputCaption;
  String? get statusBanner => _statusBanner;

  String get effectiveApiKey {
    final repoKey = repository.geminiApiKey.trim();
    if (repoKey.isNotEmpty) return repoKey;
    return _settings.geminiApiKey.trim();
  }

  bool get isLiveActive =>
      _phase == JoseAssistantPhase.connecting ||
      _phase == JoseAssistantPhase.listeningContinuous ||
      _phase == JoseAssistantPhase.joseSpeaking;

  Future<void> initialize() async {
    if (_initialized) return;
    await storage.init();

    _settings = storage.loadSettings();
    if (_settings.userName.isEmpty) {
      _settings = _settings.copyWith(
        userName: repository.medicalCard.seniorName,
      );
    }
    _reminders = storage.loadReminders();
    _messages = storage.loadTranscript();
    _memorySummary = storage.loadMemorySummary();
    _initialized = true;
    _phase = JoseAssistantPhase.standby;
    notifyListeners();
  }

  void _onRepositoryChanged() {
    if (_disposed) return;
    final seniorName = repository.medicalCard.seniorName;
    if (seniorName.isNotEmpty && _settings.userName != seniorName) {
      _settings = _settings.copyWith(userName: seniorName);
    }
  }

  void _wireGeminiCallbacks() {
    geminiLive.onConnectionChanged = (state) {
      if (_disposed) return;
      if (state == LiveConnectionState.connecting) {
        _phase = JoseAssistantPhase.connecting;
      } else if (state == LiveConnectionState.disconnected && isLiveActive) {
        _phase = JoseAssistantPhase.standby;
      }
      notifyListeners();
    };

    geminiLive.onSetupComplete = () async {
      if (_disposed) return;
      _phase = JoseAssistantPhase.listeningContinuous;
      _statusBanner = null;
      notifyListeners();

      try {
        await audioIo.startCapture(
          onAudioChunk: (chunk) {
            if (audioIo.isEchoGuardActive) return;
            geminiLive.sendAudioChunk(chunk);
          },
          onError: (err) {
            if (_disposed) return;
            _statusBanner = 'Microphone stream error: $err';
            notifyListeners();
          },
        );
      } catch (e) {
        if (_disposed) return;
        _statusBanner = 'Voice mic unavailable ($e); you can still type to Jose.';
        notifyListeners();
      }
    };

    geminiLive.onAudioOutput = (pcmBytes) async {
      if (_disposed) return;
      _phase = JoseAssistantPhase.joseSpeaking;
      notifyListeners();
      await audioIo.enqueueOutputAudio(pcmBytes);
    };

    geminiLive.onInputTranscript = (chunk) {
      if (_disposed || audioIo.isEchoGuardActive) return;
      _liveInputCaption = '$_liveInputCaption$chunk'.trimLeft();
      notifyListeners();
    };

    geminiLive.onOutputTranscript = (chunk) {
      if (_disposed) return;
      _liveOutputCaption = '$_liveOutputCaption$chunk'.trimLeft();
      notifyListeners();
    };

    geminiLive.onInterrupted = () async {
      if (_disposed) return;
      await audioIo.interruptPlayback();
      _commitDraftTranscripts();
      _phase = JoseAssistantPhase.listeningContinuous;
      notifyListeners();
    };

    geminiLive.onTurnComplete = () {
      if (_disposed) return;
      _commitDraftTranscripts();
      if (isLiveActive && !audioIo.isEchoGuardActive) {
        _phase = JoseAssistantPhase.listeningContinuous;
      }
      notifyListeners();
    };

    geminiLive.onToolCalls = (calls) async {
      if (_disposed) return;
      final responses = <Map<String, dynamic>>[];
      for (final call in calls) {
        final result = await toolExecutor.execute(
          call: call,
          reminders: _reminders,
          onSaveReminders: (items) async {
            _reminders = items;
            await storage.saveReminders(items);
          },
          onSwitchLanguage: (lang) async {
            await updateSettings(_settings.copyWith(language: lang));
          },
          onEndConversation: (summary) async {
            if (summary.isNotEmpty) {
              _memorySummary = summary;
              await storage.saveMemorySummary(summary);
            }
            Future.delayed(const Duration(seconds: 3), () {
              if (!_disposed) {
                stopLiveSession();
              }
            });
          },
        );

        _appendMessage(
          JoseConversationMessage(
            id: _uuid.v4(),
            sender: JoseMessageSender.systemTool,
            text: _formatToolBanner(call.name, result),
            timestamp: DateTime.now(),
            toolName: call.name,
          ),
        );

        responses.add({
          'id': call.id,
          'name': call.name,
          'response': result,
        });
      }
      geminiLive.sendToolResponses(responses);
      notifyListeners();
    };

    geminiLive.onError = (message) {
      if (_disposed) return;
      _statusBanner = message;
      notifyListeners();
    };
  }

  String _formatToolBanner(String toolName, Map<String, dynamic> result) {
    final status = result['status'] ?? 'completed';
    switch (toolName) {
      case 'mark_medicine_taken':
        return 'Marked ${result['medicine'] ?? 'medicine'} as taken';
      case 'schedule_medicine':
        return 'Scheduled ${result['medicineName'] ?? 'medicine'} (${result['slotLabel'] ?? ''})';
      case 'request_medicine_refill':
        return 'Refill requested for ${result['medicine'] ?? 'medicine'}';
      case 'call_contact':
        return 'Calling ${result['contact'] ?? 'contact'}';
      case 'send_whatsapp_message':
        return 'WhatsApp to ${result['contact'] ?? 'contact'}';
      case 'request_local_service':
        return 'Booked ${result['partner'] ?? 'service'} (${result['fixedRate'] ?? ''})';
      case 'log_wellness_good':
        return 'Logged "I\'m Doing Good Today"';
      case 'trigger_sos':
        return 'SOS Emergency Countdown Started';
      case 'cancel_sos':
        return 'SOS Cancelled / Safe';
      case 'set_extra_large_text':
        return result['extraLargeText'] == true
            ? 'Extra-Large Text Enabled'
            : 'Standard Text Size Restored';
      case 'switch_view_mode':
        return 'Switched to ${result['mode'] ?? ''} view';
      case 'set_language':
        return 'Language set to ${result['language'] ?? ''}';
      case 'highlight_button':
        return 'Highlighted ${result['label'] ?? 'button'}';
      default:
        return '$toolName → $status';
    }
  }

  void _commitDraftTranscripts() {
    if (_liveInputCaption.trim().isNotEmpty) {
      _appendMessage(
        JoseConversationMessage(
          id: _uuid.v4(),
          sender: JoseMessageSender.user,
          text: _liveInputCaption.trim(),
          timestamp: DateTime.now(),
        ),
      );
      _liveInputCaption = '';
    }
    if (_liveOutputCaption.trim().isNotEmpty) {
      _appendMessage(
        JoseConversationMessage(
          id: _uuid.v4(),
          sender: JoseMessageSender.jose,
          text: _liveOutputCaption.trim(),
          timestamp: DateTime.now(),
        ),
      );
      _liveOutputCaption = '';
    }
  }

  void _appendMessage(JoseConversationMessage msg) {
    _messages = [..._messages, msg];
    storage.saveTranscript(_messages);
  }

  Future<bool> _ensureMicPermission() async {
    if (!enablePlatformPermissions || kIsWeb) return true;
    try {
      final status = await Permission.microphone.request();
      return status.isGranted;
    } catch (_) {
      return true;
    }
  }

  Future<void> startLiveSession({
    String initialCommand = '',
    bool requireMic = true,
  }) async {
    await initialize();
    final apiKey = effectiveApiKey;
    if (apiKey.isEmpty) {
      _statusBanner =
          'Please add your Gemini API Key in Jose Settings to talk.';
      notifyListeners();
      return;
    }

    if (!enableLiveConnection) {
      _statusBanner = 'Live connection disabled in test preview.';
      _phase = JoseAssistantPhase.standby;
      notifyListeners();
      return;
    }

    if (requireMic) {
      final granted = await _ensureMicPermission();
      if (!granted) {
        _statusBanner = 'Microphone permission is required for voice chat.';
        notifyListeners();
        return;
      }
    }

    _statusBanner = null;
    _phase = JoseAssistantPhase.connecting;
    notifyListeners();

    try {
      final effectiveSettings = _settings.copyWith(
        geminiApiKey: apiKey,
        userName: repository.medicalCard.seniorName,
      );
      await geminiLive.connect(
        settings: effectiveSettings,
        contextBriefing: _buildContextBriefing(),
      );
      await updateSettings(
        _settings.copyWith(totalSessions: _settings.totalSessions + 1),
      );
      if (initialCommand.isNotEmpty) {
        geminiLive.sendTextTurn(initialCommand);
      }
    } catch (e) {
      _statusBanner = 'Could not connect to Jose: $e';
      _phase = JoseAssistantPhase.standby;
      notifyListeners();
    }
  }

  Future<void> interruptJose() async {
    await audioIo.interruptPlayback();
    _commitDraftTranscripts();
    if (isLiveActive) {
      _phase = JoseAssistantPhase.listeningContinuous;
      notifyListeners();
    }
  }

  Future<void> stopLiveSession() async {
    _commitDraftTranscripts();
    await audioIo.stopCapture();
    await audioIo.interruptPlayback();
    await geminiLive.disconnect();
    _phase = JoseAssistantPhase.standby;
    notifyListeners();
  }

  Future<void> sendTextMessage(String text) async {
    await initialize();
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    _appendMessage(
      JoseConversationMessage(
        id: _uuid.v4(),
        sender: JoseMessageSender.user,
        text: trimmed,
        timestamp: DateTime.now(),
      ),
    );
    notifyListeners();

    if (!isLiveActive) {
      await startLiveSession(initialCommand: trimmed, requireMic: false);
    } else {
      geminiLive.sendTextTurn(trimmed);
    }
  }

  String _buildContextBriefing() {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final meds = repository.medicines;
    final medSummary = meds.isEmpty
        ? 'No medicines scheduled yet.'
        : meds
            .map((m) =>
                '- ${m.name} (${m.dosage}) at ${m.slotLabel} [${m.frequency}] — ${m.taken ? "TAKEN" : "DUE"}')
            .join('\n');
    final neighbours = repository.linkedNeighbours
        .map((n) => '- ${n.name} (${n.houseLabel}, ${n.distanceLabel}): ${n.phone}')
        .join('\n');
    final recentTurns = _messages
        .where((m) => m.sender != JoseMessageSender.systemTool)
        .toList()
        .reversed
        .take(6)
        .toList()
        .reversed
        .map((m) => '${m.sender.name}: ${m.text}')
        .join('\n');

    return '''
Today: $today
Senior Name: ${repository.medicalCard.seniorName} (Age ${repository.medicalCard.age}, Blood Group ${repository.medicalCard.bloodGroup})
App Locale: ${repository.localeCode}
Checked in today ("I'm Doing Good Today"): ${repository.checkedInToday}
Emergency Contact: ${repository.medicalCard.emergencyContactName} (${repository.medicalCard.emergencyContactPhone})
Linked Neighbours:
$neighbours
Scheduled Medicines:
$medSummary
Memory summary from prior chats: ${_memorySummary.isEmpty ? 'None yet' : _memorySummary}
Recent conversation turns:
${recentTurns.isEmpty ? 'Fresh conversation.' : recentTurns}
''';
  }

  Future<void> updateSettings(JoseSettings next) async {
    _settings = next;
    await storage.saveSettings(_settings);
    if (next.geminiApiKey.trim().isNotEmpty &&
        next.geminiApiKey.trim() != repository.geminiApiKey) {
      await repository.setGeminiApiKey(next.geminiApiKey.trim());
    }
    notifyListeners();
  }

  Future<void> recordSatisfactionRating(int stars) async {
    final count = _settings.totalSessions == 0 ? 1 : _settings.totalSessions;
    final prevAvg = _settings.satisfactionRatingAvg;
    final nextAvg = prevAvg == 0.0
        ? stars.toDouble()
        : ((prevAvg * (count - 1)) + stars) / count;
    await updateSettings(_settings.copyWith(satisfactionRatingAvg: nextAvg));
  }

  Future<void> clearConversationMemory() async {
    _messages = [];
    _memorySummary = '';
    await storage.clearConversationMemory();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    repository.removeListener(_onRepositoryChanged);
    audioIo.dispose();
    geminiLive.disconnect();
    super.dispose();
  }
}
