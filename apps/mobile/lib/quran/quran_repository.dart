import 'dart:convert';

import 'package:flutter/services.dart';

import 'quran_models.dart';

abstract interface class QuranRepository {
  Future<QuranPassage> loadAlFatiha();
}

abstract interface class MushafRepository {
  Future<MushafCatalog> loadMushaf();
}

class AssetQuranRepository implements QuranRepository, MushafRepository {
  const AssetQuranRepository();

  static const _assetPath = 'assets/quran/al-fatiha.json';
  static const _mushafAssetPath = 'assets/quran/mushaf-catalog.json';

  @override
  Future<QuranPassage> loadAlFatiha() async {
    final raw = await rootBundle.loadString(_assetPath);
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Quran fixture must be a JSON object.');
    }

    final surahJson = decoded['surah'];
    final ayahsJson = decoded['ayahs'];
    if (surahJson is! Map<String, dynamic> || ayahsJson is! List) {
      throw const FormatException('Quran fixture has an invalid shape.');
    }

    final ayahs = ayahsJson
        .map((item) {
          if (item is! Map<String, dynamic> ||
              item['number'] is! int ||
              item['text'] is! String) {
            throw const FormatException(
              'Quran fixture contains an invalid ayah.',
            );
          }
          return Ayah(
            number: item['number'] as int,
            text: item['text'] as String,
          );
        })
        .toList(growable: false);

    if (surahJson['number'] is! int ||
        surahJson['nameArabic'] is! String ||
        surahJson['ayahCount'] is! int ||
        decoded['recitation'] is! String) {
      throw const FormatException('Quran fixture contains invalid metadata.');
    }

    final surah = Surah(
      number: surahJson['number'] as int,
      nameArabic: surahJson['nameArabic'] as String,
      ayahCount: surahJson['ayahCount'] as int,
    );
    if (ayahs.length != surah.ayahCount ||
        ayahs.asMap().entries.any(
          (entry) => entry.value.number != entry.key + 1,
        )) {
      throw const FormatException('Quran fixture has non-contiguous ayahs.');
    }

    return QuranPassage(
      surah: surah,
      recitation: decoded['recitation'] as String,
      ayahs: List.unmodifiable(ayahs),
    );
  }

  @override
  Future<MushafCatalog> loadMushaf() async {
    final raw = await rootBundle.loadString(_mushafAssetPath);
    final decoded = jsonDecode(raw);
    final catalogJson = _asObject(decoded, 'Mushaf catalog');
    final surahItems = _asArray(catalogJson['surahs'], 'surahs');
    final juzItems = _asArray(catalogJson['juzs'], 'juzs');
    final pageItems = _asArray(catalogJson['pages'], 'pages');

    final surahs = surahItems
        .map((item) {
          final json = _asObject(item, 'surah');
          return Surah(
            number: _asInt(json['number'], 'surah.number'),
            nameArabic: _asString(json['nameArabic'], 'surah.nameArabic'),
            nameEnglish: _asString(json['nameEnglish'], 'surah.nameEnglish'),
            nameTransliteration: _asString(
              json['nameTransliteration'],
              'surah.nameTransliteration',
            ),
            ayahCount: _asInt(json['ayahCount'], 'surah.ayahCount'),
            startPage: _asInt(json['startPage'], 'surah.startPage'),
            revelationType: _asString(
              json['revelationType'],
              'surah.revelationType',
            ),
          );
        })
        .toList(growable: false);

    final juzs = juzItems
        .map((item) {
          final json = _asObject(item, 'juz');
          return QuranJuz(
            number: _asInt(json['number'], 'juz.number'),
            startSurah: _asInt(json['startSurah'], 'juz.startSurah'),
            startAyah: _asInt(json['startAyah'], 'juz.startAyah'),
          );
        })
        .toList(growable: false);

    final pages = pageItems
        .map((item) {
          final json = _asObject(item, 'page');
          final pageNumber = _asInt(json['number'], 'page.number');
          final ayahs = _asArray(json['ayahs'], 'page.ayahs')
              .map((ayahItem) {
                final ayah = _asObject(ayahItem, 'ayah');
                return MushafAyah(
                  surahNumber: _asInt(ayah['surahNumber'], 'ayah.surahNumber'),
                  ayahNumber: _asInt(ayah['ayahNumber'], 'ayah.ayahNumber'),
                  text: _asString(ayah['text'], 'ayah.text'),
                  pageNumber: pageNumber,
                  juzNumber: _asInt(ayah['juzNumber'], 'ayah.juzNumber'),
                );
              })
              .toList(growable: false);
          return MushafPage(
            number: pageNumber,
            ayahs: List.unmodifiable(ayahs),
          );
        })
        .toList(growable: false);

    final catalog = MushafCatalog(
      surahs: List.unmodifiable(surahs),
      juzs: List.unmodifiable(juzs),
      pages: List.unmodifiable(pages),
    );
    _validateMushaf(catalog);
    return catalog;
  }

  void _validateMushaf(MushafCatalog catalog) {
    if (catalog.surahs.length != 114 ||
        catalog.juzs.length != 30 ||
        catalog.pages.length != 604 ||
        catalog.allAyahs.length != 6236) {
      throw const FormatException(
        'Mushaf catalog must contain 114 surahs, 30 juz, 604 pages, '
        'and 6,236 ayahs.',
      );
    }

    for (var index = 0; index < catalog.surahs.length; index++) {
      final surah = catalog.surahs[index];
      if (surah.number != index + 1 ||
          surah.ayahCount < 1 ||
          surah.startPage == null ||
          surah.startPage! < 1 ||
          surah.startPage! > catalog.pages.length) {
        throw const FormatException('Mushaf catalog has invalid surah data.');
      }
    }
    for (var index = 0; index < catalog.juzs.length; index++) {
      if (catalog.juzs[index].number != index + 1) {
        throw const FormatException('Mushaf catalog has invalid juz order.');
      }
    }
    for (var index = 0; index < catalog.pages.length; index++) {
      final page = catalog.pages[index];
      if (page.number != index + 1 || page.ayahs.isEmpty) {
        throw const FormatException('Mushaf catalog has invalid page data.');
      }
    }

    var expectedSurah = 1;
    var expectedAyah = 1;
    for (final ayah in catalog.allAyahs) {
      if (ayah.surahNumber != expectedSurah ||
          ayah.ayahNumber != expectedAyah ||
          ayah.text.isEmpty ||
          ayah.pageNumber < 1 ||
          ayah.pageNumber > catalog.pages.length ||
          ayah.juzNumber < 1 ||
          ayah.juzNumber > catalog.juzs.length) {
        throw const FormatException(
          'Mushaf catalog ayahs must be canonical, contiguous, and mapped.',
        );
      }
      if (expectedAyah == catalog.surah(expectedSurah).ayahCount) {
        expectedSurah++;
        expectedAyah = 1;
      } else {
        expectedAyah++;
      }
    }
    if (expectedSurah != 115 || expectedAyah != 1) {
      throw const FormatException('Mushaf catalog is missing ayahs.');
    }
    for (final juz in catalog.juzs) {
      if (juz.startSurah < 1 ||
          juz.startSurah > 114 ||
          juz.startAyah < 1 ||
          juz.startAyah > catalog.surah(juz.startSurah).ayahCount) {
        throw const FormatException('Mushaf catalog has an invalid juz start.');
      }
    }
  }

  Map<String, dynamic> _asObject(Object? value, String field) {
    if (value is Map<String, dynamic>) return value;
    throw FormatException('$field must be a JSON object.');
  }

  List<Object?> _asArray(Object? value, String field) {
    if (value is List<Object?>) return value;
    throw FormatException('$field must be a JSON array.');
  }

  int _asInt(Object? value, String field) {
    if (value is int) return value;
    throw FormatException('$field must be an integer.');
  }

  String _asString(Object? value, String field) {
    if (value is String) return value;
    throw FormatException('$field must be a string.');
  }
}
