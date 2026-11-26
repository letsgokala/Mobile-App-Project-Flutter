# Quran Recitation and Tajweed Assessment

This repository is being built incrementally. Steps 1–4 established the
foundation, Flutter passage selection, a replaceable recognition-provider
boundary, and Guided Recitation with simulated recognition. Step 5 adds
explicitly controlled, local microphone recording and playback. Step 9 adds an
experimental on-device Whisper transcript prototype for selected Al-Fatiha
recordings. Recognition does not drive word progression and is not a
pronunciation or Tajweed assessment.

## Repository layout

```text
apps/mobile/       Flutter application boundary (Step 2)
apps/api/          API boundary (later milestone)
services/ai/       Recognition and assessment boundary (later milestone)
packages/shared/   Cross-layer contracts (later milestone)
data/fixtures/     Small, reviewable source fixtures
docs/              Architecture, provenance, and milestone documentation
prisma/            Proposed persistence schema
```

## Current milestone

Completed milestones:

- repository and source/licensing foundation;
- Flutter passage selection and immutable Al-Fatiha fixture;
- replaceable recognition boundary and deterministic session state machine;
- Guided Recitation with hidden-word simulation;
- local audio capture and playback on Android.
- Step 6A speech-recognition feasibility research and architecture proposal;
  no recognition model or API is integrated.
- Step 7 model-independent evaluation tooling with deterministic simulated
  outputs; no real audio or recognition model is used.
- Step 8 passage-scoped local recording attempts with replay and deletion;
  audio remains disconnected from recognition and progression.
- Step 9 local Whisper-based Arabic transcription and word comparison for
  selected Al-Fatiha recordings; model output is experimental, unvalidated, and
  does not control progression or assess pronunciation/Tajweed.

See [Step 1 foundation](docs/step-1-foundation.md),
[Step 2 mobile foundation](docs/step-2-mobile-foundation.md),
[Step 3 provider boundary](docs/step-3-provider-boundary.md),
[Step 4 Guided Recitation UI](docs/step-4-guided-recitation-ui.md),
[Step 5 audio capture and playback](docs/step-5-audio-capture-playback.md),
[Step 6 speech-recognition feasibility](docs/step-6-speech-recognition-feasibility.md),
[Step 7 recognition evaluation](docs/step-7-recognition-evaluation-prototype.md),
[Step 8 recording/session integration](docs/step-8-recording-session-integration.md),
[Step 9 real speech-recognition prototype](docs/step-9-real-speech-recognition.md),
and [technical foundation](docs/technical-foundation.md).

## Verification

From the repository root:

```bash
python3 scripts/validate_foundation.py
```

The command validates the fixture shape, seven Al-Fatiha ayahs, source
metadata, and the Prisma schema file. The experimental Step 9 transcript
prototype is not accuracy-validated and does not provide Tajweed assessment.

For mobile verification and platform limitations, see
[Step 5 audio capture and playback](docs/step-5-audio-capture-playback.md).
Step 7 adds a simulated-only evaluation harness; candidate permissions remain
unresolved, no real model has been evaluated, and recordings still do not drive
recitation progression. Step 8 adds on-device recording history. Step 9 adds
local Whisper transcription for selected Al-Fatiha recordings only; its output
is experimental recognition text, not correctness or Tajweed feedback.
