class Surah {
  const Surah({
    required this.number,
    required this.nameArabic,
    required this.ayahCount,
  });

  final int number;
  final String nameArabic;
  final int ayahCount;
}

class Ayah {
  const Ayah({required this.number, required this.text});

  final int number;
  final String text;
}

class QuranWord {
  const QuranWord({
    required this.index,
    required this.ayahNumber,
    required this.text,
    required this.startOffset,
    required this.endOffset,
  });

  final int index;
  final int ayahNumber;
  final String text;
  final int startOffset;
  final int endOffset;
}

class QuranPassage {
  const QuranPassage({
    required this.surah,
    required this.recitation,
    required this.ayahs,
  });

  final Surah surah;
  final String recitation;
  final List<Ayah> ayahs;

  List<QuranWord> get words {
    final result = <QuranWord>[];
    final wordPattern = RegExp(r'\S+');
    for (final ayah in ayahs) {
      for (final match in wordPattern.allMatches(ayah.text)) {
        result.add(
          QuranWord(
            index: result.length,
            ayahNumber: ayah.number,
            text: match.group(0)!,
            startOffset: match.start,
            endOffset: match.end,
          ),
        );
      }
    }
    return List.unmodifiable(result);
  }

  QuranPassage selectRange(int startAyah, int endAyah) {
    if (startAyah < 1 ||
        endAyah < startAyah ||
        endAyah > surah.ayahCount ||
        ayahs.length != surah.ayahCount) {
      throw ArgumentError('Invalid ayah range: $startAyah-$endAyah');
    }

    return QuranPassage(
      surah: surah,
      recitation: recitation,
      ayahs: List.unmodifiable(
        ayahs.where(
          (ayah) => ayah.number >= startAyah && ayah.number <= endAyah,
        ),
      ),
    );
  }
}
