import '../evaluation/evaluation_models.dart';
import '../evaluation/recognition_result.dart';
import '../evaluation/word_alignment.dart';
import '../quran/quran_models.dart';

enum TranscriptWordStatus { matched, different, missing, extra }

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
    final normalizedCanonical = canonicalWords
        .map((word) => ArabicTranscriptNormalizer.normalizeWord(word.text))
        .toList(growable: false);
    final recognizedWords = ArabicTranscriptNormalizer.tokenize(rawTranscript);
    final normalizedRecognized = recognizedWords
        .map(ArabicTranscriptNormalizer.normalizeWord)
        .toList(growable: false);
    final expected = [
      for (var index = 0; index < canonicalWords.length; index++)
        ExpectedWord(
          wordId:
              's${passage.surah.number}-a${canonicalWords[index].ayahNumber}-w$index',
          ayahNumber: canonicalWords[index].ayahNumber,
          ordinal: index + 1,
          text: normalizedCanonical[index],
        ),
    ];
    final recognized = [
      for (var index = 0; index < recognizedWords.length; index++)
        RecognizedWord(text: normalizedRecognized[index]),
    ];
    final alignment = const WordAligner().align(
      reference: expected,
      recognized: recognized,
    );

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
              WordAlignmentKind.exactMatch ||
              WordAlignmentKind.orthographicMatch =>
                TranscriptWordStatus.matched,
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
  static List<String> tokenize(String text) {
    final withoutPunctuation = text.replaceAll(RegExp(r'[.,!?;:…،؛؟]'), ' ');
    return withoutPunctuation
        .split(RegExp(r'\s+'))
        .map(normalizeWord)
        .where((word) => word.isNotEmpty)
        .toList(growable: false);
  }

  static String normalizeWord(String word) {
    return word
        .replaceAll(RegExp(r'[\u064B-\u0652\u0670]'), '')
        .replaceAll('\u0640', '')
        .replaceAll('\u0671', '\u0627');
  }
}
