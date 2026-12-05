import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:wecare/domain/models/jose_models.dart';
import 'package:wecare/domain/models/wecare_models.dart';

/// Analyzes an elder's uploaded medical report (PDF, image, or clinical notes)
/// using the Gemini Interactions API (`gemini-4-hydrogen`) and turns it into
/// a clear, elder-friendly daily workout, diet, hydration, and habit routine.
class MedicalReportAiService {
  MedicalReportAiService({
    http.Client? httpClient,
    this.enableNetworkCalls = true,
  }) : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;
  final bool enableNetworkCalls;

  static const String _interactionsEndpoint =
      'https://generativelanguage.googleapis.com/v1beta/interactions';

  Future<({ElderCareRoutine routine, String statusNote})> analyzeReport({
    required MedicalCardInfo patientProfile,
    required String uploadedBy,
    String reportNotes = '',
    Uint8List? fileBytes,
    String? fileName,
    String? overrideApiKey,
  }) async {
    final cleanedNotes = reportNotes.trim();
    final safeName = (fileName ?? '').trim();
    final resolvedTitle =
        safeName.isNotEmpty ? safeName : 'Uploaded Health Summary';

    final effectiveKey = (overrideApiKey ?? '').trim().isNotEmpty
        ? overrideApiKey!.trim()
        : JoseConstants.resolvedDefaultGeminiApiKey;

    if (enableNetworkCalls && effectiveKey.isNotEmpty) {
      try {
        final aiRoutine = await _callGeminiReportAnalyzer(
          apiKey: effectiveKey,
          patientProfile: patientProfile,
          uploadedBy: uploadedBy,
          reportTitle: resolvedTitle,
          reportNotes: cleanedNotes,
          fileBytes: fileBytes,
          fileName: safeName,
        );
        if (aiRoutine != null) {
          return (
            routine: aiRoutine,
            statusNote:
                'AI analyzed "$resolvedTitle" and published the routine to ${patientProfile.seniorName}\'s home screen.',
          );
        }
      } catch (_) {
        // Fall through cleanly to offline clinical heuristic parser below.
      }
    }

    final fallback = buildFallbackRoutine(
      patientProfile: patientProfile,
      uploadedBy: uploadedBy,
      reportTitle: resolvedTitle,
      reportText: '$safeName $cleanedNotes ${_tryDecodeText(fileBytes, safeName)}',
    );
    return (
      routine: fallback,
      statusNote: enableNetworkCalls
          ? 'Offline safety mode: created tailored care routine from "$resolvedTitle" & medical profile.'
          : 'Routine created from "$resolvedTitle" and synced to ${patientProfile.seniorName}\'s screen.',
    );
  }

  Future<ElderCareRoutine?> _callGeminiReportAnalyzer({
    required String apiKey,
    required MedicalCardInfo patientProfile,
    required String uploadedBy,
    required String reportTitle,
    required String reportNotes,
    Uint8List? fileBytes,
    required String fileName,
  }) async {
    final inputItems = <Map<String, dynamic>>[];

    final prompt = '''
You are a senior-care health & lifestyle AI inside the WeCare app.
Analyze the attached medical report / notes for:
- Patient: ${patientProfile.seniorName}, Age ${patientProfile.age}
- Existing profile conditions: ${patientProfile.conditions}
- Known allergies: ${patientProfile.allergies}
- Uploaded file name: ${fileName.isEmpty ? 'Text summary only' : fileName}
${reportNotes.isNotEmpty ? '- Family notes / lab values:\n$reportNotes' : ''}

Generate practical, gentle, elderly-safe daily routine suggestions in plain language (never prescribe new prescription drugs; focus strictly on gentle exercise/workout, food & nutrition, hydration goal, and daily habits/monitoring).
Return JSON matching the schema strictly.
''';

    inputItems.add({'type': 'text', 'text': prompt});

    if (fileBytes != null && fileBytes.isNotEmpty && fileBytes.length <= 15 * 1024 * 1024) {
      final lowerName = fileName.toLowerCase();
      if (lowerName.endsWith('.pdf')) {
        inputItems.add({
          'type': 'document',
          'data': base64Encode(fileBytes),
          'mime_type': 'application/pdf',
        });
      } else if (lowerName.endsWith('.jpg') ||
          lowerName.endsWith('.jpeg') ||
          lowerName.endsWith('.png') ||
          lowerName.endsWith('.webp')) {
        final mime = lowerName.endsWith('.png')
            ? 'image/png'
            : lowerName.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg';
        inputItems.add({
          'type': 'image',
          'data': base64Encode(fileBytes),
          'mime_type': mime,
        });
      } else {
        final decodedText = _tryDecodeText(fileBytes, fileName);
        if (decodedText.isNotEmpty) {
          inputItems.add({
            'type': 'text',
            'text': 'Attached text report contents:\n$decodedText',
          });
        }
      }
    }

    final payload = <String, dynamic>{
      'model': 'gemini-4-hydrogen',
      'input': inputItems,
      'response_format': {
        'type': 'text',
        'mime_type': 'application/json',
        'schema': {
          'type': 'object',
          'properties': {
            'reportTitle': {'type': 'string'},
            'clinicalSummary': {'type': 'string'},
            'workouts': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'foodGuidance': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'hydrationGoal': {'type': 'string'},
            'dailyHabits': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'cautionNote': {'type': 'string'},
          },
          'required': [
            'reportTitle',
            'clinicalSummary',
            'workouts',
            'foodGuidance',
            'hydrationGoal',
            'dailyHabits',
            'cautionNote',
          ],
        },
      },
    };

    final response = await _httpClient
        .post(
          Uri.parse(_interactionsEndpoint),
          headers: <String, String>{
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey,
            'Api-Revision': '2026-05-20',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      return null;
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final jsonText = _extractInteractionText(decoded);
    if (jsonText == null || jsonText.trim().isEmpty) {
      return null;
    }

    final cleanedJson = _stripCodeFences(jsonText);
    final parsed = jsonDecode(cleanedJson) as Map<String, dynamic>;

    List<String> toList(String key, List<String> fallback) {
      final raw = parsed[key] as List<dynamic>? ?? const [];
      final list =
          raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      return list.isEmpty ? fallback : list;
    }

    return ElderCareRoutine(
      reportTitle: (parsed['reportTitle'] as String?)?.trim().isNotEmpty == true
          ? (parsed['reportTitle'] as String).trim()
          : reportTitle,
      clinicalSummary: (parsed['clinicalSummary'] as String? ?? '').trim(),
      workouts: toList(
        'workouts',
        const ['20-minute gentle walk on flat ground in the morning'],
      ),
      foodGuidance: toList(
        'foodGuidance',
        const ['Warm home-cooked meals with vegetables and dal'],
      ),
      hydrationGoal:
          (parsed['hydrationGoal'] as String?)?.trim().isNotEmpty == true
              ? (parsed['hydrationGoal'] as String).trim()
              : 'Drink 7–8 glasses of water spaced gently through the day.',
      dailyHabits: toList(
        'dailyHabits',
        const ['Take scheduled medicines after meals and rest 30 mins after lunch.'],
      ),
      cautionNote:
          (parsed['cautionNote'] as String?)?.trim().isNotEmpty == true
              ? (parsed['cautionNote'] as String).trim()
              : 'Always follow your doctor\'s prescribed medicines and stop any exercise if dizzy.',
      generatedAt: DateTime.now(),
      uploadedBy: uploadedBy,
      generatedByAi: true,
    );
  }

  String? _extractInteractionText(Map<String, dynamic> body) {
    final steps = body['steps'] as List<dynamic>?;
    if (steps != null) {
      for (final step in steps.reversed) {
        if (step is! Map<String, dynamic>) continue;
        if (step['type'] != 'model_output') continue;
        final content = step['content'] as List<dynamic>? ?? const [];
        for (final item in content) {
          if (item is Map<String, dynamic> && item['type'] == 'text') {
            final text = item['text'] as String?;
            if (text != null && text.trim().isNotEmpty) {
              return text;
            }
          }
        }
      }
    }
    final outputs = body['outputs'] as List<dynamic>?;
    if (outputs != null) {
      for (final item in outputs.reversed) {
        if (item is Map<String, dynamic> && item['text'] is String) {
          return item['text'] as String;
        }
      }
    }
    return body['output_text'] as String?;
  }

  String _stripCodeFences(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      final firstNewline = trimmed.indexOf('\n');
      if (firstNewline != -1) {
        trimmed = trimmed.substring(firstNewline + 1);
      }
      if (trimmed.endsWith('```')) {
        trimmed = trimmed.substring(0, trimmed.length - 3);
      }
    }
    return trimmed.trim();
  }

  String _tryDecodeText(Uint8List? bytes, String fileName) {
    if (bytes == null || bytes.isEmpty) return '';
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.txt') || lower.endsWith('.csv') || lower.endsWith('.md')) {
      return utf8.decode(bytes, allowMalformed: true).trim();
    }
    return '';
  }

  /// Builds a clear spoken summary containing ONLY the health recommendations
  /// (never reading file names, PDF titles, or report headers).
  static String buildRecommendationsOnlySpeech(
    ElderCareRoutine routine, {
    String localeCode = 'en',
  }) {
    final labels = switch (localeCode.toLowerCase()) {
      'hi' => (
          workout: 'व्यायाम और गतिविधि के सुझाव',
          food: 'भोजन और पोषण के सुझाव',
          water: 'पानी और हाइड्रेशन',
          habits: 'दैनिक आदतें',
        ),
      'ml' => (
          workout: 'വ്യായാമ നിർദ്ദേശങ്ങൾ',
          food: 'ഭക്ഷണ നിർദ്ദേശങ്ങൾ',
          water: 'വെള്ളം കുടിക്കേണ്ട വിധം',
          habits: 'ദൈനംദിന ശീലങ്ങൾ',
        ),
      'ta' => (
          workout: 'உடற்பயிற்சி பரிந்துரைகள்',
          food: 'உணவு பரிந்துரைகள்',
          water: 'நீர் மற்றும் நீரேற்றம்',
          habits: 'தினசரி பழக்கங்கள்',
        ),
      _ => (
          workout: 'Workout and movement recommendations',
          food: 'Food and nutrition recommendations',
          water: 'Water and hydration goal',
          habits: 'Daily habits',
        ),
    };

    final parts = <String>[
      if (routine.workouts.isNotEmpty)
        '${labels.workout}: ${routine.workouts.join(', ')}.',
      if (routine.foodGuidance.isNotEmpty)
        '${labels.food}: ${routine.foodGuidance.join(', ')}.',
      if (routine.hydrationGoal.trim().isNotEmpty)
        '${labels.water}: ${routine.hydrationGoal.trim()}.',
      if (routine.dailyHabits.isNotEmpty)
        '${labels.habits}: ${routine.dailyHabits.join(', ')}.',
    ];
    return parts.join(' ');
  }

  /// Translates recommendations into the selected language via Gemini Interactions
  /// when [localeCode] is Hindi, Malayalam, or Tamil (omitting titles & filenames).
  Future<String> formatRecommendationsInLanguage({
    required ElderCareRoutine routine,
    required String localeCode,
    String? overrideApiKey,
  }) async {
    final englishOrLocal = buildRecommendationsOnlySpeech(
      routine,
      localeCode: localeCode,
    );
    final code = localeCode.toLowerCase();
    if (code == 'en' || !enableNetworkCalls) {
      return englishOrLocal;
    }

    final targetLangName = switch (code) {
      'hi' => 'Hindi (हिन्दी)',
      'ml' => 'Malayalam (മലയാളം)',
      'ta' => 'Tamil (தமிழ்)',
      _ => 'English',
    };

    final apiKey = (overrideApiKey ?? '').trim().isNotEmpty
        ? overrideApiKey!.trim()
        : JoseConstants.resolvedDefaultGeminiApiKey;
    if (apiKey.isEmpty) return englishOrLocal;

    try {
      final prompt = '''
Speak ONLY the health recommendations below naturally in $targetLangName for an elderly listener.
IMPORTANT:
- Do NOT read or mention any file name, PDF name, document title, or clinic header.
- Keep it warm, calm, clear, and concise for voice playback.

Workout & movement: ${routine.workouts.join('; ')}
Food & nutrition: ${routine.foodGuidance.join('; ')}
Water & hydration: ${routine.hydrationGoal}
Daily habits: ${routine.dailyHabits.join('; ')}
''';
      final response = await _httpClient
          .post(
            Uri.parse(_interactionsEndpoint),
            headers: <String, String>{
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey,
              'Api-Revision': '2026-05-20',
            },
            body: jsonEncode({
              'model': 'gemini-4-hydrogen',
              'input': [
                {'type': 'text', 'text': prompt},
              ],
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final text = _extractInteractionText(decoded);
        if (text != null && text.trim().isNotEmpty) {
          return text.trim();
        }
      }
    } catch (_) {}

    return englishOrLocal;
  }

  /// Offline/deterministic routine builder tailored to clinical indicators.
  static ElderCareRoutine buildFallbackRoutine({
    required MedicalCardInfo patientProfile,
    required String uploadedBy,
    required String reportTitle,
    required String reportText,
  }) {
    final combined =
        '${patientProfile.conditions} $reportText'.toLowerCase();

    final hasBp =
        combined.contains('bp') ||
        combined.contains('hypertension') ||
        combined.contains('pressure');
    final hasDiabetes =
        combined.contains('diab') ||
        combined.contains('sugar') ||
        combined.contains('hba1c') ||
        combined.contains('glucose');
    final hasJoint =
        combined.contains('knee') ||
        combined.contains('joint') ||
        combined.contains('arthritis');
    final hasCholesterol =
        combined.contains('cholesterol') || combined.contains('lipid');
    final hasKidney =
        combined.contains('kidney') ||
        combined.contains('renal') ||
        combined.contains('creatinine');

    final workouts = <String>[
      if (hasJoint)
        '15-minute seated chair stretches & gentle range-of-motion knee bends'
      else
        '20-minute flat morning or evening walk at an easy, steady pace',
      '5 minutes of slow deep-breathing & shoulder rolls before breakfast',
      if (!hasJoint) 'Light balance exercise holding a sturdy chair back (5 reps)',
    ];

    final foodGuidance = <String>[
      if (hasBp)
        'Keep meals low-salt (avoid pickles, papad & packaged salty snacks).',
      if (hasDiabetes)
        'Prefer small balanced meals with fibre (dal, ragi/oats, leafy greens) and avoid sugary tea or juices.',
      if (hasCholesterol)
        'Use minimal oil in cooking; add walnuts/flaxseeds and steamed vegetables.',
      if (!hasBp && !hasDiabetes && !hasCholesterol)
        'Eat warm, freshly cooked meals with dal, seasonal vegetables, and adequate protein.',
      'Finish dinner 2 hours before bedtime for comfortable digestion.',
    ];

    final hydration = hasKidney
        ? 'Sip moderate water as advised by your doctor (~5–6 small cups evenly spaced); avoid large gulps at night.'
        : 'Drink 7–8 glasses of water spaced calmly across morning & afternoon (keep a bottle near your chair).';

    final dailyHabits = <String>[
      if (hasBp) 'Check blood pressure each morning while seated calmly for 5 minutes.',
      if (hasDiabetes) 'Check fasting / post-meal blood sugar as logged in your clinic chart.',
      'Take morning & evening medicines right on schedule with a glass of water.',
      'Rest for 25–30 minutes after lunch and keep lights dim by 9:30 PM.',
    ];

    final summaryParts = <String>[
      if (hasBp) 'BP management',
      if (hasDiabetes) 'Blood sugar control',
      if (hasCholesterol) 'Heart & lipid balance',
      if (hasJoint) 'Joint-friendly mobility',
    ];
    final summary = summaryParts.isEmpty
        ? 'Balanced senior wellness plan built from "$reportTitle" for ${patientProfile.seniorName}.'
        : 'Focused on ${summaryParts.join(', ')} based on "$reportTitle" for ${patientProfile.seniorName}.';

    return ElderCareRoutine(
      reportTitle: reportTitle,
      clinicalSummary: summary,
      workouts: workouts,
      foodGuidance: foodGuidance,
      hydrationGoal: hydration,
      dailyHabits: dailyHabits,
      cautionNote:
          'Advisory routine only — continue prescribed medicines and avoid exertion if feeling dizzy, breathless, or chest discomfort (Allergy: ${patientProfile.allergies}).',
      generatedAt: DateTime.now(),
      uploadedBy: uploadedBy,
      generatedByAi: false,
    );
  }
}
