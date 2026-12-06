import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
import 'package:record/record.dart' hide IosAudioCategory;

import '../../domain/models/jose_models.dart';

/// Handles low-latency 16kHz PCM microphone capture and 24kHz PCM playback
/// required by the Gemini Live API, with hardware AEC configuration, a
/// playback-aware echo guard, and a 250ms output jitter prebuffer so long
/// spoken responses (such as Daily Health Routine readouts) play smoothly.
class JoseAudioIoService {
  JoseAudioIoService({bool enablePlatformPlugins = true})
      : _enablePlatformPlugins = enablePlatformPlugins;

  final bool _enablePlatformPlugins;
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _micSub;

  final Queue<Uint8List> _playbackQueue = Queue<Uint8List>();
  bool _playerInitialized = false;
  bool _isFeeding = false;
  bool _isCapturing = false;
  bool _isModelSpeaking = false;
  bool _isPlaybackStarted = false;
  int _queuedBytes = 0;
  int? _playbackCarryByte;

  DateTime _estimatedPlaybackEnd = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _echoTailUntil = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _echoTailTimer;
  Timer? _prebufferTimer;

  static const MethodChannel _androidPcmChannel =
      MethodChannel('com.example.wecare/pcm_stream');
  static const Duration _echoTailDuration = Duration(milliseconds: 900);
  static const int _prebufferTargetSamples = 6000; // 250 ms at 24 kHz
  static const int _feedThresholdSamples = 6000; // 250 ms (> Android AudioTrack min)

  VoidCallback? onPlaybackFinished;

  bool get _useAndroidNativeStream =>
      _enablePlatformPlugins &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  bool get platformEnabled => _enablePlatformPlugins;
  bool get isCapturing => _isCapturing;
  bool get isModelSpeaking => _isModelSpeaking;

  /// True while speaker output is playing or within the post-playback echo tail.
  bool get isEchoGuardActive =>
      _isModelSpeaking || DateTime.now().isBefore(_echoTailUntil);

  AudioRecorder _ensureRecorder() => _recorder ??= AudioRecorder();

  Future<void> initPlayer() async {
    if (!_enablePlatformPlugins || kIsWeb || _playerInitialized) return;
    if (_useAndroidNativeStream) {
      _androidPcmChannel.setMethodCallHandler(_handleAndroidPcmCall);
      await _androidPcmChannel.invokeMethod<void>('pcmInit', {
        'sampleRate': JoseConstants.outputSampleRate,
        'channelCount': JoseConstants.audioChannels,
      });
      _playerInitialized = true;
      return;
    }

    await FlutterPcmSound.setLogLevel(LogLevel.none);
    await FlutterPcmSound.setup(
      sampleRate: JoseConstants.outputSampleRate,
      channelCount: JoseConstants.audioChannels,
      iosAudioCategory: IosAudioCategory.playAndRecord,
    );
    await FlutterPcmSound.setFeedThreshold(_feedThresholdSamples);
    FlutterPcmSound.setFeedCallback((int remainingFrames) {
      _drainPlaybackQueue();
      if (_playbackQueue.isEmpty && remainingFrames == 0 && _isModelSpeaking) {
        _isPlaybackStarted = false;
        _estimatedPlaybackEnd = DateTime.now();
        _scheduleEchoTailClear(_echoTailDuration);
      }
    });
    _playerInitialized = true;
  }

  Future<dynamic> _handleAndroidPcmCall(MethodCall call) async {
    if (call.method == 'onPcmPlaybackIdle' && _isModelSpeaking) {
      _estimatedPlaybackEnd = DateTime.now();
      _scheduleEchoTailClear(_echoTailDuration);
    }
    return null;
  }

  Future<void> startCapture({
    required void Function(Uint8List pcm16kChunk) onAudioChunk,
    void Function(Object error)? onError,
  }) async {
    if (!_enablePlatformPlugins || _isCapturing) return;
    final recorder = _ensureRecorder();
    final hasPerm = await recorder.hasPermission();
    if (!hasPerm) {
      throw StateError('Microphone permission not granted.');
    }

    Stream<Uint8List> stream;
    try {
      stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: JoseConstants.inputSampleRate,
          numChannels: JoseConstants.audioChannels,
          echoCancel: true,
          noiseSuppress: true,
          autoGain: true,
          androidConfig: AndroidRecordConfig(
            audioSource: AndroidAudioSource.voiceRecognition,
            audioManagerMode: AudioManagerMode.modeNormal,
            manageBluetooth: false,
          ),
        ),
      );
    } catch (_) {
      // Fallback for devices whose HAL rejects hardware voiceRecognition/AEC.
      stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: JoseConstants.inputSampleRate,
          numChannels: JoseConstants.audioChannels,
        ),
      );
    }

    _isCapturing = true;
    _micSub = stream.listen(
      onAudioChunk,
      onError: (Object err) {
        onError?.call(err);
      },
    );
  }

  Future<void> stopCapture() async {
    _isCapturing = false;
    await _micSub?.cancel();
    _micSub = null;
    if (_enablePlatformPlugins && _recorder != null) {
      try {
        if (await _recorder!.isRecording()) {
          await _recorder!.stop();
        }
      } catch (_) {}
    }
  }

  /// Enqueues incoming 24kHz mono 16-bit PCM bytes from Gemini Live for playback,
  /// using a 250ms jitter prebuffer at the start of each spoken turn.
  Future<void> enqueueOutputAudio(Uint8List pcm24kBytes) async {
    if (!_enablePlatformPlugins || kIsWeb || pcm24kBytes.isEmpty) return;
    await initPlayer();

    final now = DateTime.now();
    final sampleCount = pcm24kBytes.length ~/ 2;
    final chunkMicros =
        (sampleCount * 1000000) ~/ JoseConstants.outputSampleRate;
    final baseTime =
        now.isAfter(_estimatedPlaybackEnd) ? now : _estimatedPlaybackEnd;
    _estimatedPlaybackEnd = baseTime.add(Duration(microseconds: chunkMicros));

    _isModelSpeaking = true;

    if (_useAndroidNativeStream) {
      _prebufferTimer ??= Timer(
        const Duration(milliseconds: 180),
        flushPlaybackBuffer,
      );
      await _androidPcmChannel.invokeMethod<void>('pcmFeed', {
        'bytes': pcm24kBytes,
      });
      final remainingPlay = _estimatedPlaybackEnd.difference(now);
      _scheduleEchoTailClear(remainingPlay + _echoTailDuration);
      return;
    }

    _playbackQueue.add(pcm24kBytes);
    _queuedBytes += pcm24kBytes.length;

    final queuedSamples = _queuedBytes ~/ 2;
    if (!_isPlaybackStarted) {
      if (queuedSamples >= _prebufferTargetSamples) {
        flushPlaybackBuffer();
      } else {
        _prebufferTimer ??= Timer(
          const Duration(milliseconds: 180),
          flushPlaybackBuffer,
        );
      }
    } else {
      _drainPlaybackQueue();
    }

    final remainingPlay = _estimatedPlaybackEnd.difference(now);
    _scheduleEchoTailClear(remainingPlay + _echoTailDuration);
  }

  /// Forces any prebuffered PCM audio chunks to begin playing immediately.
  void flushPlaybackBuffer() {
    _prebufferTimer?.cancel();
    _prebufferTimer = null;
    if (!_enablePlatformPlugins || kIsWeb) return;
    if (_useAndroidNativeStream) {
      if (_playerInitialized) {
        unawaited(_androidPcmChannel.invokeMethod<void>('pcmFlush'));
      }
      return;
    }
    if (_playbackQueue.isEmpty) return;
    final needsStart = !_isPlaybackStarted;
    _isPlaybackStarted = true;
    _drainPlaybackQueue();
    if (needsStart) {
      FlutterPcmSound.start();
    }
  }

  void _scheduleEchoTailClear(Duration delay) {
    _echoTailTimer?.cancel();
    final safeDelay = delay.isNegative ? Duration.zero : delay;
    _echoTailUntil = DateTime.now().add(safeDelay);
    _echoTailTimer = Timer(safeDelay, () {
      if (_playbackQueue.isEmpty) {
        _isModelSpeaking = false;
        _isPlaybackStarted = false;
        _echoTailUntil = DateTime.fromMillisecondsSinceEpoch(0);
        onPlaybackFinished?.call();
      }
    });
  }

  void _drainPlaybackQueue() {
    if (_isFeeding || _playbackQueue.isEmpty) return;
    _isFeeding = true;
    try {
      final totalBytes = _queuedBytes + (_playbackCarryByte != null ? 1 : 0);
      if (totalBytes < 2) return;

      var bytes = Uint8List(totalBytes);
      var offset = 0;
      if (_playbackCarryByte != null) {
        bytes[offset++] = _playbackCarryByte!;
        _playbackCarryByte = null;
      }
      while (_playbackQueue.isNotEmpty) {
        final chunk = _playbackQueue.removeFirst();
        bytes.setRange(offset, offset + chunk.length, chunk);
        offset += chunk.length;
      }
      _queuedBytes = 0;

      if (bytes.length.isOdd) {
        _playbackCarryByte = bytes[bytes.length - 1];
        bytes = Uint8List.sublistView(bytes, 0, bytes.length - 1);
      }
      if (bytes.isNotEmpty) {
        final pcm = Endian.host == Endian.little
            ? PcmArrayInt16(bytes: ByteData.sublistView(bytes))
            : PcmArrayInt16.fromList(_bytesToInt16List(bytes));
        FlutterPcmSound.feed(pcm);
      }
    } finally {
      _isFeeding = false;
    }
  }

  List<int> _bytesToInt16List(Uint8List bytes) {
    final byteData = ByteData.sublistView(bytes);
    final count = bytes.length ~/ 2;
    return List<int>.generate(
      count,
      (i) => byteData.getInt16(i * 2, Endian.little),
      growable: false,
    );
  }

  /// Immediately clears queued audio when interrupted.
  Future<void> interruptPlayback({bool reinitPlayer = true}) async {
    _echoTailTimer?.cancel();
    _prebufferTimer?.cancel();
    _prebufferTimer = null;
    _playbackQueue.clear();
    _queuedBytes = 0;
    _playbackCarryByte = null;
    _isModelSpeaking = false;
    _isPlaybackStarted = false;
    _estimatedPlaybackEnd = DateTime.fromMillisecondsSinceEpoch(0);
    _echoTailUntil = DateTime.fromMillisecondsSinceEpoch(0);
    if (_enablePlatformPlugins && !kIsWeb && _playerInitialized) {
      if (_useAndroidNativeStream) {
        await _androidPcmChannel.invokeMethod<void>('pcmInterrupt');
        return;
      }
      await FlutterPcmSound.release();
      _playerInitialized = false;
      if (reinitPlayer) {
        await initPlayer();
      }
    }
  }

  Future<void> dispose() async {
    _echoTailTimer?.cancel();
    _prebufferTimer?.cancel();
    _prebufferTimer = null;
    await stopCapture();
    _playbackQueue.clear();
    _queuedBytes = 0;
    _playbackCarryByte = null;
    _isModelSpeaking = false;
    _isPlaybackStarted = false;
    if (_enablePlatformPlugins && !kIsWeb && _playerInitialized) {
      if (_useAndroidNativeStream) {
        _androidPcmChannel.setMethodCallHandler(null);
        await _androidPcmChannel.invokeMethod<void>('pcmRelease');
        _playerInitialized = false;
      } else {
        await FlutterPcmSound.release();
        _playerInitialized = false;
      }
    }
    if (_recorder != null) {
      await _recorder!.dispose();
      _recorder = null;
    }
  }
}
