import 'evaluation_models.dart';
import 'word_alignment.dart';

enum RecitationEvaluationStatus { completed, noSpeech, failed }

class EvaluationRecordingConditions {
  const EvaluationRecordingConditions({
    required this.environment,
    required this.speed,
    required this.distance,
    required this.recitationStyle,
  });

  const EvaluationRecordingConditions.unknown()
    : environment = 'unknown',
      speed = 'unknown',
      distance = 'unknown',
      recitationStyle = 'unknown';

  final String environment;
  final String speed;
  final String distance;
  final String recitationStyle;

  Map<String, Object> toJson() => {
    'environment': environment,
    'speed': speed,
    'distance': distance,
    'recitationStyle': recitationStyle,
  };

  factory EvaluationRecordingConditions.fromJson(Object? value) {
    if (value is! Map ||
        value['environment'] is! String ||
        value['speed'] is! String ||
        value['distance'] is! String ||
        value['recitationStyle'] is! String) {
      throw const FormatException(
        'Evaluation recording conditions are invalid.',
      );
    }
    return EvaluationRecordingConditions(
      environment: value['environment'] as String,
      speed: value['speed'] as String,
      distance: value['distance'] as String,
      recitationStyle: value['recitationStyle'] as String,
    );
  }
}

class RecitationEvaluationRecord {
  RecitationEvaluationRecord({
    required this.sampleId,
    required this.canonicalReference,
    required this.speakerId,
    required this.recordingId,
    required this.sessionId,
    required this.recordingCreatedAt,
    required this.recordingDuration,
    required this.recordingSizeInBytes,
    required this.recordingConditions,
    required this.status,
    required this.evaluatedAt,
    required this.processingDuration,
    required this.referenceWordCount,
    required this.recognizedWordCount,
    required this.exactMatches,
    required this.orthographicMatches,
    required this.substitutions,
    required this.deletions,
    required this.insertions,
    this.engineId = 'unknown',
    this.engineName = 'Unknown recognition engine',
    this.engineVersion = 'unknown',
    this.modelPreparationDuration = Duration.zero,
    this.characterMetrics,
    this.rawTranscript,
    this.rawModelOutput,
    List<String> rawTokens = const [],
    List<double> tokenTimestamps = const [],
    this.errorMessage,
  }) : rawTokens = List.unmodifiable(rawTokens),
       tokenTimestamps = List.unmodifiable(tokenTimestamps) {
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(sampleId) ||
        speakerId.trim().isEmpty ||
        recordingId.trim().isEmpty ||
        sessionId.trim().isEmpty ||
        engineId.trim().isEmpty ||
        engineName.trim().isEmpty ||
        engineVersion.trim().isEmpty ||
        !recordingCreatedAt.isUtc ||
        recordingDuration <= Duration.zero ||
        recordingSizeInBytes <= 44 ||
        !evaluatedAt.isUtc ||
        processingDuration < Duration.zero ||
        modelPreparationDuration < Duration.zero ||
        referenceWordCount < 0 ||
        recognizedWordCount < 0 ||
        exactMatches < 0 ||
        orthographicMatches < 0 ||
        substitutions < 0 ||
        deletions < 0 ||
        insertions < 0) {
      throw ArgumentError('Recognition evaluation metadata is invalid.');
    }
    if (this.tokenTimestamps.any(
      (timestamp) => !timestamp.isFinite || timestamp < 0,
    )) {
      throw ArgumentError('Recognition token timestamps are invalid.');
    }
    final hasResult = status != RecitationEvaluationStatus.failed;
    if (hasResult &&
        (rawTranscript == null ||
            exactMatches + orthographicMatches + substitutions + deletions !=
                referenceWordCount ||
            exactMatches + orthographicMatches + substitutions + insertions !=
                recognizedWordCount ||
            errorMessage != null)) {
      throw ArgumentError('Recognition evaluation metrics are inconsistent.');
    }
    if (!hasResult && (errorMessage == null || errorMessage!.trim().isEmpty)) {
      throw ArgumentError('Failed evaluation requires an explicit error.');
    }
  }

  final String sampleId;
  final CanonicalPassageReference canonicalReference;
  final String speakerId;
  final String recordingId;
  final String sessionId;
  final DateTime recordingCreatedAt;
  final Duration recordingDuration;
  final int recordingSizeInBytes;
  final EvaluationRecordingConditions recordingConditions;
  final RecitationEvaluationStatus status;
  final DateTime evaluatedAt;
  final Duration processingDuration;
  final int referenceWordCount;
  final int recognizedWordCount;
  final int exactMatches;
  final int orthographicMatches;
  final int substitutions;
  final int deletions;
  final int insertions;
  final String engineId;
  final String engineName;
  final String engineVersion;
  final Duration modelPreparationDuration;
  final CharacterErrorMetrics? characterMetrics;
  final String? rawTranscript;
  final String? rawModelOutput;
  final List<String> rawTokens;
  final List<double> tokenTimestamps;
  final String? errorMessage;

  int get correctWords => exactMatches + orthographicMatches;
  int get errors => substitutions + deletions + insertions;
  double? get wordErrorRate => referenceWordCount == 0 || !hasResult
      ? null
      : errors / referenceWordCount;
  double? get realTimeFactor => recordingDuration.inMicroseconds == 0
      ? null
      : processingDuration.inMicroseconds / recordingDuration.inMicroseconds;
  bool get hasResult => status != RecitationEvaluationStatus.failed;

  Map<String, Object?> toJson() => {
    'sampleId': sampleId,
    'canonicalReference': {
      'sourceId': canonicalReference.sourceId,
      'sourceVersion': canonicalReference.sourceVersion,
      'surahNumber': canonicalReference.surahNumber,
      'ayahNumbers': canonicalReference.ayahNumbers,
    },
    'speakerId': speakerId,
    'recordingId': recordingId,
    'sessionId': sessionId,
    'recordingCreatedAt': recordingCreatedAt.toIso8601String(),
    'recordingDurationMs': recordingDuration.inMilliseconds,
    'recordingSizeInBytes': recordingSizeInBytes,
    'recordingConditions': recordingConditions.toJson(),
    'status': status.name,
    'evaluatedAt': evaluatedAt.toIso8601String(),
    'processingDurationMs': processingDuration.inMilliseconds,
    'referenceWordCount': referenceWordCount,
    'recognizedWordCount': recognizedWordCount,
    'exactMatches': exactMatches,
    'orthographicMatches': orthographicMatches,
    'substitutions': substitutions,
    'deletions': deletions,
    'insertions': insertions,
    'engineId': engineId,
    'engineName': engineName,
    'engineVersion': engineVersion,
    'modelPreparationDurationMs': modelPreparationDuration.inMilliseconds,
    'characterMetrics': characterMetrics?.toJson(),
    'rawTranscript': rawTranscript,
    'rawModelOutput': rawModelOutput,
    'rawTokens': rawTokens,
    'tokenTimestamps': tokenTimestamps,
    'errorMessage': errorMessage,
  };

  factory RecitationEvaluationRecord.fromJson(Object? value) {
    if (value is! Map ||
        value['sampleId'] is! String ||
        value['canonicalReference'] is! Map ||
        value['speakerId'] is! String ||
        value['recordingId'] is! String ||
        value['sessionId'] is! String ||
        value['recordingCreatedAt'] is! String ||
        value['recordingDurationMs'] is! int ||
        value['recordingSizeInBytes'] is! int ||
        value['status'] is! String ||
        value['evaluatedAt'] is! String ||
        value['processingDurationMs'] is! int ||
        value['referenceWordCount'] is! int ||
        value['recognizedWordCount'] is! int ||
        value['exactMatches'] is! int ||
        value['orthographicMatches'] is! int ||
        value['substitutions'] is! int ||
        value['deletions'] is! int ||
        value['insertions'] is! int ||
        (value['engineId'] != null && value['engineId'] is! String) ||
        (value['engineName'] != null && value['engineName'] is! String) ||
        (value['engineVersion'] != null && value['engineVersion'] is! String) ||
        (value['modelPreparationDurationMs'] != null &&
            value['modelPreparationDurationMs'] is! int) ||
        (value['rawModelOutput'] != null &&
            value['rawModelOutput'] is! String) ||
        (value['rawTokens'] != null &&
            (value['rawTokens'] is! List ||
                (value['rawTokens'] as List).any((item) => item is! String))) ||
        (value['tokenTimestamps'] != null &&
            (value['tokenTimestamps'] is! List ||
                (value['tokenTimestamps'] as List).any(
                  (item) => item is! num,
                ))) ||
        (value['rawTranscript'] != null && value['rawTranscript'] is! String) ||
        (value['errorMessage'] != null && value['errorMessage'] is! String)) {
      throw const FormatException('Recognition evaluation record is invalid.');
    }
    final rawReference = value['canonicalReference'] as Map;
    if (rawReference['sourceId'] is! String ||
        rawReference['sourceVersion'] is! String ||
        rawReference['surahNumber'] is! int ||
        rawReference['ayahNumbers'] is! List ||
        (rawReference['ayahNumbers'] as List).any((item) => item is! int)) {
      throw const FormatException('Canonical passage reference is invalid.');
    }
    final status = RecitationEvaluationStatus.values.where(
      (item) => item.name == value['status'],
    );
    final evaluatedAt = DateTime.tryParse(value['evaluatedAt'] as String);
    final recordingCreatedAt = DateTime.tryParse(
      value['recordingCreatedAt'] as String,
    );
    if (status.isEmpty ||
        evaluatedAt == null ||
        !evaluatedAt.isUtc ||
        recordingCreatedAt == null ||
        !recordingCreatedAt.isUtc) {
      throw const FormatException('Evaluation status or time is invalid.');
    }
    try {
      return RecitationEvaluationRecord(
        sampleId: value['sampleId'] as String,
        canonicalReference: CanonicalPassageReference(
          sourceId: rawReference['sourceId'] as String,
          sourceVersion: rawReference['sourceVersion'] as String,
          surahNumber: rawReference['surahNumber'] as int,
          ayahNumbers: (rawReference['ayahNumbers'] as List).cast<int>(),
        ),
        speakerId: value['speakerId'] as String,
        recordingId: value['recordingId'] as String,
        sessionId: value['sessionId'] as String,
        recordingCreatedAt: recordingCreatedAt,
        recordingDuration: Duration(
          milliseconds: value['recordingDurationMs'] as int,
        ),
        recordingSizeInBytes: value['recordingSizeInBytes'] as int,
        recordingConditions: EvaluationRecordingConditions.fromJson(
          value['recordingConditions'],
        ),
        status: status.single,
        evaluatedAt: evaluatedAt,
        processingDuration: Duration(
          milliseconds: value['processingDurationMs'] as int,
        ),
        referenceWordCount: value['referenceWordCount'] as int,
        recognizedWordCount: value['recognizedWordCount'] as int,
        exactMatches: value['exactMatches'] as int,
        orthographicMatches: value['orthographicMatches'] as int,
        substitutions: value['substitutions'] as int,
        deletions: value['deletions'] as int,
        insertions: value['insertions'] as int,
        engineId: value['engineId'] as String? ?? 'unknown',
        engineName:
            value['engineName'] as String? ?? 'Unknown recognition engine',
        engineVersion: value['engineVersion'] as String? ?? 'unknown',
        modelPreparationDuration: Duration(
          milliseconds: value['modelPreparationDurationMs'] as int? ?? 0,
        ),
        characterMetrics: value['characterMetrics'] == null
            ? null
            : CharacterErrorMetrics.fromJson(value['characterMetrics']),
        rawTranscript: value['rawTranscript'] as String?,
        rawModelOutput: value['rawModelOutput'] as String?,
        rawTokens: (value['rawTokens'] as List?)?.cast<String>() ?? const [],
        tokenTimestamps:
            (value['tokenTimestamps'] as List?)
                ?.cast<num>()
                .map((value) => value.toDouble())
                .toList(growable: false) ??
            const [],
        errorMessage: value['errorMessage'] as String?,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Recognition evaluation data is invalid: $error');
    }
  }
}

class RecitationEvaluationSummary {
  const RecitationEvaluationSummary({
    required this.totalSamples,
    required this.evaluatedSamples,
    required this.failedSamples,
    required this.referenceWordCount,
    required this.recognizedWordCount,
    required this.exactMatches,
    required this.orthographicMatches,
    required this.substitutions,
    required this.deletions,
    required this.insertions,
    required this.evaluatedCharacterSamples,
    required this.referenceCharacterCount,
    required this.recognizedCharacterCount,
    required this.characterSubstitutions,
    required this.characterDeletions,
    required this.characterInsertions,
  });

  factory RecitationEvaluationSummary.fromRecords(
    Iterable<RecitationEvaluationRecord> records,
  ) {
    final all = records.toList(growable: false);
    final evaluated = all.where((record) => record.hasResult);
    final characterEvaluated = evaluated.where(
      (record) => record.characterMetrics != null,
    );
    return RecitationEvaluationSummary(
      totalSamples: all.length,
      evaluatedSamples: evaluated.length,
      failedSamples: all.where((record) => !record.hasResult).length,
      referenceWordCount: evaluated.fold(
        0,
        (sum, record) => sum + record.referenceWordCount,
      ),
      recognizedWordCount: evaluated.fold(
        0,
        (sum, record) => sum + record.recognizedWordCount,
      ),
      exactMatches: evaluated.fold(
        0,
        (sum, record) => sum + record.exactMatches,
      ),
      orthographicMatches: evaluated.fold(
        0,
        (sum, record) => sum + record.orthographicMatches,
      ),
      substitutions: evaluated.fold(
        0,
        (sum, record) => sum + record.substitutions,
      ),
      deletions: evaluated.fold(0, (sum, record) => sum + record.deletions),
      insertions: evaluated.fold(0, (sum, record) => sum + record.insertions),
      evaluatedCharacterSamples: characterEvaluated.length,
      referenceCharacterCount: characterEvaluated.fold(
        0,
        (sum, record) => sum + record.characterMetrics!.referenceCharacterCount,
      ),
      recognizedCharacterCount: characterEvaluated.fold(
        0,
        (sum, record) =>
            sum + record.characterMetrics!.recognizedCharacterCount,
      ),
      characterSubstitutions: characterEvaluated.fold(
        0,
        (sum, record) => sum + record.characterMetrics!.substitutions,
      ),
      characterDeletions: characterEvaluated.fold(
        0,
        (sum, record) => sum + record.characterMetrics!.deletions,
      ),
      characterInsertions: characterEvaluated.fold(
        0,
        (sum, record) => sum + record.characterMetrics!.insertions,
      ),
    );
  }

  final int totalSamples;
  final int evaluatedSamples;
  final int failedSamples;
  final int referenceWordCount;
  final int recognizedWordCount;
  final int exactMatches;
  final int orthographicMatches;
  final int substitutions;
  final int deletions;
  final int insertions;
  final int evaluatedCharacterSamples;
  final int referenceCharacterCount;
  final int recognizedCharacterCount;
  final int characterSubstitutions;
  final int characterDeletions;
  final int characterInsertions;

  int get errors => substitutions + deletions + insertions;
  double? get wordErrorRate =>
      referenceWordCount == 0 ? null : errors / referenceWordCount;
  int get characterErrors =>
      characterSubstitutions + characterDeletions + characterInsertions;
  double? get characterErrorRate =>
      evaluatedCharacterSamples == 0 || referenceCharacterCount == 0
      ? null
      : characterErrors / referenceCharacterCount;
}

RecitationEvaluationRecord recordFromAlignment({
  required String sampleId,
  required CanonicalPassageReference canonicalReference,
  required String speakerId,
  required String recordingId,
  required String sessionId,
  required DateTime recordingCreatedAt,
  required Duration recordingDuration,
  required int recordingSizeInBytes,
  required EvaluationRecordingConditions recordingConditions,
  required DateTime evaluatedAt,
  required Duration processingDuration,
  required String rawTranscript,
  required WordAlignmentResult alignment,
}) {
  final status = rawTranscript.trim().isEmpty
      ? RecitationEvaluationStatus.noSpeech
      : RecitationEvaluationStatus.completed;
  return RecitationEvaluationRecord(
    sampleId: sampleId,
    canonicalReference: canonicalReference,
    speakerId: speakerId,
    recordingId: recordingId,
    sessionId: sessionId,
    recordingCreatedAt: recordingCreatedAt,
    recordingDuration: recordingDuration,
    recordingSizeInBytes: recordingSizeInBytes,
    recordingConditions: recordingConditions,
    status: status,
    evaluatedAt: evaluatedAt,
    processingDuration: processingDuration,
    referenceWordCount: alignment.referenceWordCount,
    recognizedWordCount: alignment.recognizedWordCount,
    exactMatches: alignment.exactMatches,
    orthographicMatches: alignment.orthographicMatches,
    substitutions: alignment.substitutions,
    deletions: alignment.deletions,
    insertions: alignment.insertions,
    rawTranscript: rawTranscript,
  );
}
