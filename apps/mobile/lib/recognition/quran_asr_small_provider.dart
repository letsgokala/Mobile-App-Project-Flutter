import 'dart:async';
import 'dart:isolate';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'speech_recognition_provider.dart';
import 'quran_asr_model_store.dart';
import 'quran_asr_wav_decoder.dart';

class QuranAsrInferenceOutput {
  QuranAsrInferenceOutput({
    required this.rawText,
    required List<String> tokens,
    required List<double> timestamps,
    required this.modelLoadDuration,
    required this.processingDuration,
  }) : tokens = List.unmodifiable(tokens),
       timestamps = List.unmodifiable(timestamps);

  final String rawText;
  final List<String> tokens;
  final List<double> timestamps;
  final Duration modelLoadDuration;
  final Duration processingDuration;
}

typedef QuranAsrInference =
    Future<QuranAsrInferenceOutput> Function(
      QuranAsrModelFiles modelFiles,
      String audioPath, {
      required void Function(SpeechRecognitionStage stage) onStage,
      required void Function(Isolate isolate) onIsolateStarted,
    });

class QuranAsrSmallSpeechRecognitionProvider
    implements SpeechRecognitionProvider {
  QuranAsrSmallSpeechRecognitionProvider({
    QuranAsrModelStore? modelStore,
    QuranAsrInference? inference,
  }) : _modelStore = modelStore ?? FileQuranAsrModelStore(),
       _inference = inference ?? _runQuranAsrInference;

  final QuranAsrModelStore _modelStore;
  final QuranAsrInference _inference;
  bool _running = false;
  bool _cancelRequested = false;
  Isolate? _inferenceIsolate;

  @override
  RecognitionEngineDescriptor get descriptor => RecognitionEngineDescriptor(
    id: 'quran-asr-small',
    name: 'Quran ASR Small',
    version: quranAsrSmallRevision,
    modelDownloadSizeInBytes:
        quranAsrSmallModel.sizeInBytes + quranAsrSmallTokens.sizeInBytes,
  );

  @override
  Future<void> cancel() async {
    _cancelRequested = true;
    await _modelStore.cancel();
    _inferenceIsolate?.kill(priority: Isolate.immediate);
    _inferenceIsolate = null;
  }

  @override
  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  }) async {
    if (_running) {
      throw StateError('Speech recognition is already running.');
    }
    _running = true;
    _cancelRequested = false;
    try {
      await QuranAsrWavDecoder.inspectFile(audioPath);
      if (_cancelRequested) {
        throw StateError('Speech recognition was interrupted.');
      }

      final modelFiles = await _modelStore.ensureAvailable(
        onProgress: (downloaded, total) {
          final progress = total == 0 ? 100 : downloaded * 100 ~/ total;
          onProgress?.call(
            SpeechRecognitionStage.downloadingModel,
            progress.clamp(0, 100).toInt(),
          );
        },
      );
      if (_cancelRequested) {
        throw StateError('Speech recognition was interrupted.');
      }

      final output = await _inference(
        modelFiles,
        audioPath,
        onStage: (stage) => onProgress?.call(stage, null),
        onIsolateStarted: (isolate) => _inferenceIsolate = isolate,
      );
      if (_cancelRequested) {
        throw StateError('Speech recognition was interrupted.');
      }
      final displayText = output.rawText.replaceAll('▁', ' ').trim();
      return SpeechRecognitionTranscript(
        text: displayText,
        language: 'ar',
        confidence: null,
        processingDuration: output.processingDuration,
        modelPreparationDuration: output.modelLoadDuration,
        rawModelOutput: output.rawText,
        rawTokens: output.tokens,
        tokenTimestamps: output.timestamps,
      );
    } finally {
      _inferenceIsolate = null;
      _running = false;
    }
  }
}

Future<QuranAsrInferenceOutput> _runQuranAsrInference(
  QuranAsrModelFiles modelFiles,
  String audioPath, {
  required void Function(SpeechRecognitionStage stage) onStage,
  required void Function(Isolate isolate) onIsolateStarted,
}) async {
  final response = ReceivePort();
  final result = Completer<QuranAsrInferenceOutput>();
  final subscription = response.listen((message) {
    if (message is Map && message['type'] == 'stage') {
      final stageName = message['stage'];
      if (stageName == 'loadingModel') {
        onStage(SpeechRecognitionStage.loadingModel);
      } else if (stageName == 'transcribing') {
        onStage(SpeechRecognitionStage.transcribing);
      }
    } else if (message is Map &&
        message['type'] == 'result' &&
        !result.isCompleted) {
      result.complete(
        QuranAsrInferenceOutput(
          rawText: message['text'] as String,
          tokens: (message['tokens'] as List).cast<String>(),
          timestamps: (message['timestamps'] as List)
              .cast<num>()
              .map((value) => value.toDouble())
              .toList(growable: false),
          modelLoadDuration: Duration(
            microseconds: message['modelLoadMicros'] as int,
          ),
          processingDuration: Duration(
            microseconds: message['processingMicros'] as int,
          ),
        ),
      );
    } else if (message is Map &&
        message['type'] == 'error' &&
        !result.isCompleted) {
      result.completeError(
        StateError(
          'Quran ASR inference failed: ${message['message']}\n'
          '${message['stack']}',
        ),
      );
    } else if (message is List && message.length == 2 && !result.isCompleted) {
      result.completeError(
        StateError('Quran ASR inference isolate failed: ${message.first}'),
      );
    } else if (message == null && !result.isCompleted) {
      result.completeError(
        StateError('Quran ASR inference isolate exited without a result.'),
      );
    }
  });

  try {
    final isolate = await Isolate.spawn<List<Object?>>(
      _quranAsrInferenceWorker,
      [
        response.sendPort,
        modelFiles.modelPath,
        modelFiles.tokensPath,
        audioPath,
      ],
      onError: response.sendPort,
      onExit: response.sendPort,
      errorsAreFatal: true,
    );
    onIsolateStarted(isolate);
    return await result.future;
  } finally {
    await subscription.cancel();
    response.close();
  }
}

Future<void> _quranAsrInferenceWorker(List<Object?> arguments) async {
  final reply = arguments[0] as SendPort;
  sherpa.OfflineRecognizer? recognizer;
  sherpa.OfflineStream? stream;
  try {
    final waveform = await QuranAsrWavDecoder.decodeFile(
      arguments[3] as String,
    );
    reply.send({'type': 'stage', 'stage': 'loadingModel'});
    final loading = Stopwatch()..start();
    sherpa.initBindings();
    recognizer = sherpa.OfflineRecognizer(
      sherpa.OfflineRecognizerConfig(
        model: sherpa.OfflineModelConfig(
          zipformerCtc: sherpa.OfflineZipformerCtcModelConfig(
            model: arguments[1] as String,
          ),
          tokens: arguments[2] as String,
          numThreads: 2,
          debug: false,
        ),
      ),
    );
    loading.stop();

    reply.send({'type': 'stage', 'stage': 'transcribing'});
    stream = recognizer.createStream();
    final processing = Stopwatch()..start();
    stream.acceptWaveform(
      samples: waveform.samples,
      sampleRate: waveform.sampleRate,
    );
    recognizer.decode(stream);
    final output = recognizer.getResult(stream);
    processing.stop();
    reply.send({
      'type': 'result',
      'text': output.text,
      'tokens': output.tokens,
      'timestamps': output.timestamps,
      'modelLoadMicros': loading.elapsedMicroseconds,
      'processingMicros': processing.elapsedMicroseconds,
    });
  } catch (error, stackTrace) {
    reply.send({
      'type': 'error',
      'message': error.toString(),
      'stack': stackTrace.toString(),
    });
  } finally {
    try {
      stream?.free();
    } finally {
      recognizer?.free();
    }
  }
}
