# Roadmap Step 4: Guided Recitation UI

## Implemented

- Passage selection navigates to Guided Recitation with the selected ayah
  range.
- The passage is presented in ayah-sized Arabic RTL text blocks with ayah
  markers and responsive wrapping. On standard-height screens, progress and
  controls remain visible while the passage scrolls; on very short screens,
  the page scrolls to prevent overflow and keep controls reachable. It uses the
  platform Arabic font, not a licensed Mushaf page font or page-layout asset.
- Canonical words are tokenized using exact source-string spans. Hidden words
  remain layout-stable and are excluded from accessibility labels until
  revealed (except the expected word intentionally shown for correction).
- Correct simulated observations reveal exactly the next canonical word.
- Incorrect and low-confidence events retain position and offer a retry.
- Pause/resume, stop, reset, progress, and passage completion are connected to
  the existing state machine.
- The expected ayah is brought into view after recognition or retry events.
- Simulation controls are explicitly labeled development-only and do not use
  a microphone.

## Verification

From `apps/mobile`:

```bash
dart format --output=none --set-exit-if-changed lib test
dart analyze
flutter test
```

From the repository root:

```bash
python3 scripts/validate_foundation.py
git diff --check
```

## Limitations

- Only the verified Al-Fatiha fixture is available; selection is limited to
  its seven ayahs.
- The display is a reflowing Arabic passage, not a page-accurate Mushaf layout.
  Exact page geometry and typography await rights-cleared edition metadata.
- Recognition is deterministic simulation. It does not evaluate real speech,
  pronunciation, or Tajweed.
- Reset repeats the selected passage manually; no repetition-count settings
  or automatic looping are included.
