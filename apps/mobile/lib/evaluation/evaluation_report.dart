import 'evaluation_models.dart';
import 'recognition_result.dart';
import 'word_alignment.dart';

class SampleEvaluation {
  SampleEvaluation({
    required this.evaluationCase,
    required this.recognitionResult,
    required this.alignment,
  });

  factory SampleEvaluation.evaluate({
    required EvaluationCase evaluationCase,
    required RecognitionResult recognitionResult,
    required ArabicNormalizationPolicy normalizationPolicy,
    DateTime? evaluatedAt,
  }) {
    final evaluationTime = evaluatedAt ?? DateTime.now();
    final requiresModelPermissions =
        recognitionResult.provenance.mode == RecognitionMode.model &&
        recognitionResult.status != RecognitionResultStatus.unavailable &&
        recognitionResult.status != RecognitionResultStatus.invalid;
    if (requiresModelPermissions &&
        (!evaluationCase.sample.permissions.allowsModelBenchmarkingAt(
              evaluationTime,
            ) ||
            (evaluationCase.sample.audioLocation != null &&
                !evaluationCase.sample.permissions.allowsAudioEvaluationAt(
                  evaluationTime,
                )))) {
      recognitionResult = RecognitionResult.unavailable(
        reason: 'Model output permission is not current for this sample.',
        provenance: recognitionResult.provenance,
      );
    }

    final hasWords =
        recognitionResult.status == RecognitionResultStatus.complete ||
        recognitionResult.status == RecognitionResultStatus.partial;
    return SampleEvaluation(
      evaluationCase: evaluationCase,
      recognitionResult: recognitionResult,
      alignment: hasWords
          ? WordAligner(normalizationPolicy: normalizationPolicy).align(
              reference: evaluationCase.expectedWords,
              recognized: recognitionResult.words,
            )
          : null,
    );
  }

  final EvaluationCase evaluationCase;
  final RecognitionResult recognitionResult;
  final WordAlignmentResult? alignment;
}

class EvaluationMetrics {
  EvaluationMetrics._({
    required this.totalSamples,
    required this.evaluatedSamples,
    required this.partialSamples,
    required this.abstainedSamples,
    required this.unavailableSamples,
    required this.invalidSamples,
    required this.referenceWordCount,
    required this.correctWords,
    required this.exactMatches,
    required this.orthographicMatches,
    required this.substitutions,
    required this.deletions,
    required this.insertions,
    required this.confidenceCount,
    required this.meanConfidence,
    required this.brierScore,
    required this.expectedCalibrationError,
  });

  factory EvaluationMetrics.fromEvaluations(
    List<SampleEvaluation> evaluations,
  ) {
    final aligned = evaluations
        .where((evaluation) => evaluation.alignment != null)
        .map((evaluation) => evaluation.alignment!)
        .toList(growable: false);
    final confidencePairs = <_ConfidencePair>[];
    for (final evaluation in evaluations) {
      for (final operation
          in evaluation.alignment?.operations ??
              const <WordAlignmentOperation>[]) {
        final word = operation.recognizedWord;
        if (word?.confidence == null) {
          continue;
        }
        confidencePairs.add(
          _ConfidencePair(
            confidence: word!.confidence!,
            isCorrect: operation.isCorrect,
          ),
        );
      }
    }

    final confidenceValues = confidencePairs
        .map((pair) => pair.confidence)
        .toList(growable: false);
    final brierScore = confidencePairs.isEmpty
        ? null
        : confidencePairs
                  .map(
                    (pair) =>
                        (pair.confidence - (pair.isCorrect ? 1 : 0)) *
                        (pair.confidence - (pair.isCorrect ? 1 : 0)),
                  )
                  .reduce((left, right) => left + right) /
              confidencePairs.length;

    return EvaluationMetrics._(
      totalSamples: evaluations.length,
      evaluatedSamples: aligned.length,
      partialSamples: evaluations
          .where(
            (evaluation) =>
                evaluation.recognitionResult.status ==
                RecognitionResultStatus.partial,
          )
          .length,
      abstainedSamples: _countStatus(
        evaluations,
        RecognitionResultStatus.abstained,
      ),
      unavailableSamples: _countStatus(
        evaluations,
        RecognitionResultStatus.unavailable,
      ),
      invalidSamples: _countStatus(
        evaluations,
        RecognitionResultStatus.invalid,
      ),
      referenceWordCount: aligned.fold(
        0,
        (total, alignment) => total + alignment.referenceWordCount,
      ),
      correctWords: aligned.fold(
        0,
        (total, alignment) => total + alignment.correctWords,
      ),
      exactMatches: aligned.fold(
        0,
        (total, alignment) => total + alignment.exactMatches,
      ),
      orthographicMatches: aligned.fold(
        0,
        (total, alignment) => total + alignment.orthographicMatches,
      ),
      substitutions: aligned.fold(
        0,
        (total, alignment) => total + alignment.substitutions,
      ),
      deletions: aligned.fold(
        0,
        (total, alignment) => total + alignment.deletions,
      ),
      insertions: aligned.fold(
        0,
        (total, alignment) => total + alignment.insertions,
      ),
      confidenceCount: confidenceValues.length,
      meanConfidence: confidenceValues.isEmpty
          ? null
          : confidenceValues.reduce((left, right) => left + right) /
                confidenceValues.length,
      brierScore: brierScore,
      expectedCalibrationError: _expectedCalibrationError(confidencePairs),
    );
  }

  final int totalSamples;
  final int evaluatedSamples;
  final int partialSamples;
  final int abstainedSamples;
  final int unavailableSamples;
  final int invalidSamples;
  final int referenceWordCount;
  final int correctWords;
  final int exactMatches;
  final int orthographicMatches;
  final int substitutions;
  final int deletions;
  final int insertions;
  final int confidenceCount;
  final double? meanConfidence;
  final double? brierScore;
  final double? expectedCalibrationError;

  int get incorrectWords => substitutions + deletions + insertions;

  double? get wordErrorRate =>
      referenceWordCount == 0 ? null : incorrectWords / referenceWordCount;

  double get abstentionRate =>
      totalSamples == 0 ? 0 : abstainedSamples / totalSamples;

  double get unavailableRate =>
      totalSamples == 0 ? 0 : unavailableSamples / totalSamples;

  double get invalidRate =>
      totalSamples == 0 ? 0 : invalidSamples / totalSamples;

  static int _countStatus(
    List<SampleEvaluation> evaluations,
    RecognitionResultStatus status,
  ) {
    return evaluations
        .where((evaluation) => evaluation.recognitionResult.status == status)
        .length;
  }

  static double? _expectedCalibrationError(List<_ConfidencePair> pairs) {
    if (pairs.isEmpty) {
      return null;
    }

    const binCount = 10;
    var weightedError = 0.0;
    for (var bin = 0; bin < binCount; bin++) {
      final lowerBound = bin / binCount;
      final upperBound = (bin + 1) / binCount;
      final binPairs = pairs.where((pair) {
        return pair.confidence >= lowerBound &&
            (bin == binCount - 1
                ? pair.confidence <= upperBound
                : pair.confidence < upperBound);
      });
      final count = binPairs.length;
      if (count == 0) {
        continue;
      }
      final averageConfidence =
          binPairs.fold(0.0, (total, pair) => total + pair.confidence) / count;
      final averageAccuracy =
          binPairs.where((pair) => pair.isCorrect).length / count;
      weightedError +=
          (count / pairs.length) * (averageConfidence - averageAccuracy).abs();
    }
    return weightedError;
  }
}

class PerWordStatistics {
  const PerWordStatistics({
    required this.expectedWord,
    required this.occurrences,
    required this.correct,
    required this.substitutions,
    required this.deletions,
  });

  final ExpectedWord expectedWord;
  final int occurrences;
  final int correct;
  final int substitutions;
  final int deletions;

  int get errors => substitutions + deletions;

  double get errorRate => occurrences == 0 ? 0 : errors / occurrences;
}

class EvaluationReport {
  EvaluationReport({
    required this.runId,
    required this.datasetId,
    required this.datasetVersion,
    required List<SampleEvaluation> evaluations,
    required this.normalizationPolicy,
    List<String> limitations = const [],
  }) : evaluations = List.unmodifiable(evaluations),
       limitations = List.unmodifiable(limitations) {
    if (runId.trim().isEmpty ||
        datasetId.trim().isEmpty ||
        datasetVersion.trim().isEmpty ||
        this.evaluations.isEmpty ||
        this.limitations.any((limitation) => limitation.trim().isEmpty)) {
      throw ArgumentError('Evaluation report metadata is incomplete.');
    }
    final sampleIds = this.evaluations
        .map((evaluation) => evaluation.evaluationCase.sample.sampleId)
        .toSet();
    if (sampleIds.length != this.evaluations.length) {
      throw ArgumentError('An evaluation report cannot repeat a sample ID.');
    }
  }

  final String runId;
  final String datasetId;
  final String datasetVersion;
  final List<SampleEvaluation> evaluations;
  final ArabicNormalizationPolicy normalizationPolicy;
  final List<String> limitations;

  EvaluationMetrics get metrics =>
      EvaluationMetrics.fromEvaluations(evaluations);

  List<PerWordStatistics> get perWordStatistics {
    final counts = <String, _MutablePerWordStatistics>{};
    for (final evaluation in evaluations) {
      for (final operation
          in evaluation.alignment?.operations ??
              const <WordAlignmentOperation>[]) {
        final expectedWord = operation.expectedWord;
        if (expectedWord == null) {
          continue;
        }
        final statistics = counts.putIfAbsent(
          expectedWord.wordId,
          () => _MutablePerWordStatistics(expectedWord),
        );
        statistics.occurrences++;
        switch (operation.kind) {
          case WordAlignmentKind.exactMatch:
          case WordAlignmentKind.orthographicMatch:
            statistics.correct++;
          case WordAlignmentKind.substitution:
            statistics.substitutions++;
          case WordAlignmentKind.deletion:
            statistics.deletions++;
          case WordAlignmentKind.insertion:
            break;
        }
      }
    }
    return List.unmodifiable(
      counts.values.map(
        (statistics) => PerWordStatistics(
          expectedWord: statistics.expectedWord,
          occurrences: statistics.occurrences,
          correct: statistics.correct,
          substitutions: statistics.substitutions,
          deletions: statistics.deletions,
        ),
      ),
    );
  }

  Set<RecognitionMode> get modes => evaluations
      .map((evaluation) => evaluation.recognitionResult.provenance.mode)
      .toSet();

  Set<RecognitionMode> get outputModes => evaluations
      .where((evaluation) => evaluation.alignment != null)
      .map((evaluation) => evaluation.recognitionResult.provenance.mode)
      .toSet();

  String renderMarkdown() {
    final summary = metrics;
    final buffer = StringBuffer()
      ..writeln('# Recognition evaluation: $runId')
      ..writeln()
      ..writeln('- Dataset: `$datasetId` (version `$datasetVersion`)')
      ..writeln('- Provider provenance: **${_modeLabel()}**')
      ..writeln('- Evaluated word output: **${_outputModeLabel()}**')
      ..writeln(
        '- Normalization: `${normalizationPolicy.name}` '
        '(${_normalizationDescription()})',
      )
      ..writeln()
      ..writeln('## Summary')
      ..writeln()
      ..writeln('| Measure | Result |')
      ..writeln('|---|---:|')
      ..writeln('| Total samples | ${summary.totalSamples} |')
      ..writeln(
        '| Evaluated samples (complete or partial) | ${summary.evaluatedSamples} |',
      )
      ..writeln('| Correct words | ${summary.correctWords} |')
      ..writeln('| Exact matches | ${summary.exactMatches} |')
      ..writeln(
        '| Orthographic-only matches | ${summary.orthographicMatches} |',
      )
      ..writeln(
        '| Incorrect words (all edit operations) | ${summary.incorrectWords} |',
      )
      ..writeln('| Insertions | ${summary.insertions} |')
      ..writeln('| Deletions | ${summary.deletions} |')
      ..writeln('| Substitutions | ${summary.substitutions} |')
      ..writeln('| Word Error Rate | ${_formatRate(summary.wordErrorRate)} |')
      ..writeln(
        '| Abstention rate | ${_formatRate(summary.abstentionRate)} '
        '(${summary.abstainedSamples}/${summary.totalSamples}) |',
      )
      ..writeln(
        '| Unavailable / invalid samples | '
        '${summary.unavailableSamples} / ${summary.invalidSamples} |',
      )
      ..writeln('| Partial samples | ${summary.partialSamples} |')
      ..writeln(
        '| Mean reported confidence | ${_formatNumber(summary.meanConfidence)} '
        '(${summary.confidenceCount} words) |',
      )
      ..writeln(
        '| Confidence Brier score | ${_formatNumber(summary.brierScore)} |',
      )
      ..writeln(
        '| Confidence expected calibration error (10 bins) | '
        '${_formatNumber(summary.expectedCalibrationError)} |',
      )
      ..writeln()
      ..writeln('## Per-word statistics')
      ..writeln()
      ..writeln(
        'Counts include complete and partial outputs only; error rate is per '
        'evaluated occurrence and excludes abstained/unavailable samples.',
      )
      ..writeln()
      ..writeln(
        '| Word ID | Canonical word | Samples | Correct | Substitutions | Deletions | Error rate |',
      )
      ..writeln('|---|---|---:|---:|---:|---:|---:|');
    for (final statistics in perWordStatistics) {
      buffer.writeln(
        '| ${_escapeCell(statistics.expectedWord.wordId)} | '
        '${_escapeCell(statistics.expectedWord.text)} | '
        '${statistics.occurrences} | ${statistics.correct} | '
        '${statistics.substitutions} | ${statistics.deletions} | '
        '${_formatRate(statistics.errorRate)} |',
      );
    }
    buffer
      ..writeln()
      ..writeln('## Per-word alignment')
      ..writeln()
      ..writeln(
        '| Sample | Ref. index | Expected | Recognized | Outcome | Confidence |',
      )
      ..writeln('|---|---:|---|---|---|---:|');

    for (final evaluation in evaluations) {
      final alignment = evaluation.alignment;
      if (alignment == null) {
        buffer.writeln(
          '| ${evaluation.evaluationCase.sample.sampleId} | — | — | — | '
          '${evaluation.recognitionResult.status.name}: '
          '${_escapeCell(evaluation.recognitionResult.reason ?? '')} | — |',
        );
        continue;
      }
      for (final operation in alignment.operations) {
        buffer.writeln(
          '| ${evaluation.evaluationCase.sample.sampleId} | '
          '${operation.referenceIndex == null ? '—' : operation.referenceIndex! + 1} | '
          '${_escapeCell(operation.expectedWord?.text ?? '—')} | '
          '${_escapeCell(operation.recognizedWord?.text ?? '—')} | '
          '${operation.kind.name} | '
          '${_formatNumber(operation.recognizedWord?.confidence)} |',
        );
      }
    }

    buffer
      ..writeln()
      ..writeln('## Limitations')
      ..writeln()
      ..writeln(
        '- This evaluates word-token alignment only; it does not identify '
        'pronunciation or Tajweed errors.',
      )
      ..writeln(
        '- Confidence statistics describe supplied scores and are not proof '
        'of calibration or correctness.',
      );
    if (outputModes.contains(RecognitionMode.simulated)) {
      buffer.writeln(
        '- Simulated recognition output is test data and is not evidence of '
        'real speech-recognition accuracy.',
      );
    }
    for (final limitation in limitations) {
      buffer.writeln('- $limitation');
    }
    return buffer.toString();
  }

  String _modeLabel() {
    if (modes.length == 1) {
      return switch (modes.single) {
        RecognitionMode.simulated => 'SIMULATED PROVIDER',
        RecognitionMode.model => 'MODEL PROVIDER',
        RecognitionMode.unknown => 'UNKNOWN PROVENANCE',
      };
    }
    return 'MIXED — simulated and/or real model output '
        '(${modes.map((mode) => mode.name).join(', ')})';
  }

  String _outputModeLabel() {
    if (outputModes.isEmpty) {
      return 'NONE — no complete or partial word output';
    }
    if (outputModes.length == 1) {
      return switch (outputModes.single) {
        RecognitionMode.simulated => 'SIMULATED — no real model output',
        RecognitionMode.model => 'REAL MODEL OUTPUT',
        RecognitionMode.unknown => 'UNKNOWN PROVENANCE',
      };
    }
    return 'MIXED — simulated and real model word output '
        '(${outputModes.map((mode) => mode.name).join(', ')})';
  }

  String _normalizationDescription() {
    return switch (normalizationPolicy) {
      ArabicNormalizationPolicy.strict =>
        'exact token strings; no Arabic characters removed or unified',
      ArabicNormalizationPolicy.ignoreTatweel =>
        'tatweel U+0640 ignored for comparison only',
      ArabicNormalizationPolicy.quranTranscript =>
        'Arabic vowel marks and tatweel removed; alif wasla mapped to alif; punctuation split',
    };
  }

  static String _formatRate(double? rate) =>
      rate == null ? 'N/A' : '${(rate * 100).toStringAsFixed(2)}%';

  static String _formatNumber(double? value) =>
      value == null ? 'N/A' : value.toStringAsFixed(4);

  static String _escapeCell(String value) =>
      value.replaceAll('|', r'\|').replaceAll('\n', ' ');
}

class _MutablePerWordStatistics {
  _MutablePerWordStatistics(this.expectedWord);

  final ExpectedWord expectedWord;
  int occurrences = 0;
  int correct = 0;
  int substitutions = 0;
  int deletions = 0;
}

class _ConfidencePair {
  const _ConfidencePair({required this.confidence, required this.isCorrect});

  final double confidence;
  final bool isCorrect;
}
