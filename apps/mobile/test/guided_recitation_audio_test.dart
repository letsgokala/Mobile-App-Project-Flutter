import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/audio/audio_capture_service.dart';
import 'package:quran_recitation_mobile/audio/audio_models.dart';
import 'package:quran_recitation_mobile/audio/audio_playback_service.dart';
import 'package:quran_recitation_mobile/audio/recitation_audio_controller.dart';
import 'package:quran_recitation_mobile/audio/recording_history.dart';
import 'package:quran_recitation_mobile/quran/quran_models.dart';
import 'package:quran_recitation_mobile/quran/quran_repository.dart';
import 'package:quran_recitation_mobile/recognition/speech_recognition_provider.dart';
import 'package:quran_recitation_mobile/recitation/guided_recitation_screen.dart';

void main() {
  late QuranPassage passage;

  setUpAll(() async {
    passage = await const AssetQuranRepository().loadAlFatiha();
  });

  testWidgets('Quran ASR Small is the default recording analysis engine', (
    tester,
  ) async {
    final capture = _FakeCaptureService();
    final playback = _FakePlaybackService();
    final history = _FakeRecordingHistoryRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedRecitationScreen(
          passage: passage.selectRange(1, 1),
          audioControllerFactory: (session) => RecitationAudioController(
            captureService: capture,
            playbackService: playback,
            recordingSession: session,
            recordingHistory: history,
            isSupported: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tapAudioControl(tester, 'audio-start-recording');
    await tester.pumpAndSettle();
    await _tapAudioControl(tester, 'audio-stop-recording');
    await tester.pumpAndSettle();

    expect(find.textContaining('Quran ASR Small'), findsOneWidget);
    expect(find.byTooltip('Choose practice mode · Recording'), findsOneWidget);
  });

  testWidgets(
    'recording is default and analysis does not advance the session',
    (tester) async {
      final capture = _FakeCaptureService();
      final playback = _FakePlaybackService();
      final history = _FakeRecordingHistoryRepository();
      final recognition = _FakeSpeechRecognitionProvider();
      await tester.pumpWidget(
        MaterialApp(
          home: GuidedRecitationScreen(
            passage: passage.selectRange(1, 1),
            audioControllerFactory: (session) => RecitationAudioController(
              captureService: capture,
              playbackService: playback,
              recordingSession: session,
              recordingHistory: history,
              isSupported: true,
            ),
            speechRecognitionProvider: recognition,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(capture.startCount, 0);
      expect(
        find.byTooltip('Choose practice mode · Recording'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('recording-panel')), findsOneWidget);
      expect(find.byKey(const ValueKey('simulate-correct')), findsNothing);

      await _tapAudioControl(tester, 'audio-start-recording');
      await tester.pumpAndSettle();
      expect(capture.startCount, 1);
      expect(find.textContaining('Recording ·'), findsOneWidget);
      await _tapAudioControl(tester, 'audio-stop-recording');
      await tester.pumpAndSettle();
      expect(history.records, hasLength(1));
      expect(history.records.single.surahNumber, 1);
      expect(history.records.single.startAyah, 1);
      expect(history.records.single.endAyah, 1);
      expect(
        find.byKey(const ValueKey('recording-history-heading')),
        findsOneWidget,
      );
      expect(find.textContaining('Attempt 1'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('audio-play-recording')),
        findsOneWidget,
      );
      _expectProgress(tester, 0, 4);
      expect(_firstWordSpan(tester).style?.color, isNot(Colors.transparent));

      await tester.ensureVisible(
        find.byKey(const ValueKey('analyze-recitation')),
      );
      await tester.tap(find.byKey(const ValueKey('analyze-recitation')));
      await tester.pumpAndSettle();
      expect(find.textContaining('34.4 MiB'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('confirm-model-download')));
      await tester.pumpAndSettle();
      expect(recognition.callCount, 1);
      expect(
        find.byKey(const ValueKey('recognition-transcript')),
        findsOneWidget,
      );
      expect(find.textContaining('raw model output'), findsOneWidget);
      _expectProgress(tester, 0, 4);
      expect(_firstWordSpan(tester).style?.color, isNot(Colors.transparent));

      await _tapAudioControl(tester, 'audio-play-recording');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('audio-playback-progress')),
        findsOneWidget,
      );
      expect(find.text('Playing recording'), findsOneWidget);
      _expectProgress(tester, 0, 4);
      expect(_firstWordSpan(tester).style?.color, isNot(Colors.transparent));

      await _selectMode(tester, 'Developer simulation');
      expect(find.byKey(const ValueKey('simulate-correct')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('guided-start')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('simulate-correct')));
      await tester.pumpAndSettle();
      _expectProgress(tester, 1, 4);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('leaving the screen removes only the temporary copy', (
    tester,
  ) async {
    final capture = _FakeCaptureService();
    final playback = _FakePlaybackService();
    final history = _FakeRecordingHistoryRepository();
    late RecitationAudioController audioController;
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedRecitationScreen(
          passage: passage.selectRange(1, 1),
          audioControllerFactory: (session) =>
              audioController = RecitationAudioController(
                captureService: capture,
                playbackService: playback,
                recordingSession: session,
                recordingHistory: history,
                isSupported: true,
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _selectMode(tester, 'Record audio');
    await _tapAudioControl(tester, 'audio-start-recording');
    await tester.pumpAndSettle();
    expect(capture.startCount, 1);
    await _tapAudioControl(tester, 'audio-stop-recording');
    await tester.pumpAndSettle();
    expect(audioController.clip, isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );

    expect(audioController.isClosed, isTrue);
    await audioController.close();
    expect(capture.disposed, isTrue);
    expect(playback.disposed, isTrue);
    expect(capture.deletedPaths, ['temp/recording.wav']);
    expect(history.records, hasLength(1));
  });
}

Future<void> _selectMode(WidgetTester tester, String mode) async {
  await tester.tap(find.byKey(const ValueKey('guided-mode-selector')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(mode).last);
  await tester.pumpAndSettle();
}

Future<void> _tapAudioControl(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _expectProgress(WidgetTester tester, int current, int total) {
  final recordingMode = find
      .byTooltip('Choose practice mode · Recording')
      .evaluate()
      .isNotEmpty;
  expect(
    tester
        .widget<Text>(find.byKey(const ValueKey('guided-progress-label')))
        .data,
    recordingMode
        ? 'Full passage · recognition runs after recording'
        : 'Words revealed: $current / $total',
  );
}

TextSpan _firstWordSpan(WidgetTester tester) {
  final passage = tester.widget<Text>(
    find.byKey(const ValueKey('guided-passage-ayah-1')),
  );
  return _findTextSpan(passage.textSpan!, 'بِسْمِ');
}

TextSpan _findTextSpan(InlineSpan span, String text) {
  if (span is TextSpan) {
    if (span.text == text) return span;
    for (final child in span.children ?? const <InlineSpan>[]) {
      try {
        return _findTextSpan(child, text);
      } on StateError {
        continue;
      }
    }
  }
  throw StateError('Could not find "$text" in the Quran passage.');
}

class _FakeSpeechRecognitionProvider implements SpeechRecognitionProvider {
  int callCount = 0;

  @override
  RecognitionEngineDescriptor get descriptor =>
      const RecognitionEngineDescriptor(
        id: 'guided-test-engine',
        name: 'Guided test engine',
        version: 'test',
        modelDownloadSizeInBytes: 36081942,
      );

  @override
  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  }) async {
    callCount++;
    onProgress?.call(SpeechRecognitionStage.transcribing, null);
    return const SpeechRecognitionTranscript(
      text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
      language: 'ar',
    );
  }

  @override
  Future<void> cancel() async {}
}

class _FakeCaptureService implements AudioCaptureService {
  final StreamController<AudioCaptureEvent> _events =
      StreamController<AudioCaptureEvent>.broadcast();
  bool _active = false;
  bool disposed = false;
  int startCount = 0;
  final List<String> deletedPaths = [];

  static const _clip = RecordedAudio(
    path: 'temp/recording.wav',
    duration: Duration(seconds: 3),
    sizeInBytes: 1200,
  );

  @override
  bool get isActive => _active;

  @override
  Duration get elapsed => _clip.duration;

  @override
  Stream<AudioCaptureEvent> get events => _events.stream;

  @override
  Future<void> cancel() async {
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
  Future<bool> openSettings() async => true;

  @override
  Future<void> pause() async {}

  @override
  Future<MicrophonePermissionDecision> start() async {
    startCount++;
    _active = true;
    return MicrophonePermissionDecision.granted;
  }

  @override
  Future<void> resume() async {}

  @override
  Future<RecordedAudio?> stop() async {
    _active = false;
    return _clip;
  }
}

class _FakeRecordingHistoryRepository implements RecordingHistoryRepository {
  final List<SessionRecording> records = [];
  var _nextId = 0;

  @override
  Future<void> delete(SessionRecording recording) async {
    records.removeWhere((item) => item.recordingId == recording.recordingId);
  }

  @override
  Future<bool> fileExists(SessionRecording recording) async => true;

  @override
  Future<List<SessionRecording>> listForPassage(
    RecordingSessionReference session,
  ) async {
    return records
        .where(
          (item) =>
              item.surahNumber == session.surahNumber &&
              item.startAyah == session.startAyah &&
              item.endAyah == session.endAyah,
        )
        .toList(growable: false);
  }

  @override
  Future<SessionRecording> save({
    required RecordingSessionReference session,
    required RecordedAudio clip,
    RecordingOutcome outcome = RecordingOutcome.completed,
  }) async {
    final id = 'widget-recording-${_nextId++}';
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
    records.add(recording);
    return recording;
  }
}

class _FakePlaybackService implements AudioPlaybackService {
  final StreamController<AudioPlaybackSnapshot> _events =
      StreamController<AudioPlaybackSnapshot>.broadcast();
  bool disposed = false;
  AudioPlaybackSnapshot _snapshot = const AudioPlaybackSnapshot();

  @override
  Stream<AudioPlaybackSnapshot> get events => _events.stream;

  @override
  Future<void> dispose() async {
    disposed = true;
    await _events.close();
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> play(RecordedAudio clip) async {
    _snapshot = AudioPlaybackSnapshot(
      status: AudioPlaybackStatus.playing,
      duration: clip.duration,
    );
    _events.add(_snapshot);
  }

  @override
  Future<void> resume() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> stop() async {
    _snapshot = const AudioPlaybackSnapshot();
    _events.add(_snapshot);
  }
}
