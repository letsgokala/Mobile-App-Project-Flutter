import 'dart:typed_data';

import '../quran/quran_models.dart';
import 'recognition_provider.dart';
import 'recitation_session.dart';

enum SimulatedRecognitionResult { correct, incorrect, uncertain }

typedef RecognitionProviderFactory =
    RecognitionProvider Function(List<RecognitionObservation> observations);

class GuidedRecitationController {
  GuidedRecitationController({
    required this.passage,
    RecognitionProviderFactory? providerFactory,
  }) : providerFactory = providerFactory ?? _simulatedProviderFactory {
    if (passage.words.isEmpty) {
      throw ArgumentError.value(passage, 'passage', 'Must contain words.');
    }
    _session = RecitationSession(wordCount: passage.words.length);
  }

  static const minimumConfidence = 0.75;

  static RecognitionProvider _simulatedProviderFactory(
    List<RecognitionObservation> observations,
  ) {
    return SimulatedRecognitionProvider(observations: observations);
  }

  final QuranPassage passage;
  final RecognitionProviderFactory providerFactory;

  late RecitationSession _session;
  RecitationSession get session => _session;
  List<QuranWord> get words => passage.words;

  bool _isProcessing = false;
  bool get isProcessing => _isProcessing;

  AttemptOutcome? lastOutcome;

  void start() => _session.startRecording();

  void pause() => _session.pause();

  void resume() => _session.resume();

  void retry() {
    _session.retry();
    lastOutcome = null;
  }

  void stop() => _session.stop();

  void reset() {
    if (_isProcessing) {
      throw StateError('Cannot reset while a recognition event is processing.');
    }
    _session = RecitationSession(wordCount: words.length);
    lastOutcome = null;
  }

  Future<AttemptOutcome> simulate(SimulatedRecognitionResult result) async {
    if (_isProcessing) {
      throw StateError('A recognition event is already processing.');
    }
    if (_session.state == RecitationSessionState.revealed) {
      _session.startRecording();
    }
    if (_session.state != RecitationSessionState.recording) {
      throw StateError(
        'Cannot simulate recognition while the session is '
        '${_session.state}.',
      );
    }

    _isProcessing = true;
    try {
      final expected = words[_session.position];
      final observation = _observationFor(result, expected);
      final provider = providerFactory([observation]);
      await provider.start([expected.text]);
      await provider.pushAudio(Uint8List(0), observation.startMs);
      final observations = await provider.finish();

      if (observations.length != 1) {
        throw StateError(
          'The simulated provider must return exactly one observation.',
        );
      }

      final observed = observations.single;
      final isExpectedWord =
          observed.kind == RecitationObservationKind.recognizedWord &&
          observed.unit == expected.text;
      final outcome = _session.evaluate(
        recognized: isExpectedWord,
        confidence: observed.confidence,
      );
      lastOutcome = outcome.outcome;
      return outcome.outcome;
    } finally {
      _isProcessing = false;
    }
  }

  RecognitionObservation _observationFor(
    SimulatedRecognitionResult result,
    QuranWord expected,
  ) {
    final startMs = expected.index * 500;
    return switch (result) {
      SimulatedRecognitionResult.correct => RecognitionObservation(
        unit: expected.text,
        startMs: startMs,
        endMs: startMs + 400,
        confidence: 0.95,
        kind: RecitationObservationKind.recognizedWord,
      ),
      SimulatedRecognitionResult.incorrect => RecognitionObservation(
        unit: '[simulated mismatch]',
        startMs: startMs,
        endMs: startMs + 400,
        confidence: 0.95,
        kind: RecitationObservationKind.substitutedWord,
      ),
      SimulatedRecognitionResult.uncertain => RecognitionObservation(
        unit: expected.text,
        startMs: startMs,
        endMs: startMs + 400,
        confidence: minimumConfidence - 0.25,
        kind: RecitationObservationKind.recognizedWord,
      ),
    };
  }
}
