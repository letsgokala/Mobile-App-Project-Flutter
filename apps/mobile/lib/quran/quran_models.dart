class Surah {
  const Surah({
    required this.number,
    required this.nameArabic,
    required this.ayahCount,
    this.nameEnglish = '',
    this.nameTransliteration = '',
    this.revelationType = '',
    this.startPage,
  });

  final int number;
  final String nameArabic;
  final int ayahCount;
  final String nameEnglish;
  final String nameTransliteration;
  final String revelationType;
  final int? startPage;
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

class MushafAyah {
  const MushafAyah({
    required this.surahNumber,
    required this.ayahNumber,
    required this.text,
    required this.pageNumber,
    required this.juzNumber,
  });

  final int surahNumber;
  final int ayahNumber;
  final String text;
  final int pageNumber;
  final int juzNumber;
}

class MushafPage {
  const MushafPage({required this.number, required this.ayahs});

  final int number;
  final List<MushafAyah> ayahs;
}

class QuranJuz {
  const QuranJuz({
    required this.number,
    required this.startSurah,
    required this.startAyah,
  });

  final int number;
  final int startSurah;
  final int startAyah;
}

class MushafCatalog {
  MushafCatalog({required this.surahs, required this.juzs, required this.pages})
    : allAyahs = List.unmodifiable(pages.expand((page) => page.ayahs));

  final List<Surah> surahs;
  final List<QuranJuz> juzs;
  final List<MushafPage> pages;
  final List<MushafAyah> allAyahs;

  Surah surah(int number) {
    if (number < 1 || number > surahs.length) {
      throw ArgumentError.value(number, 'number', 'Unknown surah.');
    }
    return surahs[number - 1];
  }

  MushafPage page(int number) {
    if (number < 1 || number > pages.length) {
      throw ArgumentError.value(number, 'number', 'Unknown page.');
    }
    return pages[number - 1];
  }

  int pageForAyah(int surahNumber, int ayahNumber) {
    return allAyahs
        .firstWhere(
          (ayah) =>
              ayah.surahNumber == surahNumber && ayah.ayahNumber == ayahNumber,
        )
        .pageNumber;
  }

  int pageForJuz(int juzNumber) {
    if (juzNumber < 1 || juzNumber > juzs.length) {
      throw ArgumentError.value(juzNumber, 'juzNumber', 'Unknown juz.');
    }
    final juz = juzs[juzNumber - 1];
    return pageForAyah(juz.startSurah, juz.startAyah);
  }

  QuranPassage passageForAyah(MushafAyah target) {
    final surahAyahs = allAyahs
        .where((ayah) => ayah.surahNumber == target.surahNumber)
        .map((ayah) => Ayah(number: ayah.ayahNumber, text: ayah.text))
        .toList(growable: false);
    return QuranPassage(
      surah: surah(target.surahNumber),
      recitation: "Hafs 'an Asim",
      ayahs: List.unmodifiable(surahAyahs),
    ).selectRange(target.ayahNumber, target.ayahNumber);
  }
}
