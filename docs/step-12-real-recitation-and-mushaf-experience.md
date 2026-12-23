# Step 12: Real recitation and Mushaf experience

## Status

This step corrects the normal Guided Recitation entry path and makes the
available local speech-recognition workflow explicit. It does not claim
live/incremental recognition, reliable word-level feedback, a complete Mushaf,
or Tajweed assessment.

The reading-data limitation documented here was addressed in the later
[complete Mushaf reader milestone](complete-mushaf-and-audio-experience.md).
Step 12 remains the recognition/recording milestone; its device and accuracy
limitations still apply.

## Why the app appeared simulated

The Guided Recitation screen initialized in `simulated` mode. Its first visible
controls offered fabricated correct/incorrect/uncertain events, while recording
and saved-recording analysis were behind a separate mode selector. The real
analysis path also defaulted to Whisper even though Quran ASR Small had been
added as a separate evaluation provider. As a result, opening the app naturally
led a learner to the simulator rather than the microphone/model path.

The underlying recording and recognition code was not wholly simulated:

- Android capture requests microphone permission and records a local WAV.
- Stopped takes are saved to passage-scoped local history and can be replayed.
- Quran ASR Small uses a pinned offline CTC model and preserves its actual
  transcript output; model/inference failures are reported rather than replaced
  with simulated transcripts.
- Whisper remains a separate local evaluation engine.

Automated provider tests inject inference results and fake model downloads.
Those tests establish wiring and error handling, not successful native model
inference or recognition accuracy.

## Changes in this step

- Guided Recitation now opens in full-text recording mode.
- Quran ASR Small is the default analysis provider. The first analysis asks
  before downloading its pinned model and vocabulary (36,081,942 bytes, about
  34.4 MiB). Files are cached on-device and checked against pinned sizes and
  SHA-256 digests before use.
- Saved audio is analyzed after recording; the screen communicates that this
  is passage-level transcript recognition, not live feedback.
- The ordinary screen no longer presents simulator controls. The explicitly
  named developer simulator is offered only in debug builds.
- Recording, playback, and transcript analysis do not advance guided session
  state. The ASR provider does not expose calibrated word confidence, so exact
  text alignment alone is not treated as sufficient evidence to mark a word
  correct or incorrect.
- The evaluation screen continues to support Quran ASR Small and Whisper as
  distinct engines.

## Model, audio, and privacy

The default provider is Quran ASR Small, revision
`89fa27a5f643fe6c565725f7869a7312337d9e3c`. The model card declares MIT; see
the [Step 11 report](step-11-quran-specific-recognition-engine.md) for the
model/runtime source references, training-data provenance caveats, hashes, and
license review. No model weights are bundled in the repository.

The Android recorder requests mono 16 kHz WAV. Quran ASR accepts PCM16 mono WAV
at 16 kHz, rejects malformed, empty, unsupported, too-short, or over-450-second
files, and converts samples to normalized floats for the offline recognizer.
Model downloads require internet on first use; transcription runs locally once
the model is available. Recordings remain in app-private storage unless the
learner deletes them. No recording is uploaded by these providers.

## Reading surface and canonical data

The attached screenshot was used only as a visual reference for a calm,
page-like RTL reading surface and verse-end markers. MueenApp does not use
Tarteel branding, screenshots, or proprietary assets.

At the time of this step, only the verified Al-Fatiha fixture was included.
The later reader milestone added the full Tanzil Uthmani catalog, verified 604
page boundaries, and the SIL OFL-licensed Amiri Quran font. The resulting
surface remains reflowable: exact printed line geometry is not bundled.

## Verification performed

- Focused guided-recitation widget tests: passed.
- `dart format --output=none --set-exit-if-changed lib test`: passed.
- `dart analyze`: passed.
- `flutter analyze`: passed.
- `flutter test`: passed, 115 tests.
- `flutter build apk --debug`: passed.
- Initial `adb devices -l` and `flutter devices` detected the Samsung Galaxy
  A17 (`RRGL503WM7N`, Android 17 / API 37). The device was no longer visible to
  ADB after the APK build and before installation. `flutter run -d
  RRGL503WM7N --no-resident` then failed with “No supported devices found”; a
  second device check confirmed it was offline. Therefore the APK was not
  installed/launched and no actual
  microphone recording, model download, or native inference was tested.

No latency, memory, real-time-factor, WER, or CER result was measured on a
learner recording. Fake-provider tests are not model-inference evidence.

## Remaining work

1. Reconnect the phone; install and launch the debug app.
2. Record a consented recitation, confirm the model download, and verify
   native inference output, model initialization errors, and offline reuse.
3. Test microphone permission, interrupted downloads, playback/history, and
   repeated analysis on the device.
4. If word progression is to consume ASR, add a validated evidence policy with
   calibrated word alignment/confidence and abstention. Do not treat lexical
   transcript matches as pronunciation or Tajweed judgments.
5. Test the complete catalog and font shaping on physical devices; obtain
   separate permission if exact King Fahd page images or line geometry are
   required.
6. Keep TajweedFormer and all Tajweed scores out of production until licensing,
   privacy, calibration, and teacher-reviewed validation are resolved.
