import 'dart:math';

import '../audio/recording_history_contract.dart';
import '../quran/quran_models.dart';
import '../recognition/speech_recognition_provider.dart';
import 'arabic_text_evaluation.dart';
import 'evaluation_models.dart';
import 'evaluation_history_contract.dart';
import 'recitation_evaluation_record.dart';

class RecitationEvaluationService {
  RecitationEvaluationService({
    required QuranPassage passage,
    required SpeechRecognitionProvider provider,
    required EvaluationHistoryRepository historyRepository,
    DateTime Function()? clock,
    String Function()? sampleIdFactory,
  }) : _passage = passage,
       _provider = provider,
       _historyRepository = historyRepository,
       _clock = clock ?? DateTime.now,
       _sampleIdFactory = sampleIdFactory ?? _createSampleId;

  static const canonicalSourceId = 'tanzil-quran-uthmani';
  static const canonicalSourceVersion = '1.1';

  final QuranPassage _passage;
  final SpeechRecognitionProvider _provider;
  final EvaluationHistoryRepository _historyRepository;
  final DateTime Function() _clock;
  final String Function() _sampleIdFactory;
  bool _running = false;

  Future<void> cancel() => _provider.cancel();

  Future<RecitationEvaluationRecord> evaluate({
    required SessionRecording recording,
    required EvaluationRecordingConditions conditions,
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  }) async {
    if (_running) throw StateError('An evaluation is already in progress.');
    _running = true;
    final canonicalReference = CanonicalPassageReference(
      sourceId: canonicalSourceId,
      sourceVersion: canonicalSourceVersion,
      surahNumber: _passage.surah.number,
      ayahNumbers: _passage.ayahs.map((ayah) => ayah.number).toList(),
    );
    final sample = _sampleIdFactory();
    final referenceCount = _passage.words.length;
    var status = RecitationEvaluationStatus.failed;
    var transcript = '';
    var rawModelOutput = '';
    var rawTokens = <String>[];
    var tokenTimestamps = <double>[];
    var errorMessage = 'Evaluation did not complete.';
    var processingDuration = Duration.zero;
    var modelPreparationDuration = Duration.zero;
    ArabicTextEvaluation? textEvaluation;
    try {
      if (_passage.surah.number != 1) {
        throw UnsupportedError(
          'Real speech recognition evaluation is currently limited to Al-Fatiha.',
        );
      }
      if (recording.status != SavedRecordingStatus.available) {
        throw StateError('The selected recording is missing on this device.');
      }
      if (recording.surahNumber != _passage.surah.number ||
          recording.startAyah != _passage.ayahs.first.number ||
          recording.endAyah != _passage.ayahs.last.number) {
        throw ArgumentError(
          'The recording does not match the selected canonical passage.',
        );
      }

      final stopwatch = Stopwatch()..start();
      try {
        final result = await _provider.transcribeFile(
          recording.filePath,
          onProgress: onProgress,
        );
        stopwatch.stop();
        transcript = result.text;
        rawModelOutput = result.rawModelOutput ?? result.text;
        rawTokens = result.rawTokens;
        tokenTimestamps = result.tokenTimestamps;
        processingDuration = result.processingDuration ?? stopwatch.elapsed;
        modelPreparationDuration =
            result.modelPreparationDuration ?? Duration.zero;
        final reference = _passage.ayahs.map((ayah) => ayah.text).join(' ');
        textEvaluation = ArabicTextEvaluator.evaluate(
          referenceText: reference,
          rawTranscript: transcript,
        );
        status = transcript.trim().isEmpty
            ? RecitationEvaluationStatus.noSpeech
            : RecitationEvaluationStatus.completed;
        errorMessage = '';
      } catch (error) {
        stopwatch.stop();
        processingDuration = stopwatch.elapsed;
        errorMessage = error.toString();
      }
    } catch (error) {
      errorMessage = error.toString();
    } finally {
      _running = false;
    }

    final metrics = textEvaluation?.alignment;
    final record = metrics == null
        ? RecitationEvaluationRecord(
            sampleId: sample,
            canonicalReference: canonicalReference,
            speakerId: 'local-${recording.sessionId}',
            recordingId: recording.recordingId,
            sessionId: recording.sessionId,
            recordingCreatedAt: recording.createdAt,
            recordingDuration: recording.duration,
            recordingSizeInBytes: recording.sizeInBytes,
            recordingConditions: conditions,
            status: RecitationEvaluationStatus.failed,
            evaluatedAt: _clock().toUtc(),
            processingDuration: processingDuration,
            engineId: _provider.descriptor.id,
            engineName: _provider.descriptor.name,
            engineVersion: _provider.descriptor.version,
            modelPreparationDuration: modelPreparationDuration,
            referenceWordCount: referenceCount,
            recognizedWordCount: 0,
            exactMatches: 0,
            orthographicMatches: 0,
            substitutions: 0,
            deletions: 0,
            insertions: 0,
            errorMessage: errorMessage,
          )
        : RecitationEvaluationRecord(
            sampleId: sample,
            canonicalReference: canonicalReference,
            speakerId: 'local-${recording.sessionId}',
            recordingId: recording.recordingId,
            sessionId: recording.sessionId,
            recordingCreatedAt: recording.createdAt,
            recordingDuration: recording.duration,
            recordingSizeInBytes: recording.sizeInBytes,
            recordingConditions: conditions,
            status: status,
            evaluatedAt: _clock().toUtc(),
            processingDuration: processingDuration,
            engineId: _provider.descriptor.id,
            engineName: _provider.descriptor.name,
            engineVersion: _provider.descriptor.version,
            modelPreparationDuration: modelPreparationDuration,
            referenceWordCount: metrics.referenceWordCount,
            recognizedWordCount: metrics.recognizedWordCount,
            exactMatches: metrics.exactMatches,
            orthographicMatches: metrics.orthographicMatches,
            substitutions: metrics.substitutions,
            deletions: metrics.deletions,
            insertions: metrics.insertions,
            rawTranscript: transcript,
            rawModelOutput: rawModelOutput,
            rawTokens: rawTokens,
            tokenTimestamps: tokenTimestamps,
            characterMetrics: textEvaluation!.characterMetrics,
          );
    await _historyRepository.append(record);
    return record;
  }

  static String _createSampleId() {
    final time = DateTime.now().toUtc().microsecondsSinceEpoch;
    final random = Random.secure().nextInt(1 << 32).toRadixString(16);
    return 'evaluation-$time-$random';
  }
}
