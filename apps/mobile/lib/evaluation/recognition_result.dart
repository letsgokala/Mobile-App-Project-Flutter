import 'dart:convert';

enum RecognitionResultStatus {
  complete,
  partial,
  abstained,
  unavailable,
  invalid,
}

enum RecognitionMode { simulated, model, unknown }

class RecognitionProvenance {
  RecognitionProvenance({
    required this.mode,
    required this.providerName,
    this.modelName,
    this.modelVersion,
  }) {
    if (providerName.trim().isEmpty ||
        (modelName != null && modelName!.trim().isEmpty) ||
        (modelVersion != null && modelVersion!.trim().isEmpty)) {
      throw ArgumentError('Recognition provenance values must not be empty.');
    }
    if (mode == RecognitionMode.model && modelName == null) {
      throw ArgumentError('Model results require a model name.');
    }
  }

  final RecognitionMode mode;
  final String providerName;
  final String? modelName;
  final String? modelVersion;

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'providerName': providerName,
    'modelName': modelName,
    'modelVersion': modelVersion,
  };

  static RecognitionProvenance? fromJson(Object? json) {
    if (json is! Map ||
        json['mode'] is! String ||
        json['providerName'] is! String) {
      return null;
    }
    final mode = RecognitionMode.values.where(
      (value) => value.name == json['mode'],
    );
    if (mode.isEmpty ||
        (json['modelName'] != null && json['modelName'] is! String) ||
        (json['modelVersion'] != null && json['modelVersion'] is! String)) {
      return null;
    }
    try {
      return RecognitionProvenance(
        mode: mode.first,
        providerName: json['providerName'] as String,
        modelName: json['modelName'] as String?,
        modelVersion: json['modelVersion'] as String?,
      );
    } on ArgumentError {
      return null;
    }
  }

  static final unknown = RecognitionProvenance(
    mode: RecognitionMode.unknown,
    providerName: 'unknown',
  );
}

class RecognizedWord {
  RecognizedWord({required this.text, this.confidence}) {
    if (text.trim().isEmpty || text.contains(RegExp(r'\s'))) {
      throw ArgumentError.value(
        text,
        'text',
        'A recognized word must be a non-empty single token.',
      );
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

  final String text;
  final double? confidence;

  Map<String, Object?> toJson() => {'text': text, 'confidence': confidence};
}

class RecognitionResult {
  RecognitionResult._({
    required this.status,
    required List<RecognizedWord> words,
    required this.provenance,
    this.reason,
  }) : words = List.unmodifiable(words) {
    final hasTokens =
        status == RecognitionResultStatus.complete ||
        status == RecognitionResultStatus.partial;
    if (hasTokens && reason != null) {
      throw ArgumentError('Completed results cannot include a failure reason.');
    }
    if (!hasTokens && (reason == null || reason!.trim().isEmpty)) {
      throw ArgumentError(
        'Abstained, unavailable, and invalid results need a reason.',
      );
    }
    if (!hasTokens && this.words.isNotEmpty) {
      throw ArgumentError('Non-recognition results cannot contain words.');
    }
  }

  factory RecognitionResult.complete({
    required List<RecognizedWord> words,
    required RecognitionProvenance provenance,
  }) {
    return RecognitionResult._(
      status: RecognitionResultStatus.complete,
      words: words,
      provenance: provenance,
    );
  }

  factory RecognitionResult.partial({
    required List<RecognizedWord> words,
    required RecognitionProvenance provenance,
  }) {
    return RecognitionResult._(
      status: RecognitionResultStatus.partial,
      words: words,
      provenance: provenance,
    );
  }

  factory RecognitionResult.abstained({
    required String reason,
    required RecognitionProvenance provenance,
  }) {
    return RecognitionResult._(
      status: RecognitionResultStatus.abstained,
      words: const [],
      provenance: provenance,
      reason: reason,
    );
  }

  factory RecognitionResult.unavailable({
    required String reason,
    required RecognitionProvenance provenance,
  }) {
    return RecognitionResult._(
      status: RecognitionResultStatus.unavailable,
      words: const [],
      provenance: provenance,
      reason: reason,
    );
  }

  factory RecognitionResult.invalid({
    required String reason,
    RecognitionProvenance? provenance,
  }) {
    return RecognitionResult._(
      status: RecognitionResultStatus.invalid,
      words: const [],
      provenance: provenance ?? RecognitionProvenance.unknown,
      reason: reason,
    );
  }

  final RecognitionResultStatus status;
  final List<RecognizedWord> words;
  final RecognitionProvenance provenance;
  final String? reason;

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'status': status.name,
    'words': words.map((word) => word.toJson()).toList(),
    'provenance': provenance.toJson(),
    'reason': reason,
  };

  static RecognitionResult fromJsonString(String jsonText) {
    Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException catch (error) {
      return RecognitionResult.invalid(
        reason: 'Malformed JSON: ${error.message}',
      );
    }
    return fromJson(decoded);
  }

  static RecognitionResult fromJson(Object? json) {
    if (json is! Map || json['schemaVersion'] != 1) {
      return RecognitionResult.invalid(
        reason: 'Expected recognition-result schema version 1.',
      );
    }

    final provenance = RecognitionProvenance.fromJson(json['provenance']);
    if (provenance == null) {
      return RecognitionResult.invalid(
        reason: 'Recognition provenance is missing or invalid.',
      );
    }

    final statusName = json['status'];
    final status = RecognitionResultStatus.values.where(
      (value) => value.name == statusName,
    );
    if (status.isEmpty) {
      return RecognitionResult.invalid(
        reason: 'Recognition result status is unknown.',
        provenance: provenance,
      );
    }

    final rawWords = json['words'];
    if (rawWords is! List) {
      return RecognitionResult.invalid(
        reason: 'Recognition result words must be a list.',
        provenance: provenance,
      );
    }

    final words = <RecognizedWord>[];
    for (final rawWord in rawWords) {
      if (rawWord is! Map ||
          rawWord['text'] is! String ||
          (rawWord['confidence'] != null && rawWord['confidence'] is! num)) {
        return RecognitionResult.invalid(
          reason: 'A recognition word has an invalid shape.',
          provenance: provenance,
        );
      }
      try {
        words.add(
          RecognizedWord(
            text: rawWord['text'] as String,
            confidence: (rawWord['confidence'] as num?)?.toDouble(),
          ),
        );
      } on ArgumentError catch (error) {
        return RecognitionResult.invalid(
          reason: 'A recognition word is invalid: ${error.message}',
          provenance: provenance,
        );
      }
    }

    final rawReason = json['reason'];
    if (rawReason != null && rawReason is! String) {
      return RecognitionResult.invalid(
        reason: 'Recognition result reason must be text.',
        provenance: provenance,
      );
    }
    final reason = rawReason as String?;
    final hasTokens =
        status.first == RecognitionResultStatus.complete ||
        status.first == RecognitionResultStatus.partial;
    if (hasTokens && reason != null) {
      return RecognitionResult.invalid(
        reason:
            'Completed recognition results cannot include a failure reason.',
        provenance: provenance,
      );
    }
    if (!hasTokens && words.isNotEmpty) {
      return RecognitionResult.invalid(
        reason: 'Non-recognition results cannot contain recognized words.',
        provenance: provenance,
      );
    }

    try {
      return switch (status.first) {
        RecognitionResultStatus.complete => RecognitionResult.complete(
          words: words,
          provenance: provenance,
        ),
        RecognitionResultStatus.partial => RecognitionResult.partial(
          words: words,
          provenance: provenance,
        ),
        RecognitionResultStatus.abstained => RecognitionResult.abstained(
          reason: reason ?? '',
          provenance: provenance,
        ),
        RecognitionResultStatus.unavailable => RecognitionResult.unavailable(
          reason: reason ?? '',
          provenance: provenance,
        ),
        RecognitionResultStatus.invalid => RecognitionResult.invalid(
          reason: reason ?? '',
          provenance: provenance,
        ),
      };
    } on ArgumentError catch (error) {
      return RecognitionResult.invalid(
        reason: 'Recognition result is invalid: ${error.message}',
        provenance: provenance,
      );
    }
  }
}
