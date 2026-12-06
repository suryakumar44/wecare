import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/jose_models.dart';
import '../../domain/models/wecare_models.dart';
import '../repositories/ecosystem_repository.dart';
import 'jose_audio_io_service.dart';
import 'jose_gemini_live_service.dart';
import 'jose_storage_service.dart';
import 'jose_tool_executor.dart';
import 'jose_wake_word_service.dart';
import 'medical_report_ai_service.dart';
import 'weather_service.dart';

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
    JoseWakeWordService? wakeWordService,
    this.enablePlatformPermissions = true,
    this.enableLiveConnection = true,
    DateTime Function()? clock,
  })  : _wakeWordService = wakeWordService ??
            JoseWakeWordService(enablePlatformPlugins: enablePlatformPermissions),
        _clock = clock ?? DateTime.now {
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
  final JoseWakeWordService _wakeWordService;
  final bool enablePlatformPermissions;
  final bool enableLiveConnection;
  final DateTime Function() _clock;
  Timer? _expiryTimer;
  Timer? _goodbyeTimer;

  bool _handsFreeWakeEnabled = true;
  bool _openedViaWakeWord = false;
  bool _pendingGoodbyeShutdown = false;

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
  bool get handsFreeWakeEnabled => _handsFreeWakeEnabled;
  bool get isWakeWordStandbyActive => _wakeWordService.isStandbyEnabled;
  JoseWakeWordService get wakeWordService => _wakeWordService;

  String get customOverrideApiKey {
    final custom = _settings.geminiApiKey.trim();
    if (custom.isNotEmpty) return custom;
    return repository.geminiApiKey.trim();
  }

  bool get hasCustomOverrideApiKey => customOverrideApiKey.isNotEmpty;

  String get effectiveApiKey {
    final overrideKey = customOverrideApiKey;
    if (overrideKey.isNotEmpty) return overrideKey;
    return JoseConstants.resolvedDefaultGeminiApiKey;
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
    _syncLanguageFromRepository();
    _expiryTimer?.cancel();
    _expiryTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => pruneExpiredMessages(),
    );
    _initialized = true;
    _phase = JoseAssistantPhase.standby;
    _syncWakeWordStandbyState();
    notifyListeners();
  }

  Future<void> setHandsFreeWakeEnabled(bool enabled) async {
    _handsFreeWakeEnabled = enabled;
    if (!enabled) {
      await _wakeWordService.stopStandby();
    } else {
      _syncWakeWordStandbyState();
    }
    notifyListeners();
  }

  void _syncWakeWordStandbyState() {
    if (_disposed || !_initialized) return;
    final shouldListen =
        _handsFreeWakeEnabled &&
        !isLiveActive &&
        repository.authStage == AuthEntryStage.authenticated &&
        repository.activeRole == AppRole.senior &&
        repository.seniorSubRoute == SeniorSubRoute.home &&
        !repository.isSosAlarmRinging &&
        repository.ringingMedicineAlarm == null;

    if (shouldListen) {
      if (!_wakeWordService.isStandbyEnabled && enablePlatformPermissions) {
        unawaited(
          _wakeWordService.startStandby(
            language: _settings.language,
            onWakeDetected: handleWakeWordDetected,
            onStatusChanged: () {
              if (!_disposed) notifyListeners();
            },
            apiKey: effectiveApiKey,
          ),
        );
      }
    } else if (_wakeWordService.isStandbyEnabled) {
      unawaited(_wakeWordService.stopStandby());
    }
  }

  /// Called automatically when the wake-word engine hears "Hey Jose"
  /// (and also directly invocable in tests to simulate wake-word activation).
  Future<void> handleWakeWordDetected(String trailingCommand) async {
    if (_disposed || isLiveActive) return;
    _openedViaWakeWord = true;
    _pendingGoodbyeShutdown = false;

    final wasStandbyListening = _wakeWordService.isListening;
    await _wakeWordService.stopStandby();
    if (wasStandbyListening && enablePlatformPermissions && !kIsWeb) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }

    if (repository.activeRole == AppRole.senior &&
        repository.seniorSubRoute != SeniorSubRoute.joseAssistant) {
      repository.setSeniorSubRoute(SeniorSubRoute.joseAssistant);
    }

    await startLiveSession(
      initialCommand: trailingCommand.trim(),
      requireMic: true,
    );
  }

  Future<void> _returnToStandby({bool fromGoodbye = false}) async {
    _goodbyeTimer?.cancel();
    _goodbyeTimer = null;
    await stopLiveSession();
    if (fromGoodbye &&
        _openedViaWakeWord &&
        repository.activeRole == AppRole.senior &&
        repository.seniorSubRoute == SeniorSubRoute.joseAssistant) {
      repository.setSeniorSubRoute(SeniorSubRoute.home);
    }
    _openedViaWakeWord = false;
    _pendingGoodbyeShutdown = false;
    _syncWakeWordStandbyState();
    notifyListeners();
  }

  void _scheduleGoodbyeStandby({Duration delay = const Duration(seconds: 2)}) {
    _goodbyeTimer?.cancel();
    _goodbyeTimer = Timer(delay, () {
      if (!_disposed) {
        unawaited(_returnToStandby(fromGoodbye: true));
      }
    });
  }

  void _syncLanguageFromRepository() {
    final desired = JoseLanguage.fromCode(repository.localeCode);
    if (repository.localeCode != 'en' || _settings.language != JoseLanguage.auto) {
      if (_settings.language != desired) {
        _settings = _settings.copyWith(language: desired);
      }
    }
  }

  void pruneExpiredMessages({DateTime? now}) {
    if (_disposed) return;
    final filtered = storage.filterFreshTranscript(
      _messages,
      now: now ?? _clock(),
    );
    if (filtered.length != _messages.length) {
      _messages = filtered;
      storage.saveTranscript(_messages);
      notifyListeners();
    }
  }

  void _onRepositoryChanged() {
    if (_disposed) return;
    final seniorName = repository.medicalCard.seniorName;
    if (seniorName.isNotEmpty && _settings.userName != seniorName) {
      _settings = _settings.copyWith(userName: seniorName);
    }
    _syncLanguageFromRepository();
    _syncWakeWordStandbyState();
  }

  void _wireGeminiCallbacks() {
    geminiLive.onConnectionChanged = (state) {
      if (_disposed) return;
      if (state == LiveConnectionState.connecting) {
        _phase = JoseAssistantPhase.connecting;
      } else if (state == LiveConnectionState.disconnected && isLiveActive) {
        _phase = JoseAssistantPhase.standby;
        _syncWakeWordStandbyState();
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
        _statusBanner = 'Voice mic unavailable ($e); you can still type to Tom.';
        notifyListeners();
      }
    };

    geminiLive.onAudioOutput = (pcmBytes) async {
      if (_disposed) return;
      if (_phase != JoseAssistantPhase.joseSpeaking) {
        _phase = JoseAssistantPhase.joseSpeaking;
        notifyListeners();
      }
      await audioIo.enqueueOutputAudio(pcmBytes);
    };

    geminiLive.onInputTranscript = (chunk) {
      if (_disposed || audioIo.isEchoGuardActive) return;
      _liveInputCaption = '$_liveInputCaption$chunk'.trimLeft();
      if (GoodbyePhraseMatcher.matches(_liveInputCaption)) {
        _pendingGoodbyeShutdown = true;
      }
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
      audioIo.flushPlaybackBuffer();
      _commitDraftTranscripts();
      if (_pendingGoodbyeShutdown) {
        _scheduleGoodbyeStandby(delay: const Duration(milliseconds: 1400));
        notifyListeners();
        return;
      }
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
            _pendingGoodbyeShutdown = true;
            _scheduleGoodbyeStandby(delay: const Duration(milliseconds: 2400));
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
      case 'get_current_weather':
        if (result['status'] == 'ok') {
          final temp = (result['temperatureC'] as num?)?.round();
          return 'Checked weather: ${temp ?? '--'}°C in ${result['location'] ?? 'your area'}';
        }
        return 'Weather check unavailable';
      case 'get_care_routine':
        return result['status'] == 'ok'
            ? 'Loaded daily health recommendations'
            : 'No health routine uploaded yet';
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
    _messages = storage.filterFreshTranscript(
      [..._messages, msg],
      now: _clock(),
    );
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
          'Please add your Gemini API Key in Tom Settings to talk.';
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
    _pendingGoodbyeShutdown = false;
    final wasStandbyListening = _wakeWordService.isListening;
    await _wakeWordService.stopStandby();
    if (wasStandbyListening && enablePlatformPermissions && !kIsWeb) {
      await Future<void>.delayed(const Duration(milliseconds: 220));
    }
    _phase = JoseAssistantPhase.connecting;
    notifyListeners();

    try {
      await audioIo.initPlayer().catchError((_) {});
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
      } else if (_openedViaWakeWord) {
        geminiLive.sendTextTurn(
          'The user just said "Hey Tom" to start hands-free chat. Briefly greet them in one short warm sentence confirming you are listening.',
        );
      }
    } catch (e) {
      if (initialCommand.isNotEmpty &&
          _looksLikeWeatherQuestion(initialCommand)) {
        _phase = JoseAssistantPhase.standby;
        _syncWakeWordStandbyState();
        await _answerWeatherLocally();
        return;
      }
      _statusBanner = 'Could not connect to Tom: $e';
      _phase = JoseAssistantPhase.standby;
      _syncWakeWordStandbyState();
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
    _goodbyeTimer?.cancel();
    _goodbyeTimer = null;
    _commitDraftTranscripts();
    await audioIo.stopCapture();
    await audioIo.interruptPlayback(reinitPlayer: false);
    await geminiLive.disconnect();
    _phase = JoseAssistantPhase.standby;
    _syncWakeWordStandbyState();
    notifyListeners();
  }

  bool _looksLikeWeatherQuestion(String text) {
    final lower = text.toLowerCase();
    return const [
      'weather',
      'temperature',
      'forecast',
      'rain',
      'umbrella',
      'humid',
      'hot outside',
      'cold outside',
      'go for a walk',
      'step outside',
      'मौसम',
      'കാലാവസ്ഥ',
      'வானிலை',
    ].any(lower.contains);
  }

  Future<void> _answerWeatherLocally() async {
    final report =
        repository.currentWeather ??
        await repository.refreshWeather(requestPermission: true);
    if (report == null) {
      _appendMessage(
        JoseConversationMessage(
          id: _uuid.v4(),
          sender: JoseMessageSender.jose,
          text:
              repository.weatherNote ??
                  'I could not reach the weather service right now. Please check your internet and location settings.',
          timestamp: DateTime.now(),
        ),
      );
      notifyListeners();
      return;
    }

    _appendMessage(
      JoseConversationMessage(
        id: _uuid.v4(),
        sender: JoseMessageSender.systemTool,
        text:
            'Checked weather: ${report.temperatureRounded} in ${report.locationLabel}',
        timestamp: DateTime.now(),
        toolName: 'get_current_weather',
      ),
    );
    _appendMessage(
      JoseConversationMessage(
        id: _uuid.v4(),
        sender: JoseMessageSender.jose,
        text: WeatherService.formatJoseAssessment(report),
        timestamp: DateTime.now(),
      ),
    );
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

    // If live Gemini session isn't usable (offline/no API key/test mode),
    // still assess device-location weather directly for weather queries.
    if (!isLiveActive &&
        (effectiveApiKey.isEmpty || !enableLiveConnection) &&
        _looksLikeWeatherQuestion(trimmed)) {
      await _answerWeatherLocally();
      return;
    }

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

    final weather = repository.currentWeather;
    final weatherBrief = weather == null
        ? 'Live weather not fetched yet — call get_current_weather if asked about weather.'
        : WeatherService.formatJoseAssessment(weather);
    final routine = repository.elderCareRoutine;
    final routineBrief = routine == null
        ? 'No custom family medical report routine uploaded yet.'
        : 'From ${routine.reportTitle}: ${routine.clinicalSummary} | Workouts: ${routine.workouts.join("; ")} | Food: ${routine.foodGuidance.join("; ")} | Hydration: ${routine.hydrationGoal}';

    return '''
Today: $today
Senior Name: ${repository.medicalCard.seniorName} (Age ${repository.medicalCard.age}, Blood Group ${repository.medicalCard.bloodGroup})
App Locale: ${repository.localeCode}
Checked in today ("I'm Doing Good Today"): ${repository.checkedInToday}
Emergency Contact: ${repository.medicalCard.emergencyContactName} (${repository.medicalCard.emergencyContactPhone})
Current Local Weather Snapshot:
$weatherBrief
AI Health & Daily Routine (uploaded by family):
$routineBrief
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
    final trimmedNextKey = next.geminiApiKey.trim();
    final keyChanged = trimmedNextKey != _settings.geminiApiKey.trim();
    _settings = next.copyWith(geminiApiKey: trimmedNextKey);
    await storage.saveSettings(_settings);
    if (keyChanged ||
        (trimmedNextKey.isNotEmpty &&
            trimmedNextKey != repository.geminiApiKey)) {
      await repository.setGeminiApiKey(trimmedNextKey);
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

  /// Has Jose read ONLY the health recommendations aloud in the selected language
  /// (never reading file names, PDF titles, or report headers).
  Future<String?> readCareRoutineWithJose() async {
    await initialize();
    _syncLanguageFromRepository();
    final routine = repository.elderCareRoutine;
    if (routine == null) return null;

    final langCode = repository.localeCode;
    final langName = switch (langCode.toLowerCase()) {
      'hi' => 'Hindi (हिन्दी)',
      'ml' => 'Malayalam (മലയാളം)',
      'ta' => 'Tamil (தமிழ்)',
      _ => 'English',
    };

    if (effectiveApiKey.isNotEmpty && enableLiveConnection) {
      final prompt =
          'Read out my daily health recommendations in $langName using get_care_routine. Read ONLY the workout, food, water, and daily habit recommendations. Do NOT say any title or PDF file name.';
      await sendTextMessage(prompt);
      return null;
    }

    final translated = await MedicalReportAiService(
      enableNetworkCalls: enableLiveConnection,
    ).formatRecommendationsInLanguage(
      routine: routine,
      localeCode: langCode,
      overrideApiKey: effectiveApiKey,
    );

    _appendMessage(
      JoseConversationMessage(
        id: _uuid.v4(),
        sender: JoseMessageSender.systemTool,
        text: 'Loaded daily health recommendations',
        timestamp: _clock(),
        toolName: 'get_care_routine',
      ),
    );
    _appendMessage(
      JoseConversationMessage(
        id: _uuid.v4(),
        sender: JoseMessageSender.jose,
        text: translated,
        timestamp: _clock(),
      ),
    );
    notifyListeners();
    return translated;
  }

  @override
  void dispose() {
    _disposed = true;
    _expiryTimer?.cancel();
    _goodbyeTimer?.cancel();
    unawaited(_wakeWordService.dispose());
    repository.removeListener(_onRepositoryChanged);
    audioIo.dispose();
    geminiLive.disconnect();
    super.dispose();
  }
}
