import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/recitation/recognition_provider.dart';
import 'package:quran_recitation_mobile/recitation/recitation_session.dart';

void main() {
  test('advances only for confident recognition', () {
    final session = RecitationSession(wordCount: 3);

    session.startRecording();
    final revealed = session.evaluate(recognized: true, confidence: 0.91);
    expect(revealed.outcome, AttemptOutcome.correct);
    expect(session.position, 1);
    expect(session.state, RecitationSessionState.revealed);

    session.startRecording();
    final uncertain = session.evaluate(recognized: true, confidence: 0.40);
    expect(uncertain.outcome, AttemptOutcome.uncertain);
    expect(session.position, 1);
    expect(session.state, RecitationSessionState.uncertain);

    session.retry();
    expect(session.state, RecitationSessionState.recording);

    final retried = session.evaluate(recognized: true, confidence: 0.75);
    expect(retried.position, 2);
    expect(session.position, 2);
  });

  test('holds the reading position after an incorrect word', () {
    final session = RecitationSession(wordCount: 3);

    session.startRecording();
    final issue = session.evaluate(recognized: false, confidence: 0.95);

    expect(issue.outcome, AttemptOutcome.issue);
    expect(session.position, 0);
    expect(session.state, RecitationSessionState.correctionRequired);

    session.retry();
    expect(session.position, 0);

    final corrected = session.evaluate(recognized: true, confidence: 0.95);
    expect(corrected.position, 1);
  });

  test('completes and resets the position between repetitions', () {
    final session = RecitationSession(wordCount: 1);

    session.startRecording();
    final finalWord = session.evaluate(recognized: true, confidence: 0.90);
    expect(finalWord.position, 1);
    expect(session.position, 1);
    expect(session.state, RecitationSessionState.repetitionComplete);
    expect(() => session.startRecording(), throwsStateError);
    expect(
      () => session.evaluate(recognized: true, confidence: 0.9),
      throwsStateError,
    );

    session.resetForNextRepetition();
    expect(session.position, 0);
    expect(session.state, RecitationSessionState.ready);
    expect(() => session.resetForNextRepetition(), throwsStateError);
  });

  test('rejects empty passages and invalid thresholds', () {
    expect(() => RecitationSession(wordCount: 0), throwsArgumentError);
    expect(
      () => RecitationSession(wordCount: 1, minimumConfidence: -0.1),
      throwsArgumentError,
    );
    expect(
      () => RecitationSession(wordCount: 1, minimumConfidence: double.nan),
      throwsArgumentError,
    );
  });

  test('rejects invalid confidence and out-of-range transitions', () {
    final session = RecitationSession(wordCount: 2);

    expect(
      () => session.evaluate(recognized: true, confidence: 0.9),
      throwsStateError,
    );
    session.startRecording();
    expect(
      () => session.evaluate(recognized: true, confidence: double.nan),
      throwsArgumentError,
    );
    session.evaluate(recognized: true, confidence: 1);
    expect(() => session.resetForNextRepetition(), throwsStateError);
    expect(() => session.startRecording(), returnsNormally);
  });

  test('cannot bypass retries or revive a stopped session', () {
    final session = RecitationSession(wordCount: 2);

    session.startRecording();
    session.evaluate(recognized: false, confidence: 0.9);
    expect(() => session.startRecording(), throwsStateError);
    session.retry();
    session.evaluate(recognized: true, confidence: 0.9);
    session.stop();

    expect(() => session.startRecording(), throwsStateError);
    expect(() => session.resetForNextRepetition(), throwsStateError);
    expect(session.position, 1);
  });

  test('pause and resume preserve position and enforce valid transitions', () {
    final session = RecitationSession(wordCount: 2);

    expect(() => session.resume(), throwsStateError);
    session.startRecording();
    session.pause();
    expect(session.state, RecitationSessionState.paused);
    expect(session.position, 0);
    expect(() => session.pause(), throwsStateError);
    session.resume();
    expect(session.state, RecitationSessionState.recording);
    expect(() => session.resume(), throwsStateError);
  });

  test('simulated provider returns timestamped observations', () async {
    final provider = SimulatedRecognitionProvider(
      observations: [
        RecognitionObservation(
          unit: 'بِسْمِ',
          startMs: 120,
          endMs: 540,
          confidence: 0.93,
          kind: RecitationObservationKind.recognizedWord,
        ),
      ],
    );

    await provider.start(const ['بِسْمِ']);
    await provider.pushAudio(Uint8List(0), 120);
    final observations = await provider.finish();

    expect(observations.single.startMs, 120);
    expect(observations.single.endMs, 540);
    expect(observations.single.confidence, 0.93);
  });

  test('observation rejects invalid timestamps and confidence', () {
    expect(
      () => RecognitionObservation(
        unit: 'word',
        startMs: 200,
        endMs: 100,
        confidence: 0.9,
        kind: RecitationObservationKind.recognizedWord,
      ),
      throwsArgumentError,
    );
    expect(
      () => RecognitionObservation(
        unit: 'word',
        startMs: 0,
        endMs: 100,
        confidence: double.infinity,
        kind: RecitationObservationKind.recognizedWord,
      ),
      throwsArgumentError,
    );
  });
}
