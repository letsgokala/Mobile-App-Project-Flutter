import 'evaluation_report.dart';
import 'recognition_provider.dart';
import 'recognition_result.dart';
import 'word_alignment.dart';

class EvaluationRunner {
  EvaluationRunner({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  Future<EvaluationReport> run({
    required String runId,
    required List<EvaluationInput> inputs,
    required RecognitionProvider provider,
    ArabicNormalizationPolicy normalizationPolicy =
        ArabicNormalizationPolicy.strict,
    List<String> limitations = const [],
  }) async {
    if (inputs.isEmpty) {
      throw ArgumentError('An evaluation run requires at least one sample.');
    }

    final datasetId = inputs.first.datasetId;
    final datasetVersion = inputs.first.datasetVersion;
    if (inputs.any(
      (input) =>
          input.datasetId != datasetId ||
          input.datasetVersion != datasetVersion,
    )) {
      throw ArgumentError(
        'All evaluation inputs must use one dataset version.',
      );
    }

    final sampleIds = inputs
        .map((input) => input.evaluationCase.sample.sampleId)
        .toSet();
    if (sampleIds.length != inputs.length) {
      throw ArgumentError('An evaluation run cannot repeat a sample ID.');
    }

    final evaluations = <SampleEvaluation>[];
    for (final input in inputs) {
      final sample = input.evaluationCase.sample;
      final RecognitionResult result;
      final now = _clock();
      if (provider.provenance.mode == RecognitionMode.model &&
          (!provider.permissions.allowsModelBenchmarkingAt(now) ||
              !sample.permissions.allowsModelBenchmarkingAt(now))) {
        result = RecognitionResult.unavailable(
          reason: 'Model benchmarking permission is not current.',
          provenance: provider.provenance,
        );
      } else if (provider.provenance.mode == RecognitionMode.unknown) {
        result = RecognitionResult.unavailable(
          reason: 'Provider provenance must be established before evaluation.',
          provenance: provider.provenance,
        );
      } else if (provider.provenance.mode == RecognitionMode.model &&
          sample.audioLocation == null) {
        result = RecognitionResult.unavailable(
          reason:
              'Model evaluation requires an explicitly located audio sample.',
          provenance: provider.provenance,
        );
      } else if (sample.audioLocation != null &&
          !sample.permissions.allowsAudioEvaluationAt(now)) {
        result = RecognitionResult.unavailable(
          reason: 'Audio permission is not current for evaluation.',
          provenance: provider.provenance,
        );
      } else {
        final providerResult = await provider.recognize(
          RecognitionRequest(
            sampleId: sample.sampleId,
            audioLocation: sample.audioLocation,
          ),
        );
        result = providerResult.provenance.mode == provider.provenance.mode
            ? providerResult
            : RecognitionResult.invalid(
                reason:
                    'Recognition result provenance does not match provider.',
                provenance: providerResult.provenance,
              );
      }

      evaluations.add(
        SampleEvaluation.evaluate(
          evaluationCase: input.evaluationCase,
          recognitionResult: result,
          normalizationPolicy: normalizationPolicy,
          evaluatedAt: now,
        ),
      );
    }

    return EvaluationReport(
      runId: runId,
      datasetId: datasetId,
      datasetVersion: datasetVersion,
      evaluations: evaluations,
      normalizationPolicy: normalizationPolicy,
      limitations: limitations,
    );
  }
}
