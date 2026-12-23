# Quran Recitation and Tajweed Assessment

This repository is being built incrementally. Steps 1–4 established the
foundation, Flutter passage selection, a replaceable recognition-provider
boundary, and Guided Recitation. Step 5 adds local microphone recording and
playback; Steps 9–11 add local Whisper and Quran ASR Small transcript
evaluation. The learner screen now defaults to full-text recording and
Quran-ASR analysis, while the simulator is debug-only. Batch transcript
comparison still does not drive word progression or assess pronunciation or
Tajweed.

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
  later steps implement local transcript recognition.
- Step 7 model-independent evaluation tooling with deterministic simulated
  outputs; no real audio or recognition model is used.
- Step 8 passage-scoped local recording attempts with replay and deletion;
  recording remains disconnected from recitation progression.
- Step 9 local Whisper-based Arabic transcription and word comparison for
  selected Al-Fatiha recordings; model output is experimental, unvalidated, and
  does not control progression or assess pronunciation/Tajweed.
- Step 10 local evaluation of selected recordings with WER, edit counts,
  conservative Arabic normalization, self-reported recording conditions, and
  persistent evaluation history. No real-world accuracy measurements have
  been collected.
- Step 11 adds Quran ASR Small through sherpa-onnx alongside Whisper, with a
  checksum-verified local model cache, CER, and engine provenance. Step 12
  makes it the default Guided Recitation analysis provider and removes
  simulation from release builds. Model inference on a learner recording and
  physical-device behavior remain unverified; no MueenApp accuracy claim is
  available.
- The complete offline Quran reader now includes all 114 Surahs, 6,236 ayahs,
  30 Juz, and 604 Tanzil Madinah page boundaries. Each ayah opens the existing
  local recording workflow. Dr. Ayman Suwayd's hosted audio is not bundled or
  streamed until its in-app usage rights are documented.

See [Step 1 foundation](docs/step-1-foundation.md),
[Step 2 mobile foundation](docs/step-2-mobile-foundation.md),
[Step 3 provider boundary](docs/step-3-provider-boundary.md),
[Step 4 Guided Recitation UI](docs/step-4-guided-recitation-ui.md),
[Step 5 audio capture and playback](docs/step-5-audio-capture-playback.md),
[Step 6 speech-recognition feasibility](docs/step-6-speech-recognition-feasibility.md),
[Step 7 recognition evaluation](docs/step-7-recognition-evaluation-prototype.md),
[Step 8 recording/session integration](docs/step-8-recording-session-integration.md),
[Step 9 real speech-recognition prototype](docs/step-9-real-speech-recognition.md),
[Step 10 recognition evaluation](docs/step-10-recognition-evaluation.md),
[Step 11 Quran-specific recognition engine](docs/step-11-quran-specific-recognition-engine.md),
[Step 12 real recitation and Mushaf experience](docs/step-12-real-recitation-and-mushaf-experience.md),
[complete Mushaf and audio experience](docs/complete-mushaf-and-audio-experience.md),
and [technical foundation](docs/technical-foundation.md).

## Verification

From the repository root:

```bash
python3 scripts/validate_foundation.py
```

The command validates the Al-Fatiha fixture, full Quran catalog counts and
boundaries, Tanzil checksums/attribution, and the Prisma schema file. The
experimental transcript prototypes are not accuracy-validated and do not
provide Tajweed assessment.

For mobile verification and platform limitations, see
[Step 5 audio capture and playback](docs/step-5-audio-capture-playback.md).
Step 7 adds a simulated-only evaluation harness; candidate permissions remain
unresolved, no real model has been evaluated, and recordings still do not drive
recitation progression. Step 8 adds on-device recording history. Step 9 adds
local Whisper transcription for selected Al-Fatiha recordings only; Step 10
adds an evaluation history and WER comparison. Step 11 adds Quran ASR Small
through sherpa-onnx and CER evaluation. These outputs are experimental
recognition text, not correctness, pronunciation, or Tajweed feedback. The
Galaxy A17 was visible during initial device discovery but no longer visible
after the APK build and before installation, so no device launch or recognition
verification is claimed.
