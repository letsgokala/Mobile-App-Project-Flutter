import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/quran/quran_models.dart';

void main() {
  const passage = QuranPassage(
    surah: Surah(number: 1, nameArabic: 'الفاتحة', ayahCount: 3),
    recitation: "Hafs 'an Asim",
    ayahs: [
      Ayah(number: 1, text: 'one'),
      Ayah(number: 2, text: 'two'),
      Ayah(number: 3, text: 'three'),
    ],
  );

  test('selects an inclusive ayah range', () {
    final selected = passage.selectRange(2, 3);

    expect(selected.ayahs.map((ayah) => ayah.number), [2, 3]);
  });

  test('rejects invalid ayah ranges', () {
    expect(() => passage.selectRange(0, 1), throwsArgumentError);
    expect(() => passage.selectRange(3, 2), throwsArgumentError);
    expect(() => passage.selectRange(1, 4), throwsArgumentError);
  });

  test('tokenizes words without changing their canonical spelling', () {
    const text = 'بِسْمِ ٱللَّهِ';
    const sourcePassage = QuranPassage(
      surah: Surah(number: 1, nameArabic: 'الفاتحة', ayahCount: 1),
      recitation: "Hafs 'an Asim",
      ayahs: [Ayah(number: 1, text: text)],
    );

    expect(sourcePassage.words.map((word) => word.text), ['بِسْمِ', 'ٱللَّهِ']);
    expect(
      text.substring(
        sourcePassage.words.first.startOffset,
        sourcePassage.words.last.endOffset,
      ),
      text,
    );
  });
}
