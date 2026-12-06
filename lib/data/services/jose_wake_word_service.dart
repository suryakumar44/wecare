import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

import '../../domain/models/jose_models.dart';

/// Pure matcher utility for detecting the "Hey Tom" wake word across English,
/// Malayalam, Hindi, Tamil, and common speech-recognizer approximations.
class WakeWordMatcher {
  const WakeWordMatcher._();

  /// Returns true if [transcript] contains "Hey Tom" / "Tom" (or variant).
  static bool matches(String transcript) {
    final normalized = transcript.toLowerCase().trim();
    if (normalized.isEmpty) return false;

    for (final phrase in JoseConstants.wakeWordPhrases) {
      if (phrase.contains(RegExp(r'[^\x00-\x7F]'))) {
        if (normalized.contains(phrase)) return true;
      } else {
        final pattern = RegExp('\\b${RegExp.escape(phrase)}\\b');
        if (pattern.hasMatch(normalized)) return true;
      }
    }
    return false;
  }

  /// Extracts any immediate command spoken right after "Hey Tom" in the same breath,
  /// e.g. "Hey Tom what is the weather today" -> "what is the weather today".
  static String extractTrailingCommand(String transcript) {
    final trimmed = transcript.trim();
    if (trimmed.isEmpty) return '';

    final sorted = List<String>.from(JoseConstants.wakeWordPhrases)
      ..sort((a, b) => b.length.compareTo(a.length));

    final lower = trimmed.toLowerCase();
    for (final phrase in sorted) {
      if (phrase.contains(RegExp(r'[^\x00-\x7F]'))) {
        final idx = lower.indexOf(phrase);
        if (idx != -1) {
          final after = trimmed.substring(idx + phrase.length).trim();
          return after.replaceFirst(RegExp(r'^[,.:;!?]+\s*'), '').trim();
        }
      } else {
        final match = RegExp('\\b${RegExp.escape(phrase)}\\b').firstMatch(lower);
        if (match != null) {
          final after = trimmed.substring(match.end).trim();
          return after.replaceFirst(RegExp(r'^[,.:;!?]+\s*'), '').trim();
        }
      }
    }
    return '';
  }
}

/// Pure matcher utility for detecting "Goodbye" cues that return Tom to standby.
class GoodbyePhraseMatcher {
  const GoodbyePhraseMatcher._();

  static bool matches(String transcript) {
    final normalized = transcript.toLowerCase().trim();
    if (normalized.isEmpty) return false;

    for (final phrase in JoseConstants.goodbyePhrases) {
      if (phrase.contains(RegExp(r'[^\x00-\x7F]'))) {
        if (normalized.contains(phrase)) return true;
      } else {
        final pattern = RegExp('\\b${RegExp.escape(phrase)}\\b');
        if (pattern.hasMatch(normalized)) return true;
      }
    }
    return false;
  }
}

/// Continuous hybrid wake-word detector for "Hey Tom" on the Home screen.
///
/// Stage 1: Uses on-device Silero VAD (`silero_vad.onnx`) over a single
/// continuous `16 kHz` PCM stream—zero Android `SpeechRecognizer` mic cycling
/// and zero network traffic during silence.
///
/// Stage 2: Runs an instant offline check with the bundled Zipformer ASR on
/// normalized isolated speech, and falls back to `gemini-2.5-flash-lite` audio
/// verification so accented, soft, noisy, or Malayalam/Hindi/Tamil "Hey Tom"
/// wake calls are detected accurately before handing off to Gemini Live.
class JoseWakeWordService {
  JoseWakeWordService({
    bool enablePlatformPlugins = true,
    http.Client? httpClient,
  })  : _enablePlatformPlugins = enablePlatformPlugins,
        _httpClient = httpClient ?? http.Client();

  final bool _enablePlatformPlugins;
  final http.Client _httpClient;

  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _micSub;
  sherpa_onnx.VoiceActivityDetector? _vad;
  sherpa_onnx.OnlineRecognizer? _recognizer;

  final List<double> _vadSampleBuffer = <double>[];

  bool _bindingsInitialized = false;
  bool _modelLoaded = false;
  bool _shouldStayActive = false;
  bool _isStreaming = false;
  bool _handlingTrigger = false;
  bool _inFlightVerify = false;
  bool _permissionGranted = false;
  int? _carryByte;
  int _chunkCount = 0;
  double _windowPeak = 0.0;
  String _apiKey = '';

  void Function(String trailingCommand)? _onWakeDetected;
  void Function(String partialTranscript)? _onHeardTranscript;
  VoidCallback? _onStatusChanged;

  static const int _sampleRate = JoseConstants.inputSampleRate;
  static const int _vadWindowSize = 512;
  static const List<String> _assetFiles = [
    'silero_vad.onnx',
    'encoder.int8.onnx',
    'decoder.int8.onnx',
    'joiner.int8.onnx',
    'tokens.txt',
  ];

  bool get isStandbyEnabled => _shouldStayActive;
  bool get isListening => _enablePlatformPlugins && !kIsWeb && _isStreaming;

  AudioRecorder _ensureRecorder() => _recorder ??= AudioRecorder();

  Future<bool> _ensureMicPermission() async {
    if (!_enablePlatformPlugins || kIsWeb) return false;
    if (_permissionGranted) return true;
    try {
      final status = await Permission.microphone.status;
      if (status.isGranted) {
        _permissionGranted = true;
        return true;
      }
      final req = await Permission.microphone.request();
      _permissionGranted = req.isGranted;
      if (!_permissionGranted) {
        _permissionGranted = await _ensureRecorder().hasPermission();
      }
      return _permissionGranted;
    } catch (_) {
      return false;
    }
  }

  Future<String> _prepareModelDirectory() async {
    final modelDir = Directory('${Directory.systemTemp.path}/wecare_kws');
    if (!await modelDir.exists()) {
      await modelDir.create(recursive: true);
    }
    for (final fileName in _assetFiles) {
      final outFile = File('${modelDir.path}/$fileName');
      if (!await outFile.exists()) {
        final byteData = await rootBundle.load('assets/kws/$fileName');
        await outFile.writeAsBytes(
          byteData.buffer.asUint8List(
            byteData.offsetInBytes,
            byteData.lengthInBytes,
          ),
          flush: true,
        );
      }
    }
    return modelDir.path;
  }

  Future<bool> initialize() async {
    if (!_enablePlatformPlugins || kIsWeb) return false;
    if (_modelLoaded && _vad != null) return true;
    try {
      final okPerm = await _ensureMicPermission();
      if (!okPerm) return false;

      if (!_bindingsInitialized) {
        sherpa_onnx.initBindings();
        _bindingsInitialized = true;
      }

      final dir = await _prepareModelDirectory();
      _vad ??= sherpa_onnx.VoiceActivityDetector(
        config: sherpa_onnx.VadModelConfig(
          sileroVad: sherpa_onnx.SileroVadModelConfig(
            model: '$dir/silero_vad.onnx',
            threshold: 0.35,
            minSilenceDuration: 0.35,
            minSpeechDuration: 0.18,
            windowSize: _vadWindowSize,
            maxSpeechDuration: 4.5,
          ),
          sampleRate: _sampleRate,
          numThreads: 1,
          provider: 'cpu',
          debug: false,
        ),
        bufferSizeInSeconds: 12.0,
      );

      _recognizer ??= sherpa_onnx.OnlineRecognizer(
        sherpa_onnx.OnlineRecognizerConfig(
          feat: const sherpa_onnx.FeatureConfig(
            sampleRate: _sampleRate,
            featureDim: 80,
          ),
          model: sherpa_onnx.OnlineModelConfig(
            transducer: sherpa_onnx.OnlineTransducerModelConfig(
              encoder: '$dir/encoder.int8.onnx',
              decoder: '$dir/decoder.int8.onnx',
              joiner: '$dir/joiner.int8.onnx',
            ),
            tokens: '$dir/tokens.txt',
            numThreads: 2,
            provider: 'cpu',
            debug: false,
          ),
          decodingMethod: 'greedy_search',
          enableEndpoint: false,
        ),
      );

      _modelLoaded = true;
      debugPrint('JoseWakeWordService: SileroVAD + WakeVerifier ready');
      return true;
    } catch (e) {
      debugPrint('JoseWakeWordService: init error: $e');
      return false;
    }
  }

  Future<bool> startStandby({
    required JoseLanguage language,
    required void Function(String trailingCommand) onWakeDetected,
    void Function(String partialTranscript)? onHeardTranscript,
    VoidCallback? onStatusChanged,
    String apiKey = '',
  }) async {
    _onWakeDetected = onWakeDetected;
    _onHeardTranscript = onHeardTranscript;
    _onStatusChanged = onStatusChanged;
    _apiKey = apiKey.trim().isNotEmpty
        ? apiKey.trim()
        : JoseConstants.resolvedDefaultGeminiApiKey;
    _shouldStayActive = true;
    _handlingTrigger = false;
    _inFlightVerify = false;

    if (!_enablePlatformPlugins || kIsWeb) {
      _onStatusChanged?.call();
      return false;
    }

    final ok = await initialize();
    if (!ok || !_shouldStayActive) {
      _shouldStayActive = false;
      _onStatusChanged?.call();
      return false;
    }

    await _beginPcmStream();
    _onStatusChanged?.call();
    return _isStreaming;
  }

  Future<void> _beginPcmStream() async {
    if (!_enablePlatformPlugins || kIsWeb || !_shouldStayActive || _isStreaming) {
      return;
    }
    final recorder = _ensureRecorder();
    try {
      if (await recorder.isRecording()) {
        await recorder.stop();
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
      _carryByte = null;
      _chunkCount = 0;
      _windowPeak = 0.0;
      _vadSampleBuffer.clear();
      _vad?.reset();

      Stream<Uint8List> pcmStream;
      try {
        pcmStream = await recorder.startStream(
          const RecordConfig(
            encoder: AudioEncoder.pcm16bits,
            sampleRate: _sampleRate,
            numChannels: 1,
            echoCancel: false,
            noiseSuppress: false,
            autoGain: false,
            androidConfig: AndroidRecordConfig(
              audioSource: AndroidAudioSource.mic,
              audioManagerMode: AudioManagerMode.modeNormal,
              manageBluetooth: false,
            ),
          ),
        );
      } catch (_) {
        pcmStream = await recorder.startStream(
          const RecordConfig(
            encoder: AudioEncoder.pcm16bits,
            sampleRate: _sampleRate,
            numChannels: 1,
          ),
        );
      }

      _isStreaming = true;
      _micSub = pcmStream.listen(
        _processPcmChunk,
        onError: (Object err) {
          debugPrint('JoseWakeWordService: stream error: $err');
          _isStreaming = false;
          _onStatusChanged?.call();
        },
        onDone: () {
          _isStreaming = false;
          _onStatusChanged?.call();
        },
      );
    } catch (e) {
      debugPrint('JoseWakeWordService: startStream failed: $e');
      _isStreaming = false;
    }
  }

  void _processPcmChunk(Uint8List chunk) {
    if (!_shouldStayActive || _handlingTrigger || _vad == null) {
      return;
    }
    final float32 = _pcm16ToFloat32(chunk);
    if (float32.isEmpty) return;

    _chunkCount += 1;
    if (_chunkCount == 1 || _chunkCount % 60 == 0) {
      debugPrint(
        'JoseWakeWordService: chunk=$_chunkCount bytes=${chunk.length} windowPeak=${_windowPeak.toStringAsFixed(4)}',
      );
      _windowPeak = 0.0;
    }

    _vadSampleBuffer.addAll(float32);
    while (_vadSampleBuffer.length >= _vadWindowSize) {
      final window = Float32List(_vadWindowSize);
      for (var i = 0; i < _vadWindowSize; i++) {
        window[i] = _vadSampleBuffer[i];
      }
      _vadSampleBuffer.removeRange(0, _vadWindowSize);
      _vad!.acceptWaveform(window);
    }

    while (!_vad!.isEmpty()) {
      final segment = _vad!.front();
      _vad!.pop();
      if (_shouldStayActive &&
          !_handlingTrigger &&
          !_inFlightVerify &&
          segment.samples.length >= 4000) {
        unawaited(_evaluateSpeechSegment(segment.samples));
      }
    }
  }

  Future<void> _evaluateSpeechSegment(Float32List rawSamples) async {
    if (!_shouldStayActive || _handlingTrigger || _inFlightVerify) return;
    _inFlightVerify = true;
    try {
      var segPeak = 0.0;
      for (var i = 0; i < rawSamples.length; i++) {
        final av = rawSamples[i].abs();
        if (av > segPeak) segPeak = av;
      }
      if (segPeak < 0.015) return;

      // Uniformly normalize the isolated speech segment so quiet room voices remain crisp.
      final gain = segPeak < 0.70 ? (0.75 / segPeak).clamp(1.0, 6.0) : 1.0;
      final normalized = Float32List(rawSamples.length);
      for (var i = 0; i < rawSamples.length; i++) {
        normalized[i] = (rawSamples[i] * gain).clamp(-1.0, 1.0);
      }

      // Tier 1: Fast offline check using the bundled local Zipformer stream.
      String localText = '';
      if (_recognizer != null) {
        final stream = _recognizer!.createStream();
        try {
          stream.acceptWaveform(samples: normalized, sampleRate: _sampleRate);
          stream.acceptWaveform(
            samples: Float32List(6400),
            sampleRate: _sampleRate,
          );
          while (_recognizer!.isReady(stream)) {
            _recognizer!.decode(stream);
          }
          localText = _recognizer!.getResult(stream).text.trim();
        } finally {
          stream.free();
        }
      }

      debugPrint(
        'JoseWakeWordService: VAD segment ${(rawSamples.length / _sampleRate).toStringAsFixed(2)}s peak=${segPeak.toStringAsFixed(3)} local="$localText"',
      );
      if (localText.isNotEmpty) {
        _onHeardTranscript?.call(localText);
      }

      if (WakeWordMatcher.matches(localText)) {
        final trailing = WakeWordMatcher.extractTrailingCommand(localText);
        debugPrint('JoseWakeWordService: spotted locally "$localText" -> trailing="$trailing"');
        _handlingTrigger = true;
        await _triggerWakeCallback(trailing);
        return;
      }

      // Tier 2: Fast Gemini audio verification for Indian accents & EN/ML/HI/TA wake calls.
      if (_apiKey.isEmpty) return;
      final wavBytes = encodeWav16k(normalized);
      final resp = await _httpClient
          .post(
            Uri.parse(
              'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-lite:generateContent?key=${Uri.encodeQueryComponent(_apiKey)}',
            ),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {
                      'text':
                          'Listen to this short clip. Did the speaker address the assistant "Tom" (e.g. "Hey Tom", "Tom", "Okay Tom", "Hi Tom", "Hello Tom", or Malayalam/Hindi/Tamil equivalents ടോം / टॉम / டாம்)? Reply ONLY JSON {"wake": true/false, "transcript": "...", "command": "ONLY any question or request spoken AFTER Tom, or empty string"}.',
                    },
                    {
                      'inlineData': {
                        'mimeType': 'audio/wav',
                        'data': base64Encode(wavBytes),
                      },
                    },
                  ],
                }
              ],
              'generationConfig': {
                'responseMimeType': 'application/json',
                'maxOutputTokens': 64,
                'thinkingConfig': {'thinkingBudget': 0},
              },
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (!_shouldStayActive || _handlingTrigger) return;
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final outer = jsonDecode(resp.body) as Map<String, dynamic>;
        final candidates = outer['candidates'] as List<dynamic>? ?? const [];
        if (candidates.isNotEmpty) {
          final content =
              (candidates.first as Map<String, dynamic>)['content']
                  as Map<String, dynamic>? ??
              const {};
          final parts = content['parts'] as List<dynamic>? ?? const [];
          if (parts.isNotEmpty) {
            final rawJson =
                ((parts.first as Map<String, dynamic>)['text'] as String? ?? '')
                    .trim();
            debugPrint('JoseWakeWordService: gemini verify=$rawJson');
            final parsed = parseGeminiWakeResult(rawJson);
            if (parsed.transcript.isNotEmpty) {
              _onHeardTranscript?.call(parsed.transcript);
            }
            if (parsed.wake) {
              _handlingTrigger = true;
              await _triggerWakeCallback(parsed.command);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('JoseWakeWordService: segment verify error: $e');
    } finally {
      _inFlightVerify = false;
    }
  }

  /// Parses structured JSON returned by the audio wake verifier.
  @visibleForTesting
  static ({bool wake, String transcript, String command}) parseGeminiWakeResult(
    String rawJson,
  ) {
    try {
      var cleaned = rawJson.trim();
      if (cleaned.startsWith('```')) {
        cleaned = cleaned
            .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
            .replaceFirst(RegExp(r'\s*```$'), '')
            .trim();
      }
      final map = jsonDecode(cleaned) as Map<String, dynamic>;
      final wake = map['wake'] == true;
      final transcript = (map['transcript'] as String? ?? '').trim();
      var command = (map['command'] as String? ?? '').trim();
      // Guard against the model repeating "Tom" / "Hey Tom" inside command when only waking.
      if (WakeWordMatcher.matches(command)) {
        final stripped = WakeWordMatcher.extractTrailingCommand(command);
        if (stripped.isEmpty) {
          command = '';
        } else {
          command = stripped;
        }
      }
      return (wake: wake, transcript: transcript, command: command);
    } catch (_) {
      return (wake: false, transcript: '', command: '');
    }
  }

  /// Encodes mono `16 kHz` float32 samples into a standard PCM16 WAV byte array.
  @visibleForTesting
  static Uint8List encodeWav16k(Float32List samples) {
    final pcmLen = samples.length * 2;
    final bd = ByteData(44 + pcmLen);
    void writeAscii(int off, String s) {
      for (var i = 0; i < s.length; i++) {
        bd.setUint8(off + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    bd.setUint32(4, 36 + pcmLen, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    bd.setUint32(16, 16, Endian.little);
    bd.setUint16(20, 1, Endian.little);
    bd.setUint16(22, 1, Endian.little);
    bd.setUint32(24, _sampleRate, Endian.little);
    bd.setUint32(28, _sampleRate * 2, Endian.little);
    bd.setUint16(32, 2, Endian.little);
    bd.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    bd.setUint32(40, pcmLen, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      final clamped = samples[i].clamp(-1.0, 1.0);
      bd.setInt16(44 + i * 2, (clamped * 32767.0).round(), Endian.little);
    }
    return bd.buffer.asUint8List();
  }

  Float32List _pcm16ToFloat32(Uint8List rawBytes) {
    Uint8List alignedBytes = rawBytes;
    if (_carryByte != null) {
      alignedBytes = Uint8List(rawBytes.length + 1);
      alignedBytes[0] = _carryByte!;
      alignedBytes.setRange(1, alignedBytes.length, rawBytes);
      _carryByte = null;
    }
    if (alignedBytes.length.isOdd) {
      _carryByte = alignedBytes[alignedBytes.length - 1];
      alignedBytes = Uint8List.sublistView(alignedBytes, 0, alignedBytes.length - 1);
    }

    final sampleCount = alignedBytes.length ~/ 2;
    if (sampleCount == 0) return Float32List(0);

    final byteData = ByteData.sublistView(alignedBytes);
    final samples = Float32List(sampleCount);
    var maxAbs = 0.0;
    for (var i = 0; i < sampleCount; i++) {
      final v = byteData.getInt16(i * 2, Endian.little) / 32768.0;
      samples[i] = v;
      final av = v.abs();
      if (av > maxAbs) maxAbs = av;
    }
    if (maxAbs > _windowPeak) _windowPeak = maxAbs;
    return samples;
  }

  Future<void> _triggerWakeCallback(String trailingCommand) async {
    await stopStandby();
    if (_enablePlatformPlugins && !kIsWeb) {
      // Allow Android AudioRecord HAL to release mic cleanly before Gemini Live captures.
      await Future<void>.delayed(const Duration(milliseconds: 220));
    }
    _handlingTrigger = false;
    _onWakeDetected?.call(trailingCommand);
  }

  Future<void> stopStandby() async {
    _shouldStayActive = false;
    _isStreaming = false;
    _carryByte = null;
    _vadSampleBuffer.clear();
    final sub = _micSub;
    _micSub = null;
    await sub?.cancel();
    if (_enablePlatformPlugins && !kIsWeb && _recorder != null) {
      try {
        if (await _recorder!.isRecording()) {
          await _recorder!.stop();
        }
      } catch (_) {}
    }
    _onStatusChanged?.call();
  }

  /// Exposed for unit/widget tests to simulate a recognized wake-word phrase
  /// cleanly without requiring a physical microphone.
  @visibleForTesting
  Future<void> simulateWakePhraseForTest(String recognizedTranscript) async {
    if (!WakeWordMatcher.matches(recognizedTranscript)) return;
    final trailing = WakeWordMatcher.extractTrailingCommand(recognizedTranscript);
    await stopStandby();
    _onWakeDetected?.call(trailing);
  }

  Future<void> dispose() async {
    await stopStandby();
    if (_vad != null) {
      try {
        _vad!.free();
      } catch (_) {}
      _vad = null;
    }
    if (_recognizer != null) {
      try {
        _recognizer!.free();
      } catch (_) {}
      _recognizer = null;
    }
    if (_recorder != null) {
      try {
        await _recorder!.dispose();
      } catch (_) {}
      _recorder = null;
    }
    _modelLoaded = false;
  }
}
