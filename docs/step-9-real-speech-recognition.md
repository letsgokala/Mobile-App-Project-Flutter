# Step 9: Real speech-recognition prototype

## Status and boundaries

The app now has a genuine, on-device speech-recognition path for a selected,
saved Al-Fatiha recording. It is an experimental transcript-and-comparison
prototype, not a validated Quran-recitation judge.

- Audio capture and storage remain in the existing recording workflow.
- Analysis is user-triggered and accepts a selected local WAV only.
- Recognition does not reveal words, change Guided Recitation state, advance
  ayahs, score pronunciation, or assess Tajweed.
- The canonical Quran fixture is only read to build the comparison reference;
  neither recognition nor normalization changes that fixture.
- Existing simulated-recognition controls remain separate and labeled
  **DEMO / SIMULATION**.
- No recording is uploaded. No cloud ASR API is used.

## Model, runtime, license, and network behavior

The prototype uses multilingual OpenAI Whisper `base-q5_1` through
[`flutter_whisper_ggml` 0.1.0](https://pub.dev/packages/flutter_whisper_ggml),
which packages the MIT-licensed
[`whisper.cpp` v1.9.5](https://github.com/ggml-org/whisper.cpp) runtime.
The converted model is hosted at
[`ggerganov/whisper.cpp`](https://huggingface.co/ggerganov/whisper.cpp) under
MIT terms. The model's exact catalog entry is `ggml-base-q5_1.bin`:

- Download: <https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base-q5_1.bin>
- Size: 59,707,625 bytes (about 57 MiB)
- SHA-256: `422f1ae452ade6f30a004d7e5c6a43195e4433bc370bf23fac9cc591f01a8898`
- Model/runtime provenance is recorded in [source-manifest.yml](source-manifest.yml).

The package is beta; the app pins version `0.1.0` and currently requires Dart
3.10.7 or newer. Its Android native runtime supports API 24+ on ARM64 and
x86_64; the installed Flutter Gradle plugin defaults the app to Android API 24.
The package is MIT licensed, and the bundled whisper.cpp code retains its
upstream MIT notices.

On the first explicit **Analyze Recitation** action, the user is told that the
verified model file may be downloaded. The model is cached in app support
storage. The app's Android `INTERNET` permission is used to retrieve that
model only; the provider passes the local WAV path to whisper.cpp and contains
no audio-upload code. After the model is cached, transcription runs locally
without a network connection. Model weights are not bundled in the APK and
were not downloaded as part of implementation or tests.

This is general multilingual ASR, not Quran-specific or validated for Hafs
'an Asim. Its model license permits this prototype, but that does not establish
accuracy, religious suitability, or suitability for a production assessment
product.

## Recognition and comparison flow

```text
selected SessionRecording
  -> validate local WAV path/header
  -> obtain and load checksum-verified Whisper base-q5_1 model
  -> transcribe with Arabic selected and translation disabled
  -> retain raw model transcript and detected language
  -> normalize only for comparison
  -> align against read-only words from the selected Al-Fatiha passage
  -> display transcript and recognition-output differences
```

`OfflineWhisperSpeechRecognitionProvider` owns model setup and inference;
`RecitationAnalysisController` owns the explicit analysis state and failure
reporting; `ArabicTranscriptComparison` performs normalization and reuses the
model-independent word edit aligner. The widget accepts a provider interface,
so tests inject a fake provider without adding simulated output to the
application provider.

Comparison statuses mean only:

- **Matched:** words agree under the documented comparison normalization.
- **Different recognized word:** the aligned transcript token differs.
- **Missing from transcript:** a canonical word has no aligned token.
- **Extra in transcript:** a transcript token has no aligned canonical word.

The normalizer preserves the original transcript for display and changes only
the comparison tokens. It removes Arabic vowel marks U+064B–U+0652 and dagger
alif U+0670, tatweel U+0640, and common Arabic/Latin punctuation. Combining
hamza and maddah marks are retained. It maps alif wasla U+0671 to plain alif
U+0627 to accommodate the canonical fixture's Uthmani spelling against
ordinary ASR orthography. It does **not** collapse other hamza/alif forms,
yaa/alif maqsurah, or other letter differences. These are orthographic
comparison choices, not phonetic equivalence rules; they may still hide a
spelling difference and must not be interpreted as a pronunciation judgment.

The provider reports detected language but no confidence score. Whisper
exposes token probabilities, but they are not calibrated word-confidence
scores in this integration. The app therefore labels confidence unavailable and
does not convert low probabilities into “uncertain” pronunciation states.
The package can return segment timestamps, but this prototype does not present
them as word-level alignment. The displayed alignment is lexical edit
alignment only.

## Privacy and user flow

1. Select Al-Fatiha, record, and stop a take using the existing recording UI.
2. Select the saved take in its passage history.
3. Choose **Analyze Recitation** and review the first-use model download notice.
4. Wait for model preparation and local transcription, then review the raw
   Arabic transcript and word comparison.

The recording is read from local app storage. No audio leaves the device in
this implementation. An internet connection is needed only if the model has
not yet been cached; future analysis can run offline. The model cache remains
in app-private support storage until app data is cleared or the app is
uninstalled. Clearing app data also removes the recording history/audio as
described in Step 8.

## Limitations and risks

- Whisper can omit, substitute, normalize, repeat, or hallucinate words,
  especially for short or unfamiliar speech. A match does not prove that the
  user recited correctly, and a mismatch does not prove an error.
- No Quran/Hafs accuracy evaluation has been run. Simulated test output is
  strictly test-only and is not evidence of real recognition performance.
- There are no calibrated confidence values, pronunciation classifications,
  Tajweed findings, or word-level audio timestamps.
- The first model download is about 57 MiB; model loading, RAM usage, battery
  impact, thermal behavior, latency, and performance on real Android devices
  have not been measured.
- The Flutter package is beta and has a short public release history. Keep it
  pinned, review native dependency/license changes before upgrades, and treat
  runtime integration as a maintenance risk.
- Android's `INTERNET` permission is application-wide. The current feature
  uses the package's model-download path; a future network feature would need a
  separate privacy and security review.
- Physical-device microphone capture, model download, offline inference, and
  transcript quality have not been verified for this milestone.

The app remains a learning aid and should supplement, not replace, qualified
Quran teachers. Recognition results must not be presented as religious
guidance or authoritative recitation assessment.

## Verification and manual testing

Automated tests use a fake whisper backend and a fake application provider.
They verify input validation, Arabic normalization, lexical alignment, no-speech
and failure states, and that showing a transcript does not affect Guided
Recitation progress. These tests do not load Whisper weights or assert model
accuracy.

To try the real provider on a supported Android device:

1. Install and launch the debug APK or run the Flutter app.
2. Select Al-Fatiha, make and stop a recording, then select that saved attempt.
3. Press **Analyze Recitation**, approve model preparation, and allow the
   approximately 57 MiB model to download on first use.
4. Review the transcript and remember that all differences are ASR output
   comparisons, not pronunciation or Tajweed feedback.
5. After the model has been cached, disable network access and analyze another
   saved take to confirm offline operation.

The manual device steps above are not reported as completed until run on
physical Android hardware.

## Next stage

Step 10 adds a local WER evaluation screen and persistent run history for
selected saved recordings. It does not add accuracy claims or change the
recognition boundaries above. See
[Step 10 recognition evaluation](step-10-recognition-evaluation.md).

Next, verify model loading, real inference, first-use download, and offline
inference on representative Android devices. Then conduct a separately
consented, teacher-reviewed Al-Fatiha evaluation with speaker diversity,
annotated ground truth, false-positive analysis, and measured latency/RAM.
Do not connect this transcript prototype to progression or Tajweed feedback
without that evidence and a new scope review.
