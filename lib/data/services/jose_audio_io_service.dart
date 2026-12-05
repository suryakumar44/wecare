import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
import 'package:record/record.dart' hide IosAudioCategory;

import '../../domain/models/jose_models.dart';

/// Handles low-latency 16kHz PCM microphone capture and 24kHz PCM playback
/// required by the Gemini Live API, with hardware AEC configuration and a
/// playback-aware echo guard so Jose never hears or replies to its own output.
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

  DateTime _estimatedPlaybackEnd = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _echoTailUntil = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _echoTailTimer;

  static const Duration _echoTailDuration = Duration(milliseconds: 550);

  VoidCallback? onPlaybackFinished;

  bool get platformEnabled => _enablePlatformPlugins;
  bool get isCapturing => _isCapturing;
  bool get isModelSpeaking => _isModelSpeaking;

  /// True while speaker output is playing or within the post-playback echo tail.
  bool get isEchoGuardActive =>
      _isModelSpeaking || DateTime.now().isBefore(_echoTailUntil);

  AudioRecorder _ensureRecorder() => _recorder ??= AudioRecorder();

  Future<void> initPlayer() async {
    if (!_enablePlatformPlugins || kIsWeb || _playerInitialized) return;
    await FlutterPcmSound.setup(
      sampleRate: JoseConstants.outputSampleRate,
      channelCount: JoseConstants.audioChannels,
      iosAudioCategory: IosAudioCategory.playAndRecord,
    );
    await FlutterPcmSound.setFeedThreshold(JoseConstants.outputSampleRate ~/ 10);
    FlutterPcmSound.setFeedCallback((int remainingFrames) {
      _drainPlaybackQueue();
      if (_playbackQueue.isEmpty && remainingFrames == 0 && _isModelSpeaking) {
        _estimatedPlaybackEnd = DateTime.now();
        _scheduleEchoTailClear(_echoTailDuration);
      }
    });
    _playerInitialized = true;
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

  /// Enqueues incoming 24kHz mono 16-bit PCM bytes from Gemini Live for playback.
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

    _playbackQueue.add(pcm24kBytes);
    _isModelSpeaking = true;
    FlutterPcmSound.start();
    _drainPlaybackQueue();

    final remainingPlay = _estimatedPlaybackEnd.difference(now);
    _scheduleEchoTailClear(remainingPlay + _echoTailDuration);
  }

  void _scheduleEchoTailClear(Duration delay) {
    _echoTailTimer?.cancel();
    final safeDelay = delay.isNegative ? Duration.zero : delay;
    _echoTailUntil = DateTime.now().add(safeDelay);
    _echoTailTimer = Timer(safeDelay, () {
      if (_playbackQueue.isEmpty) {
        _isModelSpeaking = false;
        _echoTailUntil = DateTime.fromMillisecondsSinceEpoch(0);
        onPlaybackFinished?.call();
      }
    });
  }

  void _drainPlaybackQueue() {
    if (_isFeeding || _playbackQueue.isEmpty) return;
    _isFeeding = true;
    try {
      while (_playbackQueue.isNotEmpty) {
        final chunk = _playbackQueue.removeFirst();
        final usableLen = chunk.length - (chunk.length % 2);
        if (usableLen <= 0) continue;
        final aligned = usableLen == chunk.length
            ? chunk
            : Uint8List.sublistView(chunk, 0, usableLen);
        FlutterPcmSound.feed(PcmArrayInt16.fromList(_bytesToInt16List(aligned)));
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
  Future<void> interruptPlayback() async {
    _echoTailTimer?.cancel();
    _playbackQueue.clear();
    _isModelSpeaking = false;
    _estimatedPlaybackEnd = DateTime.fromMillisecondsSinceEpoch(0);
    _echoTailUntil = DateTime.fromMillisecondsSinceEpoch(0);
    if (_enablePlatformPlugins && !kIsWeb && _playerInitialized) {
      await FlutterPcmSound.release();
      _playerInitialized = false;
      await initPlayer();
    }
  }

  Future<void> dispose() async {
    _echoTailTimer?.cancel();
    await stopCapture();
    _playbackQueue.clear();
    _isModelSpeaking = false;
    if (_enablePlatformPlugins && !kIsWeb && _playerInitialized) {
      await FlutterPcmSound.release();
      _playerInitialized = false;
    }
    if (_recorder != null) {
      await _recorder!.dispose();
      _recorder = null;
    }
  }
}
