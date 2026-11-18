import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/audio/audio_capture_service.dart';
import 'package:quran_recitation_mobile/audio/audio_models.dart';
import 'package:quran_recitation_mobile/audio/audio_playback_service.dart';
import 'package:quran_recitation_mobile/audio/recitation_audio_controller.dart';
import 'package:quran_recitation_mobile/audio/recording_history.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('permission denial and permanent denial are explicit states', () async {
    final denied = _controller(
      capture: _FakeCaptureService()
        ..permissionDecision = MicrophonePermissionDecision.denied,
    );
    await denied.startRecording();
    expect(denied.captureStatus, AudioCaptureStatus.permissionDenied);
    expect(denied.isRecordingActive, isFalse);
    await denied.close();

    final capture = _FakeCaptureService()
      ..permissionDecision = MicrophonePermissionDecision.permanentlyDenied;
    final blocked = _controller(capture: capture);
    await blocked.startRecording();
    expect(blocked.captureStatus, AudioCaptureStatus.permanentlyDenied);
    expect(await blocked.openMicrophoneSettings(), isTrue);
    expect(capture.settingsOpened, isTrue);
    await blocked.close();
  });

  test('granted recording supports pause, resume and stop', () async {
    final capture = _FakeCaptureService();
    final controller = _controller(capture: capture);

    await controller.startRecording();
    expect(controller.captureStatus, AudioCaptureStatus.recording);
    expect(controller.isRecordingActive, isTrue);
    await controller.pauseRecording();
    expect(controller.captureStatus, AudioCaptureStatus.paused);
    await controller.resumeRecording();
    expect(controller.captureStatus, AudioCaptureStatus.recording);
    await controller.stopRecording();

    expect(controller.captureStatus, AudioCaptureStatus.recorded);
    expect(controller.clip?.path, 'local/recording-0.wav');
    expect(capture.pauseCount, 1);
    expect(capture.resumeCount, 1);
    expect(capture.stopCount, 1);
    await controller.close();
    expect(capture.deletedPaths, ['temp/take.wav']);
  });

  test(
    'each stopped attempt is saved and associated without overwriting',
    () async {
      final capture = _FakeCaptureService();
      final history = _FakeRecordingHistoryRepository();
      final controller = _controller(capture: capture, history: history);

      await controller.loadHistory();
      await controller.startRecording();
      await controller.stopRecording();
      final first = controller.recordings.single;
      await controller.startRecording();
      await controller.stopRecording();

      expect(controller.recordings, hasLength(2));
      expect(controller.recordings.first.recordingId, isNot(first.recordingId));
      expect(history.deletedRecordingIds, isEmpty);
      expect(history.savedSessions, everyElement(controller.recordingSession));
      expect(
        controller.selectedRecording?.recordingId,
        isNot(first.recordingId),
      );
      expect(capture.deletedPaths, ['temp/take.wav', 'temp/take.wav']);
      await controller.close();
    },
  );

  test(
    'selecting and deleting a history item removes only that attempt',
    () async {
      final history = _FakeRecordingHistoryRepository();
      final controller = _controller(
        capture: _FakeCaptureService(),
        history: history,
      );
      await controller.startRecording();
      await controller.stopRecording();
      final saved = controller.recordings.single;
      await controller.selectRecording(saved.recordingId);

      expect(controller.selectedRecording?.recordingId, saved.recordingId);
      expect(controller.clip?.path, saved.filePath);
      await controller.deleteRecording(saved.recordingId);

      expect(controller.recordings, isEmpty);
      expect(controller.clip, isNull);
      expect(history.deletedRecordingIds, [saved.recordingId]);
      await controller.close();
    },
  );

  test(
    'failed save retains an unsaved take and disables the next attempt',
    () async {
      final history = _FakeRecordingHistoryRepository()..failSaves = true;
      final controller = _controller(
        capture: _FakeCaptureService(),
        history: history,
      );
      await controller.startRecording();
      await controller.stopRecording();

      expect(controller.hasUnsavedRecording, isTrue);
      expect(controller.canStartRecording, isFalse);
      expect(controller.errorMessage, contains('could not be saved'));
      expect(controller.recordings, isEmpty);

      history.failSaves = false;
      await controller.saveCurrentRecording();
      expect(controller.hasUnsavedRecording, isFalse);
      expect(controller.recordings, hasLength(1));
      await controller.close();
    },
  );

  test(
    'capture failures are surfaced without reporting a saved attempt',
    () async {
      final capture = _FakeCaptureService()
        ..startError = StateError('init failed');
      final controller = _controller(capture: capture);

      await controller.startRecording();

      expect(controller.captureStatus, AudioCaptureStatus.error);
      expect(controller.errorMessage, contains('init failed'));
      expect(controller.recordings, isEmpty);
      await controller.close();
    },
  );

  test(
    'stop failures are visible and do not enter recording history',
    () async {
      final capture = _FakeCaptureService()
        ..stopError = StateError('encoder failed');
      final history = _FakeRecordingHistoryRepository();
      final controller = _controller(capture: capture, history: history);

      await controller.startRecording();
      await controller.stopRecording();

      expect(controller.captureStatus, AudioCaptureStatus.error);
      expect(controller.errorMessage, contains('encoder failed'));
      expect(controller.recordings, isEmpty);
      expect(history.savedSessions, isEmpty);
      await controller.close();
    },
  );

  test('interrupted clips are retained with an interrupted outcome', () async {
    final capture = _FakeCaptureService();
    final history = _FakeRecordingHistoryRepository();
    final controller = _controller(capture: capture, history: history);
    await controller.startRecording();
    capture.emit(
      AudioCaptureEvent(
        type: AudioCaptureEventType.failed,
        clip: _FakeCaptureService._clip,
        error: StateError('microphone interrupted'),
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(controller.recordings, hasLength(1));
    expect(controller.recordings.single.outcome, RecordingOutcome.interrupted);
    expect(controller.errorMessage, contains('interrupted and saved'));
    await controller.close();
  });

  test('missing saved files are marked and cannot be played', () async {
    final history = _FakeRecordingHistoryRepository()..fileExistsResult = false;
    final controller = _controller(
      capture: _FakeCaptureService(),
      history: history,
    );
    await controller.startRecording();
    await controller.stopRecording();
    final saved = controller.recordings.single;
    await controller.selectRecording(saved.recordingId);

    expect(controller.recordings.single.status, SavedRecordingStatus.missing);
    expect(controller.clip, isNull);
    expect(controller.errorMessage, contains('missing'));
    await controller.close();
  });

  test(
    'empty recording shows a retry message and does not create a clip',
    () async {
      final capture = _FakeCaptureService()..returnEmpty = true;
      final controller = _controller(capture: capture);

      await controller.startRecording();
      await controller.stopRecording();

      expect(controller.clip, isNull);
      expect(controller.captureStatus, AudioCaptureStatus.idle);
      expect(controller.errorMessage, contains('No audio was captured'));
      await controller.close();
    },
  );

  test(
    'cancel and discard remove audio without changing recitation state',
    () async {
      final capture = _FakeCaptureService();
      final controller = _controller(capture: capture);

      await controller.startRecording();
      await controller.cancelRecording();
      expect(capture.cancelCount, 1);
      expect(controller.captureStatus, AudioCaptureStatus.idle);

      await controller.startRecording();
      await controller.stopRecording();
      await controller.discardRecording();
      expect(controller.clip, isNull);
      expect(controller.captureStatus, AudioCaptureStatus.idle);
      expect(capture.deletedPaths, ['temp/take.wav', 'temp/take.wav']);
      await controller.close();
    },
  );

  test('playback pauses, resumes, seeks and reports completion', () async {
    final playback = _FakePlaybackService();
    final controller = _controller(
      capture: _FakeCaptureService(),
      playback: playback,
    );
    await controller.startRecording();
    await controller.stopRecording();

    await controller.playRecording();
    await Future<void>.delayed(Duration.zero);
    expect(controller.playback.status, AudioPlaybackStatus.playing);
    await controller.pausePlayback();
    await Future<void>.delayed(Duration.zero);
    expect(controller.playback.status, AudioPlaybackStatus.paused);
    await controller.resumePlayback();
    await Future<void>.delayed(Duration.zero);
    expect(controller.playback.status, AudioPlaybackStatus.playing);
    await controller.seekPlayback(const Duration(seconds: 1));
    await Future<void>.delayed(Duration.zero);
    expect(playback.lastSeek, const Duration(seconds: 1));

    playback.complete();
    await Future<void>.delayed(Duration.zero);
    expect(controller.playback.status, AudioPlaybackStatus.completed);
    await controller.close();
  });

  test(
    'playback failure is visible and does not report successful playback',
    () async {
      final playback = _FakePlaybackService()
        ..playError = StateError('audio decoder unavailable');
      final controller = _controller(
        capture: _FakeCaptureService(),
        playback: playback,
      );
      await controller.startRecording();
      await controller.stopRecording();

      await controller.playRecording();

      expect(controller.playback.status, AudioPlaybackStatus.error);
      expect(controller.errorMessage, contains('audio decoder unavailable'));
      await controller.close();
    },
  );

  test(
    'recording stops playback and playback cannot start during recording',
    () async {
      final playback = _FakePlaybackService();
      final capture = _FakeCaptureService();
      capture.onStart = () {
        expect(playback.snapshot.status, AudioPlaybackStatus.idle);
      };
      final controller = _controller(capture: capture, playback: playback);

      await controller.startRecording();
      await controller.stopRecording();
      await controller.playRecording();
      final playbackCalls = playback.playCount;
      await controller.startRecording();

      expect(playback.stopCount, 1);
      expect(playback.playCount, playbackCalls);
      expect(controller.isRecordingActive, isTrue);
      await controller.playRecording();
      expect(playback.playCount, playbackCalls);
      await controller.cancelRecording();

      await controller.playRecording();
      await Future<void>.delayed(Duration.zero);
      playback.complete();
      await Future<void>.delayed(Duration.zero);
      await controller.startRecording();
      expect(playback.stopCount, 2);
      await controller.cancelRecording();
      await controller.close();
    },
  );

  test('leaving the foreground stops and retains the current take', () async {
    final history = _FakeRecordingHistoryRepository();
    final controller = _controller(
      capture: _FakeCaptureService(),
      history: history,
    );

    await controller.startRecording();
    controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    await Future<void>.delayed(const Duration(milliseconds: 1));

    expect(controller.captureStatus, AudioCaptureStatus.recorded);
    expect(controller.errorMessage, contains('app left the foreground'));
    expect(controller.recordings.single.outcome, RecordingOutcome.interrupted);
    await controller.close();
  });

  test('inactive system prompt does not stop an active recording', () async {
    final capture = _FakeCaptureService();
    final controller = _controller(capture: capture);

    await controller.startRecording();
    controller.didChangeAppLifecycleState(AppLifecycleState.inactive);

    expect(controller.captureStatus, AudioCaptureStatus.recording);
    expect(capture.stopCount, 0);
    await controller.close();
  });

  test(
    'backgrounding during startup stops recording once startup completes',
    () async {
      final capture = _FakeCaptureService();
      late RecitationAudioController controller;
      capture.onStart = () {
        controller.didChangeAppLifecycleState(AppLifecycleState.paused);
      };
      controller = _controller(capture: capture);

      await controller.startRecording();
      await Future<void>.delayed(const Duration(milliseconds: 1));

      expect(capture.stopCount, 1);
      expect(controller.captureStatus, AudioCaptureStatus.recorded);
      expect(controller.errorMessage, contains('app left the foreground'));
      await controller.close();
    },
  );

  test('close cancels an active take and deletes its temporary file', () async {
    final capture = _FakeCaptureService();
    final controller = _controller(capture: capture);

    await controller.startRecording();
    await controller.close();

    expect(capture.cancelCount, 1);
    expect(capture.deletedPaths, ['temp/take.wav']);
    expect(capture.disposed, isTrue);
  });

  test('close disposes services after a saved take', () async {
    final capture = _FakeCaptureService();
    final playback = _FakePlaybackService();
    final controller = _controller(capture: capture, playback: playback);

    await controller.startRecording();
    await controller.stopRecording();
    await controller.close();

    expect(capture.deletedPaths, ['temp/take.wav']);
    expect(capture.disposed, isTrue);
    expect(playback.disposed, isTrue);
  });

  test('unsupported platforms never request microphone permission', () async {
    final capture = _FakeCaptureService();
    final controller = _controller(capture: capture, supported: false);

    await controller.startRecording();

    expect(capture.startCount, 0);
    expect(controller.errorMessage, contains('Android app only'));
    await controller.close();
  });
}

RecitationAudioController _controller({
  required _FakeCaptureService capture,
  _FakePlaybackService? playback,
  _FakeRecordingHistoryRepository? history,
  bool supported = true,
}) {
  return RecitationAudioController(
    captureService: capture,
    playbackService: playback ?? _FakePlaybackService(),
    recordingSession: RecordingSessionReference(
      sessionId: 'test-session',
      surahNumber: 1,
      surahNameArabic: 'الفاتحة',
      startAyah: 1,
      endAyah: 7,
    ),
    recordingHistory: history ?? _FakeRecordingHistoryRepository(),
    isSupported: supported,
  );
}

class _FakeCaptureService implements AudioCaptureService {
  final StreamController<AudioCaptureEvent> _events =
      StreamController<AudioCaptureEvent>.broadcast();
  MicrophonePermissionDecision permissionDecision =
      MicrophonePermissionDecision.granted;
  bool returnEmpty = false;
  bool settingsOpened = false;
  bool disposed = false;
  bool _active = false;
  Object? startError;
  int startCount = 0;
  int pauseCount = 0;
  int resumeCount = 0;
  int stopCount = 0;
  int cancelCount = 0;
  Duration _elapsed = Duration.zero;
  Object? stopError;
  VoidCallback? onStart;
  final List<String> deletedPaths = [];

  static const _clip = RecordedAudio(
    path: 'temp/take.wav',
    duration: Duration(seconds: 3),
    sizeInBytes: 1200,
  );

  @override
  bool get isActive => _active;

  @override
  Duration get elapsed => _elapsed;

  @override
  Stream<AudioCaptureEvent> get events => _events.stream;

  @override
  Future<void> cancel() async {
    cancelCount++;
    if (_active) deletedPaths.add(_clip.path);
    _active = false;
  }

  @override
  Future<void> delete(RecordedAudio clip) async {
    deletedPaths.add(clip.path);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _events.close();
  }

  @override
  Future<bool> openSettings() async {
    settingsOpened = true;
    return true;
  }

  @override
  Future<void> pause() async {
    pauseCount++;
    _active = true;
  }

  @override
  Future<MicrophonePermissionDecision> start() async {
    startCount++;
    if (startError != null) throw startError!;
    if (permissionDecision == MicrophonePermissionDecision.granted) {
      onStart?.call();
      _active = true;
    }
    return permissionDecision;
  }

  @override
  Future<void> resume() async {
    resumeCount++;
    _active = true;
  }

  @override
  Future<RecordedAudio?> stop() async {
    stopCount++;
    _active = false;
    if (stopError != null) throw stopError!;
    _elapsed = _clip.duration;
    return returnEmpty ? null : _clip;
  }

  void emit(AudioCaptureEvent event) {
    if (event.type == AudioCaptureEventType.failed ||
        event.type == AudioCaptureEventType.stopped) {
      _active = false;
    }
    _events.add(event);
  }
}

class _FakeRecordingHistoryRepository implements RecordingHistoryRepository {
  final List<SessionRecording> _records = [];
  final List<RecordingSessionReference> savedSessions = [];
  final List<String> deletedRecordingIds = [];
  var fileExistsResult = true;
  var failSaves = false;
  var _nextId = 0;

  @override
  Future<void> delete(SessionRecording recording) async {
    deletedRecordingIds.add(recording.recordingId);
    _records.removeWhere((item) => item.recordingId == recording.recordingId);
  }

  @override
  Future<bool> fileExists(SessionRecording recording) async => fileExistsResult;

  @override
  Future<List<SessionRecording>> listForPassage(
    RecordingSessionReference session,
  ) async {
    return _records
        .where(
          (recording) =>
              recording.surahNumber == session.surahNumber &&
              recording.startAyah == session.startAyah &&
              recording.endAyah == session.endAyah,
        )
        .toList(growable: false);
  }

  @override
  Future<SessionRecording> save({
    required RecordingSessionReference session,
    required RecordedAudio clip,
    RecordingOutcome outcome = RecordingOutcome.completed,
  }) async {
    if (failSaves) throw StateError('disk full');
    final id = 'recording-${_nextId++}';
    final recording = SessionRecording(
      recordingId: id,
      sessionId: session.sessionId,
      surahNumber: session.surahNumber,
      surahNameArabic: session.surahNameArabic,
      startAyah: session.startAyah,
      endAyah: session.endAyah,
      filePath: 'local/$id.wav',
      createdAt: DateTime.utc(2026, 11, 27, 12, 0, _nextId),
      duration: clip.duration,
      sizeInBytes: clip.sizeInBytes,
      status: SavedRecordingStatus.available,
      outcome: outcome,
    );
    _records.add(recording);
    savedSessions.add(session);
    return recording;
  }
}

class _FakePlaybackService implements AudioPlaybackService {
  final StreamController<AudioPlaybackSnapshot> _events =
      StreamController<AudioPlaybackSnapshot>.broadcast();
  AudioPlaybackSnapshot snapshot = const AudioPlaybackSnapshot();
  bool disposed = false;
  int playCount = 0;
  int pauseCount = 0;
  int resumeCount = 0;
  int stopCount = 0;
  Duration? lastSeek;
  Object? playError;

  @override
  Stream<AudioPlaybackSnapshot> get events => _events.stream;

  @override
  Future<void> dispose() async {
    disposed = true;
    await _events.close();
  }

  @override
  Future<void> pause() async {
    pauseCount++;
    _emit(snapshot.copyWith(status: AudioPlaybackStatus.paused));
  }

  @override
  Future<void> play(RecordedAudio clip) async {
    playCount++;
    if (playError != null) throw playError!;
    _emit(
      AudioPlaybackSnapshot(
        status: AudioPlaybackStatus.playing,
        duration: clip.duration,
      ),
    );
  }

  @override
  Future<void> resume() async {
    resumeCount++;
    _emit(snapshot.copyWith(status: AudioPlaybackStatus.playing));
  }

  @override
  Future<void> seek(Duration position) async {
    lastSeek = position;
    _emit(snapshot.copyWith(position: position));
  }

  @override
  Future<void> stop() async {
    stopCount++;
    _emit(const AudioPlaybackSnapshot());
  }

  void complete() {
    _emit(snapshot.copyWith(status: AudioPlaybackStatus.completed));
  }

  void _emit(AudioPlaybackSnapshot value) {
    snapshot = value;
    _events.add(value);
  }
}

extension on AudioPlaybackSnapshot {
  AudioPlaybackSnapshot copyWith({
    AudioPlaybackStatus? status,
    Duration? position,
  }) {
    return AudioPlaybackSnapshot(
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration,
      error: error,
    );
  }
}
