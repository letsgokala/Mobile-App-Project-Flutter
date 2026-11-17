import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/audio/audio_capture_service.dart';
import 'package:quran_recitation_mobile/audio/audio_models.dart';
import 'package:quran_recitation_mobile/audio/recording_storage.dart';
import 'package:record/record.dart';

void main() {
  test('denied permission never starts the recorder', () async {
    final permission = _FakePermissionGateway(
      MicrophonePermissionDecision.denied,
    );
    final recorder = _FakeRecorderBackend();
    final storage = _FakeRecordingStorage();
    final service = _service(permission, recorder, storage);

    final result = await service.start();

    expect(result, MicrophonePermissionDecision.denied);
    expect(permission.requestCount, 1);
    expect(recorder.startCount, 0);
    expect(storage.createdCount, 0);
    await service.dispose();
  });

  test('permanently denied permission never starts the recorder', () async {
    final permission = _FakePermissionGateway(
      MicrophonePermissionDecision.permanentlyDenied,
    );
    final recorder = _FakeRecorderBackend();
    final service = _service(permission, recorder, _FakeRecordingStorage());

    expect(
      await service.start(),
      MicrophonePermissionDecision.permanentlyDenied,
    );
    expect(recorder.startCount, 0);
    expect(await service.openSettings(), isTrue);
    expect(permission.settingsOpened, isTrue);
    await service.dispose();
  });

  test(
    'granted permission records, pauses, resumes and returns a clip',
    () async {
      final recorder = _FakeRecorderBackend();
      final storage = _FakeRecordingStorage()..fileSize = 128;
      final service = _service(
        _FakePermissionGateway(MicrophonePermissionDecision.granted),
        recorder,
        storage,
      );

      expect(await service.start(), MicrophonePermissionDecision.granted);
      expect(recorder.startCount, 1);
      expect(recorder.startedPath, 'temp/take.wav');
      await Future<void>.delayed(const Duration(milliseconds: 520));

      await service.pause();
      final pausedDuration = service.elapsed;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(service.elapsed, pausedDuration);

      await service.resume();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final clip = await service.stop();

      expect(recorder.pauseCount, 1);
      expect(recorder.resumeCount, 1);
      expect(recorder.stopCount, 1);
      expect(clip?.path, 'temp/take.wav');
      expect(clip!.duration, greaterThan(Duration.zero));
      expect(clip.sizeInBytes, 128);
      await service.dispose();
    },
  );

  test('an empty WAV is deleted and is not returned as a recording', () async {
    final recorder = _FakeRecorderBackend();
    final storage = _FakeRecordingStorage()..fileSize = 44;
    final service = _service(
      _FakePermissionGateway(MicrophonePermissionDecision.granted),
      recorder,
      storage,
    );

    await service.start();
    await Future<void>.delayed(const Duration(milliseconds: 2));
    final clip = await service.stop();

    expect(clip, isNull);
    expect(storage.deletedPaths, ['temp/take.wav']);
    await service.dispose();
  });

  test(
    'recorder initialization failure cancels and deletes the provisional file',
    () async {
      final recorder = _FakeRecorderBackend()
        ..startError = StateError('recorder unavailable');
      final storage = _FakeRecordingStorage();
      final service = _service(
        _FakePermissionGateway(MicrophonePermissionDecision.granted),
        recorder,
        storage,
      );

      await expectLater(service.start(), throwsStateError);

      expect(recorder.cancelCount, 1);
      expect(storage.deletedPaths, ['temp/take.wav']);
      expect(service.isActive, isFalse);
      await service.dispose();
    },
  );

  test('an extremely short WAV is deleted instead of being saved', () async {
    final recorder = _FakeRecorderBackend();
    final storage = _FakeRecordingStorage()..fileSize = 128;
    final service = _service(
      _FakePermissionGateway(MicrophonePermissionDecision.granted),
      recorder,
      storage,
    );

    await service.start();
    await Future<void>.delayed(const Duration(milliseconds: 25));
    final clip = await service.stop();

    expect(clip, isNull);
    expect(storage.deletedPaths, ['temp/take.wav']);
    await service.dispose();
  });

  test('cancelling a recording discards its temporary file', () async {
    final recorder = _FakeRecorderBackend();
    final storage = _FakeRecordingStorage();
    final service = _service(
      _FakePermissionGateway(MicrophonePermissionDecision.granted),
      recorder,
      storage,
    );

    await service.start();
    await service.cancel();

    expect(recorder.cancelCount, 1);
    expect(storage.deletedPaths, ['temp/take.wav']);
    expect(service.isActive, isFalse);
    await service.dispose();
  });

  test(
    'WAV configuration is mono 16 kHz PCM with non-legacy Android input',
    () {
      expect(RecordAudioRecorderBackend.config.encoder, AudioEncoder.wav);
      expect(RecordAudioRecorderBackend.config.sampleRate, 16000);
      expect(RecordAudioRecorderBackend.config.numChannels, 1);
      expect(
        RecordAudioRecorderBackend.config.androidConfig.useLegacy,
        isFalse,
      );
    },
  );

  test('unexpected recorder pause and stop are reported', () async {
    final recorder = _FakeRecorderBackend();
    final storage = _FakeRecordingStorage()..fileSize = 128;
    final service = _service(
      _FakePermissionGateway(MicrophonePermissionDecision.granted),
      recorder,
      storage,
    );
    final paused = service.events.first;
    await service.start();

    recorder.emit(RecorderBackendEvent.paused);
    expect((await paused).type, AudioCaptureEventType.paused);
    final interrupted = service.events.firstWhere(
      (event) => event.type == AudioCaptureEventType.failed,
    );
    await Future<void>.delayed(const Duration(milliseconds: 2));
    recorder.emit(RecorderBackendEvent.stopped);

    final event = await interrupted.timeout(const Duration(seconds: 1));
    expect(event.error, isNotNull);
    expect(service.isActive, isFalse);
    await service.dispose();
  });
}

PlatformAudioCaptureService _service(
  _FakePermissionGateway permission,
  _FakeRecorderBackend recorder,
  _FakeRecordingStorage storage,
) {
  return PlatformAudioCaptureService(
    permissionGateway: permission,
    recorder: recorder,
    storage: storage,
  );
}

class _FakePermissionGateway implements MicrophonePermissionGateway {
  _FakePermissionGateway(this.decision);

  final MicrophonePermissionDecision decision;
  var requestCount = 0;
  var settingsOpened = false;

  @override
  Future<bool> openSettings() async {
    settingsOpened = true;
    return true;
  }

  @override
  Future<MicrophonePermissionDecision> request() async {
    requestCount++;
    return decision;
  }
}

class _FakeRecorderBackend implements AudioRecorderBackend {
  final StreamController<RecorderBackendEvent> _events =
      StreamController<RecorderBackendEvent>.broadcast();
  String? startedPath;
  var startCount = 0;
  var pauseCount = 0;
  var resumeCount = 0;
  var stopCount = 0;
  var cancelCount = 0;
  Object? startError;
  var hasPermissionResult = true;

  @override
  Stream<RecorderBackendEvent> get events => _events.stream;

  @override
  Future<void> cancel() async {
    cancelCount++;
  }

  @override
  Future<void> dispose() => _events.close();

  @override
  Future<bool> hasPermission() async => hasPermissionResult;

  @override
  Future<void> pause() async {
    pauseCount++;
  }

  @override
  Future<void> resume() async {
    resumeCount++;
  }

  @override
  Future<void> start(String path) async {
    startCount++;
    startedPath = path;
    if (startError != null) throw startError!;
  }

  @override
  Future<String?> stop() async {
    stopCount++;
    return startedPath;
  }

  void emit(RecorderBackendEvent event) => _events.add(event);
}

class _FakeRecordingStorage implements RecordingStorage {
  var createdCount = 0;
  var fileSize = 128;
  final List<String> deletedPaths = [];

  @override
  Future<int> byteLength(String path) async => fileSize;

  @override
  Future<String> createRecordingPath() async {
    createdCount++;
    return 'temp/take.wav';
  }

  @override
  Future<void> delete(String path) async {
    deletedPaths.add(path);
  }
}
