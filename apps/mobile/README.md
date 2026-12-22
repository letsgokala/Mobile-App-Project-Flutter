# Mobile application

This Flutter prototype provides passage selection and the canonical Al-Fatiha
fixture. Guided Recitation opens in full-text recording mode on supported Android
builds. It records mono 16 kHz WAV locally, saves passage-scoped attempts, and
analyzes selected recordings with the local Quran ASR Small engine by default;
Whisper remains available in the separate evaluation screen. Speech recognition
runs after recording, and transcript comparison does not advance guided word
progression or assess pronunciation/Tajweed. The explicit developer simulator is
available only in debug builds.

Run from this directory:

```bash
flutter pub get
dart format --output=none --set-exit-if-changed lib test
dart analyze
flutter test
flutter run -d <android-device>
```

Microphone permission is requested only after the user chooses **Start
recording**. Stopped takes are copied from temporary storage into the app's
private recording history; each attempt can be replayed or explicitly deleted.
Unfinished takes are discarded when Guided Recitation is left. The first
analysis asks before downloading the pinned Quran ASR Small model (about 34.4
MiB); downloads are checksum-verified and inference runs locally. Recording is
unavailable on web and Linux. Release builds do not offer simulated
recognition.

See the
[Step 4 Guided Recitation UI](../../docs/step-4-guided-recitation-ui.md) and
[Step 5 audio capture and playback](../../docs/step-5-audio-capture-playback.md)
for behavior, test commands, package choices, and limitations. See
[Step 6 speech-recognition feasibility](../../docs/step-6-speech-recognition-feasibility.md),
[Step 11 Quran-specific recognition](../../docs/step-11-quran-specific-recognition-engine.md),
and [Step 12 real recitation and Mushaf experience](../../docs/step-12-real-recitation-and-mushaf-experience.md)
for provider behavior and remaining limitations. See
[Step 8 recording/session integration](../../docs/step-8-recording-session-integration.md)
for local attempt history and lifecycle behavior.
