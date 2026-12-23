import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/quran/quran_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const repository = AssetQuranRepository();

  test(
    'loads the complete Tanzil Mushaf catalog and canonical boundaries',
    () async {
      final catalog = await repository.loadMushaf();

      expect(catalog.surahs, hasLength(114));
      expect(catalog.allAyahs, hasLength(6236));
      expect(catalog.juzs, hasLength(30));
      expect(catalog.pages, hasLength(604));
      expect(catalog.pages.first.ayahs.first.surahNumber, 1);
      expect(catalog.pages.first.ayahs.first.ayahNumber, 1);
      expect(catalog.pages.last.ayahs.last.surahNumber, 114);
      expect(catalog.pages.last.ayahs.last.ayahNumber, 6);
      expect(catalog.pageForAyah(2, 1), 2);
      expect(catalog.juzs.last.startSurah, 78);
      expect(catalog.juzs.last.startAyah, 1);
      expect(catalog.pageForJuz(30), 582);
    },
  );

  test('bundled full text preserves the existing Al-Fatiha fixture', () async {
    final fixtureJson =
        jsonDecode(await rootBundle.loadString('assets/quran/al-fatiha.json'))
            as Map<String, dynamic>;
    final fixtureTexts = (fixtureJson['ayahs'] as List<dynamic>)
        .map((ayah) => (ayah as Map<String, dynamic>)['text'] as String)
        .toList();
    final catalog = await repository.loadMushaf();
    final fullTexts = catalog.pages.first.ayahs
        .where((ayah) => ayah.surahNumber == 1)
        .map((ayah) => ayah.text)
        .toList();

    expect(fullTexts, fixtureTexts);
  });

  test('turns an ayah into the single-ayah guided recording passage', () async {
    final catalog = await repository.loadMushaf();
    final passage = catalog.passageForAyah(catalog.pages[1].ayahs.first);

    expect(passage.surah.number, 2);
    expect(passage.ayahs, hasLength(1));
    expect(passage.ayahs.single.number, 1);
  });
}
