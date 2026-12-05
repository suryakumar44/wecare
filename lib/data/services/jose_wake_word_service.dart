import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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

/// Continuous on-device Sherpa-ONNX streaming wake-word detector for "Hey Tom"
/// on the Home screen.
///
/// Uses a single low-power 16kHz PCM audio stream fed into an offline Zipformer
/// [sherpa_onnx.OnlineRecognizer] (`greedy_search`) paired with
/// [WakeWordMatcher], avoiding Android's 5-second `SpeechRecognizer` cycling and
/// catching natural accented speech cleanly before handing off to Gemini Live.
class JoseWakeWordService {
  JoseWakeWordService({bool enablePlatformPlugins = true})
      : _enablePlatformPlugins = enablePlatformPlugins;

  final bool _enablePlatformPlugins;

  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _micSub;
  sherpa_onnx.OnlineRecognizer? _recognizer;
  sherpa_onnx.OnlineStream? _stream;

  bool _bindingsInitialized = false;
  bool _modelLoaded = false;
  bool _shouldStayActive = false;
  bool _isStreaming = false;
  bool _handlingTrigger = false;
  bool _permissionGranted = false;
  int? _carryByte;
  int _chunkCount = 0;
  double _windowPeak = 0.0;
  String _lastHeardText = '';
  String _pendingWakeTranscript = '';
  Timer? _wakeDispatchTimer;

  void Function(String trailingCommand)? _onWakeDetected;
  void Function(String partialTranscript)? _onHeardTranscript;
  VoidCallback? _onStatusChanged;

  static const int _sampleRate = JoseConstants.inputSampleRate;
  static const List<String> _asrAssetFiles = [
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
    for (final fileName in _asrAssetFiles) {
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
    if (_modelLoaded && _recognizer != null && _stream != null) return true;
    try {
      final okPerm = await _ensureMicPermission();
      if (!okPerm) return false;

      if (!_bindingsInitialized) {
        sherpa_onnx.initBindings();
        _bindingsInitialized = true;
      }

      final dir = await _prepareModelDirectory();
      final config = sherpa_onnx.OnlineRecognizerConfig(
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
        enableEndpoint: true,
        rule1MinTrailingSilence: 1.8,
        rule2MinTrailingSilence: 0.75,
        rule3MinUtteranceLength: 10.0,
      );

      _recognizer ??= sherpa_onnx.OnlineRecognizer(config);
      _stream ??= _recognizer!.createStream();
      _modelLoaded = true;
      debugPrint('JoseWakeWordService: OnlineRecognizer ready');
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
  }) async {
    _onWakeDetected = onWakeDetected;
    _onHeardTranscript = onHeardTranscript;
    _onStatusChanged = onStatusChanged;
    _shouldStayActive = true;
    _handlingTrigger = false;
    _pendingWakeTranscript = '';
    _lastHeardText = '';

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
      _lastHeardText = '';
      _pendingWakeTranscript = '';
      _wakeDispatchTimer?.cancel();
      _recognizer?.reset(_stream!);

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
    if (!_shouldStayActive || _handlingTrigger || _recognizer == null || _stream == null) {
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

    _stream!.acceptWaveform(samples: float32, sampleRate: _sampleRate);
    while (_recognizer!.isReady(_stream!)) {
      _recognizer!.decode(_stream!);
    }

    final result = _recognizer!.getResult(_stream!);
    final text = result.text.trim();
    if (text.isNotEmpty && text != _lastHeardText) {
      _lastHeardText = text;
      debugPrint('JoseWakeWordService: heard "$text"');
      _onHeardTranscript?.call(text);

      if (WakeWordMatcher.matches(text)) {
        _pendingWakeTranscript = text;
        _wakeDispatchTimer?.cancel();
        _wakeDispatchTimer = Timer(const Duration(milliseconds: 350), () {
          if (_shouldStayActive && !_handlingTrigger && _pendingWakeTranscript.isNotEmpty) {
            _commitWakeTrigger();
          }
        });
      }
    }

    if (_recognizer!.isEndpoint(_stream!)) {
      if (_pendingWakeTranscript.isNotEmpty) {
        _commitWakeTrigger();
        return;
      }
      _recognizer!.reset(_stream!);
      _lastHeardText = '';
    }
  }

  void _commitWakeTrigger() {
    if (_handlingTrigger) return;
    _wakeDispatchTimer?.cancel();
    _wakeDispatchTimer = null;
    final transcript = _pendingWakeTranscript;
    _pendingWakeTranscript = '';
    _lastHeardText = '';
    final trailing = WakeWordMatcher.extractTrailingCommand(transcript);
    debugPrint('JoseWakeWordService: spotted "$transcript" -> trailing="$trailing"');
    _recognizer?.reset(_stream!);
    _handlingTrigger = true;
    unawaited(_triggerWakeCallback(trailing));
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
    _lastHeardText = '';
    _pendingWakeTranscript = '';
    _wakeDispatchTimer?.cancel();
    _wakeDispatchTimer = null;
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
    if (_stream != null) {
      try {
        _stream!.free();
      } catch (_) {}
      _stream = null;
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
