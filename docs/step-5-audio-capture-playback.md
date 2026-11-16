# Roadmap Step 5: Local audio capture and playback

## Scope implemented

- Guided Recitation offers a separately labeled audio mode; simulated
  recognition remains available and is still the only way to reveal words.
- Recording begins only after the user presses **Start recording** and grants
  microphone permission. The interface explains why permission is needed,
  distinguishes denied, permanently denied, and restricted access, and offers
  app settings for permanently denied access.
- The user can pause, resume, stop, replay, pause/resume playback, seek, and
  discard a take. Recording and playback are mutually exclusive.
- Step 5 originally kept one take in temporary storage. Step 8 supersedes that
  behavior with passage-scoped, app-private recording history: stopped takes
  remain on device until explicitly deleted. Unfinished takes are still
  temporary and are discarded when Guided Recitation is left. Nothing is
  uploaded.
- Leaving the foreground stops an active recording and retains the take for
  review. Playback is paused. The controller handles a background transition
  that occurs while recording is still starting.
- Recording does not call the recognition provider or advance the recitation
  session. The Quran fixture and displayed text remain unchanged.

## Package selection

The implementation uses versions locked in `apps/mobile/pubspec.lock`:

| Package | Purpose | Selection notes |
|---|---|---|
| [`record`](https://pub.dev/packages/record) 6.2.1 | Microphone capture | Compatible with this project's Dart/Flutter constraints. The newer 7.x line requires a newer SDK than the original project baseline. Android WAV output is supported by the modern recorder; the legacy recorder is disabled. |
| [`just_audio`](https://pub.dev/packages/just_audio) 0.10.6 | Local playback | Plays app-local files and provides playback state, completion, position, pause/resume, and seek. No separate playback package is needed. |
| [`permission_handler`](https://pub.dev/packages/permission_handler) 12.0.3 | Runtime permission and app settings | Used to request the microphone permission at the point of recording and guide recovery from permanent denial. Version 13.0.2 resolves `permission_handler_android` 14.1.1, whose Gradle build script is incompatible with this project's Android/Kotlin Gradle setup; 12.0.3 resolves Android plugin 13.0.1. |
| [`path_provider`](https://pub.dev/packages/path_provider) 2.1.6 | Local paths | Places in-progress takes in app cache and saved attempts in app-private support storage; no broad storage permission is required. |

The project is constrained to Dart `>=3.10.0` and Flutter `>=3.38.0` and was
validated with Flutter 3.41.9 / Dart 3.11.5. Plugin support for iOS and desktop
does not mean those app targets are implemented: this prototype enables capture
and playback only on Android. Web and Linux keep simulation available and
report audio capture as unsupported. There is no iOS app scaffold.

Package references:

- [`record` Android configuration](https://pub.dev/packages/record#android)
- [`just_audio` documentation](https://pub.dev/packages/just_audio)
- [`permission_handler` documentation](https://pub.dev/packages/permission_handler)
- [`path_provider` documentation](https://pub.dev/packages/path_provider)

## Recording format

The recorder requests WAV/PCM, mono, 16,000 Hz. This common uncompressed format
is a practical future speech-processing input and avoids lossy encoding; it is
not a claim that a particular recognition model accepts it optimally. Actual
sample-rate support can vary by device/OS and has not been measured on physical
hardware. The app uses the modern Android recorder because WAV is not supported
by the package's legacy Android recorder.

The recorder's state stream and errors are observed so unexpected stops and
microphone interruptions become visible. There is no background recording
service. Android declares only `RECORD_AUDIO` for this feature; it adds no
storage or internet permission for audio. In-progress takes stay in app cache;
Step 8 saved attempts stay in app-private support storage. Neither is uploaded.

## Verification

From `apps/mobile`:

```bash
flutter pub get
dart format --output=none --set-exit-if-changed lib test
dart analyze
flutter test
flutter build apk --debug
```

From the repository root:

```bash
python3 scripts/validate_foundation.py
git diff --check
```

Tests use fake recorder, permission, and playback services to exercise
permission denial, recording/playback state changes, lifecycle handling,
temporary-file deletion, and preservation of simulated recitation behavior.
They do not verify physical microphone input or speaker output.

Verification in the current environment:

- `dart format --output=none --set-exit-if-changed lib test`: passed.
- `dart analyze`: passed with no issues.
- `flutter test`: passed (43 tests).
- `python3 scripts/validate_foundation.py`: passed.
- `git diff --check`: passed.
- `flutter build web --release`: passed; the browser UI was launched and
  visually checked for selection, hidden-word state, simulated progression,
  and the unsupported-platform recording message.
- `flutter build apk --debug`: passed after reinstalling the malformed
  `28.2.13676358` NDK and selecting `permission_handler` 12.0.3. The APK is
  `apps/mobile/build/app/outputs/flutter-apk/app-debug.apk` (144 MB).

## Limitations and next step

- No Android device or emulator was available in the implementation
  environment, so microphone permission prompts, real capture, and audible
  playback have not been physically verified.
- A force-stop may leave an in-progress app-cache file until the operating
  system reclaims temporary storage; successfully saved attempts persist until
  explicitly deleted or app data is cleared.
- The 16 kHz sample rate is requested, not guaranteed across hardware.
- There is no Quran speech recognition, upload, Tajweed evaluation, or
  repetition-count setting.
- The app is the Android target only; web/Linux builds provide UI simulation,
  not microphone operation.

Step 6A's candidate research and proposed architecture are documented in
[Step 6 speech-recognition feasibility](step-6-speech-recognition-feasibility.md).
The next work is to obtain teacher approval and rights clearance for the
Al-Fatiha evaluation set, then measure candidate licensing, device support,
latency, confidence calibration, and false positives. No recording currently
influences word progression.
