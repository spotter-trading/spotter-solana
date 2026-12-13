/// Audio playback service abstraction and `just_audio` implementation for
/// replaying recorded voice notes (§5.3).
library;

import 'dart:async';

import 'package:just_audio/just_audio.dart';

final class VoicePlaybackState {
  const VoicePlaybackState({
    this.playingNoteId,
    this.isPlaying = false,
  });

  final String? playingNoteId;
  final bool isPlaying;
}

abstract interface class VoiceAudioPlayerService {
  Stream<VoicePlaybackState> get stateStream;
  VoicePlaybackState get currentState;

  Future<void> togglePlay({
    required String noteId,
    required String filePath,
  });

  Future<void> stop();
  Future<void> dispose();
}

final class JustAudioPlayerService implements VoiceAudioPlayerService {
  JustAudioPlayerService({AudioPlayer? player})
      : _player = player ?? AudioPlayer() {
    _sub = _player.playerStateStream.listen((playerState) {
      if (playerState.processingState == ProcessingState.completed) {
        _player.seek(Duration.zero);
        _player.pause();
        _updateState(
          const VoicePlaybackState(playingNoteId: null, isPlaying: false),
        );
      } else {
        _updateState(
          VoicePlaybackState(
            playingNoteId: _currentNoteId,
            isPlaying: playerState.playing,
          ),
        );
      }
    });
  }

  final AudioPlayer _player;
  StreamSubscription<PlayerState>? _sub;
  String? _currentNoteId;
  VoicePlaybackState _currentState = const VoicePlaybackState();

  final StreamController<VoicePlaybackState> _stateController =
      StreamController<VoicePlaybackState>.broadcast();

  void _updateState(VoicePlaybackState next) {
    _currentState = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  @override
  Stream<VoicePlaybackState> get stateStream => _stateController.stream;

  @override
  VoicePlaybackState get currentState => _currentState;

  @override
  Future<void> togglePlay({
    required String noteId,
    required String filePath,
  }) async {
    if (_currentNoteId == noteId && _player.playing) {
      await _player.pause();
      _updateState(
        VoicePlaybackState(playingNoteId: noteId, isPlaying: false),
      );
      return;
    }

    if (_currentNoteId != noteId) {
      _currentNoteId = noteId;
      await _player.setFilePath(filePath);
    }
    _updateState(
      VoicePlaybackState(playingNoteId: noteId, isPlaying: true),
    );
    await _player.play();
  }

  @override
  Future<void> stop() async {
    _currentNoteId = null;
    await _player.stop();
    _updateState(const VoicePlaybackState());
  }

  @override
  Future<void> dispose() async {
    await _sub?.cancel();
    await _stateController.close();
    await _player.dispose();
  }
}

final class NoopVoiceAudioPlayerService implements VoiceAudioPlayerService {
  final StreamController<VoicePlaybackState> _controller =
      StreamController<VoicePlaybackState>.broadcast();
  VoicePlaybackState _state = const VoicePlaybackState();

  @override
  Stream<VoicePlaybackState> get stateStream => _controller.stream;

  @override
  VoicePlaybackState get currentState => _state;

  @override
  Future<void> togglePlay({
    required String noteId,
    required String filePath,
  }) async {
    if (_state.playingNoteId == noteId && _state.isPlaying) {
      _state = VoicePlaybackState(playingNoteId: noteId, isPlaying: false);
    } else {
      _state = VoicePlaybackState(playingNoteId: noteId, isPlaying: true);
    }
    if (!_controller.isClosed) {
      _controller.add(_state);
    }
  }

  @override
  Future<void> stop() async {
    _state = const VoicePlaybackState();
    if (!_controller.isClosed) {
      _controller.add(_state);
    }
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}
