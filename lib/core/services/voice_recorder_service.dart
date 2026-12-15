/// Voice recording service abstraction and `package:record` implementation
/// with live amplitude streaming, haptic feedback, and a 3-minute cap (§5.3).
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

/// Maximum voice note length: 3 minutes (§5.3).
const Duration kMaxVoiceNoteDuration = Duration(minutes: 3);

/// Live state emitted while recording a voice note.
final class VoiceRecordingProgress {
  const VoiceRecordingProgress({
    required this.elapsed,
    required this.normalizedLevel,
  });

  final Duration elapsed;

  /// Normalized microphone input level in `[0.0, 1.0]`.
  final double normalizedLevel;
}

/// Result returned when a recording stops.
final class CompletedVoiceRecording {
  const CompletedVoiceRecording({
    required this.filePath,
    required this.durationMs,
    required this.reachedMaxDuration,
  });

  final String filePath;
  final int durationMs;
  final bool reachedMaxDuration;
}

abstract interface class VoiceRecorderService {
  /// Allocates a new target audio file path before starting recording.
  Future<String> prepareTargetFilePath();

  /// Checks and requests microphone permission if needed.
  Future<bool> hasMicrophonePermission();

  /// Starts recording into [filePath].
  ///
  /// Calls [onMaxDurationReached] automatically if the recording hits
  /// [kMaxVoiceNoteDuration].
  Future<void> startRecording({
    required String filePath,
    required void Function() onMaxDurationReached,
  });

  /// Stops the active recording and returns the completed file details.
  Future<CompletedVoiceRecording?> stopRecording({
    bool reachedMaxDuration = false,
  });

  /// Stream of live amplitude & elapsed duration updates while recording.
  Stream<VoiceRecordingProgress> get progressStream;

  bool get isRecording;

  Future<void> dispose();
}

final class RecordVoiceRecorderService implements VoiceRecorderService {
  RecordVoiceRecorderService({
    AudioRecorder? recorder,
    this._uuid = const Uuid(),
  }) : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  final Uuid _uuid;

  final StreamController<VoiceRecordingProgress> _progressController =
      StreamController<VoiceRecordingProgress>.broadcast();

  Timer? _tickTimer;
  DateTime? _startedAt;
  String? _activeFilePath;
  bool _isRecording = false;
  void Function()? _onMaxDurationReached;

  @override
  Stream<VoiceRecordingProgress> get progressStream =>
      _progressController.stream;

  @override
  bool get isRecording => _isRecording;

  @override
  Future<String> prepareTargetFilePath() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final notesDir = Directory(p.join(docsDir.path, 'voice_notes'));
    if (!notesDir.existsSync()) {
      await notesDir.create(recursive: true);
    }
    return p.join(notesDir.path, 'note_${_uuid.v4()}.m4a');
  }

  @override
  Future<bool> hasMicrophonePermission() async {
    return _recorder.hasPermission();
  }

  @override
  Future<void> startRecording({
    required String filePath,
    required void Function() onMaxDurationReached,
  }) async {
    if (_isRecording) return;

    await HapticFeedback.mediumImpact();
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: filePath,
    );

    _activeFilePath = filePath;
    _startedAt = DateTime.now();
    _isRecording = true;
    _onMaxDurationReached = onMaxDurationReached;

    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(milliseconds: 120), (_) async {
      if (!_isRecording || _startedAt == null) return;
      final elapsed = DateTime.now().difference(_startedAt!);
      if (elapsed >= kMaxVoiceNoteDuration) {
        final callback = _onMaxDurationReached;
        _onMaxDurationReached = null;
        callback?.call();
        return;
      }
      double level = 0.15;
      try {
        final amp = await _recorder.getAmplitude();
        // dBFS typically ranges from -50 dB (quiet) to 0 dB (loud).
        final clampedDb = amp.current.clamp(-50.0, 0.0);
        level = ((clampedDb + 50.0) / 50.0).clamp(0.08, 1.0);
      } on Object {
        level = 0.2;
      }
      if (!_progressController.isClosed) {
        _progressController.add(
          VoiceRecordingProgress(
            elapsed: elapsed,
            normalizedLevel: level,
          ),
        );
      }
    });
  }

  @override
  Future<CompletedVoiceRecording?> stopRecording({
    bool reachedMaxDuration = false,
  }) async {
    if (!_isRecording) return null;
    _tickTimer?.cancel();
    _tickTimer = null;
    _isRecording = false;
    _onMaxDurationReached = null;

    final startedAt = _startedAt ?? DateTime.now();
    _startedAt = null;
    final fallbackPath = _activeFilePath;
    _activeFilePath = null;

    await HapticFeedback.lightImpact();

    String? recordedPath;
    try {
      recordedPath = await _recorder.stop();
    } on Object {
      recordedPath = fallbackPath;
    }

    final finalPath = recordedPath ?? fallbackPath;
    if (finalPath == null) return null;

    final durationMs = DateTime.now()
        .difference(startedAt)
        .inMilliseconds
        .clamp(500, kMaxVoiceNoteDuration.inMilliseconds);

    return CompletedVoiceRecording(
      filePath: finalPath,
      durationMs: durationMs,
      reachedMaxDuration: reachedMaxDuration,
    );
  }

  @override
  Future<void> dispose() async {
    _tickTimer?.cancel();
    await _progressController.close();
    await _recorder.dispose();
  }
}
