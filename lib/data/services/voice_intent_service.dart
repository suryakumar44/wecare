import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:wecare/domain/models/wecare_models.dart';

enum VoiceAiProvider {
  gemini,
  groq,
  huggingFace,
}

extension VoiceAiProviderInfo on VoiceAiProvider {
  String get displayName {
    switch (this) {
      case VoiceAiProvider.gemini:
        return 'Gemini 2.5 Flash (Free Tier)';
      case VoiceAiProvider.groq:
        return 'Groq Llama 3.3 70B (Ultra-Fast Free)';
      case VoiceAiProvider.huggingFace:
        return 'Hugging Face Qwen 2.5 72B (Open Source)';
    }
  }

  String get shortLabel {
    switch (this) {
      case VoiceAiProvider.gemini:
        return 'Gemini 2.5';
      case VoiceAiProvider.groq:
        return 'Groq Llama 3.3';
      case VoiceAiProvider.huggingFace:
        return 'HF Qwen 2.5';
    }
  }
}

enum VoiceActionType {
  none,
  goHome,
  findButton,
  openMedicalCard,
  openScamShield,
  openUpiPractice,
  openSilverWisdom,
  openServices,
  readMedicineSchedule,
  markMorningMedicineTaken,
  markSpecificMedicineTaken,
  requestMedicineRefill,
  logWellnessGood,
  setMood,
  switchLanguage,
  switchMode,
  switchRole,
  requestPlumberConfirm,
  requestServiceConfirm,
  toggleRestingToday,
  toggleWisdomOffer,
  rsvpCommunityEvent,
  analyzeScamText,
  triggerSos,
  cancelSos,
  toggleSiren,
  confirmPending,
  cancelPending,
  callDaughter,
  callPrimaryNeighbour,
  callContact,
  whatsAppContact,
  sleepAssistant,
}

class WakeWordParseResult {
  const WakeWordParseResult({
    required this.detected,
    required this.commandText,
  });

  final bool detected;
  final String commandText;
}

class VoiceChatTurn {
  const VoiceChatTurn({
    required this.isUser,
    required this.text,
    this.usedGemini = false,
  });

  final bool isUser;
  final String text;
  final bool usedGemini;
}

class VoiceElderContext {
  const VoiceElderContext({
    this.seniorName = 'Narayanan',
    this.dueMedicinesCount = 1,
    this.nextMedicineName = 'Morning BP Tablet (Amlodipine)',
    this.medicinesSummary = '',
    this.neighboursSummary = '',
    this.partnersSummary = '',
    this.checkedInToday = false,
    this.restingToday = false,
    this.sosActive = false,
    this.localeCode = 'en',
    this.viewMode = SeniorViewMode.simple,
    this.hasPendingConfirmation = false,
    this.pendingConfirmationSummary,
  });

  final String seniorName;
  final int dueMedicinesCount;
  final String nextMedicineName;
  final String medicinesSummary;
  final String neighboursSummary;
  final String partnersSummary;
  final bool checkedInToday;
  final bool restingToday;
  final bool sosActive;
  final String localeCode;
  final SeniorViewMode viewMode;
  final bool hasPendingConfirmation;
  final String? pendingConfirmationSummary;
}

class VoiceIntentPlan {
  const VoiceIntentPlan({
    required this.actionType,
    required this.spokenReply,
    required this.requiresConfirmation,
    this.confirmLabel,
    this.targetLocaleCode,
    this.targetViewMode,
    this.targetName,
    this.payloadText,
    this.targetBool,
    this.replyLocaleCode,
    this.usedGemini = false,
  });

  final VoiceActionType actionType;
  final String spokenReply;
  final bool requiresConfirmation;
  final String? confirmLabel;
  final String? targetLocaleCode;
  final SeniorViewMode? targetViewMode;
  final String? targetName;
  final String? payloadText;
  final bool? targetBool;
  final String? replyLocaleCode;
  final bool usedGemini;
}

/// Hands-free Agentic AI Companion ("Jozz") intent & conversational router.
///
/// Supports wake-word activation ("Jozz" / "Hey Jozz"), continuous friend-like
/// conversation via Gemini Free Tier (`gemini-2.5-flash`) when an API key is
/// configured, and a warm deterministic offline companion covering every WeCare
/// feature, device contact calls, and medicine schedules at $0 cost.
class VoiceIntentService {
  VoiceIntentService({
    http.Client? httpClient,
    String? apiKey,
    VoiceAiProvider provider = VoiceAiProvider.gemini,
  })  : _httpClient = httpClient ?? http.Client(),
        _apiKey = apiKey ?? const String.fromEnvironment('GEMINI_API_KEY'),
        _provider = provider;

  final http.Client _httpClient;
  String _apiKey;
  VoiceAiProvider _provider;
  String? _lastAiError;
  final List<VoiceChatTurn> _history = <VoiceChatTurn>[];

  String get apiKey => _apiKey;
  VoiceAiProvider get provider => _provider;
  bool get hasGeminiKey => _apiKey.trim().isNotEmpty;
  bool get hasAiKey => _apiKey.trim().isNotEmpty;
  String? get lastAiError => _lastAiError;
  List<VoiceChatTurn> get history => List.unmodifiable(_history);

  static final RegExp _wakePrefixRegex = RegExp(
    r'^(?:(?:hey|hi|hello|ok|okay|yo|ഹേ|ഹലോ|नमस्ते|हे|ஹலோ|ஹே)\s+)?(?:tom|thomas|ടോം|ടോമ്|टॉम|டாம்)\b[\s,.:;!?-]*',
    caseSensitive: false,
    unicode: true,
  );

  static final RegExp _wakeAnywhereRegex = RegExp(
    r'(?:hey\s+tom|hi\s+tom|ok\s+tom|okay\s+tom|hello\s+tom|hey\s+thomas|\btom\b|ടോം|टॉम|டாம்)',
    caseSensitive: false,
    unicode: true,
  );

  /// Detects Malayalam, Tamil, or Hindi from Unicode script or common
  /// romanized phrases so replies match the user's spoken language.
  static String detectSpokenLocale(
    String transcript, {
    String fallback = 'en',
  }) {
    if (RegExp(r'[\u0D00-\u0D7F]').hasMatch(transcript)) return 'ml';
    if (RegExp(r'[\u0B80-\u0BFF]').hasMatch(transcript)) return 'ta';
    if (RegExp(r'[\u0900-\u097F]').hasMatch(transcript)) return 'hi';

    final lower = transcript.toLowerCase();
    if (RegExp(
      r'\b(sukhamano|sukham|marunnu|gulika|vilikku|vilikk|nanni|enthaanu|enthu|evideyaanu|evide|namaskaram|vellam|chaya|katha|thamasha)\b',
    ).hasMatch(lower)) {
      return 'ml';
    }
    if (RegExp(
      r'\b(vanakkam|eppadi|nandri|marundhu|maathirai|koopidu|sollu|enna|enge|thanni|saapadu|kadhai)\b',
    ).hasMatch(lower)) {
      return 'ta';
    }
    if (RegExp(
      r'\b(namaste|kaise|kaisi|dawa|dawai|goli|madad|batao|kahan|paani|chai|kahani|shukriya|dhanyawad|haan|nahi)\b',
    ).hasMatch(lower)) {
      return 'hi';
    }
    return fallback;
  }

  /// Returns text localized for EN / HI / ML / TA voice replies.
  static String tr(
    String localeCode, {
    required String en,
    required String hi,
    required String ml,
    required String ta,
  }) {
    switch (localeCode) {
      case 'hi':
        return hi;
      case 'ml':
        return ml;
      case 'ta':
        return ta;
      default:
        return en;
    }
  }

  /// Checks whether [transcript] invokes the "Jozz" / "Hey Jozz" wake word
  /// and extracts any trailing command spoken in the same breath.
  static WakeWordParseResult parseWakePhrase(String transcript) {
    final cleaned = transcript.trim();
    if (cleaned.isEmpty) {
      return const WakeWordParseResult(detected: false, commandText: '');
    }

    final prefixMatch = _wakePrefixRegex.firstMatch(cleaned);
    if (prefixMatch != null) {
      final remainder = cleaned.substring(prefixMatch.end).trim();
      return WakeWordParseResult(detected: true, commandText: remainder);
    }

    final anywhereMatch = _wakeAnywhereRegex.firstMatch(cleaned);
    if (anywhereMatch != null) {
      final before = cleaned.substring(0, anywhereMatch.start).trim();
      final after = cleaned.substring(anywhereMatch.end).trim();
      final combined = [before, after]
          .where((part) => part.isNotEmpty)
          .join(' ')
          .replaceFirst(RegExp(r'^[,.:;!?-\s]+'), '')
          .trim();
      return WakeWordParseResult(detected: true, commandText: combined);
    }

    return const WakeWordParseResult(detected: false, commandText: '');
  }

  /// Checks whether the user wants Jozz to return to standby wake-word mode.
  static bool isSleepCommand(String transcript) {
    final lower = transcript.toLowerCase().trim();
    return lower == 'bye' ||
        lower == 'goodbye' ||
        lower.contains('bye tom') ||
        lower.contains('goodbye tom') ||
        lower.contains('good night tom') ||
        lower.contains('go to sleep') ||
        lower.contains('stop listening') ||
        lower.contains('sleep mode') ||
        lower.contains("that's all") ||
        lower.contains('thats all') ||
        lower.contains('nothing else') ||
        lower.contains('ബൈ') ||
        lower.contains('നിർത്തൂ') ||
        lower.contains('बाय') ||
        lower.contains('अलविदा') ||
        lower.contains('ബോയ്') ||
        lower.contains('പോയി വരാം') ||
        lower.contains('பை') ||
        lower.contains('நிறுத்து');
  }

  static String buildWakeGreeting(
    String seniorName, {
    String localeCode = 'en',
  }) {
    final name = seniorName.trim().isEmpty ? 'friend' : seniorName.trim();
    return tr(
      localeCode,
      en: "Hi $name! I'm Tom, right here with you. Ask me to call someone, find any button, check medicines, or just talk!",
      hi: 'नमस्ते $name! मैं टॉम हूँ, आपके साथ। आप किसी को कॉल करने, कोई बटन खोजने, दवाई देखने या बात करने के लिए कह सकते हैं।',
      ml: 'നമസ്കാരം $name! ഞാൻ ടോം ആണ്. ആരെയെങ്കിലും വിളിക്കാനോ, ബട്ടൺ കണ്ടെത്താനോ, മരുന്നുകൾ അറിയാനോ സംസാരിക്കൂ!',
      ta: 'வணக்கம் $name! நான் டாம். யாரையாவது அழைக்க, பட்டனைக் கண்டுபிடிக்க, அல்லது மருந்துகளைப் பார்க்கச் சொல்லுங்கள்!',
    );
  }

  static String localizedConfirmReply(String localeCode) => tr(
        localeCode,
        en: 'Done! I have taken care of that right away for you.',
        hi: 'हो गया! मैंने आपका काम अभी पूरा कर दिया है।',
        ml: 'ശരി! ഞാൻ അത് ഉടൻ ചെയ്തുതന്നിട്ടുണ്ട്.',
        ta: 'சரி! அதை உடனே செய்துவிட்டேன்.',
      );

  static String localizedCancelReply(String localeCode) => tr(
        localeCode,
        en: 'No problem at all—I cancelled it. Nothing was sent.',
        hi: 'कोई बात नहीं, मैंने रद्द कर दिया। कुछ भी नहीं भेजा गया।',
        ml: 'കുഴപ്പമില്ല, ഞാൻ അത് റദ്ദാക്കി. ഒന്നും അയച്ചിട്ടില്ല.',
        ta: 'பரவாயில்லை, ரத்து செய்துவிட்டேன். எதுவும் அனுப்பப்படவில்லை.',
      );

  void setApiKey(String key) {
    _apiKey = key.trim();
    _lastAiError = null;
  }

  void setProvider(VoiceAiProvider provider) {
    _provider = provider;
    _lastAiError = null;
  }

  void clearHistory() {
    _history.clear();
  }

  /// Verifies live connectivity with the configured AI provider & free key.
  Future<String> testConnection() async {
    if (!hasAiKey) {
      return 'No API key entered yet — running in Built-in Offline Companion mode.';
    }
    try {
      final plan = await _queryRemoteAi(
        'Say hello in one warm sentence.',
        const VoiceElderContext(),
      );
      if (plan != null && plan.spokenReply.isNotEmpty) {
        return 'Connected to ${_provider.displayName}: "${plan.spokenReply}"';
      }
      return _lastAiError ?? 'Unexpected empty response from ${_provider.displayName}.';
    } catch (e) {
      return 'Connection failed: $e';
    }
  }

  void _recordTurn(bool isUser, String text, {bool usedGemini = false}) {
    _history.add(VoiceChatTurn(isUser: isUser, text: text, usedGemini: usedGemini));
    if (_history.length > 12) {
      _history.removeRange(0, _history.length - 12);
    }
  }

  Future<VoiceIntentPlan> resolveIntent(
    String transcript, {
    VoiceElderContext context = const VoiceElderContext(),
  }) async {
    final cleaned = transcript.trim();
    final lang = detectSpokenLocale(cleaned, fallback: context.localeCode);
    final effectiveContext = lang == context.localeCode
        ? context
        : VoiceElderContext(
            seniorName: context.seniorName,
            dueMedicinesCount: context.dueMedicinesCount,
            nextMedicineName: context.nextMedicineName,
            medicinesSummary: context.medicinesSummary,
            neighboursSummary: context.neighboursSummary,
            partnersSummary: context.partnersSummary,
            checkedInToday: context.checkedInToday,
            restingToday: context.restingToday,
            sosActive: context.sosActive,
            localeCode: lang,
            viewMode: context.viewMode,
            hasPendingConfirmation: context.hasPendingConfirmation,
            pendingConfirmationSummary: context.pendingConfirmationSummary,
          );

    if (cleaned.isEmpty) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.none,
        spokenReply: tr(
          lang,
          en: 'Hi ${effectiveContext.seniorName}! I am right here with you. Just talk naturally—ask me to call someone, find any button, check your medicine schedule, book help, or chat.',
          hi: 'नमस्ते ${effectiveContext.seniorName}! मैं आपके साथ हूँ। किसी को कॉल करने, कोई बटन खोजने, दवाई पूछने या मदद मंगाने के लिए बस बोलिए।',
          ml: 'നമസ്കാരം ${effectiveContext.seniorName}! ഞാൻ ഇവിടെയുണ്ട്. ആരെയെങ്കിലും വിളിക്കാനോ, ബട്ടൺ കണ്ടെത്താനോ, മരുന്ന് അറിയാനോ സംസാരിക്കൂ.',
          ta: 'வணக்கம் ${effectiveContext.seniorName}! நான் இங்கே இருக்கிறேன். யாரையாவது அழைக்க, பட்டனைக் கண்டுபிடிக்க, அல்லது மருந்துகளைக் கேட்கப் பேசுங்கள்.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    _recordTurn(true, cleaned);

    // Handle verbal Yes/No confirmation immediately when an action is waiting.
    if (effectiveContext.hasPendingConfirmation) {
      final verbalDecision = _checkPendingVerbalConfirmation(cleaned, lang);
      if (verbalDecision != null) {
        _recordTurn(false, verbalDecision.spokenReply);
        return VoiceIntentPlan(
          actionType: verbalDecision.actionType,
          spokenReply: verbalDecision.spokenReply,
          requiresConfirmation: verbalDecision.requiresConfirmation,
          replyLocaleCode: lang,
        );
      }
    }

    // Immediate local safety & sleep shortcuts for zero-latency reliability.
    if (effectiveContext.sosActive && _looksLikeCancelSos(cleaned)) {
      final plan = VoiceIntentPlan(
        actionType: VoiceActionType.cancelSos,
        spokenReply: tr(
          lang,
          en: 'I am so glad you are safe. Cancelling the emergency alert right now.',
          hi: 'यह जानकर अच्छा लगा कि आप सुरक्षित हैं। मैं अभी आपातकालीन अलर्ट रद्द कर रहा हूँ।',
          ml: 'നിങ്ങൾ സുരക്ഷിതനാണെന്ന് അറിഞ്ഞതിൽ സന്തോഷം. അടിയന്തര അലർട്ട് ഇപ്പോൾ റദ്ദാക്കുന്നു.',
          ta: 'நீங்கள் பாதுகாப்பாக இருப்பது மகிழ்ச்சி. அவசர எச்சரிக்கையை இப்போது ரத்து செய்கிறேன்.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
      _recordTurn(false, plan.spokenReply);
      return plan;
    }

    if (isSleepCommand(cleaned)) {
      final plan = VoiceIntentPlan(
        actionType: VoiceActionType.sleepAssistant,
        spokenReply: tr(
          lang,
          en: 'Anytime, ${effectiveContext.seniorName}! Just say "Hey Tom" whenever you need me.',
          hi: 'कभी भी याद कीजिए, ${effectiveContext.seniorName}! जरूरत हो तो बस "हे टॉम" कहिए।',
          ml: 'എപ്പോൾ വേണമെങ്കിലും വിളിക്കൂ ${effectiveContext.seniorName}! ആവശ്യമുള്ളപ്പോൾ "ഹേയ് ടോം" എന്ന് പറയൂ.',
          ta: 'எப்போது வேண்டுமானாலும் கூப்பிடுங்கள் ${effectiveContext.seniorName}! தேவைப்பட்டால் "ஹே டாம்" என்று சொல்லுங்கள்.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
      _recordTurn(false, plan.spokenReply);
      return plan;
    }

    if (hasAiKey) {
      try {
        final remote = await _queryRemoteAi(cleaned, effectiveContext);
        if (remote != null) {
          _lastAiError = null;
          _recordTurn(false, remote.spokenReply, usedGemini: true);
          return VoiceIntentPlan(
            actionType: remote.actionType,
            spokenReply: remote.spokenReply,
            requiresConfirmation: remote.requiresConfirmation,
            confirmLabel: remote.confirmLabel,
            targetLocaleCode: remote.targetLocaleCode,
            targetViewMode: remote.targetViewMode,
            targetName: remote.targetName,
            payloadText: remote.payloadText,
            targetBool: remote.targetBool,
            replyLocaleCode: remote.targetLocaleCode ?? lang,
            usedGemini: true,
          );
        }
      } catch (e) {
        _lastAiError = e.toString();
      }
    }

    final offline = resolveOffline(cleaned, context: effectiveContext);
    _recordTurn(false, offline.spokenReply);
    return VoiceIntentPlan(
      actionType: offline.actionType,
      spokenReply: offline.spokenReply,
      requiresConfirmation: offline.requiresConfirmation,
      confirmLabel: offline.confirmLabel,
      targetLocaleCode: offline.targetLocaleCode,
      targetViewMode: offline.targetViewMode,
      targetName: offline.targetName,
      payloadText: offline.payloadText,
      targetBool: offline.targetBool,
      replyLocaleCode: offline.replyLocaleCode ?? offline.targetLocaleCode ?? lang,
      usedGemini: offline.usedGemini,
    );
  }

  bool _looksLikeCancelSos(String transcript) {
    final lower = transcript.toLowerCase();
    return lower.contains('i am safe') ||
        lower.contains("i'm safe") ||
        lower.contains('im safe') ||
        lower.contains('cancel sos') ||
        lower.contains('cancel alert') ||
        lower.contains('cancel emergency') ||
        lower.contains('false alarm') ||
        lower.contains('stop sos') ||
        lower.contains('mark safe') ||
        lower.contains('मैं ठीक हूँ') ||
        lower.contains('സുരക്ഷിതനാണ്') ||
        lower.contains('ഞാൻ സേഫ്') ||
        lower.contains('நான் நலமாக');
  }

  VoiceIntentPlan? _checkPendingVerbalConfirmation(
    String transcript,
    String localeCode,
  ) {
    final lower = transcript.toLowerCase();
    if (lower.contains('yes') ||
        lower.contains('yeah') ||
        lower.contains('sure') ||
        lower.contains('okay') ||
        lower.contains('ok') ||
        lower.contains('send') ||
        lower.contains('book') ||
        lower.contains('confirm') ||
        lower.contains('go ahead') ||
        lower.contains('please do') ||
        lower.contains('haan') ||
        lower.contains('हाँ') ||
        lower.contains('जी') ||
        lower.contains('sheri') ||
        lower.contains('ശരി') ||
        lower.contains('അതെ') ||
        lower.contains('ആയിക്കോട്ടെ') ||
        lower.contains('aam') ||
        lower.contains('ஆம்') ||
        lower.contains('சரி')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.confirmPending,
        spokenReply: localizedConfirmReply(localeCode),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('no') ||
        lower.contains('cancel') ||
        lower.contains('stop') ||
        lower.contains('wait') ||
        lower.contains('leave it') ||
        lower.contains('nahi') ||
        lower.contains('नहीं') ||
        lower.contains('venda') ||
        lower.contains('വേണ്ട') ||
        lower.contains('வேண்டாம்')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.cancelPending,
        spokenReply: localizedCancelReply(localeCode),
        requiresConfirmation: false,
      );
    }
    return null;
  }

  String? _extractCallTarget(String transcript) {
    final englishMatch = RegExp(
      r'(?:call|phone|dial|ring)\s+(?:to\s+)?(?:my\s+)?([\p{L}\p{N}\s.+_-]+)$',
      caseSensitive: false,
      unicode: true,
    ).firstMatch(transcript);
    if (englishMatch != null) {
      var target = (englishMatch.group(1) ?? '').trim();
      target = target
          .replaceAll(
            RegExp(r'\b(please|now|right now|for me|on phone)\b',
                caseSensitive: false),
            '',
          )
          .replaceAll(RegExp(r'[?.!]+$'), '')
          .trim();
      if (target.isNotEmpty) return target;
    }

    // Also match regional suffixes like "രാജേഷിനെ വിളിക്കൂ", "मीरा को कॉल करो", "ராஜேஷுக்கு போன்"
    final prefixMatch = RegExp(
      r'^([\p{L}\p{N}\s.+_-]+?)\s+(?:को\s+)?(?:कॉल|फोन|मिलाओ|വിളിക്കൂ|കോൾ|ഫോൺ|അழை|போன்|கால்)',
      caseSensitive: false,
      unicode: true,
    ).firstMatch(transcript.trim());
    if (prefixMatch != null) {
      var target = (prefixMatch.group(1) ?? '').trim();
      target = target
          .replaceAll(RegExp(r'(?:നെ|യെ|ിനെ|ക്ക്|ന്|को|க்கு)$'), '')
          .trim();
      if (target.isNotEmpty) return target;
    }
    return null;
  }

  String? _extractWhatsAppTarget(String transcript) {
    final match = RegExp(
      r'(?:whatsapp|message|text)\s+(?:to\s+)?(?:my\s+)?([\p{L}\p{N}\s.+_-]+)$',
      caseSensitive: false,
      unicode: true,
    ).firstMatch(transcript);
    if (match == null) return null;
    var target = (match.group(1) ?? '').trim();
    target = target
        .replaceAll(RegExp(r'\b(please|now|on whatsapp)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'[?.!]+$'), '')
        .trim();
    return target.isEmpty ? null : target;
  }

  VoiceIntentPlan? _matchFindButtonIntent(String lower, String lang) {
    final asksLocate = lower.contains('where is') ||
        lower.contains('find ') ||
        lower.contains('show me ') ||
        lower.contains('locate ') ||
        lower.contains('point to') ||
        lower.contains('highlight ') ||
        lower.contains('which button') ||
        lower.contains('button') ||
        lower.contains('कहाँ') ||
        lower.contains('बटन') ||
        lower.contains('दिखाओ') ||
        lower.contains('എവിടെ') ||
        lower.contains('ബട്ടൺ') ||
        lower.contains('കാണിക്കൂ') ||
        lower.contains('எங்கே') ||
        lower.contains('பட்டன்') ||
        lower.contains('காட்டு');
    if (!asksLocate) return null;

    if (lower.contains('sos') ||
        lower.contains('emergency') ||
        lower.contains('red button') ||
        lower.contains('അടിയന്തര') ||
        lower.contains('आपातकालीन') ||
        lower.contains('அவசர')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.findButton,
        targetName: 'sos_button',
        spokenReply: tr(
          lang,
          en: 'I highlighted the red NEED HELP NOW emergency button right at the top of your home screen. Tap it anytime for urgent help.',
          hi: 'मैंने होम स्क्रीन के सबसे ऊपर लाल SOS मदद बटन को हाइलाइट कर दिया है।',
          ml: 'ഹോം സ്ക്രീനിന്റെ മുകളിലുള്ള ചുവന്ന NEED HELP NOW ബട്ടൺ ഞാൻ ഹൈലൈറ്റ് ചെയ്തിട്ടുണ്ട്.',
          ta: 'முகப்புத் திரையின் மேலே உள்ள சிவப்பு அவசர SOS பட்டனைக் காட்டியுள்ளேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('medicine') ||
        lower.contains('pill') ||
        lower.contains('tablet') ||
        lower.contains('മരുന്ന്') ||
        lower.contains('दवा') ||
        lower.contains('மருந்து')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.findButton,
        targetName: 'take_medicine_button',
        spokenReply: tr(
          lang,
          en: 'I highlighted your "I Took This" medicine button right here on your home screen.',
          hi: 'मैंने होम स्क्रीन पर "मैंने दवाई ली" बटन हाइलाइट कर दिया है।',
          ml: 'നിങ്ങളുടെ മരുന്ന് എടുത്തു എന്ന ബട്ടൺ ഞാൻ ഇവിടെ കാണിച്ചിട്ടുണ്ട്.',
          ta: 'மருந்து எடுத்தேன் பட்டனை இங்கே காட்டியுள்ளேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('meera') ||
        lower.contains('daughter') ||
        lower.contains('call button') ||
        lower.contains('മീര') ||
        lower.contains('मीरा') ||
        lower.contains('மீரா')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.findButton,
        targetName: 'call_meera_button',
        spokenReply: tr(
          lang,
          en: 'I highlighted the Call Daughter Meera button right below your medicine card.',
          hi: 'मैंने दवाई कार्ड के नीचे "बेटी मीरा को कॉल करें" बटन हाइलाइट कर दिया है।',
          ml: 'മരുന്ന് കാർഡിന് താഴെയുള്ള മകൾ മീരയെ വിളിക്കാനുള്ള ബട്ടൺ ഞാൻ ഹൈലൈറ്റ് ചെയ്തിട്ടുണ്ട്.',
          ta: 'மருந்து அட்டைக்குக் கீழே மகள் மீராவை அழைக்கும் பட்டனைக் காட்டியுள்ளேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('good') ||
        lower.contains('check in') ||
        lower.contains('check-in') ||
        lower.contains('morning') ||
        lower.contains('സുഖമാണ്') ||
        lower.contains('ठीक हूँ') ||
        lower.contains('நலமாக')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.findButton,
        targetName: 'check_in_button',
        spokenReply: tr(
          lang,
          en: 'I highlighted the "I am Doing Good Today" daily check-in button at the bottom of the cards.',
          hi: 'मैंने "आज मैं ठीक हूँ" चेक-इन बटन को हाइलाइट कर दिया है।',
          ml: '"ഇന്ന് എനിക്ക് സുഖമാണ്" എന്ന ബട്ടൺ ഞാൻ ഇവിടെ ഹൈലൈറ്റ് ചെയ്തിട്ടുണ്ട്.',
          ta: '"இன்று நான் நலமாக இருக்கிறேன்" பட்டனை இங்கே காட்டியுள்ளேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('large text') ||
        lower.contains('big text') ||
        lower.contains('font') ||
        lower.contains('അക്ഷരം') ||
        lower.contains('टेक्स्ट') ||
        lower.contains('எழுத்து')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.findButton,
        targetName: 'extra_large_text_chip',
        spokenReply: tr(
          lang,
          en: 'I highlighted the Extra-Large Text button for you. Tap it anytime to make words bigger.',
          hi: 'मैंने बड़ा टेक्स्ट बटन हाइलाइट कर दिया है। अक्षर बड़े करने के लिए इसे दबाएँ।',
          ml: 'അക്ഷരങ്ങൾ വലുതാക്കാനുള്ള Extra-Large Text ബട്ടൺ ഞാൻ ഇവിടെ കാണിച്ചിട്ടുണ്ട്.',
          ta: 'பெரிய எழுத்து பட்டனைக் காட்டியுள்ளேன். எழுத்துகளைப் பெரிதாக்க இதைத் தட்டவும்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('view') ||
        lower.contains('mode') ||
        lower.contains('simple') ||
        lower.contains('intermediate') ||
        lower.contains('മോഡ്') ||
        lower.contains('व्यू')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.findButton,
        targetName: 'view_mode_button',
        spokenReply: tr(
          lang,
          en: 'I highlighted the View Mode button in the top header so you can switch between Simple and Guided modes.',
          hi: 'मैंने ऊपर हेडर में व्यू मोड बटन हाइलाइट कर दिया है।',
          ml: 'മുകളിലുള്ള View Mode ബട്ടൺ ഞാൻ ഹൈലൈറ്റ് ചെയ്തിട്ടുണ്ട്.',
          ta: 'மேலே உள்ள View Mode பட்டனைக் காட்டியுள்ளேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('language') ||
        lower.contains('ഭാഷ') ||
        lower.contains('भाषा') ||
        lower.contains('மொழி')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.findButton,
        targetName: 'language_switch_pill',
        spokenReply: tr(
          lang,
          en: 'I highlighted the Language Switch buttons (EN, Hindi, Malayalam, Tamil) at the top of the screen.',
          hi: 'मैंने सबसे ऊपर भाषा बदलने के बटन हाइलाइट कर दिए हैं।',
          ml: 'മുകളിലുള്ള ഭാഷാ മാറ്റ ബട്ടണുകൾ (EN, ഹിന്ദി, മലയാളം, തമിഴ്) ഞാൻ കാണിച്ചിട്ടുണ്ട്.',
          ta: 'மேலே உள்ள மொழி மாற்றும் பட்டன்களைக் காட்டியுள்ளேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('account') ||
        lower.contains('profile') ||
        lower.contains('qr') ||
        lower.contains('അക്കൗണ്ട്')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.findButton,
        targetName: 'account_profile_button',
        spokenReply: tr(
          lang,
          en: 'I highlighted the Account and Family QR profile icon at the top right corner.',
          hi: 'मैंने ऊपर दाईं ओर अकाउंट और QR प्रोफ़ाइल बटन हाइलाइट कर दिया है।',
          ml: 'മുകളിൽ വലതുവശത്തുള്ള അക്കൗണ്ട്, QR പ്രൊഫൈൽ ബട്ടൺ ഞാൻ കാണിച്ചിട്ടുണ്ട്.',
          ta: 'மேல் வலதுபுறத்தில் உள்ள கணக்கு மற்றும் QR பட்டனைக் காட்டியுள்ளேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('scam') || lower.contains('upi') || lower.contains('തട്ടിപ്പ്')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.openScamShield,
        spokenReply: tr(
          lang,
          en: 'I opened Safe Digital Helper where you can check suspicious messages and practice UPI safely.',
          hi: 'मैंने सेफ डिजिटल हेल्पर खोल दिया है जहाँ आप स्कैम चेक और सुरक्षित UPI अभ्यास कर सकते हैं।',
          ml: 'തട്ടിപ്പുകൾ പരിശോധിക്കാനും സുരക്ഷിത UPI പരിശീലിക്കാനുമായി Safe Digital Helper തുറന്നിട്ടുണ്ട്.',
          ta: 'மோசடி சரிபார்ப்பு மற்றும் பாதுகாப்பான UPI பயிற்சிக்கு Safe Digital Helper திறந்துள்ளேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('read aloud') || lower.contains('speaker') || lower.contains('വായിച്ചു')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.findButton,
        targetName: 'read_aloud_button',
        spokenReply: tr(
          lang,
          en: 'I highlighted the Read Aloud button near the bottom of your home card.',
          hi: 'मैंने "पढ़कर सुनाएँ" बटन हाइलाइट कर दिया है।',
          ml: 'വായിച്ചു കേൾപ്പിക്കാനുള്ള Read Aloud ബട്ടൺ ഞാൻ ഹൈലൈറ്റ് ചെയ്തിട്ടുണ്ട്.',
          ta: 'உரக்கப் படிக்கும் Read Aloud பட்டனைக் காட்டியுள்ளேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    return VoiceIntentPlan(
      actionType: VoiceActionType.findButton,
      targetName: 'sos_button',
      spokenReply: tr(
        lang,
        en: 'I brought you to the main buttons on your Home screen and highlighted the top emergency button. Ask for Medicine, Call Meera, Check In, Language, or View Mode anytime.',
        hi: 'मैं आपको मुख्य होम स्क्रीन पर ले आया हूँ। आप दवाई, मीरा को कॉल, चेक-इन, या भाषा बटन पूछ सकते हैं।',
        ml: 'ഞാൻ പ്രധാന ഹോം സ്ക്രീനിൽ എത്തി. മരുന്ന്, മീരയെ വിളിക്കുക, ഭാഷ, അല്ലെങ്കിൽ SOS ബട്ടൺ എന്ന് ചോദിക്കൂ.',
        ta: 'முகப்புத் திரைக்கு வந்துள்ளேன். மருந்து, மீராவை அழை, மொழி அல்லது SOS பட்டனைக் கேளுங்கள்.',
      ),
      requiresConfirmation: false,
    );
  }

  /// Deterministic, warm offline intent routing for zero-latency reliability & tests.
  VoiceIntentPlan resolveOffline(
    String transcript, {
    VoiceElderContext context = const VoiceElderContext(),
  }) {
    final lower = transcript.toLowerCase().trim();
    final lang = detectSpokenLocale(transcript, fallback: context.localeCode);

    // 0. Sleep / Farewell & SOS safety controls
    if (isSleepCommand(lower)) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.sleepAssistant,
        spokenReply: tr(
          lang,
          en: 'Take care, ${context.seniorName}! Say "Hey Tom" anytime you want to talk.',
          hi: 'अपना ध्यान रखिए, ${context.seniorName}! जब भी बात करनी हो "हे टॉम" कहिए।',
          ml: 'ശ്രദ്ധിക്കൂ ${context.seniorName}! എപ്പോൾ വേണമെങ്കിലും "ഹേയ് ടോം" എന്ന് പറയൂ.',
          ta: 'கவனமாக இருங்கள் ${context.seniorName}! பேச வேண்டும் என்றால் "ஹே டாம்" என்று சொல்லுங்கள்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (_looksLikeCancelSos(lower)) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.cancelSos,
        spokenReply: tr(
          lang,
          en: 'Okay, I am cancelling the SOS alert and marking you safe right now.',
          hi: 'ठीक है, मैं अभी SOS अलर्ट रद्द करके आपको सुरक्षित चिह्नित कर रहा हूँ।',
          ml: 'ശരി, ഞാൻ ഇപ്പോൾ SOS അലർട്ട് റദ്ദാക്കി നിങ്ങളെ സുരക്ഷിതനായി അടയാളപ്പെടുത്തുന്നു.',
          ta: 'சரி, இப்போது SOS எச்சரிக்கையை ரத்து செய்கிறேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    // 0b. Locate & highlight specific UI buttons
    final findButtonPlan = _matchFindButtonIntent(lower, lang);
    if (findButtonPlan != null) {
      return findButtonPlan;
    }

    if (lower.contains('mute siren') || lower.contains('silence siren')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.toggleSiren,
        targetBool: true,
        spokenReply: 'I have muted the siren for you.',
        requiresConfirmation: false,
      );
    }

    if (lower.contains('unmute siren')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.toggleSiren,
        targetBool: false,
        spokenReply: 'I turned the siren sound back on.',
        requiresConfirmation: false,
      );
    }

    // 1. Emergency / Fall
    if ((lower.contains('help') &&
            (lower.contains('fell') || lower.contains('fall'))) ||
        lower.contains('emergency') ||
        lower.contains('sos') ||
        lower.contains('chest pain') ||
        lower.contains('dizzy') ||
        lower.contains('ambulance') ||
        lower.contains('വീണു') ||
        lower.contains('നെഞ്ചുവേദന') ||
        lower.contains('തലകറക്ക') ||
        lower.contains('ആംബുലൻസ്') ||
        lower.contains('അടിയന്തര') ||
        lower.contains('गिर गया') ||
        lower.contains('गिर गई') ||
        lower.contains('चक्कर') ||
        lower.contains('बचाओ') ||
        lower.contains('आपातकाल') ||
        lower.contains('एम्बुलेंस') ||
        lower.contains('விழுந்து') ||
        lower.contains('தலைசுற்ற') ||
        lower.contains('ஆம்புலன்ஸ்') ||
        lower.contains('அவசர')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.triggerSos,
        spokenReply: tr(
          lang,
          en: 'Stay calm, I am right here. Starting your 3-second emergency alert now—say I am safe or tap the green button if you do not need help.',
          hi: 'शांत रहिए, मैं आपके साथ हूँ। मैं अभी 3 सेकंड का आपातकालीन अलर्ट शुरू कर रहा हूँ—मदद न चाहिए तो हरा बटन दबाएँ या बोलें कि मैं ठीक हूँ।',
          ml: 'ഭയപ്പെടേണ്ട, ഞാൻ ഒപ്പമുണ്ട്. 3 സെക്കൻഡ് അടിയന്തര അലർട്ട് ഇപ്പോൾ തുടങ്ങുന്നു—സഹായം വേണ്ടെങ്കിൽ പച്ച ബട്ടൺ അമർത്തൂ.',
          ta: 'பதறாதீர்கள், நான் இங்கே இருக்கிறேன். 3 வினாடி அவசர எச்சரிக்கையை இப்போது தொடங்குகிறேன்—உதவி வேண்டாம் என்றால் பச்சை பட்டனைத் தட்டவும்.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    // 2. Plumbing / Leak / Repair -> 1-step confirm
    if (lower.contains('plumber') ||
        lower.contains('tap') ||
        lower.contains('leak') ||
        lower.contains('pipe') ||
        lower.contains('electrician') ||
        lower.contains('repair') ||
        lower.contains('പ്ലംബർ') ||
        lower.contains('പൈപ്പ്') ||
        lower.contains('ടാപ്പ്') ||
        lower.contains('ഇലക്ട്രീഷ്യൻ') ||
        lower.contains('प्लंबर') ||
        lower.contains('नल') ||
        lower.contains('बिजली') ||
        lower.contains('பிளம்பர்') ||
        lower.contains('குழாய்')) {
      final isElectrician = lower.contains('electrician') ||
          lower.contains('ഇലക്ട്രീഷ്യൻ') ||
          lower.contains('बिजली');
      return VoiceIntentPlan(
        actionType: VoiceActionType.requestPlumberConfirm,
        targetName: isElectrician ? 'electrician' : 'plumber',
        spokenReply: tr(
          lang,
          en: 'Oh, a leaking tap is frustrating! I have our RWA-Verified Plumber ready for ₹150 fixed fee, and Meera can pay from Bengaluru. Should I send him now? Just say yes or tap confirm.',
          hi: 'हमारे RWA-सत्यापित प्लंबर ₹150 तय शुल्क पर तैयार हैं और मीरा भुगतान कर सकती हैं। क्या मैं उन्हें अभी भेज दूँ? हाँ कहिए या पुष्टि कीजिए।',
          ml: 'നമ്മുടെ RWA അംഗീകൃത പ്ലംബർ ₹150 നിശ്ചിത നിരക്കിൽ തയ്യാറാണ്, മീരയ്ക്ക് പേയ്‌മെന്റ് നടത്താം. ഇപ്പോൾ അയക്കട്ടെ? ശരി എന്ന് പറയൂ.',
          ta: 'RWA அங்கீகரிக்கப்பட்ட பிளம்பர் ₹150 நிலையான கட்டணத்தில் தயாராக உள்ளார், மீரா பணம் செலுத்தலாம். இப்போது அனுப்பட்டா? சரி என்று சொல்லுங்கள்.',
        ),
        requiresConfirmation: true,
        confirmLabel: tr(
          lang,
          en: 'Yes, Send Plumber',
          hi: 'हाँ, प्लंबर भेजें',
          ml: 'അതെ, പ്ലംബറെ അയക്കൂ',
          ta: 'ஆம், பிளம்பரை அனுப்பு',
        ),
        replyLocaleCode: lang,
      );
    }

    // 2b. Other trusted services (Groceries / Tiffin / Auto / Pharmacy)
    if (lower.contains('grocer') ||
        lower.contains('tiffin') ||
        lower.contains('meal') ||
        lower.contains('auto') ||
        lower.contains('cab') ||
        lower.contains('ride') ||
        lower.contains('പലചരക്ക്') ||
        lower.contains('സാധനങ്ങ') ||
        lower.contains('ഓട്ടോ') ||
        lower.contains('രാഷൻ') ||
        lower.contains('राशन') ||
        lower.contains('ऑटो') ||
        lower.contains('மளிகை') ||
        lower.contains('ஆட்டோ')) {
      final isAuto = lower.contains('auto') ||
          lower.contains('cab') ||
          lower.contains('ride') ||
          lower.contains('ഓട്ടോ') ||
          lower.contains('ऑटो') ||
          lower.contains('ஆட்டோ');
      final serviceTarget = isAuto ? 'auto' : 'groceries';
      return VoiceIntentPlan(
        actionType: VoiceActionType.requestServiceConfirm,
        targetName: serviceTarget,
        spokenReply: isAuto
            ? tr(
                lang,
                en: 'Sure, ${context.seniorName}! I can book Colony Auto Stand (Ramesh) at meter rate with zero booking fee. Should I send the request?',
                hi: 'ज़रूर ${context.seniorName}! मैं कॉलोनी ऑटो स्टैंड (रमेश) को मीटर दर पर बुक कर सकता हूँ। क्या अभी भेज दूँ?',
                ml: 'തീർച്ചയായും ${context.seniorName}! മീറ്റർ നിരക്കിൽ കോളനി ഓട്ടോ (രമേശ്) ബുക്ക് ചെയ്യട്ടെ?',
                ta: 'நிச்சயமாக ${context.seniorName}! காலனி ஆட்டோ (ரமேஷ்) மீட்டர் கட்டணத்தில் பதிவு செய்யட்டுமா?',
              )
            : tr(
                lang,
                en: 'I can request Green Park Kirana and Tiffin (₹90 fixed drop, Meera can pay). Would you like me to book it now?',
                hi: 'मैं ग्रीन पार्क किराना और टिफिन मंगा सकता हूँ। क्या अभी ऑर्डर कर दूँ?',
                ml: 'ഗ്രീൻ പാർക്ക് പലചരക്കും ടിഫിനും ഓർഡർ ചെയ്യട്ടെ? മീരയ്ക്ക് പേ ചെയ്യാം.',
                ta: 'கிரீன் பார்க் மளிகை மற்றும் டிபன் ஆர்டர் செய்யட்டுமா?',
              ),
        requiresConfirmation: true,
        confirmLabel:
            isAuto ? 'Yes, Book Auto' : 'Yes, Book Groceries & Tiffin',
        replyLocaleCode: lang,
      );
    }

    // 3. Medicine Refill
    if (lower.contains('refill') ||
        lower.contains('order medicine') ||
        lower.contains('order pill') ||
        lower.contains('finished my tablets') ||
        lower.contains('മരുന്ന് തീർന്ന') ||
        lower.contains('മരുന്ന് ഓർഡർ') ||
        lower.contains('दवा खत्म') ||
        lower.contains('दवाई मंगा') ||
        lower.contains('மருந்து தீர்ந்து') ||
        lower.contains('மருந்து ஆர்டர்')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.requestMedicineRefill,
        targetName: transcript,
        spokenReply: tr(
          lang,
          en: 'Got it, ${context.seniorName}. I am sending a refill request to Sree Krishna Pharmacy for your medicine right now.',
          hi: 'ठीक है ${context.seniorName}। मैं श्री कृष्ण फार्मेसी को आपकी दवाई रिफिल के लिए भेज रहा हूँ।',
          ml: 'ശരി ${context.seniorName}, മരുന്ന് വീണ്ടും എത്തിക്കാൻ ശ്രീകൃഷ്ണ ഫാർമസിയിലേക്ക് അഭ്യർത്ഥന അയക്കുന്നു.',
          ta: 'சரி ${context.seniorName}, மருந்து மறு நிரப்பல் கோரிக்கையை ஸ்ரீ கிருஷ்ணா மருந்தகத்திற்கு அனுப்புகிறேன்.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    // 4. Morning or specific medicine taken -> Direct action
    if ((lower.contains('took') ||
            lower.contains('taken') ||
            lower.contains('finished') ||
            lower.contains('had') ||
            lower.contains('mark') ||
            lower.contains('കഴിച്ചു') ||
            lower.contains('എടുത്തു') ||
            lower.contains('കുടിച്ചു') ||
            lower.contains('kazhichu') ||
            lower.contains('eduthu') ||
            lower.contains('ली') ||
            lower.contains('लिया') ||
            lower.contains('खाई') ||
            lower.contains('खा लिया') ||
            lower.contains('எடுத்தேன்') ||
            lower.contains('சாப்பிட்டேன்') ||
            lower.contains('போட்டுட்டேன்')) &&
        (lower.contains('medicine') ||
            lower.contains('pill') ||
            lower.contains('tablet') ||
            lower.contains('vitamin') ||
            lower.contains('amlodipine') ||
            lower.contains('metformin') ||
            lower.contains('sugar') ||
            lower.contains('bp') ||
            lower.contains('calcium') ||
            lower.contains('മരുന്ന') ||
            lower.contains('ഗുളിക') ||
            lower.contains('ടാബ്') ||
            lower.contains('marunn') ||
            lower.contains('gulika') ||
            lower.contains('दवा') ||
            lower.contains('गोली') ||
            lower.contains('dawa') ||
            lower.contains('மருந்த') ||
            lower.contains('மாத்திரை') ||
            lower.contains('marundhu'))) {
      final isMorning =
          (lower.contains('morning') || lower.contains('രാവിലെ') || lower.contains('सुबह') || lower.contains('காலை')) &&
              !lower.contains('vitamin') &&
              !lower.contains('evening');
      final isGeneric = !lower.contains('vitamin') &&
          !lower.contains('evening') &&
          !lower.contains('sugar') &&
          !lower.contains('metformin') &&
          !lower.contains('calcium') &&
          !lower.contains('lunch') &&
          !lower.contains('dinner');
      if (isMorning || isGeneric) {
        return VoiceIntentPlan(
          actionType: VoiceActionType.markMorningMedicineTaken,
          spokenReply: tr(
            lang,
            en: 'That is great, ${context.seniorName}! I marked your ${context.nextMedicineName} as taken and updated Meera so she knows you are doing well.',
            hi: 'बहुत अच्छा ${context.seniorName}! मैंने आपकी ${context.nextMedicineName} ली हुई दर्ज कर मीरा को सूचित कर दिया है।',
            ml: 'വളരെ നല്ലത് ${context.seniorName}! നിങ്ങളുടെ ${context.nextMedicineName} എടുത്തതായി രേഖപ്പെടുത്തി മീരയെ അറിയിച്ചിട്ടുണ്ട്.',
            ta: 'மிக நல்லது ${context.seniorName}! உங்கள் ${context.nextMedicineName} எடுத்ததாகப் பதிவு செய்து மீராவுக்குத் தெரிவித்தேன்.',
          ),
          requiresConfirmation: false,
          replyLocaleCode: lang,
        );
      }
      return VoiceIntentPlan(
        actionType: VoiceActionType.markSpecificMedicineTaken,
        targetName: transcript,
        spokenReply: tr(
          lang,
          en: 'Well done, ${context.seniorName}! I updated your medicine schedule and notified Meera.',
          hi: 'शाबाश ${context.seniorName}! मैंने आपका दवा शेड्यूल अपडेट कर दिया और मीरा को बता दिया।',
          ml: 'മിടുക്കൻ ${context.seniorName}! നിങ്ങളുടെ മരുന്ന് പട്ടിക അപ്‌ഡേറ്റ് ചെയ്ത് മീരയെ അറിയിച്ചു.',
          ta: 'அருமை ${context.seniorName}! மருந்து அட்டவணையைப் புதுப்பித்து மீராவுக்குத் தெரிவித்தேன்.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    // 5. Medicine schedule readout vs Medical Card
    if (lower.contains('schedule') ||
        lower.contains('what medicine') ||
        lower.contains('which medicine') ||
        lower.contains('what pill') ||
        lower.contains('which pill') ||
        lower.contains('next medicine') ||
        lower.contains('medicine list') ||
        lower.contains('മരുന്ന') ||
        lower.contains('ഗുളിക') ||
        lower.contains('marunn') ||
        lower.contains('दवा') ||
        lower.contains('दवाई') ||
        lower.contains('गोली') ||
        lower.contains('மருந்த') ||
        lower.contains('மாத்திரை')) {
      final summary = context.medicinesSummary.isNotEmpty
          ? context.medicinesSummary
          : '${context.dueMedicinesCount} medicines left today (${context.nextMedicineName}).';
      return VoiceIntentPlan(
        actionType: VoiceActionType.readMedicineSchedule,
        spokenReply: tr(
          lang,
          en: 'Here is your medicine schedule, ${context.seniorName}: $summary',
          hi: 'यहाँ आपकी दवाई का समय है ${context.seniorName}: $summary',
          ml: 'നിങ്ങളുടെ മരുന്ന് വിവരങ്ങൾ ഇതാ ${context.seniorName}: $summary',
          ta: 'உங்கள் மருந்து அட்டவணை இதோ ${context.seniorName}: $summary',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    if (lower.contains('did i take') ||
        lower.contains('have i taken') ||
        lower.contains('medicine') ||
        lower.contains('pill') ||
        lower.contains('tablet')) {
      final msg = context.dueMedicinesCount == 0
          ? tr(
              lang,
              en: 'Yes! All your scheduled medicines are done for today, ${context.seniorName}. I opened your medicine screen so you can see.',
              hi: 'हाँ ${context.seniorName}, आज की सभी दवाइयाँ पूरी हो चुकी हैं। मैंने आपका दवा स्क्रीन खोल दिया है।',
              ml: 'അതെ ${context.seniorName}, ഇന്നത്തെ എല്ലാ മരുന്നുകളും എടുത്തുകഴിഞ്ഞു. ഞാൻ മരുന്ന് പേജ് തുറന്നിട്ടുണ്ട്.',
              ta: 'ஆம் ${context.seniorName}, இன்றைய அனைத்து மருந்துகளும் முடிந்துவிட்டன.',
            )
          : tr(
              lang,
              en: 'You still have ${context.dueMedicinesCount} medicine due today, starting with ${context.nextMedicineName}. Let me open your Medicines screen.',
              hi: 'आज अभी ${context.dueMedicinesCount} दवाई बाकी है (${context.nextMedicineName})। मैंने दवा स्क्रीन खोल दिया है।',
              ml: 'ഇന്ന് ഇനി ${context.dueMedicinesCount} മരുന്ന് ബാക്കിയുണ്ട് (${context.nextMedicineName}). ഞാൻ മരുന്ന് പേജ് തുറക്കാം.',
              ta: 'இன்று இன்னும் ${context.dueMedicinesCount} மருந்து உள்ளது (${context.nextMedicineName}).',
            );
      return VoiceIntentPlan(
        actionType: VoiceActionType.openMedicalCard,
        spokenReply: msg,
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    if (lower.contains('medical card') ||
        lower.contains('blood group') ||
        lower.contains('allergy') ||
        lower.contains('allergies') ||
        lower.contains('മെഡിക്കൽ') ||
        lower.contains('ബ്ലഡ്') ||
        lower.contains('അലർജി')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.openMedicalCard,
        spokenReply: tr(
          lang,
          en: 'Here is your Medical Card with your blood group, allergies, and medicines.',
          hi: 'यहाँ आपका मेडिकल कार्ड है जिसमें ब्लड ग्रुप, एलर्जी और दवाइयाँ हैं।',
          ml: 'നിങ്ങളുടെ ബ്ലഡ് ഗ്രൂപ്പ്, അലർജി, മരുന്നുകൾ എന്നിവയടങ്ങിയ മെഡിക്കൽ കാർഡ് ഇതാ.',
          ta: 'உங்கள் இரத்த வகை, ஒவ்வாமை மற்றும் மருந்துகள் கொண்ட மருத்துவ அட்டை இதோ.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    // 6. Calling contacts (WeCare contacts + Family + Neighbours + Android phone contacts)
    final isScamReport = lower.contains('digital arrest') ||
        lower.contains('cbi') ||
        lower.contains('aadhaar') ||
        lower.contains('scam') ||
        lower.contains('fraud') ||
        lower.contains('kyc');
    final asksToCall = !isScamReport &&
        (RegExp(r'\b(call|phone|dial|ring)\b').hasMatch(lower) ||
            lower.contains('വിളിക്ക') ||
            lower.contains('കോൾ') ||
            lower.contains('ഫോൺ') ||
            lower.contains('कॉल') ||
            lower.contains('फोन') ||
            lower.contains('मिलाओ') ||
            lower.contains('அழை') ||
            lower.contains('போன்') ||
            lower.contains('கால்'));
    if (asksToCall) {
      if (lower.contains('daughter') ||
          lower.contains('meera') ||
          lower.contains('മീര') ||
          lower.contains('മകൾ') ||
          lower.contains('मीरा') ||
          lower.contains('बेटी') ||
          lower.contains('மீரா') ||
          lower.contains('மகள்')) {
        return VoiceIntentPlan(
          actionType: VoiceActionType.callDaughter,
          spokenReply: tr(
            lang,
            en: 'Calling your daughter Meera right now.',
            hi: 'मैं अभी आपकी बेटी मीरा को कॉल कर रहा हूँ।',
            ml: 'നിങ്ങളുടെ മകൾ മീരയെ ഇപ്പോൾ വിളിക്കുന്നു.',
            ta: 'உங்கள் மகள் மீராவை இப்போது அழைக்கிறேன்.',
          ),
          requiresConfirmation: false,
        );
      }
      if (lower.contains('neighbour') ||
          lower.contains('neighbor') ||
          lower.contains('rajesh') ||
          lower.contains('രാജേഷ') ||
          lower.contains('അയൽക്കാര') ||
          lower.contains('राजेश') ||
          lower.contains('पड़ोसी') ||
          lower.contains('ராஜேஷ')) {
        return VoiceIntentPlan(
          actionType: VoiceActionType.callPrimaryNeighbour,
          spokenReply: tr(
            lang,
            en: 'Calling your neighbour Rajesh next door right now.',
            hi: 'मैं अभी आपके पड़ोसी राजेश को कॉल कर रहा हूँ।',
            ml: 'അയൽക്കാരൻ രാജേഷിനെ ഇപ്പോൾ വിളിക്കുന്നു.',
            ta: 'அண்டை வீட்டுக்காரர் ராஜேஷை இப்போது அழைக்கிறேன்.',
          ),
          requiresConfirmation: false,
        );
      }
      final target = _extractCallTarget(transcript) ??
          _extractCallTarget(lower);
      if (target != null) {
        return VoiceIntentPlan(
          actionType: VoiceActionType.callContact,
          targetName: target,
          spokenReply: tr(
            lang,
            en: 'Looking up $target in your contacts to place the call.',
            hi: 'मैं अभी आपके संपर्कों में $target को खोजकर कॉल कर रहा हूँ।',
            ml: '$target നെ വിളിക്കാനായി കോൺടാക്റ്റുകളിൽ തിരയുന്നു.',
            ta: '$target அவர்களை அழைக்க தொடர்புகளில் தேடுகிறேன்.',
          ),
          requiresConfirmation: false,
        );
      }
      return VoiceIntentPlan(
        actionType: VoiceActionType.openServices,
        spokenReply: tr(
          lang,
          en: 'Tell me the person name to call—for example, Call Meera, Call Rajesh, Call Karthik, or Call 108.',
          hi: 'कृपया बताइए किसे कॉल करना है—जैसे मीरा, राजेश या 108 को कॉल करें।',
          ml: 'ആരെയാണ് വിളിക്കേണ്ടതെന്ന് പറയൂ—ഉദാഹരണത്തിന് മീരയെ വിളിക്കൂ അല്ലെങ്കിൽ രാജേഷിനെ വിളിക്കൂ.',
          ta: 'யாரை அழைக்க வேண்டும் என்று சொல்லுங்கள்—உதாரணமாக மீராவை அழை அல்லது ராஜேஷை அழை.',
        ),
        requiresConfirmation: false,
      );
    }

    // 6b. WhatsApp message
    if (lower.contains('whatsapp') ||
        lower.contains('send message') ||
        lower.contains('text ')) {
      final target = _extractWhatsAppTarget(transcript) ?? 'meera';
      return VoiceIntentPlan(
        actionType: VoiceActionType.whatsAppContact,
        targetName: target,
        spokenReply: tr(
          lang,
          en: 'Opening WhatsApp for $target right now.',
          hi: 'अभी $target के लिए WhatsApp खोल रहा हूँ।',
          ml: '$target നായി ഇപ്പോൾ WhatsApp തുറക്കുന്നു.',
          ta: '$target க்காக இப்போது WhatsApp திறக்கிறேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    // 7. Wellness check-in & mood
    if (lower.contains('doing good') ||
        lower.contains("i'm good") ||
        lower.contains('im good') ||
        lower.contains('i am good') ||
        lower.contains('i am fine') ||
        lower.contains("i'm fine") ||
        lower.contains('check in') ||
        lower.contains('tell my daughter') ||
        lower.contains('സുഖമാണ്') ||
        lower.contains('ठीक हूँ') ||
        lower.contains('நலமாக')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.logWellnessGood,
        spokenReply: tr(
          lang,
          en: 'Wonderful to hear, ${context.seniorName}! I logged your morning check-in and notified Meera.',
          hi: 'यह सुनकर बहुत अच्छा लगा ${context.seniorName}! मैंने आपकी सुबह की हाज़िरी दर्ज कर मीरा को बता दिया है।',
          ml: 'വളരെ സന്തോഷം ${context.seniorName}! നിങ്ങൾ സുഖമാണെന്ന് ഞാൻ രേഖപ്പെടുത്തി മീരയെ അറിയിച്ചിട്ടുണ്ട്.',
          ta: 'மகிழ்ச்சி ${context.seniorName}! இன்றைய நலப் பதிவை சேமித்து மீராவுக்கு தெரிவித்துவிட்டேன்.',
        ),
        requiresConfirmation: false,
      );
    }

    if (lower.contains('feeling happy') || lower.contains('i am happy')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.setMood,
        targetName: 'happy',
        spokenReply:
            'That warms my heart, ${context.seniorName}! I saved your happy mood for today.',
        requiresConfirmation: false,
      );
    }

    // 8. Language switching
    if (lower.contains('malayalam') || lower.contains('മലയാളം')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.switchLanguage,
        targetLocaleCode: 'ml',
        spokenReply: 'ശരി, മലയാളത്തിലേക്ക് മാറുന്നു. ഇനി എന്നോട് മലയാളത്തിൽ സംസാരിക്കാം.',
        requiresConfirmation: false,
      );
    }
    if (lower.contains('hindi') || lower.contains('हिंदी')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.switchLanguage,
        targetLocaleCode: 'hi',
        spokenReply: 'ठीक है, मैं भाषा हिंदी में बदल रहा हूँ।',
        requiresConfirmation: false,
      );
    }
    if (lower.contains('tamil') || lower.contains('தமிழ்')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.switchLanguage,
        targetLocaleCode: 'ta',
        spokenReply: 'சரி, இப்போது தமிழ் மொழிக்கு மாற்றுகிறேன்.',
        requiresConfirmation: false,
      );
    }
    if (lower.contains('english')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.switchLanguage,
        targetLocaleCode: 'en',
        spokenReply: 'Sure! Switching the app back to English now.',
        requiresConfirmation: false,
      );
    }

    // 9. Mode switching
    if (lower.contains('simpler') ||
        lower.contains('simple mode') ||
        lower.contains('big buttons') ||
        lower.contains('easy view')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.switchMode,
        targetViewMode: SeniorViewMode.simple,
        spokenReply:
            'Should I switch to Simple Mode with 4 giant easy buttons? Say yes to switch.',
        requiresConfirmation: true,
        confirmLabel: 'Yes, Switch to Simple Mode',
      );
    }
    if (lower.contains('intermediate') ||
        lower.contains('full view') ||
        lower.contains('all cards') ||
        lower.contains('guided mode')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.switchMode,
        targetViewMode: SeniorViewMode.intermediate,
        spokenReply:
            'Should I switch to Guided Visual Mode so you see all 4 care cards? Say yes to confirm.',
        requiresConfirmation: true,
        confirmLabel: 'Yes, Switch View',
      );
    }

    // 10. Scam Shield & UPI Sandbox
    if (lower.contains('upi') ||
        lower.contains('practice payment') ||
        lower.contains('digital payment')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.openUpiPractice,
        spokenReply:
            'Opening the risk-free zero-rupee UPI Practice Sandbox for you, ${context.seniorName}.',
        requiresConfirmation: false,
      );
    }

    if (lower.contains('digital arrest') ||
        lower.contains('kyc') ||
        lower.contains('electricity cut') ||
        lower.contains('power disconnected') ||
        lower.contains('bank blocked') ||
        lower.contains('otp') ||
        lower.contains('cbi') ||
        lower.contains('lottery') ||
        lower.contains('bit.ly') ||
        (lower.contains('someone called') || lower.contains('got an sms') || lower.contains('got a message')) &&
            (lower.contains('scam') ||
                lower.contains('fraud') ||
                lower.contains('money') ||
                lower.contains('pin') ||
                lower.contains('link'))) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.analyzeScamText,
        payloadText: transcript,
        spokenReply:
            'Let me check that carefully in Scam Shield for you right now.',
        requiresConfirmation: false,
      );
    }

    if (lower.contains('scam') ||
        lower.contains('fraud') ||
        lower.contains('suspicious') ||
        lower.contains('safe digital')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.openScamShield,
        spokenReply:
            'Do not worry, let us check it together. I opened Scam Shield—just read the message or tell me what the caller said.',
        requiresConfirmation: false,
      );
    }

    // 11. Silver Wisdom, Resting Today & Community Events
    if (lower.contains('resting today') ||
        lower.contains('take rest') ||
        lower.contains('pause sharing') ||
        lower.contains('want to rest')) {
      final turnOff = lower.contains('off') ||
          lower.contains('resume') ||
          lower.contains('stop resting');
      return VoiceIntentPlan(
        actionType: VoiceActionType.toggleRestingToday,
        targetBool: !turnOff,
        spokenReply: turnOff
            ? 'Welcome back, ${context.seniorName}! I turned off Resting Today so your community offers are active again.'
            : 'Of course, ${context.seniorName}. Take all the rest you need—I turned on Resting Today so nobody will disturb you.',
        requiresConfirmation: false,
      );
    }

    if (lower.contains('tea circle') ||
        lower.contains('laughter') ||
        lower.contains('eye checkup') ||
        lower.contains('join event') ||
        lower.contains('rsvp')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.rsvpCommunityEvent,
        targetName: transcript,
        spokenReply:
            'Lovely! I updated your community event RSVP and opened Silver Wisdom for you.',
        requiresConfirmation: false,
      );
    }

    if (lower.contains('lonely') ||
        lower.contains('alone') ||
        lower.contains('sad') ||
        lower.contains('wisdom') ||
        lower.contains('community') ||
        lower.contains('volunteer') ||
        lower.contains('tutor') ||
        lower.contains('recipe') ||
        lower.contains('stories') ||
        lower.contains('woodworking')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.openSilverWisdom,
        spokenReply:
            'I am always here to talk with you, ${context.seniorName}. Would you like to share a quick recipe or story on Silver Wisdom, or have a young volunteer call you? I opened Silver Wisdom for you.',
        requiresConfirmation: false,
      );
    }

    // 12. Services & Home Navigation
    if (lower.contains('service') ||
        lower.contains('neighbour') ||
        lower.contains('neighbor')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.openServices,
        spokenReply:
            'Opening Neighbours and Verified Services—you can call anyone just by asking me.',
        requiresConfirmation: false,
      );
    }

    if (lower.contains('go home') ||
        lower.contains('back home') ||
        lower.contains('home screen') ||
        lower.contains('main screen')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.goHome,
        spokenReply: 'Taking you back to your home screen, ${context.seniorName}.',
        requiresConfirmation: false,
      );
    }

    if (lower.contains('family dashboard') ||
        lower.contains('child view') ||
        lower.contains('meera view')) {
      return const VoiceIntentPlan(
        actionType: VoiceActionType.switchRole,
        targetName: 'child',
        spokenReply: 'Switching to the Family Care dashboard.',
        requiresConfirmation: false,
      );
    }

    // 13. Warm conversational friend mode (EN / ML / TA / HI) & Open-Ended Brain
    if (lower.contains('how are you') ||
        lower.contains('how r u') ||
        lower.contains('doing today') ||
        lower.contains('സുഖമാണോ') ||
        lower.contains('സുഖം തന്നെയോ') ||
        lower.contains('എന്തൊക്കെയുണ്ട') ||
        lower.contains('sukhamano') ||
        lower.contains('कैसे हो') ||
        lower.contains('कैसी हो') ||
        lower.contains('क्या हाल') ||
        lower.contains('எப்படி இருக்கீ') ||
        lower.contains('நலமா') ||
        lower.contains('eppadi')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.none,
        spokenReply: tr(
          lang,
          en: 'I am doing great, ${context.seniorName}, especially now that we are talking! How are you feeling today—did you rest well and have your tea?',
          hi: 'मैं बहुत अच्छा हूँ ${context.seniorName}, आपसे बात करके और अच्छा लगा! आज आप कैसा महसूस कर रहे हैं—क्या आपने चाय पी ली?',
          ml: 'എനിക്ക് വളരെ സുഖമാണ് ${context.seniorName}! നിങ്ങളോട് സംസാരിക്കാൻ കഴിഞ്ഞതിൽ സന്തോഷം. ഇന്ന് നിങ്ങൾക്ക് സുഖമാണോ, ചായ കുടിച്ചോ?',
          ta: 'நான் நலமாக இருக்கிறேன் ${context.seniorName}! உங்களுடன் பேசுவதில் மகிழ்ச்சி. இன்று நீங்கள் எப்படி இருக்கிறீர்கள்?',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    if (lower.contains('who are you') ||
        lower.contains('your name') ||
        lower.contains('what can you do') ||
        lower.contains('നീ ആരാ') ||
        lower.contains('എന്തൊക്കെ ചെയ്യ') ||
        lower.contains('आप कौन') ||
        lower.contains('तुम कौन') ||
        lower.contains('क्या कर सक') ||
        lower.contains('நீ யார்') ||
        lower.contains('என்ன செய்ய')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.none,
        spokenReply: tr(
          lang,
          en: 'I am Tom, your WeCare friend! Ask me to call anyone, find any button on screen, read or mark medicines, book a plumber or auto, check scam messages, or talk with me anytime.',
          hi: 'मैं टॉम हूँ, आपका WeCare साथी! आप मुझसे किसी को भी कॉल करने, कोई बटन खोजने, दवाई देखने, प्लंबर बुलाने या यूँ ही बात करने के लिए कह सकते हैं।',
          ml: 'ഞാൻ ടോം ആണ്, നിങ്ങളുടെ WeCare കൂട്ടുകാരൻ! ആരെയെങ്കിലും വിളിക്കാനോ, ബട്ടൺ കാണിക്കാനോ, മരുന്ന് നോക്കാനോ, തട്ടിപ്പ് സന്ദേശം പരിശോധിക്കാനോ എന്നോട് പറയാം.',
          ta: 'நான் டாம், உங்கள் WeCare நண்பன்! யாரையாவது அழைக்க, பட்டனைக் காட்ட, மருந்து பார்க்க, அல்லது உங்களுடன் பேச என்னைப் பயன்படுத்தலாம்.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    if (lower.contains('joke') ||
        lower.contains('make me laugh') ||
        lower.contains('തമാശ') ||
        lower.contains('ചിരി') ||
        lower.contains('thamasha') ||
        lower.contains('चुटकुला') ||
        lower.contains('जोक') ||
        lower.contains('हंसा') ||
        lower.contains('ஜோக்') ||
        lower.contains('நகைச்சுவை')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.none,
        spokenReply: tr(
          lang,
          en: 'Here is a gentle one for you, ${context.seniorName}: Why did the coffee file a police report? Because it got mugged! Ask me for another joke or story anytime.',
          hi: 'आपके लिए एक हल्का चुटकुला ${context.seniorName}: डॉक्टर ने पूछा नींद कैसे आएगी? मरीज़ बोला, बस फोन चार्जिंग पर रख दीजिए, अपने आप सुकून आ जाएगा!',
          ml: '${context.seniorName}, ഒരു ചെറിയ തമാശ കേൾക്കൂ: കപ്പിനോട് സ്പൂൺ ചോദിച്ചു നീ എന്താ ചൂടായിരിക്കുന്നേ? കപ്പ് പറഞ്ഞു—നിന്നെ പോലെ എന്നും കറങ്ങിയാൽ ആർക്കായാലും ചൂടാകും!',
          ta: '${context.seniorName}, ஒரு சின்ன நகைச்சுவை: காபி கப் ஏன் சிரித்தது? ஏனென்றால் சர்க்கரை அதனுடன் இனிப்பாகப் பேசியதாம்!',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    if (lower.contains('story') ||
        lower.contains('tell me something') ||
        lower.contains('കഥ') ||
        lower.contains('katha') ||
        lower.contains('कहानी') ||
        lower.contains('कथा') ||
        lower.contains('கதை') ||
        lower.contains('kadhai')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.none,
        spokenReply: tr(
          lang,
          en: 'Once an old gardener planted mango saplings every morning. Asked why, he smiled: I ate mangoes planted by people before me—this is my thank you to tomorrow.',
          hi: 'एक बुज़ुर्ग माली हर सुबह आम के पौधे लगाते थे। पूछने पर वे मुस्कुराए और बोले, मैंने पिछली पीढ़ी के लगाए आम खाए हैं, यह कल की पीढ़ी के लिए मेरा धन्यवाद है।',
          ml: 'ഒരു വൃദ്ധനായ തോട്ടക്കാരൻ എന്നും രാവിലെ മാവിൻതൈകൾ നടുമായിരുന്നു. കാരണം ചോദിച്ചപ്പോൾ അദ്ദേഹം ചിരിച്ചുകൊണ്ട് പറഞ്ഞു: മുൻതലമുറ നട്ട മാങ്ങകൾ ഞാൻ കഴിച്ചു, ഇത് നാളേയ്ക്കുള്ള എന്റെ നന്ദിയാണ്.',
          ta: 'ஒரு முதிய தோட்டக்காரர் தினமும் மாமரக் கன்றுகள் நட்டார். காரணம் கேட்டபோது, முன்னோர் நட்ட மாம்பழங்களை நான் சாப்பிட்டேன், இது நாளைக்கான என் நன்றி என்றார்.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    if (lower.contains('time') ||
        lower.contains('what day') ||
        lower.contains('today') && lower.contains('date') ||
        lower.contains('സമയം') ||
        lower.contains('മണി') ||
        lower.contains('ദിവസം') ||
        lower.contains('समय') ||
        lower.contains('बजे') ||
        lower.contains('दिन') ||
        lower.contains('நேரம்') ||
        lower.contains('மணி')) {
      final now = DateTime.now();
      final hour12 = now.hour == 0 ? 12 : (now.hour > 12 ? now.hour - 12 : now.hour);
      final min = now.minute.toString().padLeft(2, '0');
      final period = now.hour >= 12 ? 'PM' : 'AM';
      return VoiceIntentPlan(
        actionType: VoiceActionType.none,
        spokenReply: tr(
          lang,
          en: 'Right now it is $hour12:$min $period, ${context.seniorName}.',
          hi: '${context.seniorName}, अभी समय $hour12:$min $period है।',
          ml: '${context.seniorName}, ഇപ്പോൾ സമയം $hour12:$min $period ആണ്.',
          ta: '${context.seniorName}, இப்போது நேரம் $hour12:$min $period.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    if (lower.contains('thank') ||
        lower.contains('നന്ദി') ||
        lower.contains('nanni') ||
        lower.contains('धन्यवाद') ||
        lower.contains('शुक्रिया') ||
        lower.contains('shukriya') ||
        lower.contains('நன்றி') ||
        lower.contains('nandri')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.none,
        spokenReply: tr(
          lang,
          en: 'You are always welcome, ${context.seniorName}! I am right here whenever you need a hand or a chat.',
          hi: 'आपका हमेशा स्वागत है ${context.seniorName}! जब भी मदद या बात करनी हो मैं यहीं हूँ।',
          ml: 'സന്തോഷം ${context.seniorName}! സഹായത്തിനോ സംസാരിക്കാനോ ഞാൻ എപ്പോഴും ഇവിടെയുണ്ട്.',
          ta: 'எப்போதும் வரவேற்கிறேன் ${context.seniorName}! உதவிக்கோ பேசுவதற்கோ நான் இங்கே இருக்கிறேன்.',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    if (lower == 'hi' ||
        lower == 'hello' ||
        lower == 'hey' ||
        lower.contains('good morning') ||
        lower.contains('good afternoon') ||
        lower.contains('good evening') ||
        lower.contains('namaste') ||
        lower.contains('നമസ്കാരം') ||
        lower.contains('സുപ്രഭാതം') ||
        lower.contains('ഹലോ') ||
        lower.contains('namaskaram') ||
        lower.contains('नमस्ते') ||
        lower.contains('सुप्रभात') ||
        lower.contains('வணக்கம்') ||
        lower.contains('vanakkam')) {
      return VoiceIntentPlan(
        actionType: VoiceActionType.none,
        spokenReply: tr(
          lang,
          en: 'Hi ${context.seniorName}! So nice to hear your voice. How is your day going so far?',
          hi: 'नमस्ते ${context.seniorName}! आपकी आवाज़ सुनकर बहुत अच्छा लगा। आपका दिन कैसा चल रहा है?',
          ml: 'നമസ്കാരം ${context.seniorName}! നിങ്ങളുടെ ശബ്ദം കേട്ടതിൽ വലിയ സന്തോഷം. ഇന്ന് എങ്ങനെയുണ്ട്?',
          ta: 'வணக்கம் ${context.seniorName}! உங்கள் குரலைக் கேட்டதில் மகிழ்ச்சி. இன்று நாள் எப்படி போகிறது?',
        ),
        requiresConfirmation: false,
        replyLocaleCode: lang,
      );
    }

    // Topic-aware open-ended conversation answer for anything else in EN/ML/TA/HI
    return VoiceIntentPlan(
      actionType: VoiceActionType.none,
      spokenReply: _buildOpenConversationReply(transcript, lower, context, lang),
      requiresConfirmation: false,
      replyLocaleCode: lang,
    );
  }

  String _buildOpenConversationReply(
    String transcript,
    String lower,
    VoiceElderContext context,
    String lang,
  ) {
    final name = context.seniorName;

    // Tea / Food / Water / Hunger
    if (lower.contains('tea') ||
        lower.contains('coffee') ||
        lower.contains('water') ||
        lower.contains('hungry') ||
        lower.contains('food') ||
        lower.contains('eat') ||
        lower.contains('breakfast') ||
        lower.contains('lunch') ||
        lower.contains('dinner') ||
        lower.contains('ചായ') ||
        lower.contains('കാപ്പി') ||
        lower.contains('വെള്ളം') ||
        lower.contains('വിശപ്പ്') ||
        lower.contains('വിശക്കു') ||
        lower.contains('ഭക്ഷണം') ||
        lower.contains('ചോറ്') ||
        lower.contains('चाय') ||
        lower.contains('कॉफी') ||
        lower.contains('पानी') ||
        lower.contains('भूख') ||
        lower.contains('खाना') ||
        lower.contains('டீ') ||
        lower.contains('காபி') ||
        lower.contains('தண்ணீர்') ||
        lower.contains('பசி') ||
        lower.contains('சாப்பாடு')) {
      return tr(
        lang,
        en: 'Remember to drink a warm glass of water and eat something light on time, $name. Would you like me to order fresh tiffin or groceries from Green Park Kirana?',
        hi: 'समय पर थोड़ा गरम पानी और हल्का भोजन जरूर लें $name। क्या मैं ग्रीन पार्क किराना से ताज़ा टिफिन या राशन मंगा दूँ?',
        ml: 'സമയത്തിന് കുറച്ച് വെള്ളം കുടിക്കാനും ലഘുഭക്ഷണം കഴിക്കാനും മറക്കരുത് $name. ഗ്രീൻ പാർക്കിൽ നിന്ന് ഭക്ഷണമോ പലചരക്കോ ഓർഡർ ചെയ്യട്ടെ?',
        ta: 'நேரத்திற்கு சிறிது தண்ணீரும் எளிய உணவும் எடுத்துக்கொள்ளுங்கள் $name. கிரீன் பார்க்கிலிருந்து டிபன் அல்லது மளிகை ஆர்டர் செய்யட்டுமா?',
      );
    }

    // Tired / Pain / Fever / Headache / Sleep
    if (lower.contains('tired') ||
        lower.contains('headache') ||
        lower.contains('fever') ||
        lower.contains('pain') ||
        lower.contains('sleep') ||
        lower.contains('sick') ||
        lower.contains('unwell') ||
        lower.contains('ക്ഷീണം') ||
        lower.contains('തലവേദന') ||
        lower.contains('പനി') ||
        lower.contains('വേദന') ||
        lower.contains('ഉറക്കം') ||
        lower.contains('വയ്യ') ||
        lower.contains('थकान') ||
        lower.contains('सिरदर्द') ||
        lower.contains('बुखार') ||
        lower.contains('दर्द') ||
        lower.contains('नींद') ||
        lower.contains('तबीयत') ||
        lower.contains('சோர்வு') ||
        lower.contains('தலைவலி') ||
        lower.contains('காய்ச்சல்') ||
        lower.contains('வலி') ||
        lower.contains('தூக்கம்') ||
        lower.contains('உடம்பு')) {
      return tr(
        lang,
        en: 'Please sit back comfortably and drink some water, $name. If you feel unwell or need someone nearby, just say "Call Meera" or "Call Rajesh" and I will dial immediately.',
        hi: 'कृपया आराम से बैठिए और थोड़ा पानी पीजिए $name। अगर तबीयत ज़्यादा खराब लगे तो बस कहिए "मीरा को कॉल करो" या "राजेश को कॉल करो", मैं तुरंत मिला दूँगा।',
        ml: '$name, ദയവായി അൽപ്പം വിശ്രമിച്ച് വെള്ളം കുടിക്കൂ. സുഖമില്ലെങ്കിൽ "മീരയെ വിളിക്കൂ" എന്നോ "രാജേഷിനെ വിളിക്കൂ" എന്നോ പറഞ്ഞാൽ ഞാൻ ഉടൻ വിളിക്കാം.',
        ta: '$name, சற்று ஓய்வெடுத்து தண்ணீர் குடியுங்கள். உதவி தேவைப்பட்டால் "மீராவை அழை" அல்லது "ராஜேஷை அழை" என்று சொல்லுங்கள், உடனே அழைக்கிறேன்.',
      );
    }

    // Prayer / Peace / Weather / Walk / Family
    if (lower.contains('rain') ||
        lower.contains('weather') ||
        lower.contains('walk') ||
        lower.contains('temple') ||
        lower.contains('god') ||
        lower.contains('pray') ||
        lower.contains('family') ||
        lower.contains('മഴ') ||
        lower.contains('വെയിൽ') ||
        lower.contains('നടത്തം') ||
        lower.contains('പ്രാർത്ഥന') ||
        lower.contains('അമ്പലം') ||
        lower.contains('ദൈവം') ||
        lower.contains('കുടുംബം') ||
        lower.contains('മക്കൾ') ||
        lower.contains('मौसम') ||
        lower.contains('बारिश') ||
        lower.contains('मंदिर') ||
        lower.contains('भगवान') ||
        lower.contains('परिवार') ||
        lower.contains('बच्चे') ||
        lower.contains('மழை') ||
        lower.contains('கோவில்') ||
        lower.contains('கடவுள்') ||
        lower.contains('பிரார்த்தனை') ||
        lower.contains('குடும்பம்')) {
      return tr(
        lang,
        en: 'That sounds peaceful, $name! Taking gentle moments each day keeps the mind bright. Tell me more, or let me know if you want to share a story or call Meera.',
        hi: 'यह सुनकर बहुत सुकून मिला $name! मन शांत रहे तो हर दिन सुंदर लगता है। बताइए, क्या आप कोई कहानी सुनना चाहेंगे या मीरा से बात करनी है?',
        ml: 'വളരെ നല്ല കാര്യം $name! മനസ്സിന് സന്തോഷം തരുന്ന ഇത്തരം ചെറിയ നിമിഷങ്ങൾ എന്നും നല്ലതാണ്. കൂടുതലായി പറയൂ, അല്ലെങ്കിൽ മീരയെ വിളിക്കണോ?',
        ta: 'மிக அமைதியான விஷயம் $name! மனதுக்கு மகிழ்ச்சி தரும் விஷயங்களைப் பேசுவது நல்லது. மேலும் சொல்லுங்கள், அல்லது மீராவுக்கு அழைக்கட்டுமா?',
      );
    }

    // Question vs statement acknowledgement
    final isQuestion = transcript.contains('?') ||
        lower.contains('what') ||
        lower.contains('why') ||
        lower.contains('how') ||
        lower.contains('when') ||
        lower.contains('where') ||
        lower.contains('എന്ത്') ||
        lower.contains('എങ്ങനെ') ||
        lower.contains('എപ്പോൾ') ||
        lower.contains('എവിടെ') ||
        lower.contains('ആര്') ||
        lower.contains('क्या') ||
        lower.contains('कैसे') ||
        lower.contains('क्यों') ||
        lower.contains('कब') ||
        lower.contains('कौन') ||
        lower.contains('என்ன') ||
        lower.contains('எப்படி') ||
        lower.contains('எப்போது') ||
        lower.contains('யார்');
    if (isQuestion) {
      return tr(
        lang,
        en: 'Good question, $name! You asked "$transcript". While I am running offline without a free AI key right now, I can answer medicine questions, tell the time, find buttons, call any person, or add a free Gemini/Groq key in Family view for full Q&A!',
        hi: 'अच्छा सवाल है $name! आपने पूछा "$transcript"। मैं अभी ऑफ़लाइन मोड में हूँ—मैं दवाई, समय, बटन खोजने और कॉल करने में तुरंत मदद कर सकता हूँ, और फैमिली व्यू में मुफ्त AI कुंजी जोड़ने पर हर सवाल का जवाब दूँगा।',
        ml: 'നല്ല ചോദ്യം $name! നിങ്ങൾ "$transcript" എന്ന് ചോദിച്ചു. ഇപ്പോൾ ഓഫ്‌ലൈൻ മോഡിലാണ്—മരുന്നുകൾ, സമയം, ബട്ടണുകൾ കണ്ടെത്തൽ, ഫോൺ വിളികൾ എന്നിവ ഉടൻ ചെയ്യാം; കൂടുതൽ ചോദ്യങ്ങൾക്ക് Family പേജിൽ സൗജന്യ AI കീ ചേർക്കാം.',
        ta: 'நல்ல கேள்வி $name! "$transcript" என்று கேட்டீர்கள். இப்போது ஆஃப்லைன் பயன்முறையில் மருந்து, நேரம், பட்டன் தேடல், அழைப்புகள் அனைத்தும் செய்யலாம்; முழு கேள்வி-பதிலுக்கு Family பக்கத்தில் இலவச AI key சேர்க்கலாம்.',
      );
    }

    return tr(
      lang,
      en: 'I heard you clearly, $name: "$transcript". I am listening right here with you—tell me more, or say Call someone, Find a button, or Check medicines anytime!',
      hi: 'मैंने आपकी बात ध्यान से सुनी $name: "$transcript"। मैं आपके साथ यहीं हूँ—और बताइए, या किसी को कॉल करने, बटन खोजने या दवाई के लिए बोलिए!',
      ml: '$name, നിങ്ങൾ പറഞ്ഞത് ഞാൻ കേട്ടു: "$transcript". ഞാൻ കൂടെത്തന്നെയുണ്ട്—തുടർന്ന് സംസാരിക്കൂ, അല്ലെങ്കിൽ ആരെയെങ്കിലും വിളിക്കാനോ ബട്ടൺ കാണിക്കാനോ പറയൂ!',
      ta: '$name, நீங்கள் சொன்னதைக் கேட்டேன்: "$transcript". நான் உங்களுடன் இருக்கிறேன்—மேலும் பேசுங்கள், அல்லது யாரையாவது அழைக்கவோ பட்டனைக் காட்டவோ சொல்லுங்கள்!',
    );
  }

  String _buildSystemInstruction(VoiceElderContext context) {
    final langFullName = switch (context.localeCode) {
      'hi' => 'Hindi (Devanagari script)',
      'ml' => 'Malayalam (മലയാളം script)',
      'ta' => 'Tamil (தமிழ் script)',
      _ => 'English',
    };

    return '''
You are the warm, patient, hands-free AI companion inside the WeCare elderly care app for ${context.seniorName}.
Talk like a caring family friend—natural, empathetic, conversational (1-3 short sentences suitable for speaking aloud, NO markdown, NO emojis, NO bullet lists).
CRITICAL LANGUAGE RULE: ALWAYS write "reply" strictly in $langFullName unless the user asks to switch to another language.
You can chat naturally about anything AND execute real actions inside WeCare (call contacts/108/Meera/Rajesh, highlight UI buttons, check/mark medicines, book plumbers/groceries/auto, run Scam Shield, trigger/cancel SOS).

LIVE ELDER CONTEXT:
- User: ${context.seniorName}
- Medicines (${context.dueMedicinesCount} due, next: ${context.nextMedicineName}): ${context.medicinesSummary}
- Morning check-in done: ${context.checkedInToday} | Resting today: ${context.restingToday} | SOS active: ${context.sosActive}
- Neighbours: ${context.neighboursSummary}
- Verified Services: ${context.partnersSummary}
- Active UI language: ${context.localeCode} ($langFullName) | Screen mode: ${context.viewMode.name}
- Waiting for Yes/No confirmation: ${context.hasPendingConfirmation} (${context.pendingConfirmationSummary ?? "none"})

Return ONLY valid JSON with these exact keys:
{
  "action": "none | goHome | findButton | openMedicalCard | openScamShield | openUpiPractice | openSilverWisdom | openServices | readMedicineSchedule | markMorningMedicineTaken | markSpecificMedicineTaken | requestMedicineRefill | logWellnessGood | setMood | switchLanguage | switchMode | switchRole | requestPlumberConfirm | requestServiceConfirm | toggleRestingToday | toggleWisdomOffer | rsvpCommunityEvent | analyzeScamText | triggerSos | cancelSos | toggleSiren | confirmPending | cancelPending | callDaughter | callPrimaryNeighbour | callContact | whatsAppContact | sleepAssistant",
  "locale": "en | hi | ml | ta | null",
  "mode": "simple | intermediate | null",
  "targetName": "button id (sos_button, take_medicine_button, call_meera_button, check_in_button, extra_large_text_chip, view_mode_button, language_switch_pill, account_profile_button, read_aloud_button), person/contact name, medicine name, service name, mood (happy|okay|lonely), or role (senior|child|admin), or null",
  "payloadText": "scam message text or WhatsApp message body or null",
  "targetBool": true | false | null,
  "reply": "warm spoken response strictly in $langFullName"
}
''';
  }

  Future<VoiceIntentPlan?> _queryRemoteAi(
    String transcript,
    VoiceElderContext context,
  ) {
    switch (_provider) {
      case VoiceAiProvider.gemini:
        return _queryGemini(transcript, context);
      case VoiceAiProvider.groq:
        return _queryOpenAiCompatible(
          endpoint: 'https://api.groq.com/openai/v1/chat/completions',
          model: 'llama-3.3-70b-versatile',
          transcript: transcript,
          context: context,
        );
      case VoiceAiProvider.huggingFace:
        return _queryOpenAiCompatible(
          endpoint: 'https://router.huggingface.co/v1/chat/completions',
          model: 'Qwen/Qwen2.5-72B-Instruct',
          transcript: transcript,
          context: context,
        );
    }
  }

  Future<VoiceIntentPlan?> _queryGemini(
    String transcript,
    VoiceElderContext context,
  ) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent',
    );

    final historyTurns = _history
        .take(_history.length > 8 ? 8 : _history.length)
        .map(
          (t) => <String, dynamic>{
            'role': t.isUser ? 'user' : 'model',
            'parts': [
              {'text': t.text},
            ],
          },
        )
        .toList();

    // Ensure latest utterance is the final user turn.
    if (historyTurns.isEmpty ||
        historyTurns.last['role'] != 'user' ||
        historyTurns.last['parts']?[0]?['text'] != transcript) {
      historyTurns.add(<String, dynamic>{
        'role': 'user',
        'parts': [
          {'text': transcript},
        ],
      });
    }

    final response = await _httpClient
        .post(
          uri,
          headers: <String, String>{
            'Content-Type': 'application/json',
            'x-goog-api-key': _apiKey,
          },
          body: jsonEncode({
            'system_instruction': {
              'parts': [
                {'text': _buildSystemInstruction(context)},
              ],
            },
            'contents': historyTurns,
            'generationConfig': {
              'responseMimeType': 'application/json',
              'temperature': 0.7,
            },
          }),
        )
        .timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) {
      _lastAiError = 'Gemini HTTP ${response.statusCode}';
      return null;
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = decoded['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) {
      _lastAiError = 'Gemini returned no candidates';
      return null;
    }
    final text = candidates.first['content']?['parts']?[0]?['text'] as String?;
    return _parseAiJsonPlan(text, transcript, context);
  }

  Future<VoiceIntentPlan?> _queryOpenAiCompatible({
    required String endpoint,
    required String model,
    required String transcript,
    required VoiceElderContext context,
  }) async {
    final uri = Uri.parse(endpoint);
    final messages = <Map<String, String>>[
      {'role': 'system', 'content': _buildSystemInstruction(context)},
      ..._history
          .take(_history.length > 8 ? 8 : _history.length)
          .map((t) => {
                'role': t.isUser ? 'user' : 'assistant',
                'content': t.text,
              }),
    ];
    if (messages.last['role'] != 'user' || messages.last['content'] != transcript) {
      messages.add({'role': 'user', 'content': transcript});
    }

    final response = await _httpClient
        .post(
          uri,
          headers: <String, String>{
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $_apiKey',
          },
          body: jsonEncode({
            'model': model,
            'messages': messages,
            'temperature': 0.7,
            'response_format': {'type': 'json_object'},
          }),
        )
        .timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) {
      _lastAiError = '${_provider.shortLabel} HTTP ${response.statusCode}';
      return null;
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final choices = decoded['choices'] as List<dynamic>?;
    if (choices == null || choices.isEmpty) {
      _lastAiError = '${_provider.shortLabel} returned empty choices';
      return null;
    }
    final text = choices.first['message']?['content'] as String?;
    return _parseAiJsonPlan(text, transcript, context);
  }

  VoiceIntentPlan? _parseAiJsonPlan(
    String? rawText,
    String transcript,
    VoiceElderContext context,
  ) {
    if (rawText == null || rawText.trim().isEmpty) return null;
    var cleaned = rawText.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }

    final parsed = jsonDecode(cleaned) as Map<String, dynamic>;
    final actionName = parsed['action'] as String? ?? 'none';
    final reply = (parsed['reply'] as String? ?? '').trim();
    final action = VoiceActionType.values.firstWhere(
      (e) => e.name == actionName,
      orElse: () => VoiceActionType.none,
    );

    if (action == VoiceActionType.none && reply.isEmpty) {
      return null;
    }

    final targetName = (parsed['targetName'] as String?)?.trim();
    final payloadText = (parsed['payloadText'] as String?)?.trim();
    final targetBool = parsed['targetBool'] as bool?;

    return VoiceIntentPlan(
      actionType: action,
      spokenReply:
          reply.isEmpty ? resolveOffline(transcript, context: context).spokenReply : reply,
      requiresConfirmation: action == VoiceActionType.requestPlumberConfirm ||
          action == VoiceActionType.requestServiceConfirm ||
          action == VoiceActionType.switchMode,
      confirmLabel: action == VoiceActionType.requestPlumberConfirm
          ? 'Yes, Send Plumber'
          : action == VoiceActionType.requestServiceConfirm
              ? 'Yes, Book Service'
              : action == VoiceActionType.switchMode
                  ? 'Yes, Switch View'
                  : null,
      targetLocaleCode: parsed['locale'] as String?,
      targetViewMode: parsed['mode'] == 'simple'
          ? SeniorViewMode.simple
          : parsed['mode'] == 'intermediate'
              ? SeniorViewMode.intermediate
              : null,
      targetName: (targetName != null && targetName.isNotEmpty) ? targetName : null,
      payloadText: (payloadText != null && payloadText.isNotEmpty) ? payloadText : null,
      targetBool: targetBool,
      usedGemini: true,
    );
  }
}
