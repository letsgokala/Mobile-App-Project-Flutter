import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/quran/quran_models.dart';
import 'package:quran_recitation_mobile/quran/quran_reader_screen.dart';
import 'package:quran_recitation_mobile/quran/quran_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repository = _MemoryMushafRepository(_testCatalog());

  testWidgets('shows the reader and advances between Mushaf pages', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: QuranReaderScreen(repository: repository)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Page 1 / 2'), findsOneWidget);
    expect(find.byTooltip('Record 1:1'), findsOneWidget);

    await tester.drag(
      find.byKey(const ValueKey('mushaf-page-view')),
      const Offset(400, 0),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Page 2 / 2'), findsOneWidget);
    expect(find.byTooltip('Record 2:1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('previous-mushaf-page')));
    await tester.pump();

    expect(find.text('Page 1 / 2'), findsOneWidget);
  });

  testWidgets('offers page, surah, juz, and source navigation', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: QuranReaderScreen(repository: repository)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byTooltip('Navigation and sources'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Go to page'), findsOneWidget);
    expect(find.text('Go to surah'), findsOneWidget);
    expect(find.text('Go to juz'), findsOneWidget);
    expect(find.text('Text and font sources'), findsOneWidget);
  });

  testWidgets('opens the selected ayah in Guided Recitation', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: QuranReaderScreen(repository: repository)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byTooltip('Record 1:1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Guided recitation'), findsOneWidget);
  });
}

MushafCatalog _testCatalog() {
  return MushafCatalog(
    surahs: const [
      Surah(
        number: 1,
        nameArabic: 'الفاتحة',
        nameTransliteration: 'Al-Faatiha',
        ayahCount: 1,
        startPage: 1,
      ),
      Surah(
        number: 2,
        nameArabic: 'البقرة',
        nameTransliteration: 'Al-Baqara',
        ayahCount: 1,
        startPage: 2,
      ),
    ],
    juzs: const [QuranJuz(number: 1, startSurah: 1, startAyah: 1)],
    pages: const [
      MushafPage(
        number: 1,
        ayahs: [
          MushafAyah(
            surahNumber: 1,
            ayahNumber: 1,
            text: 'الفاتحة',
            pageNumber: 1,
            juzNumber: 1,
          ),
        ],
      ),
      MushafPage(
        number: 2,
        ayahs: [
          MushafAyah(
            surahNumber: 2,
            ayahNumber: 1,
            text: 'الم',
            pageNumber: 2,
            juzNumber: 1,
          ),
        ],
      ),
    ],
  );
}

class _MemoryMushafRepository implements MushafRepository {
  const _MemoryMushafRepository(this.catalog);

  final MushafCatalog catalog;

  @override
  Future<MushafCatalog> loadMushaf() async => catalog;
}
