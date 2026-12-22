import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/audio/recording_history_contract.dart';
import 'package:quran_recitation_mobile/evaluation/evaluation_models.dart';
import 'package:quran_recitation_mobile/evaluation/evaluation_history_contract.dart';
import 'package:quran_recitation_mobile/evaluation/evaluation_history_io.dart';
import 'package:quran_recitation_mobile/evaluation/recitation_evaluation_record.dart';
import 'package:quran_recitation_mobile/evaluation/recitation_evaluation_screen.dart';
import 'package:quran_recitation_mobile/evaluation/recitation_evaluation_service.dart';
import 'package:quran_recitation_mobile/quran/quran_models.dart';
import 'package:quran_recitation_mobile/quran/quran_repository.dart';
import 'package:quran_recitation_mobile/recognition/speech_recognition_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranPassage passage;

  setUpAll(() async {
    passage = await const AssetQuranRepository().loadAlFatiha();
  });

  test(
    'evaluates a saved recording against canonical text and records duration',
    () async {
      final provider = _FakeProvider(
        transcript: passage.ayahs.map((ayah) => ayah.text).join(' '),
        duration: const Duration(milliseconds: 321),
      );
      final history = _MemoryEvaluationHistory();
      var nextId = 0;
      final service = RecitationEvaluationService(
        passage: passage,
        provider: provider,
        historyRepository: history,
        clock: () => DateTime.utc(2026, 12, 9),
        sampleIdFactory: () => 'sample-${++nextId}',
      );

      final sample = await service.evaluate(
        recording: _recording(),
        conditions: const EvaluationRecordingConditions(
          environment: 'quiet',
          speed: 'natural',
          distance: 'normal',
          recitationStyle: 'murattal',
        ),
      );

      expect(sample.status, RecitationEvaluationStatus.completed);
      expect(sample.recordingId, 'recording-1');
      expect(sample.recordingCreatedAt, DateTime.utc(2026, 12, 9));
      expect(sample.recordingDuration, const Duration(seconds: 12));
      expect(sample.recordingSizeInBytes, 12000);
      expect(sample.rawTranscript, provider.transcript);
      expect(sample.processingDuration, const Duration(milliseconds: 321));
      expect(sample.referenceWordCount, passage.words.length);
      expect(sample.exactMatches, passage.words.length);
      expect(sample.wordErrorRate, 0);
      expect(sample.recordingConditions.environment, 'quiet');
      expect(sample.canonicalReference.sourceId, 'tanzil-quran-uthmani');
      expect(history.records, [sample]);
      expect(passage.ayahs.first.text, contains('بِسْمِ'));
    },
  );

  testWidgets('evaluation screen displays real-provider output as WER only', (
    tester,
  ) async {
    final provider = _FakeProvider(
      transcript: passage.ayahs.map((ayah) => ayah.text).join(' '),
      duration: const Duration(milliseconds: 321),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RecitationEvaluationScreen(
          passage: passage,
          recordings: [_recording()],
          provider: provider,
          historyRepository: _MemoryEvaluationHistory(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('evaluation-disclaimer')), findsOneWidget);
    final disclaimer = tester.widget<Text>(
      find.byKey(const ValueKey('evaluation-disclaimer')),
    );
    expect(
      disclaimer.data,
      contains('does not judge pronunciation or Tajweed'),
    );
    expect(
      find.byKey(const ValueKey('evaluation-no-recordings')),
      findsNothing,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('run-recognition-evaluation')),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.byKey(const ValueKey('run-recognition-evaluation')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('run-recognition-evaluation')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('evaluation-confirm-model-download')),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('evaluation-status')),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('evaluation-status')), findsOneWidget);
    expect(find.text('Status: completed'), findsOneWidget);
    expect(find.byKey(const ValueKey('evaluation-wer')), findsOneWidget);
    final wer = tester.widget<Text>(
      find.byKey(const ValueKey('evaluation-wer')),
    );
    expect(wer.data, startsWith('WER: 0.0%'));
    expect(find.byKey(const ValueKey('evaluation-transcript')), findsOneWidget);
    expect(provider.callCount, 1);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('evaluation-cer')),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('evaluation-cer')), findsOneWidget);
  });

  testWidgets('evaluation screen selects an engine and records provenance', (
    tester,
  ) async {
    final whisper = _FakeProvider(
      transcript: passage.ayahs.map((ayah) => ayah.text).join(' '),
    );
    final quranAsr = _FakeProvider(
      transcript: passage.ayahs.map((ayah) => ayah.text).join(' '),
      engine: const RecognitionEngineDescriptor(
        id: 'quran-asr-test',
        name: 'Quran ASR Small',
        version: 'pinned-test-revision',
        modelDownloadSizeInBytes: 36 * 1024 * 1024,
      ),
    );
    final history = _MemoryEvaluationHistory();

    await tester.pumpWidget(
      MaterialApp(
        home: RecitationEvaluationScreen(
          passage: passage,
          recordings: [_recording()],
          provider: whisper,
          additionalProviders: [quranAsr],
          historyRepository: history,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('evaluation-engine-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quran ASR Small · pinned-test-revision').last);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('run-recognition-evaluation')),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('run-recognition-evaluation')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('evaluation-confirm-model-download')),
    );
    await tester.pumpAndSettle();

    expect(whisper.callCount, 0);
    expect(quranAsr.callCount, 1);
    expect(history.records.single.engineId, 'quran-asr-test');
    expect(history.records.single.engineVersion, 'pinned-test-revision');
  });

  test(
    'persists no-speech and failed recognition as explicit separate statuses',
    () async {
      final history = _MemoryEvaluationHistory();
      final noSpeech = RecitationEvaluationService(
        passage: passage,
        provider: _FakeProvider(transcript: ''),
        historyRepository: history,
        sampleIdFactory: () => 'no-speech',
      );
      final failed = RecitationEvaluationService(
        passage: passage,
        provider: _FakeProvider(
          transcript: '',
          error: StateError('inference failed'),
        ),
        historyRepository: history,
        sampleIdFactory: () => 'failed-run',
      );

      final emptyResult = await noSpeech.evaluate(
        recording: _recording(),
        conditions: const EvaluationRecordingConditions.unknown(),
      );
      final failedResult = await failed.evaluate(
        recording: _recording(),
        conditions: const EvaluationRecordingConditions.unknown(),
      );

      expect(emptyResult.status, RecitationEvaluationStatus.noSpeech);
      expect(emptyResult.rawTranscript, isEmpty);
      expect(emptyResult.deletions, passage.words.length);
      expect(emptyResult.wordErrorRate, 1);
      expect(failedResult.status, RecitationEvaluationStatus.failed);
      expect(failedResult.rawTranscript, isNull);
      expect(failedResult.wordErrorRate, isNull);
      expect(failedResult.errorMessage, contains('inference failed'));
      expect(history.records, hasLength(2));
    },
  );

  test(
    'repeated evaluation of one recording creates independent samples',
    () async {
      final history = _MemoryEvaluationHistory();
      var currentTranscript = passage.ayahs.map((ayah) => ayah.text).join(' ');
      final service = RecitationEvaluationService(
        passage: passage,
        provider: _MutableProvider(() => currentTranscript),
        historyRepository: history,
        sampleIdFactory: (() {
          var id = 0;
          return () => 'repeat-${++id}';
        })(),
      );

      final first = await service.evaluate(
        recording: _recording(),
        conditions: const EvaluationRecordingConditions.unknown(),
      );
      currentTranscript = 'بدء';
      final second = await service.evaluate(
        recording: _recording(),
        conditions: const EvaluationRecordingConditions.unknown(),
      );

      expect(first.recordingId, second.recordingId);
      expect(first.sampleId, isNot(second.sampleId));
      expect(history.records, hasLength(2));
      expect(
        RecitationEvaluationSummary.fromRecords(
          history.records,
        ).evaluatedSamples,
        2,
      );
    },
  );

  test(
    'records missing audio and rejects passage mismatch without recognition',
    () async {
      final provider = _FakeProvider(transcript: 'should not run');
      final history = _MemoryEvaluationHistory();
      var nextId = 0;
      final service = RecitationEvaluationService(
        passage: passage,
        provider: provider,
        historyRepository: history,
        sampleIdFactory: () => 'invalid-input-${++nextId}',
      );

      final missingRecording = await service.evaluate(
        recording: _recording(status: SavedRecordingStatus.missing),
        conditions: const EvaluationRecordingConditions.unknown(),
      );
      final mismatchedRecording = await service.evaluate(
        recording: _recording(startAyah: 2),
        conditions: const EvaluationRecordingConditions.unknown(),
      );

      expect(missingRecording.status, RecitationEvaluationStatus.failed);
      expect(missingRecording.errorMessage, contains('missing'));
      expect(mismatchedRecording.status, RecitationEvaluationStatus.failed);
      expect(mismatchedRecording.errorMessage, contains('does not match'));
      expect(provider.callCount, 0);
      expect(history.records, [mismatchedRecording, missingRecording]);
    },
  );

  test(
    'file history round-trips samples and filters by canonical passage',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'mueen-evaluation-history-',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final repository = FileEvaluationHistoryRepository(
        rootDirectory: directory,
      );
      final record = _record();

      await repository.append(record);

      final loaded =
          await FileEvaluationHistoryRepository(
            rootDirectory: directory,
          ).listForPassage(
            surahNumber: 1,
            ayahNumbers: const [1, 2, 3, 4, 5, 6, 7],
          );
      final otherPassage = await repository.listForPassage(
        surahNumber: 1,
        ayahNumbers: const [1],
      );

      expect(loaded.single.toJson(), record.toJson());
      expect(loaded.single.rawTranscript, record.rawTranscript);
      expect(otherPassage, isEmpty);
      await expectLater(repository.append(record), throwsStateError);
    },
  );
}

SessionRecording _recording({
  SavedRecordingStatus status = SavedRecordingStatus.available,
  int startAyah = 1,
  int endAyah = 7,
}) {
  return SessionRecording(
    recordingId: 'recording-1',
    sessionId: 'session-local',
    surahNumber: 1,
    surahNameArabic: 'الفاتحة',
    startAyah: startAyah,
    endAyah: endAyah,
    filePath: '/private/recording.wav',
    createdAt: DateTime.utc(2026, 12, 9),
    duration: const Duration(seconds: 12),
    sizeInBytes: 12000,
    status: status,
    outcome: RecordingOutcome.completed,
  );
}

RecitationEvaluationRecord _record() {
  return RecitationEvaluationRecord(
    sampleId: 'persistent-sample',
    canonicalReference: CanonicalPassageReference(
      sourceId: 'tanzil-quran-uthmani',
      sourceVersion: '1.1',
      surahNumber: 1,
      ayahNumbers: const [1, 2, 3, 4, 5, 6, 7],
    ),
    speakerId: 'local-session-local',
    recordingId: 'recording-1',
    sessionId: 'session-local',
    recordingCreatedAt: DateTime.utc(2026, 12, 9),
    recordingDuration: const Duration(seconds: 12),
    recordingSizeInBytes: 12000,
    recordingConditions: const EvaluationRecordingConditions(
      environment: 'moderateNoise',
      speed: 'fast',
      distance: 'distant',
      recitationStyle: 'mujawwad',
    ),
    status: RecitationEvaluationStatus.completed,
    evaluatedAt: DateTime.utc(2026, 12, 9),
    processingDuration: const Duration(milliseconds: 450),
    referenceWordCount: 1,
    recognizedWordCount: 1,
    exactMatches: 1,
    orthographicMatches: 0,
    substitutions: 0,
    deletions: 0,
    insertions: 0,
    rawTranscript: 'raw transcript',
  );
}

class _MemoryEvaluationHistory implements EvaluationHistoryRepository {
  final records = <RecitationEvaluationRecord>[];

  @override
  Future<void> append(RecitationEvaluationRecord record) async {
    if (records.any((existing) => existing.sampleId == record.sampleId)) {
      throw StateError('Duplicate sample ID.');
    }
    records.insert(0, record);
  }

  @override
  Future<List<RecitationEvaluationRecord>> listForPassage({
    required int surahNumber,
    required List<int> ayahNumbers,
  }) async => records.where((record) {
    final reference = record.canonicalReference;
    return reference.surahNumber == surahNumber &&
        reference.ayahNumbers.length == ayahNumbers.length &&
        List.generate(
          ayahNumbers.length,
          (index) => index,
        ).every((index) => reference.ayahNumbers[index] == ayahNumbers[index]);
  }).toList();
}

class _FakeProvider implements SpeechRecognitionProvider {
  _FakeProvider({
    required this.transcript,
    this.error,
    this.duration,
    this.engine = const RecognitionEngineDescriptor(
      id: 'evaluation-test-engine',
      name: 'Evaluation test engine',
      version: 'test',
    ),
  });

  final String transcript;
  final Object? error;
  final Duration? duration;
  final RecognitionEngineDescriptor engine;
  var callCount = 0;

  @override
  RecognitionEngineDescriptor get descriptor => engine;

  @override
  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  }) async {
    callCount++;
    if (error != null) throw error!;
    onProgress?.call(SpeechRecognitionStage.transcribing, null);
    return SpeechRecognitionTranscript(
      text: transcript,
      language: 'ar',
      processingDuration: duration,
    );
  }

  @override
  Future<void> cancel() async {}
}

class _MutableProvider implements SpeechRecognitionProvider {
  _MutableProvider(this._transcript);

  final String Function() _transcript;

  @override
  RecognitionEngineDescriptor get descriptor =>
      const RecognitionEngineDescriptor(
        id: 'mutable-test-engine',
        name: 'Mutable test engine',
        version: 'test',
      );

  @override
  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  }) async => SpeechRecognitionTranscript(
    text: _transcript(),
    language: 'ar',
    processingDuration: const Duration(milliseconds: 50),
  );

  @override
  Future<void> cancel() async {}
}
