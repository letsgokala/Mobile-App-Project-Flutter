enum RecitationSessionState {
  ready,
  recording,
  paused,
  evaluating,
  revealed,
  correctionRequired,
  uncertain,
  repetitionComplete,
  stopped,
}

enum AttemptOutcome { correct, issue, uncertain }

class AttemptResult {
  const AttemptResult({required this.outcome, required this.position});

  final AttemptOutcome outcome;
  final int position;
}

class RecitationSession {
  RecitationSession({required this.wordCount, this.minimumConfidence = 0.75})
    : _position = 0,
      _state = RecitationSessionState.ready {
    if (wordCount <= 0) {
      throw ArgumentError.value(wordCount, 'wordCount', 'Must be positive.');
    }
    if (!minimumConfidence.isFinite ||
        minimumConfidence < 0 ||
        minimumConfidence > 1) {
      throw ArgumentError.value(
        minimumConfidence,
        'minimumConfidence',
        'Must be a finite value between 0 and 1.',
      );
    }
  }

  final int wordCount;
  final double minimumConfidence;

  int _position;
  int get position => _position;

  RecitationSessionState _state;
  RecitationSessionState get state => _state;

  void startRecording() {
    if (_state != RecitationSessionState.ready &&
        _state != RecitationSessionState.revealed) {
      throw StateError('Cannot start recording while the session is $_state.');
    }
    _state = RecitationSessionState.recording;
  }

  AttemptResult evaluate({
    required bool recognized,
    required double confidence,
  }) {
    if (_state != RecitationSessionState.recording) {
      throw StateError('Evaluation requires an active recording.');
    }
    if (!confidence.isFinite || confidence < 0 || confidence > 1) {
      throw ArgumentError.value(
        confidence,
        'confidence',
        'Must be a finite value between 0 and 1.',
      );
    }

    _state = RecitationSessionState.evaluating;
    if (confidence < minimumConfidence) {
      _state = RecitationSessionState.uncertain;
      return AttemptResult(
        outcome: AttemptOutcome.uncertain,
        position: _position,
      );
    }

    if (!recognized) {
      _state = RecitationSessionState.correctionRequired;
      return AttemptResult(outcome: AttemptOutcome.issue, position: _position);
    }

    _position += 1;
    _state = _position == wordCount
        ? RecitationSessionState.repetitionComplete
        : RecitationSessionState.revealed;
    return AttemptResult(outcome: AttemptOutcome.correct, position: _position);
  }

  void retry() {
    if (_state != RecitationSessionState.uncertain &&
        _state != RecitationSessionState.correctionRequired) {
      throw StateError('Only uncertain or incorrect attempts can be retried.');
    }
    _state = RecitationSessionState.recording;
  }

  void pause() {
    if (_state != RecitationSessionState.recording &&
        _state != RecitationSessionState.revealed) {
      throw StateError('Cannot pause while the session is $_state.');
    }
    _state = RecitationSessionState.paused;
  }

  void resume() {
    if (_state != RecitationSessionState.paused) {
      throw StateError('Cannot resume while the session is $_state.');
    }
    _state = RecitationSessionState.recording;
  }

  void resetForNextRepetition() {
    if (_state != RecitationSessionState.repetitionComplete) {
      throw StateError('Only a completed repetition can be reset.');
    }
    _position = 0;
    _state = RecitationSessionState.ready;
  }

  void stop() {
    _state = RecitationSessionState.stopped;
  }
}
