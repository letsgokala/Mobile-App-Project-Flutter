import 'evaluation_models.dart';
import 'recognition_result.dart';

enum ArabicNormalizationPolicy { strict, ignoreTatweel, quranTranscript }

enum WordAlignmentKind {
  exactMatch,
  orthographicMatch,
  substitution,
  deletion,
  insertion,
}

class WordAlignmentOperation {
  const WordAlignmentOperation({
    required this.kind,
    required this.referenceIndex,
    required this.recognizedIndex,
    required this.expectedWord,
    required this.recognizedWord,
  });

  final WordAlignmentKind kind;
  final int? referenceIndex;
  final int? recognizedIndex;
  final ExpectedWord? expectedWord;
  final RecognizedWord? recognizedWord;

  bool get isCorrect =>
      kind == WordAlignmentKind.exactMatch ||
      kind == WordAlignmentKind.orthographicMatch;
}

class WordAlignmentResult {
  WordAlignmentResult({
    required List<WordAlignmentOperation> operations,
    required this.referenceWordCount,
    required this.recognizedWordCount,
    required this.normalizationPolicy,
  }) : operations = List.unmodifiable(operations);

  final List<WordAlignmentOperation> operations;
  final int referenceWordCount;
  final int recognizedWordCount;
  final ArabicNormalizationPolicy normalizationPolicy;

  int get exactMatches => _count(WordAlignmentKind.exactMatch);

  int get orthographicMatches => _count(WordAlignmentKind.orthographicMatch);

  int get correctWords => exactMatches + orthographicMatches;

  int get substitutions => _count(WordAlignmentKind.substitution);

  int get deletions => _count(WordAlignmentKind.deletion);

  int get insertions => _count(WordAlignmentKind.insertion);

  int get incorrectWords => substitutions + deletions + insertions;

  double? get wordErrorRate =>
      referenceWordCount == 0 ? null : incorrectWords / referenceWordCount;

  int _count(WordAlignmentKind kind) =>
      operations.where((operation) => operation.kind == kind).length;
}

class WordAligner {
  const WordAligner({
    this.normalizationPolicy = ArabicNormalizationPolicy.strict,
  });

  final ArabicNormalizationPolicy normalizationPolicy;

  WordAlignmentResult align({
    required List<ExpectedWord> reference,
    required List<RecognizedWord> recognized,
  }) {
    final referenceLength = reference.length;
    final recognizedLength = recognized.length;
    final distances = List.generate(
      referenceLength + 1,
      (_) => List<int>.filled(recognizedLength + 1, 0),
    );

    for (var index = 0; index <= referenceLength; index++) {
      distances[index][0] = index;
    }
    for (var index = 0; index <= recognizedLength; index++) {
      distances[0][index] = index;
    }

    for (
      var referenceIndex = 1;
      referenceIndex <= referenceLength;
      referenceIndex++
    ) {
      for (
        var recognizedIndex = 1;
        recognizedIndex <= recognizedLength;
        recognizedIndex++
      ) {
        final sameWord =
            _normalize(reference[referenceIndex - 1].text) ==
            _normalize(recognized[recognizedIndex - 1].text);
        final substitutionCost = sameWord ? 0 : 1;
        final substitution =
            distances[referenceIndex - 1][recognizedIndex - 1] +
            substitutionCost;
        final deletion = distances[referenceIndex - 1][recognizedIndex] + 1;
        final insertion = distances[referenceIndex][recognizedIndex - 1] + 1;
        distances[referenceIndex][recognizedIndex] = [
          substitution,
          deletion,
          insertion,
        ].reduce((left, right) => left < right ? left : right);
      }
    }

    final reversedOperations = <WordAlignmentOperation>[];
    var referenceIndex = referenceLength;
    var recognizedIndex = recognizedLength;

    while (referenceIndex > 0 || recognizedIndex > 0) {
      if (referenceIndex > 0 &&
          recognizedIndex > 0 &&
          _normalize(reference[referenceIndex - 1].text) ==
              _normalize(recognized[recognizedIndex - 1].text) &&
          distances[referenceIndex][recognizedIndex] ==
              distances[referenceIndex - 1][recognizedIndex - 1]) {
        final expected = reference[referenceIndex - 1];
        final observed = recognized[recognizedIndex - 1];
        reversedOperations.add(
          WordAlignmentOperation(
            kind: expected.text == observed.text
                ? WordAlignmentKind.exactMatch
                : WordAlignmentKind.orthographicMatch,
            referenceIndex: referenceIndex - 1,
            recognizedIndex: recognizedIndex - 1,
            expectedWord: expected,
            recognizedWord: observed,
          ),
        );
        referenceIndex--;
        recognizedIndex--;
        continue;
      }

      if (referenceIndex > 0 &&
          recognizedIndex > 0 &&
          distances[referenceIndex][recognizedIndex] ==
              distances[referenceIndex - 1][recognizedIndex - 1] + 1) {
        reversedOperations.add(
          WordAlignmentOperation(
            kind: WordAlignmentKind.substitution,
            referenceIndex: referenceIndex - 1,
            recognizedIndex: recognizedIndex - 1,
            expectedWord: reference[referenceIndex - 1],
            recognizedWord: recognized[recognizedIndex - 1],
          ),
        );
        referenceIndex--;
        recognizedIndex--;
        continue;
      }

      if (referenceIndex > 0 &&
          distances[referenceIndex][recognizedIndex] ==
              distances[referenceIndex - 1][recognizedIndex] + 1) {
        reversedOperations.add(
          WordAlignmentOperation(
            kind: WordAlignmentKind.deletion,
            referenceIndex: referenceIndex - 1,
            recognizedIndex: null,
            expectedWord: reference[referenceIndex - 1],
            recognizedWord: null,
          ),
        );
        referenceIndex--;
        continue;
      }

      if (recognizedIndex > 0 &&
          distances[referenceIndex][recognizedIndex] ==
              distances[referenceIndex][recognizedIndex - 1] + 1) {
        reversedOperations.add(
          WordAlignmentOperation(
            kind: WordAlignmentKind.insertion,
            referenceIndex: null,
            recognizedIndex: recognizedIndex - 1,
            expectedWord: null,
            recognizedWord: recognized[recognizedIndex - 1],
          ),
        );
        recognizedIndex--;
        continue;
      }

      throw StateError('Unable to backtrack the word alignment.');
    }

    return WordAlignmentResult(
      operations: reversedOperations.reversed.toList(growable: false),
      referenceWordCount: referenceLength,
      recognizedWordCount: recognizedLength,
      normalizationPolicy: normalizationPolicy,
    );
  }

  String _normalize(String word) {
    return switch (normalizationPolicy) {
      ArabicNormalizationPolicy.strict => word,
      ArabicNormalizationPolicy.ignoreTatweel => word.replaceAll('\u0640', ''),
      ArabicNormalizationPolicy.quranTranscript =>
        ArabicTextNormalization.normalizeQuranTranscriptWord(word),
    };
  }
}

abstract final class ArabicTextNormalization {
  static String normalizeQuranTranscriptWord(String word) {
    return word
        .replaceAll(RegExp(r'[\u064B-\u0652\u0670]'), '')
        .replaceAll('\u0640', '')
        .replaceAll('\u0671', '\u0627');
  }
}
