class CharacterErrorMetrics {
  const CharacterErrorMetrics({
    required this.referenceCharacterCount,
    required this.recognizedCharacterCount,
    required this.substitutions,
    required this.deletions,
    required this.insertions,
  });

  final int referenceCharacterCount;
  final int recognizedCharacterCount;
  final int substitutions;
  final int deletions;
  final int insertions;

  int get errors => substitutions + deletions + insertions;
  double? get characterErrorRate =>
      referenceCharacterCount == 0 ? null : errors / referenceCharacterCount;

  Map<String, int> toJson() => {
    'referenceCharacterCount': referenceCharacterCount,
    'recognizedCharacterCount': recognizedCharacterCount,
    'substitutions': substitutions,
    'deletions': deletions,
    'insertions': insertions,
  };

  factory CharacterErrorMetrics.fromJson(Object? value) {
    if (value is! Map ||
        value['referenceCharacterCount'] is! int ||
        value['recognizedCharacterCount'] is! int ||
        value['substitutions'] is! int ||
        value['deletions'] is! int ||
        value['insertions'] is! int) {
      throw const FormatException('Character error metrics are invalid.');
    }
    final metrics = CharacterErrorMetrics(
      referenceCharacterCount: value['referenceCharacterCount'] as int,
      recognizedCharacterCount: value['recognizedCharacterCount'] as int,
      substitutions: value['substitutions'] as int,
      deletions: value['deletions'] as int,
      insertions: value['insertions'] as int,
    );
    if (metrics.referenceCharacterCount < 0 ||
        metrics.recognizedCharacterCount < 0 ||
        metrics.substitutions < 0 ||
        metrics.deletions < 0 ||
        metrics.insertions < 0 ||
        metrics.substitutions + metrics.deletions >
            metrics.referenceCharacterCount ||
        metrics.substitutions + metrics.insertions >
            metrics.recognizedCharacterCount) {
      throw const FormatException('Character error metrics are inconsistent.');
    }
    return metrics;
  }
}

enum EvaluationPermissionStatus {
  notApplicable,
  pending,
  granted,
  denied,
  revoked,
}

enum AnnotationDimension {
  orthographicDifference,
  recognitionError,
  pronunciationError,
  tajweedError,
}

class CanonicalPassageReference {
  CanonicalPassageReference({
    required this.sourceId,
    required this.sourceVersion,
    required this.surahNumber,
    required List<int> ayahNumbers,
  }) : ayahNumbers = List.unmodifiable(ayahNumbers) {
    if (sourceId.trim().isEmpty || sourceVersion.trim().isEmpty) {
      throw ArgumentError('Canonical source ID and version are required.');
    }
    if (surahNumber < 1 ||
        this.ayahNumbers.isEmpty ||
        this.ayahNumbers.any((number) => number < 1) ||
        !_isStrictlyIncreasing(this.ayahNumbers)) {
      throw ArgumentError('Canonical passage references are invalid.');
    }
  }

  final String sourceId;
  final String sourceVersion;
  final int surahNumber;
  final List<int> ayahNumbers;

  static bool _isStrictlyIncreasing(List<int> values) {
    for (var index = 1; index < values.length; index++) {
      if (values[index] <= values[index - 1]) {
        return false;
      }
    }
    return true;
  }
}

class EvaluationPermissions {
  const EvaluationPermissions({
    required this.recordingConsent,
    required this.datasetRights,
    required this.processingPermission,
    required this.retentionPermission,
    required this.modelUsePermission,
    required this.outputBenchmarkingPermission,
    required this.androidDistributionPermission,
    required this.networkAndTelemetryReview,
    this.retentionExpiresAt,
  });

  const EvaluationPermissions.notApplicable()
    : recordingConsent = EvaluationPermissionStatus.notApplicable,
      datasetRights = EvaluationPermissionStatus.notApplicable,
      processingPermission = EvaluationPermissionStatus.notApplicable,
      retentionPermission = EvaluationPermissionStatus.notApplicable,
      modelUsePermission = EvaluationPermissionStatus.notApplicable,
      outputBenchmarkingPermission = EvaluationPermissionStatus.notApplicable,
      androidDistributionPermission = EvaluationPermissionStatus.notApplicable,
      networkAndTelemetryReview = EvaluationPermissionStatus.notApplicable,
      retentionExpiresAt = null;

  final EvaluationPermissionStatus recordingConsent;
  final EvaluationPermissionStatus datasetRights;
  final EvaluationPermissionStatus processingPermission;
  final EvaluationPermissionStatus retentionPermission;
  final EvaluationPermissionStatus modelUsePermission;
  final EvaluationPermissionStatus outputBenchmarkingPermission;
  final EvaluationPermissionStatus androidDistributionPermission;
  final EvaluationPermissionStatus networkAndTelemetryReview;
  final DateTime? retentionExpiresAt;

  bool allowsAudioEvaluationAt(DateTime now) {
    return recordingConsent == EvaluationPermissionStatus.granted &&
        datasetRights == EvaluationPermissionStatus.granted &&
        processingPermission == EvaluationPermissionStatus.granted &&
        retentionPermission == EvaluationPermissionStatus.granted &&
        (retentionExpiresAt == null || now.isBefore(retentionExpiresAt!));
  }

  bool allowsModelBenchmarkingAt(DateTime now) {
    return modelUsePermission == EvaluationPermissionStatus.granted &&
        outputBenchmarkingPermission == EvaluationPermissionStatus.granted &&
        androidDistributionPermission == EvaluationPermissionStatus.granted &&
        networkAndTelemetryReview == EvaluationPermissionStatus.granted &&
        retentionPermission == EvaluationPermissionStatus.granted &&
        (retentionExpiresAt == null || now.isBefore(retentionExpiresAt!));
  }
}

class RecordingConditions {
  const RecordingConditions({
    this.deviceClass,
    this.environment,
    this.microphoneDistanceCm,
    this.sampleRateHz,
    this.noiseDescription,
  }) : assert(microphoneDistanceCm == null || microphoneDistanceCm > 0),
       assert(sampleRateHz == null || sampleRateHz > 0);

  final String? deviceClass;
  final String? environment;
  final double? microphoneDistanceCm;
  final int? sampleRateHz;
  final String? noiseDescription;
}

class EvaluationAnnotation {
  EvaluationAnnotation({
    required this.annotationId,
    required this.dimension,
    required this.category,
    required this.annotatorId,
    required this.isVerified,
    required this.isUncertain,
    this.wordId,
    this.reviewerId,
    this.confidence,
  }) {
    if (annotationId.trim().isEmpty ||
        category.trim().isEmpty ||
        annotatorId.trim().isEmpty ||
        (wordId != null && wordId!.trim().isEmpty) ||
        (reviewerId != null && reviewerId!.trim().isEmpty)) {
      throw ArgumentError('Annotation identifiers and category are required.');
    }
    if (isVerified && reviewerId == null) {
      throw ArgumentError('Verified annotations require a reviewer ID.');
    }
    if (confidence != null &&
        (!confidence!.isFinite || confidence! < 0 || confidence! > 1)) {
      throw ArgumentError.value(
        confidence,
        'confidence',
        'Must be a finite value between 0 and 1.',
      );
    }
  }

  final String annotationId;
  final String? wordId;
  final AnnotationDimension dimension;
  final String category;
  final String annotatorId;
  final String? reviewerId;
  final bool isVerified;
  final bool isUncertain;
  final double? confidence;
}

class EvaluationSample {
  EvaluationSample({
    required this.sampleId,
    required this.canonicalReference,
    required this.speakerId,
    required this.recordingId,
    required this.recordingConditions,
    required List<String> expectedWordIds,
    required List<EvaluationAnnotation> annotations,
    required this.permissions,
    this.audioLocation,
  }) : expectedWordIds = List.unmodifiable(expectedWordIds),
       annotations = List.unmodifiable(annotations) {
    if (sampleId.trim().isEmpty ||
        speakerId.trim().isEmpty ||
        recordingId.trim().isEmpty ||
        (audioLocation != null && audioLocation!.trim().isEmpty)) {
      throw ArgumentError(
        'Sample, pseudonymous speaker, and recording IDs are required.',
      );
    }
    if (this.expectedWordIds.isEmpty ||
        this.expectedWordIds.any((id) => id.trim().isEmpty) ||
        this.expectedWordIds.toSet().length != this.expectedWordIds.length) {
      throw ArgumentError(
        'Expected canonical word IDs must be non-empty and unique.',
      );
    }
    if (this.annotations.any(
      (annotation) =>
          annotation.wordId != null &&
          !this.expectedWordIds.contains(annotation.wordId),
    )) {
      throw ArgumentError('Annotations must reference a word in this sample.');
    }
  }

  final String sampleId;
  final CanonicalPassageReference canonicalReference;
  final String speakerId;
  final String recordingId;
  final String? audioLocation;
  final RecordingConditions recordingConditions;
  final List<String> expectedWordIds;
  final List<EvaluationAnnotation> annotations;
  final EvaluationPermissions permissions;
}

class EvaluationDataset {
  EvaluationDataset({
    required this.datasetId,
    required this.version,
    required List<EvaluationSample> samples,
  }) : samples = List.unmodifiable(samples) {
    if (datasetId.trim().isEmpty || version.trim().isEmpty) {
      throw ArgumentError('Dataset ID and version are required.');
    }
    final sampleIds = this.samples.map((sample) => sample.sampleId).toSet();
    if (this.samples.isEmpty || sampleIds.length != this.samples.length) {
      throw ArgumentError(
        'Dataset samples must be non-empty and uniquely identified.',
      );
    }
  }

  final String datasetId;
  final String version;
  final List<EvaluationSample> samples;
}

class ExpectedWord {
  ExpectedWord({
    required this.wordId,
    required this.ayahNumber,
    required this.ordinal,
    required this.text,
  }) {
    if (wordId.trim().isEmpty ||
        ayahNumber < 1 ||
        ordinal < 1 ||
        text.trim().isEmpty ||
        text.contains(RegExp(r'\s'))) {
      throw ArgumentError('Expected word reference is invalid.');
    }
  }

  final String wordId;
  final int ayahNumber;
  final int ordinal;
  final String text;
}

class EvaluationCase {
  EvaluationCase({
    required this.sample,
    required List<ExpectedWord> expectedWords,
  }) : expectedWords = List.unmodifiable(expectedWords) {
    final ids = this.expectedWords.map((word) => word.wordId).toList();
    var previousAyah = 0;
    var previousOrdinal = 0;
    final wordsAreOutOfOrder = this.expectedWords.any((word) {
      final outOfOrder =
          word.ayahNumber < previousAyah ||
          (word.ayahNumber == previousAyah && word.ordinal <= previousOrdinal);
      previousAyah = word.ayahNumber;
      previousOrdinal = word.ordinal;
      return outOfOrder;
    });
    if (ids.length != sample.expectedWordIds.length ||
        ids.asMap().entries.any(
          (entry) => sample.expectedWordIds[entry.key] != entry.value,
        ) ||
        wordsAreOutOfOrder ||
        this.expectedWords.any(
          (word) =>
              !sample.canonicalReference.ayahNumbers.contains(word.ayahNumber),
        )) {
      throw ArgumentError(
        'Resolved canonical words must match the sample word IDs and ayahs.',
      );
    }
  }

  final EvaluationSample sample;
  final List<ExpectedWord> expectedWords;
}
