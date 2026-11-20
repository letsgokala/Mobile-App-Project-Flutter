# Step 6A: Speech-recognition feasibility for MueenApp

**Research snapshot:** 27 November 2026
**Status at the time of this research:** Research and architecture proposal
only; no recognition model, weight, API, or audio-upload path had been added.
Step 9 later implemented a separate, general-ASR Al-Fatiha prototype using
permissively licensed local Whisper inference. That prototype does not replace
the Quran-specific feasibility recommendation or claim Quran-recitation
accuracy; see [Step 9](step-9-real-speech-recognition.md).

## Executive recommendation

Proceed with a small, controlled Al-Fatiha feasibility evaluation; do **not**
connect recognition to learner progression or ship automated correction yet.

The strongest technical candidate to evaluate first is Quran-Lab's
[TajweedFormer V4](https://huggingface.co/Quran-Lab/tajweedformer-v4). Its
published description matches this problem unusually well: streaming
Hafs-specific phoneme output, per-unit timing and confidence, no language
model, on-device inference, and a reported first model download of about
57 MB. Those are vendor-published capabilities and results, not independent
validation by MueenApp. Its NPL-1.3 license prohibits charging for a feature
it powers, prohibits training other models on its outputs, and requires use
through its SDK. The current Flutter SDK requires Flutter 3.44+ and Android
API 26+, while the installed/project-tested Flutter SDK is 3.41.9. Its SDK
also performs always-on anonymous usage/error reporting and requires an
initial model download. These are material product, privacy, and platform
constraints, not minor integration details.
The model card reports 1.23% PER in its default-context calibration read,
while its linked leaderboard reports 1.27% overall at a different context
and scorer; those publisher-reported figures are not directly comparable or
independently reproduced. Low PER does not imply high error-detection recall.
The model publisher reports catching 46% of held-out learner consonant errors,
32% of corrected vowel-error words, and 19% of corrected length-error words
at its chosen thresholds. It also reports class-specific false flags: for
example 2.1% of correct control letters in one consonant test, 9% of other
words in a vowel test, and 6% of other words in a length test; the denominators
differ and are not one comparable overall rate. Gemination is marked off,
qalqalah experimental, and one madd class has a reported 10% false-flag rate.
These results reinforce that even the most promising candidate is a research
input, not a reliable all-purpose correction engine.
NPL-1.3 is also revocable and requires deletion of the Work and its Outputs
within 14 days after rights end. It restricts bulk output retention and
requires written approval for hosted use. In particular, a model MueenApp
develops or controls and evaluates, benchmarks, ranks, or compares using V4
or its outputs becomes a derivative that must be made freely available under
NPL-1.3; do not use V4 outputs to evaluate a MueenApp-controlled model without
written permission and a product/legal decision.

In parallel, use the published [Quran Muaalem](https://github.com/obadx/quran-muaalem)
work as a research comparison, not as the first mobile integration. Its
2026-revised preprint reports a Quran phonetic-script, multi-level CTC
approach and a small real-error benchmark. However, the published model has
about 660M parameters, the project states a 1.5 GB GPU-memory requirement,
and its QML-1.0 license adds product conditions. Its model card and dataset
metadata are incomplete, and no supported Flutter/Android inference SDK was
verified.

Also run Whisper and a general Arabic model as baselines, plus a forced
aligner only when supplied a transcript. They answer different questions:
general ASR measures transcription, and forced alignment measures timing for
a supplied transcript; neither alone determines that a learner recited
correctly. If the licensing and privacy constraints of V4 are incompatible
with MueenApp's intended product, do not adopt it and do not infer that the
next-best general ASR is an equivalent substitute. Continue the research
track or build a separately licensed, independently evaluated Quran-specific
provider.

## What “recognition” must mean here

This project has at least three distinct inference tasks:

1. **Lexical recognition:** which words or phonetic units were spoken?
2. **Alignment:** where in the audio did candidate units occur?
3. **Pronunciation assessment:** was the sound a valid realization of the
   expected Hafs unit, including context-sensitive rules?

Ordinary Arabic ASR is trained to recover likely words, not to preserve every
phonetic deviation. A language model or Quran-text bias can turn a learner's
mistake into the expected verse. That may improve transcript WER while
concealing precisely the error this app hopes to detect. Conversely, an
unmatched hypothesis can result from a valid pause/stop, accent, microphone,
noise, alignment failure, or orthographic convention rather than a definite
recitation mistake.

Therefore:

- Never use a generated transcript as the canonical Quran text.
- Preserve the model's raw output and scores separately from canonical data.
- Compare raw observations with an immutable, versioned expected phonetic
  representation and explicitly represent insertion, deletion, substitution,
  and uncertainty.
- Do not advance the session on a low-confidence or ambiguous result.
- Do not call ordinary ASR mismatch “Tajweed error.”
- Do not present automated output as a religious ruling or replacement for a
  qualified Quran teacher.

## Candidate comparison

| Candidate | Quran/Hafs fit and outputs | Timing and error detection | Offline / Android / size and compute | License, data, privacy, cost | Feasibility assessment |
|---|---|---|---|---|---|
| **TajweedFormer V4 (Quran-Lab)** | Quran-specific, Hafs 'an Asim. The model card describes a 38-token phonetic alphabet, streaming unit output, and separate acoustic heads. It does not emit a normal word transcript as its primary output. | Reports per-token timing/confidence; word spans would need to be mapped to the app's stable canonical word IDs. No LM is intended to avoid text-prior “correction.” On held-out learner sets, the publisher reports catching 46% of consonant errors, 32% of teacher-corrected vowel-error words, and 19% of teacher-corrected length-error words. It reports different false-flag rates by class/denominator (including 2.1% of correct control letters, 9% of other words in a vowel test, 6% of other words in a length test, and 10% for one madd class); these are not one comparable rate. Gemination is off; qalqalah is experimental. | Vendor reports 65M parameters and an initial download of about 56 MB. Inference is on device after download. Flutter SDK 4.0.4 (published 24 Nov 2026) requires Flutter 3.44+, Android API 26+. MueenApp currently uses Flutter 3.41.9. Hardware, RAM, thermal and latency must still be measured on target phones. | NPL-1.3: no charge for the model, access, or a feature it powers; use only through Quran Lab SDK; no model training from outputs; restrictions on evaluating MueenApp-controlled models using V4 outputs; hosted use requires written approval; license is revocable and outputs must be deleted if rights end. SDK package metadata reports an unknown license, so review its own source/package terms too. It sends anonymous usage/error reports; audio sharing is separately consented. | **Best technical evaluation candidate, conditional.** New release; results are self-reported. Strong fit, but current Flutter, privacy and license constraints may make adoption a no-go. |
| **Quran Muaalem v3.2** | Quran-specific, reference-aware phoneme model using a Quran Phonetic Script and multi-level CTC. The authors' paper reports 848 h / 286k utterances in its pipeline and an error benchmark. | Model API returns phoneme probabilities/IDs and phonetic attributes against a supplied reference. Paper reports PER 0.21% on its test set, 1.94% on qdat_bench, and 75.8% Tajweed F1; qdat_bench is reported as 159 samples. These are author-reported results, not a MueenApp replication. Word-level timestamp support was not verified in the public API/schema reviewed. | About 0.6B parameters (Hugging Face model page); project README says 660M and 1.5 GB GPU memory. 16 kHz expected. Python/PyTorch workflow was verified; no maintained Android/Flutter inference library was found. Quantized derivatives exist on Hugging Face, but mobile latency/accuracy is unknown. | QML-1.0 is a custom license with mandatory AI notice and additional access, advertising, and Sharia-related conditions; do not treat it as plain Apache. The model card has missing training/evaluation/license fields; annotated dataset card did not expose a clear license. Paper CC-BY applies to the paper, not automatically its audio/model/data. | **Valuable research comparator, not first app integration.** Reproduce the paper's protocol, inspect the exact artifact/dataset terms, and test inference cost before considering deployment. |
| **Quran-Lab Zipformer Quran 3.2 (previous generation)** | Hafs-specific streaming phoneme ASR, 65.5M parameters, 251 symbols, no LM; model is explicitly marked superseded in the vendor's current catalog. | Outputs phonemes; not a normal transcript. Vendor reports 4.13% PER across its 600-clip benchmark, but lists a failure mode where the system often outputs the prescribed rule rather than the learner's deviation (e.g. ikhfa), and weaker child results. | INT8 ONNX / sherpa-onnx runtime; vendor lists 63 MB iOS package and offline operation. Android is technically plausible through sherpa-onnx, but the vendor no longer serves it through current SDK. | NPL-1.3 and gated artifact access; benchmark access is restricted to research/evaluation with upstream rights conditions. | **Do not start a new integration on this superseded release.** It is useful historical evidence about how a phoneme model can still canonicalize errors. |
| **Quran-Lab MFA Quran Hafs** | Quran/Hafs-specific forced aligner with contextual phone dictionary; accepts known Uthmani ayah text and audio. | Produces phone boundaries (grouping phones yields words). It is **not ASR** and cannot establish that the supplied words were spoken. The publisher reports median phone-boundary error of 10–20 ms on a specific landmark set and documents poorer mujawwad coverage. | Montreal Forced Aligner/Kaldi research tooling, not a Flutter/Android real-time SDK. Public model page specifies 16 kHz mono. CPU/RAM/runtime on a phone not established. | Model page states Apache-2.0 and direct download. Audio and Quran text rights remain separate. | **Strong offline alignment baseline for known transcripts**, especially in an offline evaluation pipeline. Test it on MueenApp recordings; do not use successful alignment as proof of correctness. |
| **QuranMB / Iqra'Eval** | Interspeech 2025 work introduces a Quranic-recitation pronunciation benchmark and specialized phoneme set for Arabic. It is evaluation data/protocol, not an ASR engine. | Supports controlled error-detection experiments. The paper's task is MSA reading of Quran text without Tajweed rules, with intentionally modified speech; its baselines report F1 at or below 30%. This does not establish authentic Hafs learner performance. | Research datasets/models; not an on-device dependency. | Access and license terms are dataset/version-specific. The paper is CC-BY 4.0; that does not license the underlying recordings. The v1 Hub page is access controlled; review terms and upstream rights before use. | **Use as a reference protocol and possible supplemental benchmark only.** Build a separate, teacher-reviewed Al-Fatiha set with documented rights. |
| **Tarteel Whisper Base Arabic Quran** | Exists as a Quran-fine-tuned Whisper model. Its model card reports WER 5.7544 but says the training dataset is “None” and leaves model description/use limitations incomplete. | Outputs words; no verified word timestamps or robust pronunciation-error interface. A language model can normalize to likely Quran words and erase errors. | Base-size Whisper is more plausible than large Whisper for mobile, but actual Android latency, RAM, and model size require device measurement. `whisper.cpp` provides a maintained C/C++ inference route and Android examples; it is integration work, not a Quran-specific Flutter plugin. | Exact model-weight/data rights and dataset provenance need independent review; don't infer from the engine's license. Offline inference is possible once weights are provisioned. | **Useful domain-specific transcription baseline, not a correctness judge.** The incomplete model card prevents relying on its headline WER. |
| **General Arabic Wav2Vec2/XLS-R** | Arabic ASR trained on Common Voice / Arabic Speech Corpus, not Quranic Hafs. One public model uses Buckwalter transliteration. | CTC token outputs can expose scores, but without Quran-specific phonetic labels, calibration and reference-aware analysis they do not distinguish recitation errors from dialect/orthography/phonetic mismatch. Word times require extra alignment. | 16 kHz input. Large multilingual encoder; mobile conversion/quantization and hardware performance must be proven. sherpa-onnx supports Android and on-device runtimes but is an engine, not a model-quality guarantee. | A model card may state Apache-2.0; verify base model, code, dataset and derivative permissions separately. Local inference avoids upload but requires shipping/downloading model files. | **General Arabic baseline only**, useful to quantify the gap between ordinary Arabic speech and Quran-specific phonetic recognition. |
| **OpenAI Whisper / whisper.cpp / WhisperX** | Multilingual general ASR includes Arabic but is not trained specifically for Hafs recitation. Whisper model sizes range from 39M to ~1.55B parameters (OpenAI lists higher RAM needs with larger models). `whisper.cpp` is an actively maintained MIT inference engine. | Native Whisper timestamps are segment-oriented; word timestamps are estimates added by tools such as `whisper-timestamped` or WhisperX alignment. WhisperX needs a language-specific alignment model. Alignment improves timing, not lexical truth. Whisper is generative and can normalize, omit, repeat, or hallucinate text; text/phrase hints can bias it toward the expected verse. | Local Android/offline use is possible with a suitable quantized model/engine, but the small variants' Quran performance and latency are unknown. Larger variants are memory/latency intensive. Model and tokenizer weights are separate from engine package size. | Whisper weights and whisper.cpp code have their own licensing; WhisperX is BSD-2-Clause, `whisper-timestamped` is AGPL-3.0. Check the combined distribution. Local use can protect privacy; cloud-hosted Whisper variants transfer audio and incur provider costs. | **A reproducible general-ASR baseline, not the recommended production recognizer.** Run it without Quran prompts first; separately measure how any constrained decoding changes deletion/substitution detection. |
| **Google Cloud Speech-to-Text Chirp 3** | General multilingual ASR; current supported-language table includes Arabic locales, but no Quran/Hafs-specific recognition claim. | Can return word timestamps in sync/batch modes; word timestamps are unsupported in streaming. The docs explicitly say returned “word-level confidence” is not a true confidence score. It cannot by itself diagnose Tajweed or distinguish phonetic error classes. | Cloud only; requires internet and secure credentials/backend. No model-size or local RAM concern for the client, but latency depends on network/region. | V2 standard pricing page currently lists USD $0.016/minute; rates and regional availability change. Google says Speech-to-Text does not log customer audio by default; optional data logging is separate, but audio is still sent to the service for processing. Requires explicit consent, privacy review, retention/region review and a secure server path. | **Cloud comparison baseline only.** Streaming lacks word timestamps; confidence semantics are not suitable for deterministic confidence gates. Not recommended as the default MueenApp path. |

### What the comparisons do and do not establish

- **Word-level timestamps:** available directly or via an added aligner in some
  systems, but a timestamp is not evidence that the identified word is right.
  TajweedFormer reports timed phonetic tokens rather than guaranteed word
  intervals. Chirp 3 has word offsets only in sync/batch, not streaming.
  Whisper's word timing extensions estimate/alignment-refine boundaries.
  MFA requires text and aligns it; it does not recognize it.
- **Uncertainty:** a raw softmax/CTC probability or cloud “confidence” is not a
  calibrated probability that a Quran word is correct. Calibrate on held-out
  speakers and device conditions; report coverage versus error and abstain
  outside the supported conditions.
- **Error detection:** WER/PER measures transcript/unit mismatch, not religious
  correctness. A pronunciation detector needs labeled error examples and
  teacher-reviewed categories. No general ASR score proves that errors such
  as madd, ghunnah, idgham or articulation faults are detected reliably.
- **Tajweed:** ASR alone is insufficient. Even Quran-specific systems publish
  class-specific false-flag rates, “off”/“experimental” categories and
  limitations. Any future Tajweed assessor must be a separate, versioned
  acoustic/phonetic analysis with its own expert-reviewed evaluation and
  release gate.
- **Model maintenance:** existence and recent repository activity were checked
  on 27 Nov 2026. TajweedFormer's Flutter package 4.0.4 was published on
  24 Nov 2026 and is new; its upstream Flutter repository showed six commits
  at review time. Quran Muaalem's repository showed 141 commits. Whisper.cpp
  and sherpa-onnx are established active runtimes. Activity, stars and package
  release dates are maintenance signals, not evidence of recognition quality,
  security, support guarantees, or license compatibility.

## Dataset and licensing findings

1. **QuranMB:** the Interspeech 2025 paper describes a Qur'anic
   mispronunciation benchmark for Arabic pronunciation assessment. The paper
   is available under CC-BY 4.0. Dataset/audio permissions are separate; the
   v1 Hub dataset is access-controlled. The v2 Hub page lists audio/text and
   1,642 test rows, but does not expose a clear license in the dataset card
   reviewed. Do not train on, redistribute, or include recordings until the
   exact split, upstream rights and permission are confirmed.
2. **Quran-Lab quranic-asr-benchmark:** its Hub card describes 600 clips
   (studio, held-out reciter and real phone recordings), and requires access
   approval. Its stated conditions restrict use to ASR research/evaluation,
   prohibit redistribution/voice cloning/re-identification, and require
   respect for upstream terms. Good for a permitted research comparison, not
   a product dataset without explicit rights.
3. **Quran Muaalem:** paper claims a larger 848-hour / 286k-utterance corpus
   and qdat_bench of 159 samples. The model card has incomplete provenance,
   evaluation and license fields; the annotated dataset page did not expose a
   clear dataset license. Treat paper results as a research lead and ask the
   authors for exact versioned artifacts, speaker splits, audio permissions,
   and annotation protocol.
4. **Tarteel Whisper fine-tune:** the model card gives a headline WER but
   omits the training dataset and most model limitations. Do not interpret
   that WER as transferable to unseen speakers, phone recordings, or
   mispronunciation detection.
5. **Our recordings:** use only explicit, informed, revocable consent that
   covers research capture, error elicitation, annotation, retention and any
   model-provider processing. Store locally under access controls, assign
   pseudonymous speaker IDs, restrict access, set deletion dates, and do not
   train or upload without separate permission. The current app captures
   locally; Step 6 research does not change that behavior.

## Step 6B: Al-Fatiha evaluation plan

This is a **preliminary engineering evaluation**, not evidence of religious
validity and not a substitute for scholarly review. Use adult participants
first; expand to children only after a separate safeguarding and consent
review.

### Phase 0 — access and protocol

- Obtain written rights/permissions for every model, corpus, recording and
  annotation. Record versions, SHA-256 checksums, license text, download
  dates, provenance and allowed use.
- Freeze the test protocol and scoring normalization before evaluating models.
  Do not tune a threshold on the blind test set.
- Ask two qualified Hafs teachers to approve the pronunciation inventory,
  acceptable pausal/waqf forms, error categories, and wording used to recruit
  reciters.
- Use the exact bundled Al-Fatiha text as the immutable reference. Create a
  separate versioned phonetic representation from a reviewed source; do not
  edit the Quran fixture to fit model output.

### Phase 1 — preliminary speaker-disjoint set

Target **30 adult reciters**: approximately 10 proficient/advanced, 10
intermediate, and 10 learners. Balance speaker gender where feasible and
record age band, dialect/background, recitation experience, device, distance,
room and noise level with consent. A small pilot of 8 speakers may be used to
debug the capture/scorer but must not be reported as a performance result.

For each participant:

- Record **6 complete, teacher-reviewed correct Al-Fatiha takes**: three in a
  quiet near-field condition, and three ordinary phone-microphone takes with
  modest changes in distance/room. That yields about 180 correct takes.
- Separately, under a teacher-approved script, record short, targeted
  controlled variants covering at least: a consonant substitution, vowel or
  diacritic-related substitution, omission, insertion/repetition, and a
  duration/articulation issue. Aim for two examples per category per speaker
  where safely and practically possible (up to 300 error clips).
- Include negative controls for silence, false starts, breath, partial
  recitations, valid stops, self-corrections and accepted Hafs forms. Do not
  label these as errors just because they differ from a simplistic text
  segmentation.
- Do not ask participants to create errors outside teacher-approved
  controlled prompts. Describe the task respectfully, do not use the audio
  as a teaching score, and allow participants to stop/withdraw.

This is roughly 180 clean + up to 300 controlled-error clips. It can expose
obvious failure modes and compare candidate providers. It is still too small
to support broad demographic claims or high-confidence rare-error estimates.
If error elicitation is not appropriate or acceptable to the teachers, evaluate
naturally occurring, explicitly consented learner errors instead and report
the resulting class imbalance.

### Ground truth and split

- Make splits **by speaker**, never by clip: 15 speakers for development and
  threshold calibration, 5 for validation/protocol checks, and 10 held out
  for the blind test. Keep all takes from a participant in one split.
- Two qualified reviewers independently annotate the transcript/phonetic
  units, word and phone boundaries, pause/waqf status, error class, target
  unit, and whether the take is an acceptable Hafs realization. Record
  reviewer confidence and disagreement. Adjudicate disagreements with a
  third qualified reviewer or documented consensus; retain the original
  labels and adjudication instead of silently overwriting.
- Where possible, reference timestamps should be independently marked in a
  waveform tool and spot-checked by both reviewers. Keep normalized scoring
  text separate from the verbatim Uthmani source text and preserve source
  offsets/IDs.
- Include at least two review rounds: a small annotation-pilot round to refine
  the handbook, then a locked test round after the handbook is frozen.

### Metrics

Report overall and per-speaker-group results with speaker-clustered confidence
intervals; do not treat hundreds of words from one reciter as independent
speakers.

| Question | Measures |
|---|---|
| Did it transcribe the words? | Word error rate (WER); insertion, deletion and substitution counts separately; exact-ayah/phrase rate. Publish normalization rules (diacritics, Quranic annotation marks, hamza/alif spelling) and raw/transformed scores. |
| Did it preserve pronunciation distinctions? | Phoneme error rate (PER), per-phoneme confusion matrix, and separate vowel/consonant/length scores. Do not normalize away distinctions that are the target of an error test. |
| Did it locate errors? | Precision, recall, F1 and confusion matrix per pre-agreed error class; false-positive rate per teacher-correct word and per correct take; missed-error rate; localization distance in canonical word/phone index. |
| Did it time the units? | Median, mean and 90th-percentile absolute boundary error in milliseconds, separately for word/phone on murattal and any included mujawwad; percentage within pre-registered tolerances such as ±50/±100 ms. Compare with manual landmarks and evaluate forced alignment only on known transcripts. |
| Can it abstain honestly? | Reliability plots, Brier score and expected calibration error (ECE) for any score claimed to be confidence; coverage-versus-risk curve; uncertainty rate on correct, erroneous, noisy, partial and out-of-domain takes. Calibrate only on development speakers. |
| Is it deployable? | Model/download size, peak RAM, cold-start and warm inference latency, real-time factor, p50/p95 finalized-word delay, CPU/GPU/NPU use, battery/thermal behavior, offline operation after initial install, and failures across representative Android devices. |
| Is it safe to use in progression? | Replay every automatic “wrong” decision on the blind set with reviewers; count confident false corrections and unintended state advancement. Test low-confidence abstention and no-advance behavior as separate software invariants. |

Set numeric acceptance thresholds with teachers and product stakeholders
**before** opening the locked test set. At minimum, the release gate should
require an acceptably low false-correction rate on independently reviewed
correct recitations, demonstrable abstention when evidence is ambiguous, and
repeatable performance on held-out phone recordings. If the sample cannot
bound a harmful false-positive rate tightly enough, the decision is “more
evaluation,” not “pass.”

### Qualified-teacher review

- Two teachers should independently assess the annotation handbook, examples
  for each error class, and all disagreements.
- For the blind set, teachers should review every predicted error and a
  speaker-stratified sample of predictions marked correct/uncertain.
- Compare model output to what the teachers heard, not to model-generated
  transcripts. Preserve valid pauses, accepted pronunciation/waqf, and
  uncertainty.
- Obtain signed approval of any learner-facing feedback language. Keep
  automated output advisory and clearly non-authoritative.
- Publish limitations, exclusions, confidence intervals, versioned model
  details and the exact scoring scripts with results.

## Step 6C: Proposed integration architecture

Keep the current recording service; do not let an ASR plugin own a second,
hidden microphone path. Feed explicitly user-authorized audio into independent
components. Each stage returns evidence, not a religious verdict.

```text
Explicit audio capture
    -> Audio preprocessing (preserve original; convert/resample copies)
    -> Speech recognition (raw phonemes/words + model evidence)
    -> Word/phone alignment (timings + alignment quality)
    -> Quran text constraint / correspondence (canonical IDs, no text rewrite)
    -> Confidence policy (accept / mismatch / uncertain / unsupported)
    -> Existing recitation state machine (advance only on accepted expected unit)
    -> UI evidence and retry

Aligned phonetic evidence
    -> Future independent Tajweed analyzer (versioned rules + expert review)
```

### Boundaries and proposed contracts

Illustrative types only; **not implemented**:

```dart
class RecognitionContext {
  const RecognitionContext({
    required this.surahNumber,
    required this.startAyah,
    required this.endAyah,
    required this.referenceVersion,
    required this.phoneticReferenceVersion,
  });
  final int surahNumber;
  final int startAyah;
  final int endAyah;
  final String referenceVersion;
  final String phoneticReferenceVersion;
}

class AudioDescriptor {
  const AudioDescriptor({
    required this.sampleRateHz,
    required this.channels,
    required this.durationMs,
    required this.captureId,
  });
  final int sampleRateHz;
  final int channels;
  final int durationMs;
  final String captureId;
}

class RawRecognitionUnit {
  const RawRecognitionUnit({
    required this.symbol,
    required this.kind,
    required this.startMs,
    required this.endMs,
    required this.score,
    required this.isFinal,
  });
  final String symbol; // Provider token, not Quran display text.
  final String kind; // Provider-specific phoneme/word unit.
  final int startMs;
  final int endMs;
  final double? score; // Uncalibrated provider value; nullable.
  final bool isFinal;
}

abstract interface class SpeechRecognitionProvider {
  Future<void> start(RecognitionContext context, AudioDescriptor audio);
  Stream<RawRecognitionUnit> addAudio(Uint8List pcm, int timestampMs);
  Future<List<RawRecognitionUnit>> finish();
  Future<void> cancel();
}

class QuranAlignmentEvent {
  const QuranAlignmentEvent({
    required this.operation,
    required this.expectedWordId,
    required this.expectedPhoneRange,
    required this.observed,
    required this.alignmentScore,
  });
  final String operation; // match, substitution, deletion, insertion, uncertain
  final String? expectedWordId; // Stable Quran fixture identity, if applicable.
  final String? expectedPhoneRange;
  final List<RawRecognitionUnit> observed;
  final double? alignmentScore;
}

enum RecognitionDecision { acceptedExpected, mismatch, uncertain, unsupported }
```

The final API should use exhaustive Dart enums/value types rather than string
tags; these sketches highlight data ownership and boundaries.

1. **Audio capture:** current service collects user-initiated mono 16 kHz WAV.
   Maintain the original clip as immutable evidence while it exists. No
   background recording, upload or implicit retention.
2. **Preprocessing:** produce disposable PCM/features for the provider.
   Resampling, level normalization, VAD and silence trimming must be explicit,
   versioned and tested; retain source-rate metadata and never overwrite the
   source audio.
3. **Speech recognition:** provider emits raw phonetic or lexical units,
   timestamps, tentative/final status and provider scores. No `isCorrect`
   boolean. Pin model, tokenizer, runtime, configuration and checksum.
4. **Alignment:** independently map observed units to the expected sequence
   and provide edit operations plus timing/fit evidence. A forced aligner must
   be labeled as transcript-conditioned and must not validate the transcript.
5. **Quran correspondence:** build a separate, reviewed mapping from the
   immutable canonical fixture's ayah/word IDs to phonetic units, including
   approved waqf/context forms and the exact Hafs scope. Store raw model
   symbols unchanged. A comparison/normalization view is not a replacement
   Quran text.
6. **Confidence/abstention:** calibrate model/alignment evidence using the
   speaker-disjoint development set. Return `uncertain` for weak, conflicting,
   partial, unsupported, or out-of-domain evidence. Never interpret a cloud
   confidence field as calibrated unless tested.
7. **Progression:** existing session logic consumes only a typed decision.
   Advance one canonical word only when a final, aligned, high-confidence
   match to the currently expected unit passes the calibrated policy. A
   deletion/substitution/extra unit does not reveal later words. The user can
   retry without position change. Ensure pause/stop/completion rules remain
   authoritative.
8. **Future Tajweed:** a separate analyzer consumes aligned acoustic/phonetic
   evidence and versioned Tajweed rules, with its own thresholds and teacher
   evaluation. It cannot rewrite recognition output or decide session
   progression implicitly.

Persist no audio or identity data by default. If a later report stores
observations, include source/model/runtime versions, calibration version,
reference and phonetic-reference versions, timestamps, decision and review
status. Do not store raw recordings beyond the user's existing temporary
recording choice without separate consent.

## Main risks and estimated difficulty

| Risk | Why it matters | Mitigation / effort |
|---|---|---|
| Quran-specific license incompatible with product economics or evaluation | TajweedFormer NPL-1.3 prohibits paid model-powered features, restricts comparisons using its outputs, prohibits hosted use without written approval, and can require deletion of results after revocation; QML-1.0 has additional conditions. | Product/legal decision before dependency selection; obtain written guidance for any comparison involving MueenApp-controlled models. **High** decision impact. |
| Canonical-text prior masks learner errors | WER can look good while recognition silently “repairs” the exact substitution. | First score unconstrained raw phonetic output; compare constrained decoding only as a separate experiment. **High** research risk. |
| Strong domain shift | Studio audio, adults, known reciters, and one ayah do not represent learners/phones/rooms/children. | Speaker-disjoint phone data, stratified confidence intervals, expand data before release. **High**. |
| False correction | Incorrectly telling a learner they made a Quranic error has educational/religious impact. | Conservative abstention, teacher review, false-positive release gate. **High**. |
| Word boundaries vs pronunciation | Correct word timing cannot prove correct letter articulation or Tajweed. | Measure lexical, alignment and phonetic/rule outcomes separately. **High**. |
| Incomplete dataset/model licensing | Paper licenses do not cover recordings; benchmark access may be restricted. | Written terms/provenance for each artifact before downloading/training. **High**. |
| Mobile deployment constraints | Current Flutter version predates TajweedFormer Flutter SDK requirement; model size, RAM and thermal costs are not measured. | Prototype on a real low/mid-range Android device; check SDK/API/ABI, cold start, offline state and quantization. **Medium-high**. |
| Privacy/network expectations | Some SDKs download models, send telemetry, or process audio in the cloud. | Data-flow review, user-facing consent, inspect SDK/network behavior; keep local-first fallback. **High**. |
| Voice/style/waqf variation | Accepted recitation and stopping patterns can be mislabeled if references assume one segmentation. | Teacher-authored alternatives and negative controls; explicitly scope Hafs and approved forms. **High**. |

**Effort estimate:** feasibility benchmark and data protocol: 2–4 engineering
weeks plus teacher/participant scheduling; production-quality annotated set:
several additional weeks and ongoing review; vendor SDK integration after
gates: approximately 2–4 engineering weeks plus SDK/Flutter upgrade and device
work; custom on-device port/quantization for Quran Muaalem or a general model:
high-risk, likely multiple months. These are planning estimates, not measured
commitments. Tajweed assessment and its validation are a separate project.

## What to test next

1. Resolve whether MueenApp may use NPL-1.3/QML-1.0 artifacts and their
   powered features, telemetry, data-sharing and no-ad constraints.
2. Pin the exact candidate model/SDK revisions and request dataset access and
   written terms; record checksums and data lineage.
3. Ask two qualified Hafs teachers to approve the Al-Fatiha phonetic
   representation, accepted variants, controlled-error script and annotation
   handbook.
4. Build non-shipping scoring harnesses for permitted candidates. Score
   TajweedFormer outputs against independent teacher ground truth only within
   NPL-1.3's allowed use and retention rules. Evaluate the other candidates
   independently against the same permitted recordings; do not use V4 outputs
   as labels, references, or scores for a MueenApp-controlled model without
   Quran-Lab's written permission.
5. Evaluate MFA Quran Hafs only as a timing baseline on known transcripts.
   Quantify how alignment breaks when words are inserted/deleted/substituted.
6. Run the speaker-disjoint evaluation above, report uncertainty and false
   positives, and profile candidate mobile inference on real Android hardware.
7. Make a separate go/no-go decision before implementing a production
   provider adapter or connecting any provider to session progression.

## Go / no-go

- **Go:** Step 6A feasibility documentation and a permissioned, offline
  Al-Fatiha benchmark experiment, subject to teacher approval and dataset/model
  terms.
- **Conditional go:** evaluate TajweedFormer V4 itself only after review of
  NPL-1.3's model-comparison, output-retention, revocation/deletion, hosted-use,
  no-charge, and no-training terms; SDK package license metadata; telemetry;
  download/lease behavior; Flutter 3.44+ upgrade; and Android API 26+. Do not
  use its outputs to benchmark a MueenApp-controlled model without written
  permission. This work remains research-only until all gates are resolved.
- **No-go for now:** use ASR-only output to classify pronunciation as correct
  or incorrect, advance words from recorded audio, deliver Tajweed judgements,
  upload user audio by default, or promise offline/private processing without
  verifying downloads, telemetry and runtime behavior.
- **Next roadmap step:** approve/assemble the permitted teacher-reviewed
  Al-Fatiha evaluation set and run the candidate comparison. No speech
  recognition has been implemented in this step.

## Sources

Sources were reviewed on 27 Nov 2026. Model-card metrics and technical claims
below are attributed to their publishers/authors, not independently
reproduced. Links to models and datasets do not themselves grant audio/model
rights.

### Quran-specific recognition, alignment and data

- [TajweedFormer V4 model card](https://huggingface.co/Quran-Lab/tajweedformer-v4) — architecture, per-unit outputs, publisher-reported results, class-specific limitations and NPL-1.3.
- [Quran Lab model catalog](https://quranlab.ai/models) — current model status, reported model/download sizes, alignment model, datasets and license matrix.
- [TajweedFormer Flutter SDK 4.0.4](https://pub.dev/packages/quranlab_tajweedformer/versions/4.0.4) — Flutter/Android requirements, first download, offline behavior, microphone, telemetry and license.
- [TajweedFormer Flutter repository](https://github.com/Quran-Lab/tajweedformer-flutter) — SDK API, release and implementation documentation.
- [Quran Lab MFA Quran Hafs](https://quranlab.ai/models/mfa-quran-hafs) — transcript-conditioned Hafs forced alignment and publisher-reported timing limitations.
- [Quranic ASR benchmark dataset card](https://huggingface.co/datasets/Quran-Lab/quranic-asr-benchmark) — 600-clip composition, manual access gate, scoring and upstream audio restrictions.
- [QuranMB Interspeech 2025 paper](https://eprints.whiterose.ac.uk/id/eprint/234050/) and [arXiv record](https://arxiv.org/abs/2506.07722) — Arabic pronunciation benchmark and phoneme set.
- [QuranMB v2 dataset page](https://huggingface.co/datasets/IqraEval/QuranMB.v2) — currently exposed audio/text dataset metadata; license field was not clear in the page reviewed.
- [Quran Muaalem repository](https://github.com/obadx/quran-muaalem), [model card](https://huggingface.co/obadx/muaalem-model-v3_2), [annotated dataset](https://huggingface.co/datasets/obadx/muaalem-annotated-v3), [QML-1.0 license](https://github.com/obadx/quran-muaalem/blob/main/LICENSE), and [2026-revised paper](https://arxiv.org/abs/2509.00094).
- [Tarteel Whisper Base Arabic Quran](https://huggingface.co/tarteel-ai/whisper-base-ar-quran) — model card reports WER but omits training data and limitations.

### General ASR, runtimes, alignment, cloud

- [OpenAI Whisper model card](https://github.com/openai/whisper/blob/main/model-card.md) and [repository](https://github.com/openai/whisper) — multilingual general ASR, sizes, language caveats and model documentation.
- [whisper.cpp](https://github.com/ggml-org/whisper.cpp) — maintained C/C++ inference engine with mobile/Android routes; not a Quran model.
- [WhisperX](https://github.com/m-bain/whisperX) and [whisper-timestamped](https://github.com/linto-ai/whisper-timestamped) — word alignment/timestamp extensions and their distinct dependency licenses.
- [Arabic XLS-R/Wav2Vec2 model card](https://huggingface.co/elgeish/wav2vec2-large-xlsr-53-arabic) — general Arabic training, 16 kHz input, Buckwalter output and its published Common Voice WER.
- [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) — Apache-2.0 offline runtimes and Android support; runtime support does not validate any model.
- [Google Chirp 3 documentation](https://docs.cloud.google.com/speech-to-text/docs/models/chirp-3) — sync/streaming/batch capabilities, timestamp availability and confidence limitation.
- [Google supported languages](https://docs.cloud.google.com/speech-to-text/docs/speech-to-text-supported-languages) — current Arabic locale/model feature matrix.
- [Google Speech-to-Text pricing](https://cloud.google.com/speech-to-text/pricing) — live, region/service-dependent pricing.
- [Google Speech-to-Text data logging](https://docs.cloud.google.com/speech-to-text/docs/v1/data-logging) — logging is opt-in; audio is still transmitted for service processing.
