import 'dart:convert';

import 'package:flutter/services.dart';

import 'quran_models.dart';

abstract interface class QuranRepository {
  Future<QuranPassage> loadAlFatiha();
}

class AssetQuranRepository implements QuranRepository {
  const AssetQuranRepository();

  static const _assetPath = 'assets/quran/al-fatiha.json';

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
}
