# Roadmap Step 2: Mobile foundation

## Scope completed

This milestone adds the first Flutter application slice:

- Flutter package metadata and Material app entry point;
- canonical Al-Fatiha fixture bundled as an unchanged app asset;
- typed Quran, ayah, and passage-selection models;
- asset repository with fixture-shape validation;
- Surah Al-Fatiha passage selection by inclusive start/end ayah;
- Arabic RTL passage rendering;
- focused model tests for valid and invalid ranges.

## Explicitly deferred

- Mushaf page geometry and page-layout metadata;
- hidden words and simulated word revelation;
- audio recording;
- speech or phoneme recognition;
- stop-on-mistake behavior;
- Tajweed rules and assessment;
- backend persistence and authentication.

## Verification

The source fixture and bundled asset are byte-for-byte identical:

```bash
cmp -s data/fixtures/quran/al-fatiha.json \
  apps/mobile/assets/quran/al-fatiha.json
```

Format the Dart code:

```bash
dart format apps/mobile/lib apps/mobile/test
```

When the Flutter SDK is responsive and dependencies are available, run:

```bash
cd apps/mobile
flutter pub get
flutter test
flutter run
```

In this environment, the installed Snap Flutter command timed out while
waiting for its startup lock, so `flutter pub get` and `flutter test` could not
be completed. Dart formatting completed successfully; the fixture comparison
and source-level implementation are independently verified.
