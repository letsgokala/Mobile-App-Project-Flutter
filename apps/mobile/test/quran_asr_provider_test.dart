import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/recognition/quran_asr_model_store.dart';
import 'package:quran_recitation_mobile/recognition/quran_asr_small_provider.dart';
import 'package:quran_recitation_mobile/recognition/quran_asr_wav_decoder.dart';
import 'package:quran_recitation_mobile/recognition/speech_recognition_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('QuranAsrWavDecoder', () {
    late Directory temporaryDirectory;

    setUp(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp(
        'mueen-quran-asr-wav-',
      );
    });

    tearDown(() async {
      await temporaryDirectory.delete(recursive: true);
    });

    test(
      'converts little-endian PCM16 mono samples to normalized floats',
      () async {
        final file = File('${temporaryDirectory.path}/valid.wav');
        final bytes = _wavBytes()
          ..letSample(0, 0)
          ..letSample(1, 16384)
          ..letSample(2, -32768);
        await file.writeAsBytes(bytes);

        final metadata = await QuranAsrWavDecoder.inspectFile(file.path);
        final waveform = await QuranAsrWavDecoder.decodeFile(file.path);

        expect(metadata.duration, const Duration(seconds: 1));
        expect(waveform.sampleRate, 16000);
        expect(waveform.duration, const Duration(seconds: 1));
        expect(waveform.samples.take(3), [0, 0.5, -1]);
      },
    );

    test(
      'rejects short, missing, non-WAV and unsupported-format input',
      () async {
        final short = File('${temporaryDirectory.path}/short.wav');
        await short.writeAsBytes(_wavBytes(durationMs: 200));
        final unsupported = File('${temporaryDirectory.path}/unsupported.wav');
        await unsupported.writeAsBytes(_wavBytes(sampleRate: 8000));
        final malformed = File('${temporaryDirectory.path}/malformed.wav');
        await malformed.writeAsBytes(List<int>.filled(48, 0));

        await expectLater(
          QuranAsrWavDecoder.inspectFile(short.path),
          throwsA(isA<FormatException>()),
        );
        await expectLater(
          QuranAsrWavDecoder.inspectFile(unsupported.path),
          throwsA(isA<FormatException>()),
        );
        await expectLater(
          QuranAsrWavDecoder.inspectFile(malformed.path),
          throwsA(isA<FormatException>()),
        );
        await expectLater(
          QuranAsrWavDecoder.inspectFile('${temporaryDirectory.path}/gone.wav'),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(
          QuranAsrWavDecoder.inspectFile('${temporaryDirectory.path}/clip.mp3'),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test('rejects audio longer than the bounded inference duration', () async {
      final long = File('${temporaryDirectory.path}/long.wav');
      await long.writeAsBytes(_wavBytes(durationMs: 450001));

      await expectLater(
        QuranAsrWavDecoder.inspectFile(long.path),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('450-second'),
          ),
        ),
      );
    });
  });

  group('FileQuranAsrModelStore', () {
    late Directory temporaryDirectory;
    late List<int> modelBytes;
    late List<int> tokenBytes;
    late QuranAsrModelAsset modelAsset;
    late QuranAsrModelAsset tokensAsset;

    setUp(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp(
        'mueen-quran-asr-model-',
      );
      modelBytes = [1, 2, 3, 4, 5, 6];
      tokenBytes = [7, 8, 9];
      modelAsset = _asset('model.onnx', modelBytes);
      tokensAsset = _asset('tokens.txt', tokenBytes);
    });

    tearDown(() async {
      await temporaryDirectory.delete(recursive: true);
    });

    test(
      'downloads assets once, verifies hashes and reuses the cache',
      () async {
        final downloader = _FakeDownloader({
          modelAsset.uri: modelBytes,
          tokensAsset.uri: tokenBytes,
        });
        final store = FileQuranAsrModelStore(
          rootDirectory: temporaryDirectory,
          downloader: downloader,
          modelAsset: modelAsset,
          tokensAsset: tokensAsset,
          revision: 'test-revision',
        );
        final progress = <int>[];
        final files = await store.ensureAvailable(
          onProgress: (received, total) {
            expect(total, modelBytes.length + tokenBytes.length);
            progress.add(received);
          },
        );
        final reused = await store.ensureAvailable();

        expect(downloader.downloadCount, 2);
        expect(File(files.modelPath).readAsBytesSync(), modelBytes);
        expect(File(files.tokensPath).readAsBytesSync(), tokenBytes);
        expect(reused.modelPath, files.modelPath);
        expect(progress.last, modelBytes.length + tokenBytes.length);
      },
    );

    test(
      'preserves partial downloads for retry and removes checksum failures',
      () async {
        final downloader = _FakeDownloader({
          modelAsset.uri: modelBytes,
          tokensAsset.uri: tokenBytes,
        })..interruptFirstDownload = true;
        final store = FileQuranAsrModelStore(
          rootDirectory: temporaryDirectory,
          downloader: downloader,
          modelAsset: modelAsset,
          tokensAsset: tokensAsset,
          revision: 'retry-revision',
        );

        await expectLater(
          store.ensureAvailable(),
          throwsA(isA<SocketException>()),
        );
        final partial = File(
          '${temporaryDirectory.path}/mueen_models/quran_asr_small/'
          'retry-revision/tokens.txt.part',
        );
        expect(await partial.exists(), isTrue);

        await store.ensureAvailable();
        expect(downloader.downloadCount, 3);

        final corruptDownloader = _FakeDownloader({
          modelAsset.uri: [0, 0, 0, 0, 0, 0],
          tokensAsset.uri: tokenBytes,
        });
        final corruptStore = FileQuranAsrModelStore(
          rootDirectory: temporaryDirectory,
          downloader: corruptDownloader,
          modelAsset: modelAsset,
          tokensAsset: tokensAsset,
          revision: 'corrupt-revision',
        );
        await expectLater(
          corruptStore.ensureAvailable(),
          throwsA(isA<FormatException>()),
        );
        expect(
          await File(
            '${temporaryDirectory.path}/mueen_models/quran_asr_small/'
            'corrupt-revision/model.onnx.part',
          ).exists(),
          isFalse,
        );
      },
    );
  });

  group('QuranAsrSmallSpeechRecognitionProvider', () {
    late Directory temporaryDirectory;
    late File audioFile;
    late _FakeModelStore modelStore;

    setUp(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp(
        'mueen-quran-asr-provider-',
      );
      audioFile = File('${temporaryDirectory.path}/take.wav');
      await audioFile.writeAsBytes(_wavBytes());
      modelStore = _FakeModelStore();
    });

    tearDown(() async {
      await temporaryDirectory.delete(recursive: true);
    });

    test(
      'returns genuine provider output without inventing confidence',
      () async {
        final stages = <SpeechRecognitionStage>[];
        final provider = QuranAsrSmallSpeechRecognitionProvider(
          modelStore: modelStore,
          inference:
              (
                files,
                path, {
                required onStage,
                required onIsolateStarted,
              }) async {
                expect(files.revision, quranAsrSmallRevision);
                expect(path, audioFile.path);
                onStage(SpeechRecognitionStage.loadingModel);
                onStage(SpeechRecognitionStage.transcribing);
                return QuranAsrInferenceOutput(
                  rawText: '▁بسم▁الله',
                  tokens: const ['▁', 'ب', 'س', 'م', '▁', 'ا', 'ل', 'ل', 'ه'],
                  timestamps: const [0, 0.1, 0.2],
                  modelLoadDuration: const Duration(milliseconds: 35),
                  processingDuration: const Duration(milliseconds: 180),
                );
              },
        );

        final transcript = await provider.transcribeFile(
          audioFile.path,
          onProgress: (stage, _) => stages.add(stage),
        );

        expect(transcript.text, 'بسم الله');
        expect(transcript.rawModelOutput, '▁بسم▁الله');
        expect(transcript.rawTokens, contains('ب'));
        expect(transcript.tokenTimestamps, [0, 0.1, 0.2]);
        expect(transcript.confidence, isNull);
        expect(
          transcript.modelPreparationDuration,
          const Duration(milliseconds: 35),
        );
        expect(
          transcript.processingDuration,
          const Duration(milliseconds: 180),
        );
        expect(stages, [
          SpeechRecognitionStage.downloadingModel,
          SpeechRecognitionStage.loadingModel,
          SpeechRecognitionStage.transcribing,
        ]);
      },
    );

    test(
      'validates WAV before downloading and reports inference errors',
      () async {
        final invalid = File('${temporaryDirectory.path}/invalid.wav');
        await invalid.writeAsBytes(_wavBytes(sampleRate: 8000));
        final provider = QuranAsrSmallSpeechRecognitionProvider(
          modelStore: modelStore,
          inference: (_, _, {required onStage, required onIsolateStarted}) =>
              Future.error(StateError('native inference failed')),
        );

        await expectLater(
          provider.transcribeFile(invalid.path),
          throwsA(isA<FormatException>()),
        );
        expect(modelStore.ensureCount, 0);

        await expectLater(
          provider.transcribeFile(audioFile.path),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              contains('native inference failed'),
            ),
          ),
        );
        expect(modelStore.ensureCount, 1);
      },
    );

    test(
      'cancellation interrupts model preparation and resets provider state',
      () async {
        final pendingStore = _PendingModelStore();
        final provider = QuranAsrSmallSpeechRecognitionProvider(
          modelStore: pendingStore,
          inference: (_, _, {required onStage, required onIsolateStarted}) async {
            fail(
              'Inference must not start after model preparation is cancelled.',
            );
          },
        );
        final pending = provider.transcribeFile(audioFile.path);
        final cancelled = expectLater(pending, throwsA(isA<StateError>()));
        await pendingStore.started.future;
        await provider.cancel();

        await cancelled;
        expect(pendingStore.cancelled, isTrue);
      },
    );
  });
}

QuranAsrModelAsset _asset(String name, List<int> bytes) {
  return QuranAsrModelAsset(
    fileName: name,
    uri: 'https://example.test/$name',
    sizeInBytes: bytes.length,
    sha256: sha256.convert(bytes).toString(),
  );
}

Uint8List _wavBytes({
  int sampleRate = 16000,
  int channels = 1,
  int bitsPerSample = 16,
  int durationMs = 1000,
}) {
  final blockAlign = channels * (bitsPerSample ~/ 8);
  final dataLength = sampleRate * durationMs ~/ 1000 * blockAlign;
  final bytes = Uint8List(44 + dataLength);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  bytes.setRange(8, 12, 'WAVE'.codeUnits);
  bytes.setRange(12, 16, 'fmt '.codeUnits);
  bytes.setRange(36, 40, 'data'.codeUnits);
  ByteData.sublistView(bytes)
    ..setUint32(4, bytes.length - 8, Endian.little)
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, channels, Endian.little)
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * blockAlign, Endian.little)
    ..setUint16(32, blockAlign, Endian.little)
    ..setUint16(34, bitsPerSample, Endian.little)
    ..setUint32(40, dataLength, Endian.little);
  return bytes;
}

extension on Uint8List {
  void letSample(int index, int value) {
    ByteData.sublistView(this).setInt16(44 + index * 2, value, Endian.little);
  }
}

class _FakeDownloader implements ModelAssetDownloader {
  _FakeDownloader(this.bytesByUri);

  final Map<String, List<int>> bytesByUri;
  var downloadCount = 0;
  var interruptFirstDownload = false;

  @override
  Future<void> download({
    required Uri source,
    required File partialFile,
    required int expectedSize,
    required void Function(int downloadedBytes) onProgress,
  }) async {
    downloadCount++;
    final bytes = bytesByUri[source.toString()]!;
    if (interruptFirstDownload && downloadCount == 1) {
      final half = bytes.length ~/ 2;
      await partialFile.writeAsBytes(bytes.take(half).toList());
      onProgress(half);
      throw const SocketException('download interrupted');
    }
    final offset = await partialFile.exists() ? await partialFile.length() : 0;
    await partialFile.writeAsBytes(
      bytes.skip(offset).toList(),
      mode: FileMode.append,
    );
    onProgress(bytes.length);
  }

  @override
  Future<void> cancel() async {}
}

class _FakeModelStore implements QuranAsrModelStore {
  var ensureCount = 0;

  @override
  Future<QuranAsrModelFiles> ensureAvailable({
    void Function(int downloadedBytes, int totalBytes)? onProgress,
  }) async {
    ensureCount++;
    onProgress?.call(10, 10);
    return const QuranAsrModelFiles(
      modelPath: '/private/model.onnx',
      tokensPath: '/private/tokens.txt',
      revision: quranAsrSmallRevision,
    );
  }

  @override
  Future<void> cancel() async {}
}

class _PendingModelStore implements QuranAsrModelStore {
  final started = Completer<void>();
  final _result = Completer<QuranAsrModelFiles>();
  var cancelled = false;

  @override
  Future<QuranAsrModelFiles> ensureAvailable({
    void Function(int downloadedBytes, int totalBytes)? onProgress,
  }) {
    started.complete();
    return _result.future;
  }

  @override
  Future<void> cancel() async {
    cancelled = true;
    _result.complete(
      const QuranAsrModelFiles(
        modelPath: '/private/model.onnx',
        tokensPath: '/private/tokens.txt',
        revision: quranAsrSmallRevision,
      ),
    );
  }
}
