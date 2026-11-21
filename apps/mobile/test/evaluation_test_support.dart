import 'dart:convert';
import 'dart:io';

import 'package:quran_recitation_mobile/evaluation/evaluation_models.dart';
import 'package:quran_recitation_mobile/evaluation/recognition_provider.dart';

class FatihaEvaluationFixture {
  FatihaEvaluationFixture._({
    required this.dataset,
    required this.canonicalReference,
    required this.expectedWords,
  });

  final EvaluationDataset dataset;
  final CanonicalPassageReference canonicalReference;
  final List<ExpectedWord> expectedWords;

  static Future<FatihaEvaluationFixture> load() async {
    final json = jsonDecode(
      await File('assets/quran/al-fatiha.json').readAsString(),
    );
    if (json is! Map<String, dynamic> ||
        json['sourceId'] is! String ||
        json['surah'] is! Map<String, dynamic> ||
        json['ayahs'] is! List) {
      throw const FormatException('Canonical Al-Fatiha fixture is invalid.');
    }

    final surah = json['surah'] as Map<String, dynamic>;
    final sourceId = json['sourceId'] as String;
    final ayahs = json['ayahs'] as List;
    final expectedWords = <ExpectedWord>[];
    final ayahNumbers = <int>[];
    for (final rawAyah in ayahs) {
      if (rawAyah is! Map<String, dynamic> ||
          rawAyah['number'] is! int ||
          rawAyah['text'] is! String) {
        throw const FormatException('Canonical ayah fixture is invalid.');
      }
      final ayahNumber = rawAyah['number'] as int;
      ayahNumbers.add(ayahNumber);
      final words = (rawAyah['text'] as String).trim().split(RegExp(r'\s+'));
      for (var index = 0; index < words.length; index++) {
        expectedWords.add(
          ExpectedWord(
            wordId: 's1-a$ayahNumber-w${index + 1}',
            ayahNumber: ayahNumber,
            ordinal: index + 1,
            text: words[index],
          ),
        );
      }
    }

    final reference = CanonicalPassageReference(
      sourceId: sourceId,
      sourceVersion: '1.1',
      surahNumber: surah['number'] as int,
      ayahNumbers: ayahNumbers,
    );
    final dataset = EvaluationDataset(
      datasetId: 'al-fatiha-deterministic-tests',
      version: '1',
      samples: [
        EvaluationSample(
          sampleId: 'fixture-seed',
          canonicalReference: reference,
          speakerId: 'anonymous-mock-speaker',
          recordingId: 'mock-recording-fixture-seed',
          recordingConditions: const RecordingConditions(
            deviceClass: 'simulated',
            environment: 'no audio captured',
          ),
          expectedWordIds: expectedWords.map((word) => word.wordId).toList(),
          annotations: const [],
          permissions: const EvaluationPermissions.notApplicable(),
        ),
      ],
    );
    return FatihaEvaluationFixture._(
      dataset: dataset,
      canonicalReference: reference,
      expectedWords: List.unmodifiable(expectedWords),
    );
  }

  EvaluationSample createSample(
    String sampleId,
    CanonicalPassageReference reference,
    List<ExpectedWord> words, {
    String? audioLocation,
    EvaluationPermissions permissions =
        const EvaluationPermissions.notApplicable(),
    List<EvaluationAnnotation> annotations = const [],
  }) {
    return EvaluationSample(
      sampleId: sampleId,
      canonicalReference: reference,
      speakerId: 'anonymous-mock-speaker',
      recordingId: 'mock-recording-$sampleId',
      audioLocation: audioLocation,
      recordingConditions: const RecordingConditions(
        deviceClass: 'simulated',
        environment: 'no audio captured',
      ),
      expectedWordIds: words.map((word) => word.wordId).toList(),
      annotations: annotations,
      permissions: permissions,
    );
  }

  EvaluationCase createCase(
    String sampleId,
    List<ExpectedWord> words, {
    String? audioLocation,
    EvaluationPermissions permissions =
        const EvaluationPermissions.notApplicable(),
    List<EvaluationAnnotation> annotations = const [],
  }) {
    return EvaluationCase(
      sample: createSample(
        sampleId,
        canonicalReference,
        words,
        audioLocation: audioLocation,
        permissions: permissions,
        annotations: annotations,
      ),
      expectedWords: words,
    );
  }

  EvaluationInput createInput(
    String sampleId,
    List<ExpectedWord> words, {
    String? audioLocation,
    EvaluationPermissions permissions =
        const EvaluationPermissions.notApplicable(),
    List<EvaluationAnnotation> annotations = const [],
  }) {
    return EvaluationInput(
      datasetId: dataset.datasetId,
      datasetVersion: dataset.version,
      evaluationCase: createCase(
        sampleId,
        words,
        audioLocation: audioLocation,
        permissions: permissions,
        annotations: annotations,
      ),
    );
  }
}
