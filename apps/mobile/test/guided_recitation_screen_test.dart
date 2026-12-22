import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/quran/quran_models.dart';
import 'package:quran_recitation_mobile/quran/quran_repository.dart';
import 'package:quran_recitation_mobile/quran/quran_selection_screen.dart';
import 'package:quran_recitation_mobile/recitation/guided_recitation_screen.dart';

void main() {
  late QuranPassage fullPassage;

  setUpAll(() async {
    fullPassage = await const AssetQuranRepository().loadAlFatiha();
  });

  Future<void> pumpGuided(WidgetTester tester, {QuranPassage? passage}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedRecitationScreen(
          passage: passage ?? fullPassage.selectRange(1, 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('guided-mode-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Developer simulation'));
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('selection navigates into the selected passage', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: QuranSelectionScreen(
          repository: _MemoryQuranRepository(fullPassage),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('Start ayah-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('End ayah-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    final beginButton = find.byKey(const ValueKey('begin-guided-recitation'));
    await tester.ensureVisible(beginButton);
    await tester.tap(beginButton);
    await tester.pumpAndSettle();

    expect(find.text('Guided recitation'), findsOneWidget);
    expect(find.byKey(const ValueKey('guided-surah')), findsOneWidget);
    final range = tester.widget<Text>(
      find.byKey(const ValueKey('guided-range')),
    );
    expect(range.data, contains('Ayahs 2–3'));

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Quran passage'), findsOneWidget);
  });

  testWidgets('words start hidden and passage uses RTL shaping', (
    tester,
  ) async {
    await pumpGuided(tester);

    final passage = _ayahText(tester, fullPassage.ayahs.first.number);
    expect(passage.textDirection, TextDirection.rtl);
    expect(passage.textSpan, isNotNull);
    expect(
      _spanForWord(tester, fullPassage.words.first).style?.color,
      Colors.transparent,
    );
    _expectProgress(tester, 0, 4);
  });

  testWidgets('replacing the passage resets the screen controller', (
    tester,
  ) async {
    await pumpGuided(tester, passage: fullPassage.selectRange(1, 1));
    await tapAndSettle(tester, 'guided-start');
    await tapAndSettle(tester, 'simulate-correct');
    _expectProgress(tester, 1, 4);

    await tester.pumpWidget(
      MaterialApp(
        home: GuidedRecitationScreen(passage: fullPassage.selectRange(2, 2)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('guided-mode-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Developer simulation'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const ValueKey('guided-range'))).data,
      contains('Ayahs 2–2'),
    );
    _expectProgress(tester, 0, 4);
    expect(
      _spanForWord(tester, fullPassage.words[4]).style?.color,
      Colors.transparent,
    );
  });

  testWidgets('keeps controls visible while the passage scrolls on a phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpGuided(tester, passage: fullPassage);
    final control = find.byKey(const ValueKey('simulate-correct'));
    final scaffoldBounds = tester.getRect(find.byType(Scaffold));
    expect(
      tester.getRect(control).bottom,
      lessThanOrEqualTo(scaffoldBounds.bottom),
    );

    await tester.drag(
      find.byKey(const ValueKey('guided-content-scroll')),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getRect(control).bottom,
      lessThanOrEqualTo(scaffoldBounds.bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('allows scrolling to controls on a short phone viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpGuided(tester, passage: fullPassage);
    await tapAndSettle(tester, 'guided-start');
    await tapAndSettle(tester, 'simulate-correct');

    _expectProgress(tester, 1, 29);
    expect(tester.takeException(), isNull);
  });

  testWidgets('correct recognition reveals exactly the next canonical word', (
    tester,
  ) async {
    await pumpGuided(tester);
    await tapAndSettle(tester, 'guided-start');
    await tapAndSettle(tester, 'simulate-correct');

    // Surface any asynchronous framework exception before checking UI state.
    final error = tester.takeException();
    if (error != null) fail('Guided simulation threw: $error');
    _expectProgress(tester, 1, 4);
    expect(
      _spanForWord(tester, fullPassage.words.first).style?.color,
      isNot(Colors.transparent),
    );
    expect(
      _spanForWord(tester, fullPassage.words[1]).style?.color,
      Colors.transparent,
    );
    expect(
      tester
          .getBottomLeft(find.byKey(const ValueKey('guided-passage-ayah-1')))
          .dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('simulate-correct'))).dy,
      ),
    );
    final scaffoldBounds = tester.getRect(find.byType(Scaffold));
    expect(
      tester.getRect(find.byKey(const ValueKey('simulate-correct'))).bottom,
      lessThanOrEqualTo(scaffoldBounds.bottom),
    );
  });

  testWidgets('incorrect recognition holds position and retries in place', (
    tester,
  ) async {
    await pumpGuided(tester);
    await tapAndSettle(tester, 'guided-start');
    await tapAndSettle(tester, 'simulate-incorrect');

    _expectProgress(tester, 0, 4);
    expect(find.textContaining('retry the highlighted word'), findsOneWidget);
    expect(
      _spanForWord(tester, fullPassage.words.first).style?.color,
      Colors.red.shade800,
    );

    await tapAndSettle(tester, 'guided-retry');
    await tapAndSettle(tester, 'simulate-correct');
    _expectProgress(tester, 1, 4);
    expect(
      _spanForWord(tester, fullPassage.words.first).style?.color,
      isNot(Colors.transparent),
    );
  });

  testWidgets('uncertain recognition stays neutral and can be retried', (
    tester,
  ) async {
    await pumpGuided(tester);
    await tapAndSettle(tester, 'guided-start');
    await tapAndSettle(tester, 'simulate-uncertain');

    _expectProgress(tester, 0, 4);
    expect(find.textContaining('no mistake was recorded'), findsOneWidget);
    final status = tester.widget<Container>(
      find.byKey(const ValueKey('guided-status')),
    );
    expect(status.decoration, isA<BoxDecoration>());
    expect(
      _spanForWord(tester, fullPassage.words.first).style?.color,
      Colors.transparent,
    );

    await tapAndSettle(tester, 'guided-retry');
    await tapAndSettle(tester, 'simulate-correct');
    _expectProgress(tester, 1, 4);
  });

  testWidgets('pause and resume preserve position and gate simulation', (
    tester,
  ) async {
    await pumpGuided(tester);
    await tapAndSettle(tester, 'guided-start');
    await tapAndSettle(tester, 'simulate-correct');
    await tapAndSettle(tester, 'guided-pause');

    expect(find.textContaining('Paused'), findsOneWidget);
    _expectProgress(tester, 1, 4);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('simulate-correct')))
          .onPressed,
      isNull,
    );

    await tapAndSettle(tester, 'guided-resume');
    await tapAndSettle(tester, 'simulate-correct');
    _expectProgress(tester, 2, 4);
  });

  testWidgets('reset restarts and stop prevents further progression', (
    tester,
  ) async {
    await pumpGuided(tester);
    await tapAndSettle(tester, 'guided-start');
    await tapAndSettle(tester, 'simulate-correct');
    await tapAndSettle(tester, 'guided-reset');
    _expectProgress(tester, 0, 4);
    expect(find.text('Ready when you are.'), findsOneWidget);
    expect(find.byKey(const ValueKey('guided-surah')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('guided-surah'))).dy,
      greaterThan(tester.getBottomLeft(find.byType(AppBar)).dy),
    );

    await tapAndSettle(tester, 'guided-start');
    await tapAndSettle(tester, 'guided-stop');
    expect(find.textContaining('Session stopped'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('simulate-correct')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('guided-start')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('completion disables progression and reset permits repetition', (
    tester,
  ) async {
    await pumpGuided(tester);
    await tapAndSettle(tester, 'guided-start');
    for (var index = 0; index < 4; index++) {
      await tapAndSettle(tester, 'simulate-correct');
    }

    _expectProgress(tester, 4, 4);
    expect(find.textContaining('Passage complete'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('simulate-correct')))
          .onPressed,
      isNull,
    );
    await tapAndSettle(tester, 'guided-reset');
    _expectProgress(tester, 0, 4);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('guided-start')))
          .onPressed,
      isNotNull,
    );
  });
}

void _expectProgress(WidgetTester tester, int current, int total) {
  final label = tester.widget<Text>(
    find.byKey(const ValueKey('guided-progress-label')),
  );
  expect(label.data, 'Words revealed: $current / $total');
}

TextSpan _spanForText(InlineSpan span, String text) {
  if (span is TextSpan) {
    if (span.text == text) return span;
    for (final child in span.children ?? const <InlineSpan>[]) {
      try {
        return _spanForText(child, text);
      } on StateError {
        continue;
      }
    }
  }
  throw StateError('Text span not found: $text');
}

Text _ayahText(WidgetTester tester, int ayahNumber) {
  return tester.widget<Text>(
    find.byKey(ValueKey('guided-passage-ayah-$ayahNumber')),
  );
}

TextSpan _spanForWord(WidgetTester tester, QuranWord word) {
  final passage = _ayahText(tester, word.ayahNumber);
  return _spanForText(passage.textSpan!, word.text);
}

class _MemoryQuranRepository implements QuranRepository {
  const _MemoryQuranRepository(this.passage);

  final QuranPassage passage;

  @override
  Future<QuranPassage> loadAlFatiha() async => passage;
}
