import 'dart:typed_data';

enum RecitationObservationKind {
  recognizedWord,
  substitutedWord,
  missingWord,
  extraWord,
  repeatedWord,
}

class RecognitionObservation {
  RecognitionObservation({
    required this.unit,
    required this.startMs,
    required this.endMs,
    required this.confidence,
    required this.kind,
  }) {
    if (unit.isEmpty) {
      throw ArgumentError.value(unit, 'unit', 'Must not be empty.');
    }
    if (startMs < 0 || endMs <= startMs) {
      throw ArgumentError('Observation timestamps must form a positive range.');
    }
    if (!confidence.isFinite || confidence < 0 || confidence > 1) {
      throw ArgumentError.value(
        confidence,
        'confidence',
        'Must be a finite value between 0 and 1.',
      );
    }
  }

  final String unit;
  final int startMs;
  final int endMs;
  final double confidence;
  final RecitationObservationKind kind;
}

abstract interface class RecognitionProvider {
  Future<void> start(List<String> expectedUnits);

  Future<void> pushAudio(Uint8List frame, int timestampMs);

  Future<List<RecognitionObservation>> finish();

  Future<void> stop();
}

class SimulatedRecognitionProvider implements RecognitionProvider {
  SimulatedRecognitionProvider({
    required List<RecognitionObservation> observations,
  }) : observations = List.unmodifiable(observations);

  final List<RecognitionObservation> observations;

  @override
  Future<void> start(List<String> expectedUnits) async {}

  @override
  Future<void> pushAudio(Uint8List frame, int timestampMs) async {}

  @override
  Future<List<RecognitionObservation>> finish() async {
    return List<RecognitionObservation>.unmodifiable(observations);
  }

  @override
  Future<void> stop() async {}
}
