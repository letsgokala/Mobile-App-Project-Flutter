import 'evaluation_models.dart';
import 'recognition_result.dart';

class RecognitionRequest {
  RecognitionRequest({required this.sampleId, this.audioLocation}) {
    if (sampleId.trim().isEmpty ||
        (audioLocation != null && audioLocation!.trim().isEmpty)) {
      throw ArgumentError('Recognition request identifiers must not be empty.');
    }
  }

  final String sampleId;
  final String? audioLocation;
}

abstract interface class RecognitionProvider {
  RecognitionProvenance get provenance;

  EvaluationPermissions get permissions;

  Future<RecognitionResult> recognize(RecognitionRequest request);
}

class MockRecognitionProvider implements RecognitionProvider {
  MockRecognitionProvider({
    required Map<String, RecognitionResult> resultsBySampleId,
    this.permissions = const EvaluationPermissions.notApplicable(),
  }) : _resultsBySampleId = Map.unmodifiable(resultsBySampleId) {
    if (_resultsBySampleId.keys.any((id) => id.trim().isEmpty)) {
      throw ArgumentError('Mock result sample IDs must not be empty.');
    }
    if (_resultsBySampleId.values.any(
      (result) => result.provenance.mode != RecognitionMode.simulated,
    )) {
      throw ArgumentError('The mock provider accepts simulated results only.');
    }
  }

  final Map<String, RecognitionResult> _resultsBySampleId;

  @override
  final EvaluationPermissions permissions;

  @override
  final provenance = RecognitionProvenance(
    mode: RecognitionMode.simulated,
    providerName: 'deterministic-mock',
  );

  @override
  Future<RecognitionResult> recognize(RecognitionRequest request) async {
    return _resultsBySampleId[request.sampleId] ??
        RecognitionResult.unavailable(
          reason: 'No mock result is configured for this sample.',
          provenance: provenance,
        );
  }
}

class EvaluationInput {
  EvaluationInput({
    required this.datasetId,
    required this.datasetVersion,
    required this.evaluationCase,
  }) {
    if (datasetId.trim().isEmpty || datasetVersion.trim().isEmpty) {
      throw ArgumentError('Evaluation input requires dataset provenance.');
    }
  }

  final String datasetId;
  final String datasetVersion;
  final EvaluationCase evaluationCase;
}
