import 'evaluation_models.dart';
import 'recognition_result.dart';
import 'word_alignment.dart';

class ArabicTextEvaluation {
  const ArabicTextEvaluation({
    required this.rawReferenceText,
    required this.rawTranscript,
    required this.referenceWords,
    required this.recognizedWords,
    required this.alignment,
    required this.characterMetrics,
  });

  final String rawReferenceText;
  final String rawTranscript;
  final List<String> referenceWords;
  final List<String> recognizedWords;
  final WordAlignmentResult alignment;
  final CharacterErrorMetrics characterMetrics;

  int get referenceWordCount => alignment.referenceWordCount;
  int get recognizedWordCount => alignment.recognizedWordCount;
  int get exactMatches => alignment.exactMatches;
  int get orthographicMatches => alignment.orthographicMatches;
  int get substitutions => alignment.substitutions;
  int get deletions => alignment.deletions;
  int get insertions => alignment.insertions;
  double? get wordErrorRate => alignment.wordErrorRate;
  double? get characterErrorRate => characterMetrics.characterErrorRate;
}

abstract final class ArabicTextEvaluator {
  static ArabicTextEvaluation evaluate({
    required String referenceText,
    required String rawTranscript,
  }) {
    final referenceWords = tokenize(referenceText);
    final recognizedWords = tokenize(rawTranscript);
    final expected = [
      for (var index = 0; index < referenceWords.length; index++)
        ExpectedWord(
          wordId: 'reference-${index + 1}',
          ayahNumber: 1,
          ordinal: index + 1,
          text: referenceWords[index],
        ),
    ];
    final recognized = [
      for (var index = 0; index < recognizedWords.length; index++)
        RecognizedWord(text: recognizedWords[index]),
    ];
    final alignment = const WordAligner(
      normalizationPolicy: ArabicNormalizationPolicy.quranTranscript,
    ).align(reference: expected, recognized: recognized);
    final normalizedReferenceCharacters = referenceWords
        .map(normalizeWord)
        .join()
        .runes
        .map(String.fromCharCode)
        .toList(growable: false);
    final normalizedRecognizedCharacters = recognizedWords
        .map(normalizeWord)
        .join()
        .runes
        .map(String.fromCharCode)
        .toList(growable: false);
    final characterAlignment = const WordAligner().align(
      reference: [
        for (
          var index = 0;
          index < normalizedReferenceCharacters.length;
          index++
        )
          ExpectedWord(
            wordId: 'reference-character-${index + 1}',
            ayahNumber: 1,
            ordinal: index + 1,
            text: normalizedReferenceCharacters[index],
          ),
      ],
      recognized: [
        for (final character in normalizedRecognizedCharacters)
          RecognizedWord(text: character),
      ],
    );
    return ArabicTextEvaluation(
      rawReferenceText: referenceText,
      rawTranscript: rawTranscript,
      referenceWords: List.unmodifiable(referenceWords),
      recognizedWords: List.unmodifiable(recognizedWords),
      alignment: alignment,
      characterMetrics: CharacterErrorMetrics(
        referenceCharacterCount: characterAlignment.referenceWordCount,
        recognizedCharacterCount: characterAlignment.recognizedWordCount,
        substitutions: characterAlignment.substitutions,
        deletions: characterAlignment.deletions,
        insertions: characterAlignment.insertions,
      ),
    );
  }

  static List<String> tokenize(String text) {
    final withoutPunctuation = text.replaceAll(RegExp(r'[.,!?;:…،؛؟]'), ' ');
    return withoutPunctuation
        .split(RegExp(r'\s+'))
        .map((word) => word.trim())
        .where((word) => word.isNotEmpty)
        .toList(growable: false);
  }

  static String normalizeWord(String word) {
    return ArabicTextNormalization.normalizeQuranTranscriptWord(word);
  }
}
