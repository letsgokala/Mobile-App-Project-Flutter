import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/evaluation/evaluation_models.dart';
import 'package:quran_recitation_mobile/evaluation/evaluation_report.dart';
import 'package:quran_recitation_mobile/evaluation/evaluation_runner.dart';
import 'package:quran_recitation_mobile/evaluation/recognition_provider.dart';
import 'package:quran_recitation_mobile/evaluation/recognition_result.dart';
import 'package:quran_recitation_mobile/evaluation/word_alignment.dart';

import 'evaluation_test_support.dart';

void main() {
  late FatihaEvaluationFixture fixture;

  setUpAll(() async {
    fixture = await FatihaEvaluationFixture.load();
  });

  RecognitionProvenance simulatedProvenance() => RecognitionProvenance(
    mode: RecognitionMode.simulated,
    providerName: 'deterministic-test',
  );

  EvaluationPermissions approvedPermissions({required bool modelUse}) {
    final granted = EvaluationPermissionStatus.granted;
    final notApplicable = EvaluationPermissionStatus.notApplicable;
    return EvaluationPermissions(
      recordingConsent: granted,
      datasetRights: granted,
      processingPermission: granted,
      retentionPermission: granted,
      modelUsePermission: modelUse ? granted : notApplicable,
      outputBenchmarkingPermission: modelUse ? granted : notApplicable,
      androidDistributionPermission: modelUse ? granted : notApplicable,
      networkAndTelemetryReview: modelUse ? granted : notApplicable,
      retentionExpiresAt: DateTime.utc(2026, 11, 28),
    );
  }

  List<RecognizedWord> recognizedWords(
    List<ExpectedWord> words, {
    double confidence = 0.95,
  }) {
    return words
        .map((word) => RecognizedWord(text: word.text, confidence: confidence))
        .toList();
  }

  SampleEvaluation evaluateResult(
    String sampleId,
    RecognitionResult result, {
    List<ExpectedWord>? reference,
    ArabicNormalizationPolicy normalizationPolicy =
        ArabicNormalizationPolicy.strict,
  }) {
    final words = reference ?? fixture.expectedWords;
    return SampleEvaluation.evaluate(
      evaluationCase: fixture.createCase(sampleId, words),
      recognitionResult: result,
      normalizationPolicy: normalizationPolicy,
    );
  }

  test('Al-Fatiha exact recognition aligns every canonical word', () {
    final expected = fixture.expectedWords;
    final alignment = const WordAligner().align(
      reference: expected,
      recognized: recognizedWords(expected),
    );

    expect(alignment.referenceWordCount, expected.length);
    expect(alignment.recognizedWordCount, expected.length);
    expect(alignment.exactMatches, expected.length);
    expect(alignment.correctWords, expected.length);
    expect(alignment.incorrectWords, 0);
    expect(alignment.wordErrorRate, 0);
  });

  test(
    'sample metadata stores references and annotations, not copied passage text',
    () {
      final firstWord = fixture.expectedWords.first;
      final annotation = EvaluationAnnotation(
        annotationId: 'annotation-001',
        wordId: firstWord.wordId,
        dimension: AnnotationDimension.pronunciationError,
        category: 'teacher-review-needed',
        annotatorId: 'anonymous-annotator',
        reviewerId: 'qualified-reviewer',
        isVerified: false,
        isUncertain: true,
        confidence: 0.6,
      );
      final sample = fixture.createSample(
        'annotated-sample',
        fixture.canonicalReference,
        fixture.expectedWords,
        annotations: [annotation],
      );

      expect(sample.expectedWordIds.first, firstWord.wordId);
      expect(sample.expectedWordIds, isNot(contains(firstWord.text)));
      expect(
        sample.annotations.single.dimension,
        AnnotationDimension.pronunciationError,
      );
      expect(sample.annotations.single.isUncertain, isTrue);
      expect(sample.annotations.single.confidence, 0.6);
      expect(
        () => EvaluationAnnotation(
          annotationId: 'unreviewed-verified-annotation',
          dimension: AnnotationDimension.recognitionError,
          category: 'substitution',
          annotatorId: 'anonymous-annotator',
          isVerified: true,
          isUncertain: false,
        ),
        throwsArgumentError,
      );
    },
  );

  test('resolved canonical words must be in ayah and word order', () {
    final reversedWords = fixture.expectedWords.reversed.toList();

    expect(
      () => fixture.createCase('out-of-order', reversedWords),
      throwsArgumentError,
    );
  });

  test('one substituted word is aligned and counted as one error', () {
    final recognized = recognizedWords(fixture.expectedWords);
    recognized[3] = RecognizedWord(text: '[SUBSTITUTED]', confidence: 0.8);

    final alignment = const WordAligner().align(
      reference: fixture.expectedWords,
      recognized: recognized,
    );

    expect(alignment.substitutions, 1);
    expect(alignment.insertions, 0);
    expect(alignment.deletions, 0);
    expect(alignment.wordErrorRate, 1 / fixture.expectedWords.length);
  });

  test('an omitted word is a deletion, not a substitution', () {
    final recognized = recognizedWords(fixture.expectedWords)..removeAt(4);
    final alignment = const WordAligner().align(
      reference: fixture.expectedWords,
      recognized: recognized,
    );

    expect(alignment.deletions, 1);
    expect(alignment.substitutions, 0);
    expect(alignment.insertions, 0);
    expect(
      alignment.operations
          .singleWhere(
            (operation) => operation.kind == WordAlignmentKind.deletion,
          )
          .expectedWord
          ?.wordId,
      fixture.expectedWords[4].wordId,
    );
  });

  test('an inserted word is counted without shifting later matches', () {
    final recognized = recognizedWords(fixture.expectedWords)
      ..insert(7, RecognizedWord(text: '[INSERTED]', confidence: 0.7));
    final alignment = const WordAligner().align(
      reference: fixture.expectedWords,
      recognized: recognized,
    );

    expect(alignment.insertions, 1);
    expect(alignment.substitutions, 0);
    expect(alignment.deletions, 0);
    expect(alignment.exactMatches, fixture.expectedWords.length);
  });

  test('multiple simultaneous edits produce separate counts', () {
    final recognized = recognizedWords(fixture.expectedWords)
      ..[0] = RecognizedWord(text: '[SUBSTITUTED]', confidence: 0.8)
      ..removeAt(5)
      ..insert(10, RecognizedWord(text: '[INSERTED]', confidence: 0.6));
    final alignment = const WordAligner().align(
      reference: fixture.expectedWords,
      recognized: recognized,
    );

    expect(alignment.substitutions, 1);
    expect(alignment.deletions, 1);
    expect(alignment.insertions, 1);
    expect(alignment.incorrectWords, 3);
    expect(alignment.wordErrorRate, 3 / fixture.expectedWords.length);
  });

  test(
    'partial output aligns observed words and counts missing tail as deletions',
    () {
      final partial = RecognitionResult.partial(
        words: recognizedWords(fixture.expectedWords.take(3).toList()),
        provenance: simulatedProvenance(),
      );
      final evaluation = evaluateResult('partial', partial);

      expect(evaluation.alignment, isNotNull);
      expect(evaluation.alignment!.exactMatches, 3);
      expect(evaluation.alignment!.deletions, fixture.expectedWords.length - 3);
      expect(
        evaluation.recognitionResult.status,
        RecognitionResultStatus.partial,
      );
    },
  );

  test('low confidence is reported, not silently converted to abstention', () {
    final words = recognizedWords(fixture.expectedWords);
    words[0] = RecognizedWord(text: words[0].text, confidence: 0.1);
    final evaluation = evaluateResult(
      'low-confidence',
      RecognitionResult.complete(
        words: words,
        provenance: simulatedProvenance(),
      ),
    );
    final metrics = EvaluationMetrics.fromEvaluations([evaluation]);

    expect(
      evaluation.recognitionResult.status,
      RecognitionResultStatus.complete,
    );
    expect(evaluation.alignment!.correctWords, fixture.expectedWords.length);
    expect(
      metrics.meanConfidence,
      closeTo((0.1 + 0.95 * (words.length - 1)) / words.length, 1e-10),
    );
    expect(metrics.expectedCalibrationError, greaterThan(0));
  });

  test('empty complete output is evaluated as all deletions', () {
    final evaluation = evaluateResult(
      'empty',
      RecognitionResult.complete(
        words: const [],
        provenance: simulatedProvenance(),
      ),
    );

    expect(evaluation.alignment!.deletions, fixture.expectedWords.length);
    expect(evaluation.alignment!.wordErrorRate, 1);
  });

  test(
    'abstention, unavailable, and invalid results are distinct and unscored',
    () {
      final results = [
        RecognitionResult.abstained(
          reason: 'Uncertain input.',
          provenance: simulatedProvenance(),
        ),
        RecognitionResult.unavailable(
          reason: 'No recognizer result.',
          provenance: simulatedProvenance(),
        ),
        RecognitionResult.invalid(reason: 'Malformed imported output.'),
      ];
      final evaluations = [
        for (var index = 0; index < results.length; index++)
          evaluateResult('non-result-$index', results[index]),
      ];
      final metrics = EvaluationMetrics.fromEvaluations(evaluations);

      expect(
        evaluations.every((evaluation) => evaluation.alignment == null),
        isTrue,
      );
      expect(metrics.abstainedSamples, 1);
      expect(metrics.unavailableSamples, 1);
      expect(metrics.invalidSamples, 1);
      expect(metrics.abstentionRate, closeTo(1 / 3, 1e-10));
      expect(metrics.wordErrorRate, isNull);
    },
  );

  test(
    'strict Arabic comparison preserves diacritics and letter differences',
    () {
      final expected = ExpectedWord(
        wordId: 'ref-word',
        ayahNumber: 1,
        ordinal: 1,
        text: 'بِسْمِ',
      );
      final result = const WordAligner().align(
        reference: [expected],
        recognized: [RecognizedWord(text: 'بسم', confidence: 0.9)],
      );

      expect(result.substitutions, 1);
      expect(result.orthographicMatches, 0);
    },
  );

  test('tatweel equivalence is opt-in and does not rewrite either word', () {
    final expected = ExpectedWord(
      wordId: 'ref-word',
      ayahNumber: 1,
      ordinal: 1,
      text: 'بِسْمِ',
    );
    const observed = 'بِسْـمِ';
    final strict = const WordAligner().align(
      reference: [expected],
      recognized: [RecognizedWord(text: observed)],
    );
    final normalized =
        const WordAligner(
          normalizationPolicy: ArabicNormalizationPolicy.ignoreTatweel,
        ).align(
          reference: [expected],
          recognized: [RecognizedWord(text: observed)],
        );

    expect(strict.substitutions, 1);
    expect(normalized.orthographicMatches, 1);
    expect(expected.text, 'بِسْمِ');
    expect(normalized.operations.single.recognizedWord!.text, observed);
  });

  test('report aggregates per-word correctness across evaluated samples', () {
    final firstEvaluation = evaluateResult(
      'word-stats-correct',
      RecognitionResult.complete(
        words: recognizedWords(fixture.expectedWords),
        provenance: simulatedProvenance(),
      ),
    );
    final substituted = recognizedWords(fixture.expectedWords)
      ..[3] = RecognizedWord(text: '[SUBSTITUTED]', confidence: 0.8);
    final secondEvaluation = evaluateResult(
      'word-stats-substituted',
      RecognitionResult.complete(
        words: substituted,
        provenance: simulatedProvenance(),
      ),
    );
    final report = EvaluationReport(
      runId: 'word-stats-run',
      datasetId: fixture.dataset.datasetId,
      datasetVersion: fixture.dataset.version,
      evaluations: [firstEvaluation, secondEvaluation],
      normalizationPolicy: ArabicNormalizationPolicy.strict,
    );
    final statistics = report.perWordStatistics.singleWhere(
      (item) => item.expectedWord.wordId == fixture.expectedWords[3].wordId,
    );

    expect(statistics.occurrences, 2);
    expect(statistics.correct, 1);
    expect(statistics.substitutions, 1);
    expect(statistics.errorRate, 0.5);
    expect(report.renderMarkdown(), contains('## Per-word statistics'));
  });

  test(
    'recognition result JSON imports valid output and preserves provenance',
    () {
      final original = RecognitionResult.complete(
        words: [RecognizedWord(text: 'بِسْمِ', confidence: 0.92)],
        provenance: simulatedProvenance(),
      );
      final imported = RecognitionResult.fromJsonString(
        jsonEncode(original.toJson()),
      );

      expect(imported.status, RecognitionResultStatus.complete);
      expect(imported.words.single.text, 'بِسْمِ');
      expect(imported.words.single.confidence, 0.92);
      expect(imported.provenance.mode, RecognitionMode.simulated);
    },
  );

  test(
    'malformed or contradictory imported outputs become explicit invalid results',
    () {
      final malformedJson = RecognitionResult.fromJsonString('{not json');
      final invalidWord = RecognitionResult.fromJson({
        'schemaVersion': 1,
        'status': 'complete',
        'words': [
          {'text': '', 'confidence': 0.9},
        ],
        'provenance': simulatedProvenance().toJson(),
      });
      final hiddenWordsOnAbstention = RecognitionResult.fromJson({
        'schemaVersion': 1,
        'status': 'abstained',
        'words': [
          {'text': 'بِسْمِ', 'confidence': 0.9},
        ],
        'provenance': simulatedProvenance().toJson(),
        'reason': 'uncertain',
      });

      expect(malformedJson.status, RecognitionResultStatus.invalid);
      expect(invalidWord.status, RecognitionResultStatus.invalid);
      expect(hiddenWordsOnAbstention.status, RecognitionResultStatus.invalid);
    },
  );

  test(
    'mock provider returns configured results or explicit unavailable status',
    () async {
      final provider = MockRecognitionProvider(
        resultsBySampleId: {
          'known': RecognitionResult.complete(
            words: recognizedWords(fixture.expectedWords),
            provenance: RecognitionProvenance(
              mode: RecognitionMode.simulated,
              providerName: 'deterministic-mock',
            ),
          ),
        },
      );

      final known = await provider.recognize(
        RecognitionRequest(sampleId: 'known'),
      );
      final missing = await provider.recognize(
        RecognitionRequest(sampleId: 'missing'),
      );

      expect(known.status, RecognitionResultStatus.complete);
      expect(missing.status, RecognitionResultStatus.unavailable);
      expect(missing.reason, isNotEmpty);
      expect(provider.provenance.mode, RecognitionMode.simulated);
    },
  );

  test('mock provider rejects outputs not labeled as simulated', () {
    expect(
      () => MockRecognitionProvider(
        resultsBySampleId: {
          'not-a-mock': RecognitionResult.complete(
            words: recognizedWords(fixture.expectedWords),
            provenance: RecognitionProvenance(
              mode: RecognitionMode.model,
              providerName: 'test-only-fake',
              modelName: 'not-a-real-model',
            ),
          ),
        },
      ),
      throwsArgumentError,
    );
  });

  test(
    'runner blocks audio without current consent and emits a simulated report',
    () async {
      final sample = fixture.createInput(
        'permission-pending',
        fixture.expectedWords,
        audioLocation: 'private/local/recording.wav',
      );
      final exact = RecognitionResult.complete(
        words: recognizedWords(fixture.expectedWords),
        provenance: RecognitionProvenance(
          mode: RecognitionMode.simulated,
          providerName: 'deterministic-mock',
        ),
      );
      final provider = MockRecognitionProvider(
        resultsBySampleId: {
          'permission-pending': exact,
          'simulated-no-audio': exact,
        },
      );
      final report =
          await EvaluationRunner(clock: () => DateTime.utc(2026, 11, 27)).run(
            runId: 'mock-run-001',
            inputs: [
              sample,
              fixture.createInput('simulated-no-audio', fixture.expectedWords),
            ],
            provider: provider,
            limitations: const ['No real audio or recognition model was used.'],
          );
      final rendered = report.renderMarkdown();

      expect(report.metrics.totalSamples, 2);
      expect(report.metrics.unavailableSamples, 1);
      expect(report.metrics.evaluatedSamples, 1);
      expect(report.metrics.wordErrorRate, 0);
      expect(rendered, contains('SIMULATED — no real model output'));
      expect(
        rendered,
        contains('not evidence of real speech-recognition accuracy'),
      );
      expect(rendered, contains('pronunciation or Tajweed errors'));
      expect(rendered, contains('Abstention rate'));
      expect(rendered, contains('Per-word statistics'));
    },
  );

  test(
    'runner rejects result provenance that disagrees with provider mode',
    () async {
      final providerProvenance = simulatedProvenance();
      final mismatchedResultProvenance = RecognitionProvenance(
        mode: RecognitionMode.model,
        providerName: 'test-only-fake',
        modelName: 'not-a-real-model',
      );
      final provider = _TestProvider(
        provenance: providerProvenance,
        permissions: const EvaluationPermissions.notApplicable(),
        result: RecognitionResult.complete(
          words: recognizedWords(fixture.expectedWords),
          provenance: mismatchedResultProvenance,
        ),
      );
      final report = await EvaluationRunner().run(
        runId: 'provenance-mismatch',
        inputs: [
          fixture.createInput(
            'provenance-mismatch-sample',
            fixture.expectedWords,
          ),
        ],
        provider: provider,
      );

      expect(provider.wasCalled, isTrue);
      expect(
        report.evaluations.single.recognitionResult.status,
        RecognitionResultStatus.invalid,
      );
      expect(
        report.evaluations.single.recognitionResult.reason,
        contains('provenance does not match'),
      );
      expect(report.metrics.evaluatedSamples, 0);
    },
  );

  test(
    'imported model output is not scored without sample-level permission',
    () {
      final modelProvenance = RecognitionProvenance(
        mode: RecognitionMode.model,
        providerName: 'test-only-fake',
        modelName: 'not-a-real-model',
      );
      final result = SampleEvaluation.evaluate(
        evaluationCase: fixture.createCase(
          'model-output-without-rights',
          fixture.expectedWords,
        ),
        recognitionResult: RecognitionResult.complete(
          words: recognizedWords(fixture.expectedWords),
          provenance: modelProvenance,
        ),
        normalizationPolicy: ArabicNormalizationPolicy.strict,
        evaluatedAt: DateTime.utc(2026, 11, 27),
      );

      expect(
        result.recognitionResult.status,
        RecognitionResultStatus.unavailable,
      );
      expect(
        result.recognitionResult.reason,
        contains('permission is not current'),
      );
      expect(result.alignment, isNull);
    },
  );

  test(
    'runner fails closed for unauthorized model use and missing audio',
    () async {
      final now = DateTime.utc(2026, 11, 27);
      final modelProvenance = RecognitionProvenance(
        mode: RecognitionMode.model,
        providerName: 'test-only-stub',
        modelName: 'not-a-real-model',
      );
      final unauthorizedProvider = _TestProvider(
        provenance: modelProvenance,
        permissions: const EvaluationPermissions.notApplicable(),
        result: RecognitionResult.unavailable(
          reason: 'Must not be invoked.',
          provenance: modelProvenance,
        ),
      );
      final unauthorizedInput = fixture.createInput(
        'model-not-authorized',
        fixture.expectedWords,
        audioLocation: 'private/local/recording.wav',
        permissions: approvedPermissions(modelUse: true),
      );
      final deniedReport = await EvaluationRunner(clock: () => now).run(
        runId: 'model-denied-run',
        inputs: [unauthorizedInput],
        provider: unauthorizedProvider,
      );

      expect(unauthorizedProvider.wasCalled, isFalse);
      expect(
        deniedReport.evaluations.single.recognitionResult.reason,
        contains('permission is not current'),
      );

      final authorizedProvider = _TestProvider(
        provenance: modelProvenance,
        permissions: approvedPermissions(modelUse: true),
        result: RecognitionResult.unavailable(
          reason: 'Must not be invoked without audio.',
          provenance: modelProvenance,
        ),
      );
      final noAudioInput = fixture.createInput(
        'model-no-audio',
        fixture.expectedWords,
        permissions: approvedPermissions(modelUse: true),
      );
      final noAudioReport = await EvaluationRunner(clock: () => now).run(
        runId: 'model-no-audio-run',
        inputs: [noAudioInput],
        provider: authorizedProvider,
      );

      expect(authorizedProvider.wasCalled, isFalse);
      expect(
        noAudioReport.evaluations.single.recognitionResult.reason,
        contains('audio sample'),
      );
      expect(
        noAudioReport.renderMarkdown(),
        contains('no complete or partial word output'),
      );
    },
  );

  test('permission statuses block expired and unresolved model evaluation', () {
    final unresolved = const EvaluationPermissions.notApplicable();
    final approved = EvaluationPermissions(
      recordingConsent: EvaluationPermissionStatus.granted,
      datasetRights: EvaluationPermissionStatus.granted,
      processingPermission: EvaluationPermissionStatus.granted,
      retentionPermission: EvaluationPermissionStatus.granted,
      modelUsePermission: EvaluationPermissionStatus.granted,
      outputBenchmarkingPermission: EvaluationPermissionStatus.granted,
      androidDistributionPermission: EvaluationPermissionStatus.granted,
      networkAndTelemetryReview: EvaluationPermissionStatus.granted,
      retentionExpiresAt: DateTime.utc(2026, 11, 28),
    );

    expect(
      unresolved.allowsModelBenchmarkingAt(DateTime.utc(2026, 11, 27)),
      isFalse,
    );
    expect(
      approved.allowsModelBenchmarkingAt(DateTime.utc(2026, 11, 27)),
      isTrue,
    );
    expect(
      approved.allowsModelBenchmarkingAt(DateTime.utc(2026, 11, 29)),
      isFalse,
    );
    expect(
      approved.allowsAudioEvaluationAt(DateTime.utc(2026, 11, 27)),
      isTrue,
    );
  });
}

class _TestProvider implements RecognitionProvider {
  _TestProvider({
    required this.provenance,
    required this.permissions,
    required this.result,
  });

  @override
  final RecognitionProvenance provenance;

  @override
  final EvaluationPermissions permissions;

  final RecognitionResult result;
  var wasCalled = false;

  @override
  Future<RecognitionResult> recognize(RecognitionRequest request) async {
    wasCalled = true;
    return result;
  }
}
