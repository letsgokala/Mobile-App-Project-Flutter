# Complete Mushaf reader and audio status

## Delivered

The mobile app now bundles an offline Quran catalog containing:

- all 114 Surahs and 6,236 canonical Uthmani ayahs;
- 30 Juz start references;
- the 604 Madinah page boundaries from Tanzil metadata;
- Arabic/English Surah names and revelation metadata.

Readers can swipe or use previous/next controls, jump to a page, Surah, or
Juz, and see an ayah's Surah/Ayah reference. Each ayah has a microphone action
that opens the existing Guided Recitation flow for that single ayah. Saved
learner recordings continue to use the app-private local recording history.

## Sources and integrity

The catalog generator, `scripts/build_quran_catalog.py`, fetches the pinned
Tanzil Uthmani 1.1 text and official Tanzil metadata 1.0 exports and verifies
their SHA-256 checksums before processing. It preserves each downloaded ayah
string unchanged, assigns page/Juz references from the official boundary
records, and writes the bundled JSON catalog. The catalog retains source URLs,
checksums, version details, copyright notices, and license details.

The existing Al-Fatiha fixture remains unchanged. Automated validation
confirms its ayah strings match the complete catalog and checks the 114/6,236/
30/604 counts, contiguous canonical references, page population, and valid
Juz references. Source licenses and artifact checksums are recorded in
[`source-manifest.yml`](source-manifest.yml).

The reader bundles Amiri Quran from Google Fonts under SIL OFL 1.1 and includes
the complete font license. Tanzil text and metadata attribution are available
from the reader's source menu and the bundled copyright notice.

## Layout limitation

The 604 page divisions are the official Tanzil Madinah page boundaries, but
the source does not provide King Fahd line geometry or page images. The app
renders each page's canonical ayahs with Amiri Quran and reflows them to the
screen. It does not claim pixel-accurate or line-by-line printed Mushaf
pagination. Exact page artwork or line layout would require a separately
licensed source and another validation pass.

## Dr. Ayman Suwayd audio

The MP3Quran API catalog identifies Ayman Rushdi Swaid's `r1` recitation,
lists all 114 Surahs, and exposes full-surah audio URLs and ayah timings. API
availability alone does not establish permission to embed, cache, or
redistribute the recordings.
The inspected media also carried `www.islamway.net@2020` copyright metadata,
and no explicit app-use grant was established.

Accordingly, this milestone does not bundle, download, cache, or stream that
audio. The reader's audio-status menu explains the blocker and links to the API
documentation. Integrating reciter playback requires written authorization
covering this app's in-app streaming/use, or a different source with a clear
compatible license. No reciter has been silently substituted.

## Validation

From the repository root:

```bash
python3 scripts/validate_foundation.py
cd apps/mobile
flutter test test/quran_repository_test.dart test/quran_reader_screen_test.dart
```

The automated checks validate catalog integrity and reader navigation. A
physical-device pass is still needed for RTL shaping, Amiri Quran glyph
coverage, the page layout on different screen sizes, microphone permission,
and local recording playback/history.
