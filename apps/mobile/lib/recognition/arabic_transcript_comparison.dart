import '../evaluation/evaluation_models.dart';
import '../evaluation/arabic_text_evaluation.dart';
import '../evaluation/recognition_result.dart';
import '../evaluation/word_alignment.dart';
import '../quran/quran_models.dart';

enum TranscriptWordStatus {
  matched,
  orthographicMatch,
  different,
  missing,
  extra,
}

class TranscriptWordComparison {
  const TranscriptWordComparison({
    required this.status,
    this.canonicalWord,
    this.recognizedWord,
  });

  final String? canonicalWord;
  final String? recognizedWord;
  final TranscriptWordStatus status;
}

class ArabicTranscriptComparison {
  const ArabicTranscriptComparison._({
    required this.rawTranscript,
    required this.words,
  });

  final String rawTranscript;
  final List<TranscriptWordComparison> words;

  factory ArabicTranscriptComparison.compare({
    required QuranPassage passage,
    required String rawTranscript,
  }) {
    final canonicalWords = passage.words;
    final recognizedWords = ArabicTextEvaluator.tokenize(rawTranscript);
    final expected = [
      for (var index = 0; index < canonicalWords.length; index++)
        ExpectedWord(
          wordId:
              's${passage.surah.number}-a${canonicalWords[index].ayahNumber}-w$index',
          ayahNumber: canonicalWords[index].ayahNumber,
          ordinal: index + 1,
          text: canonicalWords[index].text,
        ),
    ];
    final recognized = [
      for (var index = 0; index < recognizedWords.length; index++)
        RecognizedWord(text: recognizedWords[index]),
    ];
    final alignment = const WordAligner(
      normalizationPolicy: ArabicNormalizationPolicy.quranTranscript,
    ).align(reference: expected, recognized: recognized);

    final comparisons = alignment.operations
        .map((operation) {
          final expectedText = operation.referenceIndex == null
              ? null
              : canonicalWords[operation.referenceIndex!].text;
          final recognizedText = operation.recognizedIndex == null
              ? null
              : recognizedWords[operation.recognizedIndex!];
          return TranscriptWordComparison(
            canonicalWord: expectedText,
            recognizedWord: recognizedText,
            status: switch (operation.kind) {
              WordAlignmentKind.exactMatch => TranscriptWordStatus.matched,
              WordAlignmentKind.orthographicMatch =>
                TranscriptWordStatus.orthographicMatch,
              WordAlignmentKind.substitution => TranscriptWordStatus.different,
              WordAlignmentKind.deletion => TranscriptWordStatus.missing,
              WordAlignmentKind.insertion => TranscriptWordStatus.extra,
            },
          );
        })
        .toList(growable: false);
    return ArabicTranscriptComparison._(
      rawTranscript: rawTranscript,
      words: List.unmodifiable(comparisons),
    );
  }
}

abstract final class ArabicTranscriptNormalizer {
  static List<String> tokenize(String text) => ArabicTextEvaluator.tokenize(
    text,
  ).map(normalizeWord).toList(growable: false);

  static String normalizeWord(String word) =>
      ArabicTextEvaluator.normalizeWord(word);
}
