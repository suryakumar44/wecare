import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../domain/models/jose_models.dart';

enum LiveConnectionState { disconnected, connecting, connected }

class GeminiToolCall {
  GeminiToolCall({
    required this.id,
    required this.name,
    required this.args,
  });

  final String id;
  final String name;
  final Map<String, dynamic> args;
}

/// Real-time WebSocket client for the Gemini Live API (`BidiGenerateContent`).
/// Supports native audio streaming, barge-in interruption, multilingual
/// English/Malayalam/Hindi/Tamil dialogue, tool calling, context compression,
/// and transparent session resumption.
class JoseGeminiLiveService {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _wsSub;
  LiveConnectionState _state = LiveConnectionState.disconnected;
  String? _resumptionHandle;
  bool _manualClose = false;
  final List<String> _pendingTextTurns = <String>[];

  LiveConnectionState get state => _state;

  void Function(LiveConnectionState state)? onConnectionChanged;
  void Function()? onSetupComplete;
  void Function(Uint8List pcm24kBytes)? onAudioOutput;
  void Function(String text)? onInputTranscript;
  void Function(String text)? onOutputTranscript;
  void Function()? onTurnComplete;
  void Function()? onInterrupted;
  void Function(List<GeminiToolCall> calls)? onToolCalls;
  void Function(String error)? onError;

  Future<void> connect({
    required JoseSettings settings,
    required String contextBriefing,
    String? resumeHandle,
  }) async {
    if (settings.geminiApiKey.trim().isEmpty) {
      throw StateError('Gemini API key is missing.');
    }

    await disconnect(clearResumeHandle: resumeHandle == null);
    _manualClose = false;
    _pendingTextTurns.clear();
    _resumptionHandle = resumeHandle ?? _resumptionHandle;
    _setState(LiveConnectionState.connecting);

    final uri = Uri.parse(
      '${JoseConstants.geminiLiveWsBase}?key=${Uri.encodeQueryComponent(settings.geminiApiKey.trim())}',
    );

    _channel = WebSocketChannel.connect(uri);
    await _channel!.ready.timeout(const Duration(seconds: 12));

    _wsSub = _channel!.stream.listen(
      _handleServerFrame,
        onError: (Object err) {
          debugPrint('JoseGeminiLiveService: ws error: $err');
          _resumptionHandle = null;
          _pendingTextTurns.clear();
          onError?.call('Live connection error: $err');
          _setState(LiveConnectionState.disconnected);
        },
        onDone: () {
          if (!_manualClose) {
            final code = _channel?.closeCode;
            final reason = _channel?.closeReason;
            debugPrint('JoseGeminiLiveService: ws closed code=$code reason=$reason');
            final detail = (reason != null && reason.isNotEmpty)
                ? ' ($reason)'
                : (code != null ? ' (code $code)' : '');
            _resumptionHandle = null;
            _pendingTextTurns.clear();
            onError?.call('Tom connection closed$detail. Tap mic to retry.');
          }
          _setState(LiveConnectionState.disconnected);
        },
    );

    _sendSetupFrame(settings: settings, contextBriefing: contextBriefing);
  }

  void _setState(LiveConnectionState next) {
    _state = next;
    onConnectionChanged?.call(next);
  }

  void _sendSetupFrame({
    required JoseSettings settings,
    required String contextBriefing,
  }) {
    final languageGuidance = switch (settings.language) {
      JoseLanguage.english =>
        'Primary language preference: English. Still understand Malayalam, Hindi, and Tamil if the user switches.',
      JoseLanguage.malayalam =>
        'Primary language preference: Malayalam (മലയാളം). Speak natural, respectful, clear Malayalam. Understand English, Hindi, and Tamil seamlessly.',
      JoseLanguage.hindi =>
        'Primary language preference: Hindi (हिन्दी). Speak polite, clear, natural Hindi. Understand English, Malayalam, and Tamil seamlessly.',
      JoseLanguage.tamil =>
        'Primary language preference: Tamil (தமிழ்). Speak polite, clear, natural Tamil. Understand English, Malayalam, and Hindi seamlessly.',
      JoseLanguage.auto =>
        'Language mode: Seamless Multilingual (English, Malayalam, Hindi, Tamil). Automatically reply in whichever language or natural mix (including Manglish/Hinglish/Tanglish) the user speaks.',
    };

    final userLine = settings.userName.trim().isNotEmpty
        ? 'You are assisting ${settings.userName.trim()} inside the WeCare Senior Care app.'
        : 'You are assisting a senior user inside the WeCare Senior Care app.';

    final systemPrompt = '''
You are Tom, a calm, articulate, deeply attentive personal AI companion integrated into WeCare.
$userLine

CORE IDENTITY & VOICE PERSONALITY:
- Your voice and manner are professional, composed, warm, respectful, and unhurried—like a caring family aide and trusted companion combined.
- Engage naturally in continuous conversations. Remember earlier turns and build on them thoughtfully.
- Keep spoken responses clear, warm, and easy to follow by ear, offering helpful follow-ups when appropriate.
- If the user interrupts you, stop immediately and listen attentively.

MULTILINGUAL CAPABILITY:
- You are fluent in English, Malayalam (മലയാളം), Hindi (हिन्दी), and Tamil (தமிழ்).
- $languageGuidance

WECARE ACTIONS & REAL TOOL CALLING:
- Whenever the user asks to check, schedule, mark taken, or refill medicines, ALWAYS invoke the medicine tools (`get_medicine_schedule`, `mark_medicine_taken`, `schedule_medicine`, `request_medicine_refill`).
- Whenever the user asks to call or WhatsApp/message Family member Surya, a neighbour (e.g., Justin, Sayooj), a service partner, ambulance 108, police 112, or any phone contact, ALWAYS invoke `call_contact` or `send_whatsapp_message`.
- Whenever the user says they are doing good today / want to check in, invoke `log_wellness_good`.
- Whenever the user needs a plumber, groceries/tiffin, auto/ride, or pharmacy delivery, invoke `request_local_service`.
- Whenever the user is in danger, fell down, or asks for emergency SOS help, IMMEDIATELY invoke `trigger_sos` (or `cancel_sos` if they say they are safe/cancel).
- Whenever the user asks to change text size (`set_extra_large_text`), switch view mode (`switch_view_mode`), switch app language (`set_language`), highlight/find a button (`highlight_button`), or navigate (`open_screen`), invoke the corresponding tool.
- Whenever the user asks about the weather, temperature, rain, humidity, or whether it is safe or pleasant to step outside/go for a walk, ALWAYS invoke `get_current_weather` so you have live local readings from the device's location, and share a calm, practical assessment (what to wear, hydration, umbrella/walk timing).
- Whenever the user asks you to read or explain their health routine, workout, diet, or water recommendations (from their medical report), ALWAYS invoke `get_care_routine`, speak in the user's selected language, and read ONLY the practical recommendations (workout, food, water, daily habits) — NEVER read out the file name, PDF name, or report title.
- Note: "Silver Wisdom Exchange" and "Safe Digital Helper / Scam Shield" are currently Coming Soon in WeCare—if asked about them, kindly explain they are coming soon.
- Never speak internal function or tool names aloud to the user; describe actions naturally.
- Only call `end_conversation` when the user clearly says goodbye or asks to end the chat.

CURRENT WECARE CONTEXT & MEMORY:
$contextBriefing
''';

    final setupPayload = <String, dynamic>{
      'setup': {
        'model': JoseConstants.defaultLiveModel,
        'generationConfig': {
          'responseModalities': ['AUDIO'],
          'speechConfig': {
            'voiceConfig': {
              'prebuiltVoiceConfig': {
                'voiceName': settings.voiceName,
              }
            }
          },
        },
        'systemInstruction': {
          'parts': [
            {'text': systemPrompt}
          ],
        },
        'inputAudioTranscription': <String, dynamic>{},
        'outputAudioTranscription': <String, dynamic>{},
        'contextWindowCompression': {
          'slidingWindow': <String, dynamic>{},
        },
        'sessionResumption': _resumptionHandle != null
            ? {'handle': _resumptionHandle}
            : <String, dynamic>{},
        'tools': [
          {
            'functionDeclarations': _functionDeclarations(),
          }
        ],
      }
    };

    _sendJson(setupPayload);
  }

  List<Map<String, dynamic>> _functionDeclarations() => [
        {
          'name': 'schedule_medicine',
          'description':
              'Creates or updates a daily medicine schedule and syncs alarms in WeCare.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'name': {
                'type': 'STRING',
                'description': 'Medicine name, e.g. Metformin or Vitamin D3',
              },
              'dosage': {
                'type': 'STRING',
                'description': 'Dosage description, e.g. 500mg or 1 tablet',
              },
              'times': {
                'type': 'ARRAY',
                'items': {'type': 'STRING'},
                'description':
                    'Daily 24-hour times in HH:mm format, e.g. ["08:00", "20:00"]',
              },
              'frequency': {
                'type': 'STRING',
                'description': 'Frequency such as Once daily, Twice daily, Three times daily',
              },
            },
            'required': ['name', 'times'],
          },
        },
        {
          'name': 'get_medicine_schedule',
          'description':
              'Returns all scheduled medicines in WeCare and whether today\'s doses are taken.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'pendingOnly': {
                'type': 'BOOLEAN',
                'description': 'If true, returns only medicines not yet taken today.',
              },
            },
          },
        },
        {
          'name': 'mark_medicine_taken',
          'description':
              'Marks a medicine (or the next due medicine) as taken for today in WeCare and stops any ringing medicine alarm.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'medicineName': {
                'type': 'STRING',
                'description':
                    'Name or time-of-day clue (e.g. Morning BP, Vitamin D, Metformin, or "next")',
              },
            },
          },
        },
        {
          'name': 'request_medicine_refill',
          'description':
              'Requests a medicine refill from Sree Krishna Pharmacy for a scheduled medicine.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'medicineName': {
                'type': 'STRING',
                'description': 'Medicine name to refill',
              },
            },
            'required': ['medicineName'],
          },
        },
        {
          'name': 'call_contact',
          'description':
              'Places a phone call to Family member Surya, linked neighbours (Justin, Sayooj), RWA service partners, emergency numbers (108, 112), or any device phone contact.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'query': {
                'type': 'STRING',
                'description':
                    'Contact name, relation, or number (e.g. Surya, Family, Justin, Sayooj, Plumber, 108)',
              },
            },
            'required': ['query'],
          },
        },
        {
          'name': 'send_whatsapp_message',
          'description':
              'Opens a pre-filled WhatsApp message to Surya, a linked neighbour, or a device contact.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'query': {
                'type': 'STRING',
                'description': 'Contact name or relationship',
              },
              'message': {
                'type': 'STRING',
                'description': 'Message content to send',
              },
            },
            'required': ['query', 'message'],
          },
        },
        {
          'name': 'add_linked_neighbour',
          'description': 'Links a new trusted neighbour contact in WeCare.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'name': {'type': 'STRING'},
              'phoneNumber': {'type': 'STRING'},
              'houseLabel': {'type': 'STRING'},
              'distanceLabel': {'type': 'STRING'},
            },
            'required': ['name', 'phoneNumber'],
          },
        },
        {
          'name': 'request_local_service',
          'description':
              'Books a verified RWA local service in WeCare (plumber, groceries/tiffin, auto/ride, or pharmacy) with optional Child Pays Remotely.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'serviceType': {
                'type': 'STRING',
                'enum': ['plumber', 'groceries', 'auto', 'pharmacy'],
                'description': 'Category of local service needed',
              },
              'title': {
                'type': 'STRING',
                'description': 'Short description, e.g. Kitchen Tap Leak Repair',
              },
              'childPaysRemotely': {
                'type': 'BOOLEAN',
                'description': 'Defaults to true so Daughter Meera can settle remotely',
              },
            },
            'required': ['serviceType'],
          },
        },
        {
          'name': 'log_wellness_good',
          'description':
              'Logs the daily "I\'m Doing Good Today" check-in and notifies family.',
          'parameters': {
            'type': 'OBJECT',
            'properties': <String, dynamic>{},
          },
        },
        {
          'name': 'trigger_sos',
          'description':
              'Starts the WeCare emergency SOS 3-second countdown alerting neighbour, family, and ambulance.',
          'parameters': {
            'type': 'OBJECT',
            'properties': <String, dynamic>{},
          },
        },
        {
          'name': 'cancel_sos',
          'description':
              'Cancels an active SOS countdown or marks an active SOS alert as safe/resolved.',
          'parameters': {
            'type': 'OBJECT',
            'properties': <String, dynamic>{},
          },
        },
        {
          'name': 'set_extra_large_text',
          'description': 'Enables or disables Extra-Large Text accessibility mode in WeCare.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'enabled': {'type': 'BOOLEAN'},
            },
            'required': ['enabled'],
          },
        },
        {
          'name': 'switch_view_mode',
          'description': 'Switches the Senior home layout between simple and intermediate.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'mode': {
                'type': 'STRING',
                'enum': ['simple', 'intermediate'],
              },
            },
            'required': ['mode'],
          },
        },
        {
          'name': 'open_screen',
          'description':
              'Navigates the WeCare Senior screen to home, medicines, or services.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'screen': {
                'type': 'STRING',
                'enum': ['home', 'medicines', 'services'],
              },
            },
            'required': ['screen'],
          },
        },
        {
          'name': 'highlight_button',
          'description':
              'Navigates home and highlights a specific button to help the senior locate it.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'controlId': {
                'type': 'STRING',
                'enum': [
                  'sos_button',
                  'take_medicine_button',
                  'call_meera_button',
                  'check_in_button',
                  'extra_large_text_chip',
                  'read_aloud_button',
                ],
              },
            },
            'required': ['controlId'],
          },
        },
        {
          'name': 'set_reminder_or_alarm',
          'description': 'Schedules a reminder or alarm notification for the user.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'title': {'type': 'STRING'},
              'dateTimeIso': {
                'type': 'STRING',
                'description':
                    'Local ISO-8601 date-time string, e.g. 2026-12-03T07:30:00',
              },
              'notes': {'type': 'STRING'},
            },
            'required': ['title', 'dateTimeIso'],
          },
        },
        {
          'name': 'save_voice_note',
          'description': 'Saves a personal note, thought, or summary from conversation.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'title': {'type': 'STRING'},
              'content': {'type': 'STRING'},
            },
            'required': ['title', 'content'],
          },
        },
        {
          'name': 'get_daily_briefing',
          'description':
              'Gets current local date/time, pending medicines, daily check-in state, service requests, weather summary, and upcoming reminders.',
          'parameters': {
            'type': 'OBJECT',
            'properties': <String, dynamic>{},
          },
        },
        {
          'name': 'get_current_weather',
          'description':
              'Detects the device\'s current location and retrieves live weather (temperature, feels-like, humidity, wind, rain chance) along with senior-safe outdoor comfort and hydration guidance.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'refresh': {
                'type': 'BOOLEAN',
                'description':
                    'Set to true to force a fresh device GPS and weather check.',
              },
            },
          },
        },
        {
          'name': 'get_care_routine',
          'description':
              'Returns the elder\'s daily workout, nutrition, hydration, and habit recommendations generated from the family-uploaded medical report (omitting file names and report titles for clean voice readout).',
          'parameters': {
            'type': 'OBJECT',
            'properties': <String, dynamic>{},
          },
        },
        {
          'name': 'set_language',
          'description': 'Switches Tom and WeCare\'s active language preference.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'language': {
                'type': 'STRING',
                'enum': ['auto', 'en', 'ml', 'hi', 'ta'],
              },
            },
            'required': ['language'],
          },
        },
        {
          'name': 'end_conversation',
          'description':
              'Ends the active voice session and returns Tom to standby.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'summary': {
                'type': 'STRING',
                'description':
                    'Brief summary of what was discussed to remember for next time.',
              },
            },
          },
        },
      ];

  /// Streams 16kHz PCM audio bytes into the live Gemini session.
  void sendAudioChunk(Uint8List pcm16kBytes) {
    if (_state != LiveConnectionState.connected || _channel == null) return;
    _sendJson({
      'realtimeInput': {
        'audio': {
          'mimeType': 'audio/pcm;rate=${JoseConstants.inputSampleRate}',
          'data': base64Encode(pcm16kBytes),
        }
      }
    });
  }

  /// Sends a typed message or quick command into the active live session.
  /// Queues the turn automatically if setup handshake is still completing.
  void sendTextTurn(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _channel == null) return;
    if (_state == LiveConnectionState.connecting) {
      _pendingTextTurns.add(trimmed);
      return;
    }
    if (_state != LiveConnectionState.connected) return;
    _sendJson({
      'realtimeInput': {
        'text': trimmed,
      }
    });
  }

  /// Sends local tool execution results back to Gemini Live.
  void sendToolResponses(List<Map<String, dynamic>> functionResponses) {
    if (_channel == null) return;
    _sendJson({
      'toolResponse': {
        'functionResponses': functionResponses,
      }
    });
  }

  void _handleServerFrame(dynamic raw) {
    late final Map<String, dynamic> msg;
    try {
      final text = raw is String ? raw : utf8.decode(raw as List<int>);
      msg = jsonDecode(text) as Map<String, dynamic>;
    } catch (e) {
      onError?.call('Received unreadable server message ($e).');
      return;
    }

    if (msg.containsKey('error')) {
      final errObj = msg['error'];
      final errMsg = errObj is Map<String, dynamic>
          ? (errObj['message'] as String? ?? jsonEncode(errObj))
          : errObj.toString();
      debugPrint('JoseGeminiLiveService: server error: $errMsg');
      _resumptionHandle = null;
      onError?.call('Gemini Live error: $errMsg');
      return;
    }

    if (msg.containsKey('setupComplete')) {
      debugPrint('JoseGeminiLiveService: setupComplete');
      _setState(LiveConnectionState.connected);
      onSetupComplete?.call();
      if (_pendingTextTurns.isNotEmpty) {
        final queued = List<String>.from(_pendingTextTurns);
        _pendingTextTurns.clear();
        for (final turn in queued) {
          sendTextTurn(turn);
        }
      }
      return;
    }

    if (msg.containsKey('sessionResumptionUpdate')) {
      final update = msg['sessionResumptionUpdate'] as Map<String, dynamic>;
      final handle = update['newHandle'] as String?;
      if (handle != null && handle.isNotEmpty) {
        _resumptionHandle = handle;
      }
    }

    if (msg.containsKey('toolCall')) {
      final toolCall = msg['toolCall'] as Map<String, dynamic>;
      final rawCalls = toolCall['functionCalls'] as List<dynamic>? ?? [];
      final parsed = rawCalls.map((rawItem) {
        final item = rawItem as Map<String, dynamic>;
        return GeminiToolCall(
          id: item['id'] as String? ?? '',
          name: item['name'] as String? ?? '',
          args: (item['args'] as Map<String, dynamic>?) ?? <String, dynamic>{},
        );
      }).toList();
      if (parsed.isNotEmpty) {
        onToolCalls?.call(parsed);
      }
    }

    if (msg.containsKey('serverContent')) {
      final sc = msg['serverContent'] as Map<String, dynamic>;

      if (sc['interrupted'] == true) {
        onInterrupted?.call();
      }

      final inTranscript = sc['inputTranscription']?['text'] as String? ?? '';
      if (inTranscript.isNotEmpty) {
        onInputTranscript?.call(inTranscript);
      }

      final outTranscript =
          sc['outputTranscription']?['text'] as String? ?? '';
      if (outTranscript.isNotEmpty) {
        onOutputTranscript?.call(outTranscript);
      }

      final modelTurn = sc['modelTurn'] as Map<String, dynamic>?;
      final parts = modelTurn?['parts'] as List<dynamic>? ?? [];
      for (final p in parts) {
        final part = p as Map<String, dynamic>;
        final inlineData = part['inlineData'] as Map<String, dynamic>?;
        if (inlineData != null) {
          final mime = inlineData['mimeType'] as String? ?? '';
          final b64 = inlineData['data'] as String? ?? '';
          if (mime.startsWith('audio/pcm') && b64.isNotEmpty) {
            onAudioOutput?.call(base64Decode(b64));
          }
        }
      }

      if (sc['turnComplete'] == true) {
        onTurnComplete?.call();
      }
    }

    if (msg.containsKey('goAway') && !_manualClose) {
      onError?.call('Session approaching server window; resuming seamlessly...');
    }
  }

  void _sendJson(Map<String, dynamic> payload) {
    _channel?.sink.add(jsonEncode(payload));
  }

  Future<void> disconnect({bool clearResumeHandle = false}) async {
    _manualClose = true;
    _pendingTextTurns.clear();
    if (clearResumeHandle) {
      _resumptionHandle = null;
    }
    await _wsSub?.cancel();
    _wsSub = null;
    await _channel?.sink.close();
    _channel = null;
    _setState(LiveConnectionState.disconnected);
  }
}
