import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_whisper_ggml/flutter_whisper.dart';
import 'package:quran_recitation_mobile/audio/recording_history_contract.dart';
import 'package:quran_recitation_mobile/evaluation/arabic_text_evaluation.dart';
import 'package:quran_recitation_mobile/evaluation/recitation_evaluation_record.dart';
import 'package:quran_recitation_mobile/evaluation/evaluation_models.dart';
import 'package:quran_recitation_mobile/quran/quran_models.dart';
import 'package:quran_recitation_mobile/quran/quran_repository.dart';
import 'package:quran_recitation_mobile/recognition/arabic_transcript_comparison.dart';
import 'package:quran_recitation_mobile/recognition/recitation_analysis_controller.dart';
import 'package:quran_recitation_mobile/recognition/speech_recognition_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranPassage passage;

  setUpAll(() async {
    passage = await const AssetQuranRepository().loadAlFatiha();
  });

  group('ArabicTranscriptNormalizer', () {
    test('removes marks, tatweel, punctuation, and normalizes wasla only', () {
      expect(ArabicTranscriptNormalizer.tokenize('ٱلرَّحْمَـٰنِ، أَحَدٌ!'), [
        'الرحمن',
        'أحد',
      ]);
      expect(
        ArabicTranscriptNormalizer.normalizeWord('أَ'),
        isNot(ArabicTranscriptNormalizer.normalizeWord('اَ')),
      );
      expect(
        ArabicTranscriptNormalizer.normalizeWord('ا\u0654'),
        isNot(ArabicTranscriptNormalizer.normalizeWord('ا')),
      );
    });

    group('ArabicTextEvaluator', () {
      test('calculates standard WER and preserves raw transcripts', () {
        final result = ArabicTextEvaluator.evaluate(
          referenceText: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ',
          rawTranscript: 'بِسْمِ خَطَأ الرَّحْمَٰنِ زيادة',
        );

        expect(result.referenceWordCount, 3);
        expect(result.recognizedWordCount, 4);
        expect(result.exactMatches, 2);
        expect(result.substitutions, 1);
        expect(result.deletions, 0);
        expect(result.insertions, 1);
        expect(result.wordErrorRate, closeTo(2 / 3, 1e-10));
        expect(result.rawTranscript, 'بِسْمِ خَطَأ الرَّحْمَٰنِ زيادة');
      });

      test('handles empty transcript and empty reference text', () {
        final emptyOutput = ArabicTextEvaluator.evaluate(
          referenceText: 'بِسْمِ اللَّهِ',
          rawTranscript: '',
        );
        final emptyReference = ArabicTextEvaluator.evaluate(
          referenceText: '',
          rawTranscript: 'كلمة',
        );

        expect(emptyOutput.wordErrorRate, 1);
        expect(emptyOutput.deletions, 2);
        expect(emptyReference.referenceWordCount, 0);
        expect(emptyReference.insertions, 1);
        expect(emptyReference.wordErrorRate, isNull);
      });

      test(
        'normalizes Quranic marks, punctuation, and wasla but not hamza',
        () {
          final result = ArabicTextEvaluator.evaluate(
            referenceText: 'ٱلرَّحْمَـٰنِ، أَحَدٌ',
            rawTranscript: 'الرحمن أحد',
          );
          final differentAlif = ArabicTextEvaluator.evaluate(
            referenceText: 'أ',
            rawTranscript: 'ا',
          );

          expect(result.wordErrorRate, 0);
          expect(result.orthographicMatches, 2);
          expect(differentAlif.wordErrorRate, 1);
        },
      );

      test('calculates CER on normalized Arabic letters, excluding spaces', () {
        final exact = ArabicTextEvaluator.evaluate(
          referenceText: 'بِسْمِ اللَّهِ',
          rawTranscript: 'بسم الله',
        );
        final substituted = ArabicTextEvaluator.evaluate(
          referenceText: 'بسم',
          rawTranscript: 'بثم',
        );

        expect(exact.characterMetrics.referenceCharacterCount, 7);
        expect(exact.characterMetrics.recognizedCharacterCount, 7);
        expect(exact.characterErrorRate, 0);
        expect(substituted.characterMetrics.substitutions, 1);
        expect(substituted.characterMetrics.deletions, 0);
        expect(substituted.characterMetrics.insertions, 0);
        expect(substituted.characterErrorRate, closeTo(1 / 3, 1e-10));
        expect(substituted.wordErrorRate, 1);
      });

      test('aggregates multiple samples using weighted word counts', () {
        final first = _evaluationRecord(
          sampleId: 'evaluation-one',
          recordingId: 'recording-one',
          referenceCount: 2,
          recognizedCount: 2,
          exactMatches: 1,
          substitutions: 1,
        );
        final second = _evaluationRecord(
          sampleId: 'evaluation-two',
          recordingId: 'recording-two',
          referenceCount: 8,
          recognizedCount: 8,
          exactMatches: 8,
        );
        final summary = RecitationEvaluationSummary.fromRecords([
          first,
          second,
        ]);

        expect(summary.evaluatedSamples, 2);
        expect(summary.referenceWordCount, 10);
        expect(summary.errors, 1);
        expect(summary.wordErrorRate, 0.1);
      });
    });
  });

  group('ArabicTranscriptComparison', () {
    test('matches the canonical Al-Fatiha words', () {
      final expectedTranscript = passage.words
          .map((word) => word.text)
          .join(' ');
      final result = ArabicTranscriptComparison.compare(
        passage: passage,
        rawTranscript: expectedTranscript,
      );
      expect(
        result.words.every(
          (word) => word.status == TranscriptWordStatus.matched,
        ),
        isTrue,
      );
      expect(result.rawTranscript, expectedTranscript);
    });

    test('matches common unvowelled recognition output', () {
      final transcript = passage.words
          .map((word) => ArabicTranscriptNormalizer.normalizeWord(word.text))
          .join(' ');
      final result = ArabicTranscriptComparison.compare(
        passage: passage,
        rawTranscript: transcript,
      );
      expect(
        result.words.every(
          (word) => word.status == TranscriptWordStatus.orthographicMatch,
        ),
        isTrue,
      );
    });

    test('reports substitutions, missing words, and extra words', () {
      final words = passage.words.map((word) => word.text).toList();
      words[2] = 'خطأ';
      words.removeAt(6);
      words.insert(8, 'زيادة');

      final result = ArabicTranscriptComparison.compare(
        passage: passage,
        rawTranscript: words.join(' '),
      );

      expect(
        result.words.any(
          (word) => word.status == TranscriptWordStatus.different,
        ),
        isTrue,
      );
      expect(
        result.words.any((word) => word.status == TranscriptWordStatus.missing),
        isTrue,
      );
      expect(
        result.words.any((word) => word.status == TranscriptWordStatus.extra),
        isTrue,
      );
    });

    test('retains the raw transcript and handles empty output', () {
      final result = ArabicTranscriptComparison.compare(
        passage: passage,
        rawTranscript: '',
      );
      expect(result.rawTranscript, isEmpty);
      expect(result.words, hasLength(passage.words.length));
      expect(
        result.words.every(
          (word) => word.status == TranscriptWordStatus.missing,
        ),
        isTrue,
      );
    });

    test('aligns a partial transcript without rewriting canonical words', () {
      final result = ArabicTranscriptComparison.compare(
        passage: passage,
        rawTranscript: passage.words.take(3).map((word) => word.text).join(' '),
      );
      expect(result.rawTranscript.split(RegExp(r'\s+')), hasLength(3));
      expect(
        result.words.where(
          (word) => word.status == TranscriptWordStatus.missing,
        ),
        hasLength(passage.words.length - 3),
      );
    });
  });

  group('OfflineWhisperSpeechRecognitionProvider', () {
    late Directory temporaryDirectory;
    late File wavFile;
    late _FakeWhisperBackend backend;
    late _FakeWhisperAudioDecoder decoder;

    setUp(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp(
        'mueen-recognition-',
      );
      wavFile = File('${temporaryDirectory.path}/take.wav');
      await wavFile.writeAsBytes(_validWavBytes());
      backend = _FakeWhisperBackend();
      decoder = _FakeWhisperAudioDecoder();
    });

    tearDown(() async {
      await temporaryDirectory.delete(recursive: true);
    });

    test(
      'transcribes a validated local WAV and reports no confidence',
      () async {
        backend.resultText = 'بِسْمِ اللَّهِ';
        final provider = OfflineWhisperSpeechRecognitionProvider(
          loadSession: _fakeLoader(backend, decoder),
        );

        final transcript = await provider.transcribeFile(wavFile.path);

        expect(transcript.text, 'بِسْمِ اللَّهِ');
        expect(transcript.language, 'ar');
        expect(transcript.confidence, isNull);
        expect(decoder.decodedPath, wavFile.path);
        expect(backend.lastConfig?.language, 'ar');
        expect(backend.disposed, isTrue);
        expect(transcript.processingDuration, isNotNull);
      },
    );

    test(
      'rejects short and unsupported WAV files before loading model',
      () async {
        var loadCount = 0;
        final provider = OfflineWhisperSpeechRecognitionProvider(
          loadSession:
              ({required onDownloadProgress, required onModelProgress}) async {
                loadCount++;
                throw StateError('model must not load');
              },
        );
        final shortWav = File('${temporaryDirectory.path}/short.wav');
        await shortWav.writeAsBytes(_validWavBytes(audioDurationMs: 100));
        final unsupportedWav = File('${temporaryDirectory.path}/float.wav');
        await unsupportedWav.writeAsBytes(
          _validWavBytes(format: 3, bitsPerSample: 64),
        );

        await expectLater(
          provider.transcribeFile(shortWav.path),
          throwsA(isA<FormatException>()),
        );
        await expectLater(
          provider.transcribeFile(unsupportedWav.path),
          throwsA(isA<FormatException>()),
        );
        expect(loadCount, 0);
      },
    );

    test('surfaces model initialization and inference failures', () async {
      final failedLoad = OfflineWhisperSpeechRecognitionProvider(
        loadSession:
            ({required onDownloadProgress, required onModelProgress}) =>
                Future.error(StateError('model initialization failed')),
      );
      await expectLater(
        failedLoad.transcribeFile(wavFile.path),
        throwsA(isA<StateError>()),
      );

      backend.error = StateError('inference failed');
      final failedInference = OfflineWhisperSpeechRecognitionProvider(
        loadSession: _fakeLoader(backend, decoder),
      );
      await expectLater(
        failedInference.transcribeFile(wavFile.path),
        throwsA(isA<StateError>()),
      );
      expect(backend.disposed, isTrue);
    });

    test(
      'rejects missing, non-WAV, and malformed inputs before loading',
      () async {
        var loadCount = 0;
        final provider = OfflineWhisperSpeechRecognitionProvider(
          loadSession:
              ({required onDownloadProgress, required onModelProgress}) async {
                loadCount++;
                throw StateError('model must not load for invalid input');
              },
        );

        await expectLater(
          provider.transcribeFile('${temporaryDirectory.path}/missing.wav'),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(
          provider.transcribeFile('${temporaryDirectory.path}/take.mp3'),
          throwsA(isA<FormatException>()),
        );
        final malformed = File('${temporaryDirectory.path}/malformed.wav');
        await malformed.writeAsBytes(List<int>.filled(48, 0));
        await expectLater(
          provider.transcribeFile(malformed.path),
          throwsA(isA<FormatException>()),
        );
        expect(loadCount, 0);
      },
    );
  });

  group('RecitationAnalysisController', () {
    test(
      'reports no-speech, processing failures, and passage restrictions',
      () async {
        final provider = _FakeSpeechRecognitionProvider(
          transcript: const SpeechRecognitionTranscript(
            text: '',
            language: 'ar',
          ),
        );
        final controller = RecitationAnalysisController(
          passage: passage,
          provider: provider,
        );

        await controller.analyze(_recording());
        expect(controller.status, RecitationAnalysisStatus.noSpeech);
        expect(controller.comparison, isNull);
        expect(controller.recordingId, 'sample-recording');

        final failingController = RecitationAnalysisController(
          passage: passage,
          provider: _FakeSpeechRecognitionProvider(
            error: StateError('decoder'),
          ),
        );
        await failingController.analyze(_recording());
        expect(failingController.status, RecitationAnalysisStatus.failed);
        expect(failingController.errorMessage, contains('decoder'));

        final unsupportedController = RecitationAnalysisController(
          passage: passage,
          provider: provider,
        );
        await unsupportedController.analyze(_recording(surahNumber: 2));
        expect(unsupportedController.status, RecitationAnalysisStatus.failed);
        expect(
          unsupportedController.errorMessage,
          contains('limited to Al-Fatiha'),
        );

        controller.dispose();
        failingController.dispose();
        unsupportedController.dispose();
      },
    );

    test(
      'screen disposal during inference does not notify disposed listeners',
      () async {
        final provider = _CompletingSpeechRecognitionProvider();
        final controller = RecitationAnalysisController(
          passage: passage,
          provider: provider,
        );
        final pending = controller.analyze(_recording());
        controller.dispose();
        provider.completer.complete(
          const SpeechRecognitionTranscript(
            text: 'بِسْمِ اللَّهِ',
            language: 'ar',
          ),
        );

        await expectLater(pending, completes);
      },
    );
  });
}

WhisperSessionLoader _fakeLoader(
  _FakeWhisperBackend backend,
  _FakeWhisperAudioDecoder decoder,
) {
  return ({required onDownloadProgress, required onModelProgress}) async {
    return FlutterWhisper.withBackend(backend, audioDecoder: decoder);
  };
}

RecitationEvaluationRecord _evaluationRecord({
  required String sampleId,
  required String recordingId,
  required int referenceCount,
  required int recognizedCount,
  required int exactMatches,
  int orthographicMatches = 0,
  int substitutions = 0,
  int deletions = 0,
  int insertions = 0,
}) {
  return RecitationEvaluationRecord(
    sampleId: sampleId,
    canonicalReference: CanonicalPassageReference(
      sourceId: 'tanzil-quran-uthmani',
      sourceVersion: '1.1',
      surahNumber: 1,
      ayahNumbers: const [1, 2, 3, 4, 5, 6, 7],
    ),
    speakerId: 'anonymous-speaker',
    recordingId: recordingId,
    sessionId: 'session-one',
    recordingCreatedAt: DateTime.utc(2026, 12, 9),
    recordingDuration: const Duration(seconds: 12),
    recordingSizeInBytes: 12000,
    recordingConditions: const EvaluationRecordingConditions.unknown(),
    status: RecitationEvaluationStatus.completed,
    evaluatedAt: DateTime.utc(2026, 12, 9),
    processingDuration: const Duration(milliseconds: 100),
    referenceWordCount: referenceCount,
    recognizedWordCount: recognizedCount,
    exactMatches: exactMatches,
    orthographicMatches: orthographicMatches,
    substitutions: substitutions,
    deletions: deletions,
    insertions: insertions,
    rawTranscript: 'recognized',
  );
}

Uint8List _validWavBytes({
  int audioDurationMs = 500,
  int format = 1,
  int bitsPerSample = 16,
}) {
  const sampleRate = 16000;
  const channels = 1;
  final frameSize = (bitsPerSample ~/ 8) * channels;
  final dataLength = (sampleRate * audioDurationMs ~/ 1000) * frameSize;
  final bytes = Uint8List(44 + dataLength);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  bytes.setRange(8, 12, 'WAVE'.codeUnits);
  bytes.setRange(12, 16, 'fmt '.codeUnits);
  bytes.setRange(36, 40, 'data'.codeUnits);
  ByteData.sublistView(bytes)
    ..setUint32(4, bytes.length - 8, Endian.little)
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, format, Endian.little)
    ..setUint16(22, channels, Endian.little)
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * frameSize, Endian.little)
    ..setUint16(32, frameSize, Endian.little)
    ..setUint16(34, bitsPerSample, Endian.little)
    ..setUint32(40, dataLength, Endian.little);
  return bytes;
}

SessionRecording _recording({int surahNumber = 1}) {
  return SessionRecording(
    recordingId: 'sample-recording',
    sessionId: 'sample-session',
    surahNumber: surahNumber,
    surahNameArabic: 'الفاتحة',
    startAyah: 1,
    endAyah: 7,
    filePath: '/private/sample.wav',
    createdAt: DateTime.utc(2026, 11, 27),
    duration: const Duration(seconds: 10),
    sizeInBytes: 1024,
    status: SavedRecordingStatus.available,
    outcome: RecordingOutcome.completed,
  );
}

class _FakeSpeechRecognitionProvider implements SpeechRecognitionProvider {
  _FakeSpeechRecognitionProvider({this.transcript, this.error});

  final SpeechRecognitionTranscript? transcript;
  final Object? error;

  @override
  RecognitionEngineDescriptor get descriptor =>
      const RecognitionEngineDescriptor(
        id: 'test-engine',
        name: 'Test recognition engine',
        version: 'test',
      );

  @override
  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  }) async {
    if (error != null) throw error!;
    onProgress?.call(SpeechRecognitionStage.transcribing, null);
    return transcript!;
  }

  @override
  Future<void> cancel() async {}
}

class _CompletingSpeechRecognitionProvider
    implements SpeechRecognitionProvider {
  final completer = Completer<SpeechRecognitionTranscript>();

  @override
  RecognitionEngineDescriptor get descriptor =>
      const RecognitionEngineDescriptor(
        id: 'completing-test-engine',
        name: 'Completing test engine',
        version: 'test',
      );

  @override
  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  }) {
    return completer.future;
  }

  @override
  Future<void> cancel() async {}
}

class _FakeWhisperAudioDecoder implements WhisperAudioDecoder {
  String? decodedPath;

  @override
  Future<Float32List> decode(String inputPath) async {
    decodedPath = inputPath;
    return Float32List.fromList([0.1, 0.2]);
  }

  @override
  Future<void> cancel() async {}
}

class _FakeWhisperBackend implements WhisperBackend {
  String resultText = '';
  Object? error;
  WhisperTranscribeConfig? lastConfig;
  bool disposed = false;

  @override
  Future<WhisperResult> transcribe(
    Float32List samples,
    WhisperTranscribeConfig config, {
    void Function(int progress)? onProgress,
    void Function(WhisperSegment segment)? onSegment,
  }) async {
    if (error != null) throw error!;
    lastConfig = config;
    onProgress?.call(100);
    final segments = resultText.isEmpty
        ? const <WhisperSegment>[]
        : [
            WhisperSegment(
              text: resultText,
              start: Duration.zero,
              end: const Duration(seconds: 1),
            ),
          ];
    return WhisperResult(language: 'ar', segments: segments);
  }

  @override
  void cancel() {}

  @override
  void dispose() {
    disposed = true;
  }
}
