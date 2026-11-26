# Mobile application

This Flutter prototype provides passage selection, canonical Al-Fatiha loading,
progressive hidden-word revelation, and simulated correct/incorrect/uncertain
recognition. The Android app also supports explicitly started, passage-scoped local
recording history and playback. Saved takes remain on device until deleted. A
recording never advances the recitation session; real speech recognition and
Tajweed assessment are not implemented.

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
Unfinished takes are discarded when Guided Recitation is left. Recording is
unavailable on web and Linux; simulation remains available there.

See the
[Step 4 Guided Recitation UI](../../docs/step-4-guided-recitation-ui.md) and
[Step 5 audio capture and playback](../../docs/step-5-audio-capture-playback.md)
for behavior, test commands, package choices, and limitations. Step 6
[speech-recognition feasibility](../../docs/step-6-speech-recognition-feasibility.md)
is research only; no recognition provider is integrated. See
[Step 8 recording/session integration](../../docs/step-8-recording-session-integration.md)
for local attempt history and lifecycle behavior.
