import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_whisper_ggml/flutter_whisper.dart';
import 'package:quran_recitation_mobile/audio/recording_history_contract.dart';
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
          (word) => word.status == TranscriptWordStatus.matched,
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
      await wavFile.writeAsBytes(_validWavHeader());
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
      },
    );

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

Uint8List _validWavHeader() {
  final bytes = Uint8List(48);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  bytes.setRange(8, 12, 'WAVE'.codeUnits);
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
  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  }) async {
    if (error != null) throw error!;
    onProgress?.call(SpeechRecognitionStage.transcribing, null);
    return transcript!;
  }
}

class _CompletingSpeechRecognitionProvider
    implements SpeechRecognitionProvider {
  final completer = Completer<SpeechRecognitionTranscript>();

  @override
  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  }) {
    return completer.future;
  }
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
  WhisperTranscribeConfig? lastConfig;
  bool disposed = false;

  @override
  Future<WhisperResult> transcribe(
    Float32List samples,
    WhisperTranscribeConfig config, {
    void Function(int progress)? onProgress,
    void Function(WhisperSegment segment)? onSegment,
  }) async {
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
