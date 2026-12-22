# Step 11: Quran-specific recognition engine and evaluation

## Status

Step 11 adds Quran ASR Small as an additional on-device word-recognition
provider in the Al-Fatiha evaluation workflow. Step 12 makes it the default
provider for Guided Recitation's saved-recording analysis. Whisper remains
available as the general-Arabic baseline. Model weights are not bundled in
Git and are only fetched after the user confirms the first-use download notice.

The implementation has not been tested with a real learner recording or
successfully run on a physical Android device. A Galaxy A17 was detected during
Step 12 work but disconnected before installation. There are no MueenApp
accuracy, latency, memory, or real-time-factor measurements.
Publisher-reported benchmark results below are not MueenApp measurements.

## Existing capabilities

Before Step 11 the app already had:

- immutable, versioned Al-Fatiha text and passage models;
- a separate DEMO / SIMULATION Guided Recitation path;
- local mono 16 kHz WAV recording, playback, and passage-scoped history;
- local Whisper `base-q5_1` transcription for selected recordings;
- Step 10 WER, lexical alignment, recording conditions, and evaluation history.

Step 10 tests used fake recognizers; no actual learner recording had been
evaluated.

## Candidate decision

| Candidate | Recognition | Published size/results | Mobile and license | MueenApp status and limits |
|---|---|---|---|---|
| Whisper Base Q5_1 | General multilingual word transcript | 59,707,625-byte model; no MueenApp result | Existing Flutter adapter; MIT model/runtime | Kept as baseline. No physical-device or real-recording evaluation yet. |
| Quran ASR Small | Quran-specific Arabic text output from offline CTC; no dedicated Tajweed acoustic judgment | 33M parameters; 36,081,762-byte INT8 ONNX plus 180-byte vocabulary. Its model card reports 4.49% WER / 2.17% CER on a 600-clip benchmark and 10.45% WER / 2.84% CER on the phone subset. | Model card declares MIT. `sherpa_onnx` Flutter 2.0.4 declares Apache-2.0; its Android plugin variants declare minSdk 21. | Implemented as a selectable local evaluation provider. Published measurements are not independently verified. Output may be wrong and is never replaced with canonical text. |
| TajweedFormer V4 | Quran-specific streaming phoneme/acoustic outputs, not the same contract as word ASR | Publisher reports 1.23% PER; PER is not WER and is not a MueenApp result. | NPL-1.3 has product/output/retention/access conditions. The researched Flutter SDK version requires Flutter 3.44+ and Android API 26+. | Not integrated: project-owner license decision, official access/keys, product monetization compatibility, and SDK privacy review remain unresolved. No key was obtained. |
| Quran-Lab ASR benchmark | Research benchmark spanning studio, held-out professional-reciter, and phone recordings | 600 clips, 200 in each group | Gated access and separate terms | No audio was accessed, copied, or committed. Permission review is required before any use. |

Primary references:

- [Quran ASR Small model card](https://huggingface.co/Abdou/quran-asr-small)
- [Pinned Quran ASR Small revision](https://huggingface.co/Abdou/quran-asr-small/tree/89fa27a5f643fe6c565725f7869a7312337d9e3c)
- [sherpa-onnx Flutter package](https://pub.dev/packages/sherpa_onnx)
- [sherpa-onnx API 2.0.4](https://pub.dev/documentation/sherpa_onnx/2.0.4/)
- [sherpa-onnx source and examples](https://github.com/k2-fsa/sherpa-onnx)
- [Quran-Lab benchmark dataset and terms](https://huggingface.co/datasets/Quran-Lab/quranic-asr-benchmark)
- [TajweedFormer models](https://quranlab.ai/models)
- [TajweedFormer Flutter quick start](https://sdk.quranlab.ai/docs/quickstart/flutter)
- [TajweedFormer feedback documentation](https://sdk.quranlab.ai/docs/feedback)
- [TajweedFormer NPL-1.3 license](https://sdk.quranlab.ai/licence)
- [Official TajweedFormer Flutter SDK source](https://github.com/Quran-Lab/tajweedformer-flutter)

The Quran ASR model card identifies `tarteel-ai/tlog` and
`IqraEval/Iqra_train` as training data and notes tlog's CC-BY-4.0 terms.
Training-data rights remain separate from the model's MIT declaration.
IqraEval provenance/terms and redistribution rights need independent review.
The model license does not grant access to restricted benchmark audio.

### TajweedFormer license compatibility

NPL-1.3 is not accepted on behalf of the project owner. Its terms include
non-commercial model-powered use and restrictions concerning hosted/batch
processing, model outputs and retention, output-based model development or
comparison, protected weights, revocation, and deletion. The SDK's access,
network, telemetry, and privacy behavior also requires review. MueenApp's
monetization plans and owner acceptance are unknown; therefore compatibility
is unresolved and TajweedFormer is not used.

The provider's calibration notes also mark gemination off and qalqalah
experimental; ghunna and tafkheem lack validated thresholds in that release;
madd lazim has few calibration sites and madd muttasil is weaker. Phone
recordings and younger voices are weaker cases. No acoustic signal is
converted into a Tajweed judgment.

## Architecture and data flow

```text
local passage-scoped SessionRecording (WAV)
  -> user-selected SpeechRecognitionProvider
     -> Whisper baseline OR Quran ASR Small
  -> raw output + engine/version + timing
  -> conservative Arabic comparison
  -> WER, CER, and word-level edit alignment
  -> app-private evaluation history and RTL results screen
```

`SpeechRecognitionProvider` remains the word-transcript boundary.
`RecitationEvaluationService` coordinates comparison and history.
`QuranAsrSmallSpeechRecognitionProvider` runs the new engine;
`QuranAsrWavDecoder` validates and converts supported audio; and
`FileQuranAsrModelStore` manages model files. Guided Recitation progression
does not consume recognition output. Whisper remains a separate provider. A
future phoneme recognizer needs its own contract and must not be forced into
the transcript abstraction.

Quran ASR Small is pinned to revision
`89fa27a5f643fe6c565725f7869a7312337d9e3c`. Model and vocabulary files are
cached in app-private support storage. The UI explains the first-use download
and requires confirmation. Downloads use HTTPS, use a temporary `.part` file
and resume when supported, and are promoted to the cache only after exact
size and SHA-256 validation:

- `model.int8.onnx`: 36,081,762 bytes,
  SHA-256 `88f9df290d57b8890275d79187b77515aeeb12626a42bc76cbd0f8bfcaff00f0`
- `tokens.txt`: 180 bytes,
  SHA-256 `75b53814499cee84a07c7b7a318524d30bcaf84273c0f8b28a04176023e8c74f`

The ONNX weights and gated benchmark audio were not downloaded during
development. After the model is cached, inference is local; learner audio is
not uploaded. Network is needed only for first-time model files or a failed
download.

The existing recorder creates mono 16 kHz WAV. The Quran ASR provider accepts
PCM16 mono WAV at exactly 16 kHz, rejects unsupported/short/empty inputs, and
caps an input at 450 seconds. PCM samples are normalized into `[-1, 1]`.
Inference runs in a worker isolate; sherpa bindings are initialized in that
isolate, and native stream/recognizer resources are freed. The exact 2.0.4
Dart API was checked against the pinned package source. Android plugin
metadata includes arm64-v8a, armeabi-v7a, x86, and x86_64 variants and declares
minSdk 21; APK packaging and device behavior still require verification.

## Metrics and Arabic handling

Word Error Rate:

`WER = (substitutions + deletions + insertions) / reference word count`

Character Error Rate is computed separately with edit distance over Unicode
code points after comparison normalization; whitespace is excluded. CER is
not phoneme error rate. An empty reference yields undefined WER/CER; an empty
transcript against a non-empty reference yields deletions and rate 1.0.

For comparison only, the existing conservative Quran transcript policy
removes U+064B–U+0652 and U+0670, removes tatweel U+0640, and maps alif wasla
U+0671 to plain alif U+0627. Supported punctuation is tokenized as a
separator. Other letter distinctions remain significant. Raw canonical text
and raw engine output/tokens are preserved; neither is rewritten to force a
match. Normalization is an orthographic comparison choice, not a pronunciation
or Tajweed equivalence rule.

Evaluation records retain raw CTC text/tokens and token timestamps, engine ID,
name and version, model preparation time, and inference duration. Quran ASR
does not provide calibrated transcript confidence; confidence remains
unavailable. The screen presents engine provenance, transcript, alignment,
WER/CER, edit counts, processing duration, and real-time factor. No metric is
a pronunciation judgment.

Evaluation-history schema version 2 stores provenance and CER metadata.
Existing version-1 histories remain readable with `unknown` engine metadata
and no CER values.

## Verification and limitations

Automated tests use local fake assets and injected inference, not model
weights or network access. They cover model cache validation/retry, WAV
validation/conversion, provider progress/errors/cancellation, Arabic CER, and
engine selection/provenance. Passing fake-provider tests are not model
inference or accuracy evidence.

Current remaining limitations:

- No real recording has been analyzed. Real inference, model/runtime behavior,
  resource use, and latency are unverified.
- No successful physical Android app launch or inference test has been
  completed; the device disconnected before installation.
- No MueenApp WER/CER or cross-engine accuracy comparison exists.
- Benchmark results and training-data claims have not been independently
  reproduced; restricted benchmark audio remains untouched.
- The comparison is lexical; it is not phoneme alignment, pronunciation
  evaluation, or Tajweed assessment.
- First-use model download requires network and sufficient storage. Inference
  is local after successful caching.
- TajweedFormer remains blocked on owner license/access decisions and SDK
  privacy review.

After the device is reconnected, the next stage is supervised physical-device
testing with consented recordings, followed by a legally cleared,
speaker-diverse and human-verified Al-Fatiha evaluation set. Record actual
metrics per engine and recording condition. Do not claim model quality from
synthetic tests or one recording. Keep ASR disconnected from progression and
Tajweed feedback.
