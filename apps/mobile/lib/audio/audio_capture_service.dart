import 'dart:async';

import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import 'audio_models.dart';
import 'recording_storage.dart';

abstract interface class MicrophonePermissionGateway {
  Future<MicrophonePermissionDecision> request();

  Future<bool> openSettings();
}

abstract interface class AudioRecorderBackend {
  Stream<RecorderBackendEvent> get events;

  Future<bool> hasPermission();

  Future<void> start(String path);

  Future<void> pause();

  Future<void> resume();

  Future<String?> stop();

  Future<void> cancel();

  Future<void> dispose();
}

enum RecorderBackendEvent { recording, paused, stopped }

abstract interface class AudioCaptureService {
  bool get isActive;

  Duration get elapsed;

  Stream<AudioCaptureEvent> get events;

  Future<MicrophonePermissionDecision> start();

  Future<void> pause();

  Future<void> resume();

  Future<RecordedAudio?> stop();

  Future<void> cancel();

  Future<void> delete(RecordedAudio clip);

  Future<bool> openSettings();

  Future<void> dispose();
}

class PermissionHandlerMicrophoneGateway
    implements MicrophonePermissionGateway {
  const PermissionHandlerMicrophoneGateway();

  @override
  Future<bool> openSettings() => openAppSettings();

  @override
  Future<MicrophonePermissionDecision> request() async {
    final current = await Permission.microphone.status;
    if (current.isGranted) return MicrophonePermissionDecision.granted;
    if (current.isPermanentlyDenied) {
      return MicrophonePermissionDecision.permanentlyDenied;
    }
    if (current.isRestricted) return MicrophonePermissionDecision.restricted;

    final result = await Permission.microphone.request();
    if (result.isGranted) return MicrophonePermissionDecision.granted;
    if (result.isPermanentlyDenied) {
      return MicrophonePermissionDecision.permanentlyDenied;
    }
    if (result.isRestricted) return MicrophonePermissionDecision.restricted;
    return MicrophonePermissionDecision.denied;
  }
}

class RecordAudioRecorderBackend implements AudioRecorderBackend {
  AudioRecorder? _recorder;

  AudioRecorder get _engine => _recorder ??= AudioRecorder();

  static const config = RecordConfig(
    encoder: AudioEncoder.wav,
    sampleRate: 16000,
    numChannels: 1,
    audioInterruption: AudioInterruptionMode.pause,
    androidConfig: AndroidRecordConfig(
      useLegacy: false,
      audioSource: AndroidAudioSource.defaultSource,
    ),
  );

  @override
  Stream<RecorderBackendEvent> get events {
    return _engine.onStateChanged().map(
      (state) => switch (state) {
        RecordState.record => RecorderBackendEvent.recording,
        RecordState.pause => RecorderBackendEvent.paused,
        RecordState.stop => RecorderBackendEvent.stopped,
      },
    );
  }

  @override
  Future<void> cancel() => _engine.cancel();

  @override
  Future<void> dispose() async {
    final recorder = _recorder;
    if (recorder != null) await recorder.dispose();
  }

  @override
  Future<bool> hasPermission() => _engine.hasPermission(request: false);

  @override
  Future<void> pause() => _engine.pause();

  @override
  Future<void> resume() => _engine.resume();

  @override
  Future<void> start(String path) => _engine.start(config, path: path);

  @override
  Future<String?> stop() => _engine.stop();
}

class PlatformAudioCaptureService implements AudioCaptureService {
  PlatformAudioCaptureService({
    required MicrophonePermissionGateway permissionGateway,
    required AudioRecorderBackend recorder,
    required RecordingStorage storage,
  }) : _permissionGateway = permissionGateway,
       _recorder = recorder,
       _storage = storage;

  factory PlatformAudioCaptureService.createDefault() {
    return PlatformAudioCaptureService(
      permissionGateway: const PermissionHandlerMicrophoneGateway(),
      recorder: RecordAudioRecorderBackend(),
      storage: createRecordingStorage(),
    );
  }

  static const _wavHeaderBytes = 44;
  static const _minimumRecordingDuration = Duration(milliseconds: 500);

  final MicrophonePermissionGateway _permissionGateway;
  final AudioRecorderBackend _recorder;
  final RecordingStorage _storage;
  final StreamController<AudioCaptureEvent> _events =
      StreamController<AudioCaptureEvent>.broadcast();
  final Stopwatch _stopwatch = Stopwatch();

  StreamSubscription<RecorderBackendEvent>? _recorderSubscription;
  String? _activePath;
  bool _active = false;
  bool _starting = false;
  bool _stopping = false;
  bool _disposed = false;

  @override
  bool get isActive => _active;

  @override
  Duration get elapsed => _stopwatch.elapsed;

  @override
  Stream<AudioCaptureEvent> get events => _events.stream;

  @override
  Future<MicrophonePermissionDecision> start() async {
    if (_disposed) throw StateError('Audio capture service is disposed.');
    if (_starting || _active) {
      throw StateError('A recording is already active.');
    }

    _starting = true;
    try {
      final permission = await _permissionGateway.request();
      if (permission != MicrophonePermissionDecision.granted) {
        return permission;
      }

      if (!await _recorder.hasPermission()) {
        return MicrophonePermissionDecision.denied;
      }

      final path = await _storage.createRecordingPath();
      _activePath = path;
      await _listenForRecorderEvents();
      _stopwatch
        ..reset()
        ..start();
      _active = true;
      try {
        await _recorder.start(path);
      } catch (error, stackTrace) {
        _stopwatch.stop();
        Object? cleanupError;
        var recorderCancelled = false;
        try {
          await _recorder.cancel();
          recorderCancelled = true;
        } catch (cancelError) {
          cleanupError = cancelError;
        }
        if (recorderCancelled) {
          try {
            await _storage.delete(path);
          } catch (deleteError) {
            cleanupError ??= deleteError;
          }
        }
        _active = !recorderCancelled;
        _activePath = _active ? path : null;
        if (!_active) _stopwatch.reset();
        if (cleanupError != null) {
          Error.throwWithStackTrace(
            StateError(
              'Recording failed ($error); cleanup failed ($cleanupError).',
            ),
            stackTrace,
          );
        }
        Error.throwWithStackTrace(error, stackTrace);
      }
      return MicrophonePermissionDecision.granted;
    } finally {
      _starting = false;
    }
  }

  @override
  Future<void> pause() async {
    if (!_active || _stopping) {
      throw StateError('There is no active recording to pause.');
    }
    await _recorder.pause();
    _stopwatch.stop();
    _events.add(const AudioCaptureEvent(type: AudioCaptureEventType.paused));
  }

  @override
  Future<void> resume() async {
    if (!_active || _stopping || _stopwatch.isRunning) {
      throw StateError('There is no paused recording to resume.');
    }
    await _recorder.resume();
    _stopwatch.start();
    _events.add(const AudioCaptureEvent(type: AudioCaptureEventType.recording));
  }

  @override
  Future<RecordedAudio?> stop() async {
    if (!_active || _stopping) return null;
    _stopping = true;
    _stopwatch.stop();
    final duration = _stopwatch.elapsed;
    final originalPath = _activePath;
    try {
      final outputPath = await _recorder.stop() ?? originalPath;
      _active = false;
      _activePath = null;
      if (outputPath == null) return null;

      final sizeInBytes = await _storage.byteLength(outputPath);
      if (sizeInBytes <= _wavHeaderBytes ||
          duration < _minimumRecordingDuration) {
        await _storage.delete(outputPath);
        return null;
      }

      return RecordedAudio(
        path: outputPath,
        duration: duration,
        sizeInBytes: sizeInBytes,
      );
    } catch (error, stackTrace) {
      Object? cleanupError;
      var recorderCancelled = false;
      try {
        await _recorder.cancel();
        recorderCancelled = true;
      } catch (cancelError) {
        cleanupError = cancelError;
      }
      if (recorderCancelled && originalPath != null) {
        try {
          await _storage.delete(originalPath);
        } catch (deleteError) {
          cleanupError ??= deleteError;
        }
      }
      _active = !recorderCancelled;
      _activePath = _active ? originalPath : null;
      if (cleanupError != null) {
        Error.throwWithStackTrace(
          StateError(
            'Stopping failed ($error); cleanup failed ($cleanupError).',
          ),
          stackTrace,
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    } finally {
      if (!_active) _stopwatch.reset();
      _stopping = false;
    }
  }

  @override
  Future<void> cancel() async {
    final path = _activePath;
    if (_active) await _recorder.cancel();
    _active = false;
    _activePath = null;
    _stopwatch
      ..stop()
      ..reset();
    if (path != null) await _storage.delete(path);
  }

  @override
  Future<void> delete(RecordedAudio clip) => _storage.delete(clip.path);

  @override
  Future<bool> openSettings() => _permissionGateway.openSettings();

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    if (_active) await cancel();
    await _recorderSubscription?.cancel();
    await _recorder.dispose();
    await _events.close();
  }

  Future<void> _listenForRecorderEvents() async {
    if (_recorderSubscription != null) return;
    _recorderSubscription = _recorder.events.listen(
      _handleRecorderEvent,
      onError: (Object error, StackTrace stackTrace) {
        unawaited(_finishAfterUnexpectedStop(error));
      },
    );
  }

  void _handleRecorderEvent(RecorderBackendEvent event) {
    if (!_active || _stopping) return;
    switch (event) {
      case RecorderBackendEvent.recording:
        if (!_stopwatch.isRunning) _stopwatch.start();
        _events.add(
          const AudioCaptureEvent(type: AudioCaptureEventType.recording),
        );
      case RecorderBackendEvent.paused:
        _stopwatch.stop();
        _events.add(
          const AudioCaptureEvent(type: AudioCaptureEventType.paused),
        );
      case RecorderBackendEvent.stopped:
        unawaited(_finishAfterUnexpectedStop());
    }
  }

  Future<void> _finishAfterUnexpectedStop([Object? error]) async {
    if (!_active || _stopping) return;
    try {
      final clip = await stop();
      _events.add(
        AudioCaptureEvent(
          type: AudioCaptureEventType.failed,
          clip: clip,
          error: error ?? StateError('The recording stopped unexpectedly.'),
        ),
      );
    } catch (stopError) {
      _events.add(
        AudioCaptureEvent(type: AudioCaptureEventType.failed, error: stopError),
      );
    }
  }
}
