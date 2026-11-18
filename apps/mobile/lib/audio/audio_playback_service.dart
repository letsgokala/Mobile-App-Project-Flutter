import 'dart:async';

import 'package:just_audio/just_audio.dart';

import 'audio_models.dart';

abstract interface class AudioPlaybackService {
  Stream<AudioPlaybackSnapshot> get events;

  Future<void> play(RecordedAudio clip);

  Future<void> pause();

  Future<void> resume();

  Future<void> stop();

  Future<void> seek(Duration position);

  Future<void> dispose();
}

class JustAudioPlaybackService implements AudioPlaybackService {
  final StreamController<AudioPlaybackSnapshot> _events =
      StreamController<AudioPlaybackSnapshot>.broadcast();

  AudioPlayer? _player;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  AudioPlaybackSnapshot _snapshot = const AudioPlaybackSnapshot();
  bool _hasSource = false;
  bool _disposed = false;

  AudioPlayer get _engine {
    if (_disposed) throw StateError('Audio playback service is disposed.');
    return _player ??= _createPlayer();
  }

  @override
  Stream<AudioPlaybackSnapshot> get events => _events.stream;

  @override
  Future<void> play(RecordedAudio clip) async {
    final player = _engine;
    try {
      await player.setFilePath(clip.path);
      _hasSource = true;
      await player.seek(Duration.zero);
      _emit(
        AudioPlaybackSnapshot(
          status: AudioPlaybackStatus.playing,
          duration: clip.duration,
        ),
      );
      unawaited(
        player.play().catchError((Object error, StackTrace stackTrace) {
          _emit(
            AudioPlaybackSnapshot(
              status: AudioPlaybackStatus.error,
              error: error,
            ),
          );
        }),
      );
    } catch (error) {
      _emit(
        AudioPlaybackSnapshot(status: AudioPlaybackStatus.error, error: error),
      );
      rethrow;
    }
  }

  @override
  Future<void> pause() async {
    await _engine.pause();
    _emit(_snapshot.copyWith(status: AudioPlaybackStatus.paused));
  }

  @override
  Future<void> resume() async {
    final player = _engine;
    _emit(_snapshot.copyWith(status: AudioPlaybackStatus.playing));
    unawaited(
      player.play().catchError((Object error, StackTrace stackTrace) {
        _emit(
          AudioPlaybackSnapshot(
            status: AudioPlaybackStatus.error,
            error: error,
          ),
        );
      }),
    );
  }

  @override
  Future<void> stop() async {
    final player = _player;
    if (player == null) return;
    await player.stop();
    _emit(const AudioPlaybackSnapshot());
  }

  @override
  Future<void> seek(Duration position) async {
    await _engine.seek(position);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    final player = _player;
    if (player != null) await player.dispose();
    await _events.close();
  }

  AudioPlayer _createPlayer() {
    final player = AudioPlayer();
    _subscriptions
      ..add(
        player.positionStream.listen((position) {
          _emit(_snapshot.copyWith(position: position));
        }),
      )
      ..add(
        player.durationStream.listen((duration) {
          _emit(_snapshot.copyWith(duration: duration ?? Duration.zero));
        }),
      )
      ..add(
        player.playerStateStream.listen((state) {
          if (state.processingState == ProcessingState.completed) {
            _emit(
              _snapshot.copyWith(
                status: AudioPlaybackStatus.completed,
                position: _snapshot.duration,
              ),
            );
          } else if (state.playing) {
            _emit(_snapshot.copyWith(status: AudioPlaybackStatus.playing));
          } else if (_hasSource &&
              state.processingState == ProcessingState.ready) {
            _emit(_snapshot.copyWith(status: AudioPlaybackStatus.paused));
          }
        }),
      )
      ..add(
        player.errorStream.listen((error) {
          _emit(
            AudioPlaybackSnapshot(
              status: AudioPlaybackStatus.error,
              position: _snapshot.position,
              duration: _snapshot.duration,
              error: error,
            ),
          );
        }),
      );
    return player;
  }

  void _emit(AudioPlaybackSnapshot value) {
    if (_disposed) return;
    _snapshot = value;
    _events.add(value);
  }
}

extension on AudioPlaybackSnapshot {
  AudioPlaybackSnapshot copyWith({
    AudioPlaybackStatus? status,
    Duration? position,
    Duration? duration,
    Object? error,
  }) {
    return AudioPlaybackSnapshot(
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      error: error ?? this.error,
    );
  }
}
