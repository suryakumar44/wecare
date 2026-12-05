// Models, constants, and localization strings for the integrated Jose AI Companion.
import 'package:wecare/data/services/jose_secret_vault.dart';

class JoseVoiceOption {
  const JoseVoiceOption({
    required this.id,
    required this.label,
    required this.description,
  });

  final String id;
  final String label;
  final String description;
}

enum JoseLanguage {
  auto('auto', 'Auto (EN / ML / HI / TA)', 'en_IN'),
  english('en', 'English', 'en_IN'),
  malayalam('ml', 'മലയാളം (Malayalam)', 'ml_IN'),
  hindi('hi', 'हिन्दी (Hindi)', 'hi_IN'),
  tamil('ta', 'தமிழ் (Tamil)', 'ta_IN');

  const JoseLanguage(this.code, this.displayName, this.speechLocale);

  final String code;
  final String displayName;
  final String speechLocale;

  static JoseLanguage fromCode(String? code) {
    return JoseLanguage.values.firstWhere(
      (lang) => lang.code == code,
      orElse: () => JoseLanguage.auto,
    );
  }
}

class JoseConstants {
  JoseConstants._();

  static const String appName = 'Tom';

  /// Gemini Multimodal Live API WebSocket endpoint (v1beta).
  static const String geminiLiveWsBase =
      'wss://generativelanguage.googleapis.com/ws/'
      'google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent';

  /// Default Gemini Live native-audio model supporting real-time speech,
  /// multilingual understanding, and asynchronous function calling.
  static const String defaultLiveModel = 'models/gemini-3.8-live';

  /// Optional Gemini API key injected via `--dart-define=GEMINI_API_KEY=...`
  /// (falls back at runtime to the obfuscated key in [JoseSecretVault]).
  static const String defaultGeminiApiKey =
      String.fromEnvironment('GEMINI_API_KEY');

  static String get resolvedDefaultGeminiApiKey {
    final envKey = defaultGeminiApiKey.trim();
    if (envKey.isNotEmpty) return envKey;
    return JoseSecretVault.decodeDefaultGeminiKey();
  }

  static const int inputSampleRate = 16000;
  static const int outputSampleRate = 24000;
  static const int audioChannels = 1;

  static const List<JoseVoiceOption> voiceOptions = [
    JoseVoiceOption(
      id: 'Charon',
      label: 'Charon — Composed & Authoritative',
      description: 'Calm, articulate, warm professional tone (Default)',
    ),
    JoseVoiceOption(
      id: 'Orus',
      label: 'Orus — Crisp & Executive',
      description: 'Clear, structured, steady delivery',
    ),
    JoseVoiceOption(
      id: 'Kore',
      label: 'Kore — Calm & Reassuring',
      description: 'Gentle, attentive, clear pacing',
    ),
    JoseVoiceOption(
      id: 'Aoede',
      label: 'Aoede — Warm & Conversational',
      description: 'Friendly, expressive, natural cadence',
    ),
    JoseVoiceOption(
      id: 'Fenrir',
      label: 'Fenrir — Deep & Grounded',
      description: 'Steady, confident, unhurried',
    ),
  ];

  /// Accepted wake-word transcripts across English, Malayalam, Hindi, Tamil,
  /// and common speech-recognizer phonetic approximations of "Tom".
  static const List<String> wakeWordPhrases = [
    'hey tom',
    'ok tom',
    'okay tom',
    'hi tom',
    'hello tom',
    'hey tam',
    'hey tomb',
    'hey thom',
    'hey dom',
    'a tom',
    'hey thomas',
    'tom',
    'thomas',
    'ടോം',
    'ഹേയ് ടോം',
    'ഹലോ ടോം',
    'टॉम',
    'हे टॉम',
    'हेलो टॉम',
    'டாம்',
    'ஹே டாம்',
    'ஹலோ டாம்',
  ];

  /// Spoken phrases that return an active hands-free session back to standby.
  static const List<String> goodbyePhrases = [
    'goodbye tom',
    'good bye tom',
    'goodbye',
    'good bye',
    'bye tom',
    'see you later',
    'stop listening',
    'go to sleep',
    'sleep tom',
    'good night',
    'goodnight',
    'अलविदा',
    'बाय',
    'ബൈ',
    'പോയി വരാം',
    'പോയിട്ട് വരാം',
    'பை',
    'சென்று வருகிறேன்',
  ];
}

enum JoseMessageSender { user, jose, systemTool }

/// A single turn or action log displayed in Jose's live conversation stream.
class JoseConversationMessage {
  JoseConversationMessage({
    required this.id,
    required this.sender,
    required this.text,
    required this.timestamp,
    this.toolName,
    this.isPartial = false,
  });

  final String id;
  final JoseMessageSender sender;
  final String text;
  final DateTime timestamp;
  final String? toolName;
  final bool isPartial;

  JoseConversationMessage copyWith({
    String? text,
    bool? isPartial,
  }) {
    return JoseConversationMessage(
      id: id,
      sender: sender,
      text: text ?? this.text,
      timestamp: timestamp,
      toolName: toolName,
      isPartial: isPartial ?? this.isPartial,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'sender': sender.name,
        'text': text,
        'timestamp': timestamp.toIso8601String(),
        'toolName': toolName,
      };

  factory JoseConversationMessage.fromJson(Map<String, dynamic> json) {
    return JoseConversationMessage(
      id: json['id'] as String,
      sender: JoseMessageSender.values.firstWhere(
        (e) => e.name == json['sender'],
        orElse: () => JoseMessageSender.jose,
      ),
      text: json['text'] as String? ?? '',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      toolName: json['toolName'] as String?,
    );
  }
}

/// Represents a reminder, alarm, or voice note saved during conversation with Jose.
class JoseReminderItem {
  JoseReminderItem({
    required this.id,
    required this.title,
    this.content = '',
    this.scheduledIso,
    this.isCompleted = false,
    this.isNoteOnly = false,
    required this.createdAtIso,
  });

  final String id;
  final String title;
  final String content;
  final String? scheduledIso;
  final bool isCompleted;
  final bool isNoteOnly;
  final String createdAtIso;

  JoseReminderItem copyWith({
    String? id,
    String? title,
    String? content,
    String? scheduledIso,
    bool? isCompleted,
    bool? isNoteOnly,
    String? createdAtIso,
  }) {
    return JoseReminderItem(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      scheduledIso: scheduledIso ?? this.scheduledIso,
      isCompleted: isCompleted ?? this.isCompleted,
      isNoteOnly: isNoteOnly ?? this.isNoteOnly,
      createdAtIso: createdAtIso ?? this.createdAtIso,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'scheduledIso': scheduledIso,
        'isCompleted': isCompleted,
        'isNoteOnly': isNoteOnly,
        'createdAtIso': createdAtIso,
      };

  factory JoseReminderItem.fromJson(Map<String, dynamic> json) {
    return JoseReminderItem(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Reminder',
      content: json['content'] as String? ?? '',
      scheduledIso: json['scheduledIso'] as String?,
      isCompleted: json['isCompleted'] as bool? ?? false,
      isNoteOnly: json['isNoteOnly'] as bool? ?? false,
      createdAtIso:
          json['createdAtIso'] as String? ?? DateTime.now().toIso8601String(),
    );
  }
}

/// User preferences for Jose's voice, multilingual behavior, and session continuity.
class JoseSettings {
  const JoseSettings({
    this.geminiApiKey = '',
    this.language = JoseLanguage.auto,
    this.voiceName = 'Charon',
    this.continuousConversationMode = true,
    this.userName = '',
    this.satisfactionRatingAvg = 0.0,
    this.totalSessions = 0,
  });

  final String geminiApiKey;
  final JoseLanguage language;
  final String voiceName;
  final bool continuousConversationMode;
  final String userName;
  final double satisfactionRatingAvg;
  final int totalSessions;

  JoseSettings copyWith({
    String? geminiApiKey,
    JoseLanguage? language,
    String? voiceName,
    bool? continuousConversationMode,
    String? userName,
    double? satisfactionRatingAvg,
    int? totalSessions,
  }) {
    return JoseSettings(
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      language: language ?? this.language,
      voiceName: voiceName ?? this.voiceName,
      continuousConversationMode:
          continuousConversationMode ?? this.continuousConversationMode,
      userName: userName ?? this.userName,
      satisfactionRatingAvg:
          satisfactionRatingAvg ?? this.satisfactionRatingAvg,
      totalSessions: totalSessions ?? this.totalSessions,
    );
  }

  Map<String, dynamic> toJson() => {
        'geminiApiKey': geminiApiKey,
        'language': language.code,
        'voiceName': voiceName,
        'continuousConversationMode': continuousConversationMode,
        'userName': userName,
        'satisfactionRatingAvg': satisfactionRatingAvg,
        'totalSessions': totalSessions,
      };

  factory JoseSettings.fromJson(Map<String, dynamic> json) {
    return JoseSettings(
      geminiApiKey: json['geminiApiKey'] as String? ?? '',
      language: JoseLanguage.fromCode(json['language'] as String?),
      voiceName: json['voiceName'] as String? ?? 'Charon',
      continuousConversationMode:
          json['continuousConversationMode'] as bool? ?? true,
      userName: json['userName'] as String? ?? '',
      satisfactionRatingAvg:
          (json['satisfactionRatingAvg'] as num?)?.toDouble() ?? 0.0,
      totalSessions: json['totalSessions'] as int? ?? 0,
    );
  }
}

/// Built-in localization strings for English, Malayalam, Hindi, and Tamil.
class JoseStrings {
  JoseStrings(this.language);

  final JoseLanguage language;

  String get _langKey => switch (language) {
        JoseLanguage.malayalam => 'ml',
        JoseLanguage.hindi => 'hi',
        JoseLanguage.tamil => 'ta',
        JoseLanguage.english || JoseLanguage.auto => 'en',
      };

  static const Map<String, Map<String, String>> _strings = {
    'en': {
      'title': 'Tom',
      'app_subtitle': 'Your Calm, Multilingual Care Companion',
      'standby_hint': 'Tap the circle above to talk with Tom',
      'connecting': 'Connecting to Tom...',
      'live_continuous': 'Listening — speak naturally',
      'jose_speaking': 'Tom is speaking (tap circle to interrupt)',
      'api_key_missing': 'Add your Gemini API key in Settings to activate voice.',
      'type_message_hint': 'Type or speak in English, മലയാളം, हिन्दी, தமிழ்...',
      'end_session': 'End Chat',
      'quick_meds': 'Check my medicines',
      'quick_call': 'Call Surya',
      'quick_plumber': 'My tap is leaking',
      'quick_brief': 'Daily briefing',
      'quick_chat': 'Let\'s have a chat',
      'notes_title': 'Saved Notes & Reminders',
      'clear_memory': 'Clear Conversation History',
    },
    'ml': {
      'title': 'ടോം',
      'app_subtitle': 'നിങ്ങളുടെ വിശ്വസ്ത AI സഹായി',
      'standby_hint': 'ടോമുമായി സംസാരിക്കാൻ മുകളിലുള്ള വൃത്തത്തിൽ തൊടൂ',
      'connecting': 'ടോമുമായി ബന്ധിപ്പിക്കുന്നു...',
      'live_continuous': 'ഞാൻ കേൾക്കുന്നു — സ്വാഭാവികമായി സംസാരിക്കൂ',
      'jose_speaking': 'ടോം സംസാരിക്കുന്നു (നിർത്താൻ വൃത്തത്തിൽ തൊടൂ)',
      'api_key_missing': 'വോയ്സ് ആക്ടിവേറ്റ് ചെയ്യാൻ ക്രമീകരണത്തിൽ Gemini API കീ ചേർക്കുക.',
      'type_message_hint': 'English, മലയാളം, हिन्दी, தமிழ் എന്നിവയിൽ എഴുതൂ...',
      'end_session': 'നിർത്തുക',
      'quick_meds': 'എന്റെ മരുന്നുകൾ കാണിക്കൂ',
      'quick_call': 'മകൾ മീരയെ വിളിക്കൂ',
      'quick_plumber': 'ടാപ്പ് ചോരുന്നുണ്ട്',
      'quick_brief': 'ഇന്നത്തെ വിവരങ്ങൾ',
      'quick_chat': 'നമുക്ക് സംസാരിക്കാം',
      'notes_title': 'കുറിപ്പുകളും ഓർമ്മപ്പെടുത്തലുകളും',
      'clear_memory': 'സംഭാഷണ ചരിത്രം മായ്ക്കുക',
    },
    'hi': {
      'title': 'टॉम',
      'app_subtitle': 'आपका शांत और भरोसेमंद AI साथी',
      'standby_hint': 'टॉम से बात करने के लिए ऊपर गोले पर टैप करें',
      'connecting': 'टॉम से जुड़ रहे हैं...',
      'live_continuous': 'मैं सुन रहा हूँ — आराम से बोलिए',
      'jose_speaking': 'टॉम बोल रहे हैं (रोकने के लिए गोले पर टैप करें)',
      'api_key_missing': 'वॉइस चालू करने के लिए सेटिंग्स में Gemini API कुंजी जोड़ें।',
      'type_message_hint': 'English, हिन्दी, മലയാളം, தமிழ் में लिखें...',
      'end_session': 'बात समाप्त करें',
      'quick_meds': 'मेरी दवाइयाँ दिखाओ',
      'quick_call': 'बेटी मीरा को कॉल करो',
      'quick_plumber': 'नल टपक रहा है',
      'quick_brief': 'आज का सारांश',
      'quick_chat': 'आइए बात करें',
      'notes_title': 'सहेजे गए नोट्स और रिमाइंडर',
      'clear_memory': 'बातचीत का इतिहास साफ़ करें',
    },
    'ta': {
      'title': 'டாம்',
      'app_subtitle': 'உங்கள் அமைதியான AI துணைவர்',
      'standby_hint': 'டாமுடன் பேச மேலே உள்ள வட்டத்தைத் தட்டவும்',
      'connecting': 'டாமுடன் இணைகிறது...',
      'live_continuous': 'நான் கேட்கிறேன் — இயல்பாகப் பேசுங்கள்',
      'jose_speaking': 'டாம் பேசுகிறார் (நிறுத்த வட்டத்தைத் தட்டவும்)',
      'api_key_missing': 'குரல் உதவியை இயக்க அமைப்புகளில் Gemini API விசையைச் சேர்க்கவும்.',
      'type_message_hint': 'English, தமிழ், हिन्दी, മലയാളം ஆகியவற்றில் தட்டச்சு செய்யவும்...',
      'end_session': 'முடிக்கவும்',
      'quick_meds': 'என் மருந்துகள் என்ன?',
      'quick_call': 'மகள் மீராவை அழை',
      'quick_plumber': 'குழாய் ஒழுகுகிறது',
      'quick_brief': 'இன்றைய சுருக்கம்',
      'quick_chat': 'நாம் பேசலாம்',
      'notes_title': 'சேமித்த குறிப்புகள் & நினைவூட்டல்கள்',
      'clear_memory': 'உரையாடல் வரலாற்றை அழி',
    },
  };

  String t(String key) {
    return _strings[_langKey]?[key] ?? _strings['en']?[key] ?? key;
  }
}
