# Quran Recitation and Tajweed Assessment

## Status and scope

This is the initial technical foundation for the product described in the
project brief. It is a design document, not a claim that Level 3 assessment
already works. The mobile app began with an isolated Al-Fatiha proof-of-concept
(POC); it now includes a complete offline Quran catalog and page-navigation
reader. Assessment capabilities still require expert validation.

The document labels conclusions as:

- **Verified**: supported by a cited primary source or an observed product
  constraint.
- **Proposed**: an implementation decision for this project.
- **Assumption**: a working hypothesis that must be tested.
- **Open risk**: unresolved until evidence or permission is obtained.

## 1. Product requirements

### User outcomes

The application shall let a learner:

1. Read verified Hafs `an Asim Quran text in a Mushaf-style layout.
2. Select a surah and inclusive ayah range.
3. Practice a passage with progressive canonical-word revelation.
4. Record, pause, resume, retry, and repeat a passage a chosen number of
   times or continuously.
5. Receive separate textual, phonetic, and Tajweed feedback.
6. See each feedback item with expected unit, observed unit, timestamp,
   confidence, and an explanation.
7. Review recurring mistakes and progress.

The application shall let an Ustaz or qualified reviewer:

1. Inspect the audio, alignment, detected issue, confidence, and model
   version.
2. Mark a result as correct, incorrect, uncertain, or needs relabeling.
3. Record an explanation and methodology version.

### Non-negotiable quality requirements

- Canonical Quran text is immutable after ingestion and is never replaced by
  ASR output.
- An uncertain recognition result does not advance the reading position and
  does not automatically become a mistake.
- Tajweed assessment is independent of word recognition.
- The system must not present an automated result as a religious ruling or as
  a substitute for a qualified teacher.
- Audio stays on-device by default; upload requires explicit consent.
- Every result is reproducible from dataset version, model/provider version,
  ruleset version, and thresholds.

## 2. Architecture

```mermaid
flowchart LR
  subgraph Mobile["Flutter app (prototype)"]
    Reader["Mushaf reader\ncanonical layout"]
    Session["Recitation session state machine"]
    Audio["Explicit local audio capture"]
    Adapter["Recognition provider adapter"]
    Report["Progressive feedback + report"]
    Local["Local encrypted session store"]
    Reader --> Session
    Session --> Audio
    Audio --> Adapter
    Adapter --> Session
    Session --> Report
    Session --> Local
  end

  subgraph API["Node.js + TypeScript modular monolith"]
    Auth["Auth and authorization"]
    Quran["Quran catalog and layout"]
    Recitations["Sessions, attempts, repetitions"]
    Assessments["Assessment orchestration"]
    Reviews["Expert review"]
    Progress["Progress and mistake history"]
  end

  subgraph AI["Replaceable AI provider boundary"]
    Recognizer["Streaming phoneme/word recognizer"]
    Align["Alignment and confidence"]
    Rules["Deterministic Hafs/Tajweed rule engine"]
    Acoustic["Acoustic feature assessor"]
    Feedback["Feedback policy"]
    Recognizer --> Align --> Rules
    Align --> Acoustic --> Feedback
    Rules --> Feedback
  end

  subgraph Data["PostgreSQL + object storage"]
    DB["Prisma/PostgreSQL"]
    Blob["Consent-controlled audio"]
  end

  Adapter -. on-device .-> Recognizer
  Session --> Assessments
  Auth --> DB
  Quran --> DB
  Recitations --> DB
  Assessments --> DB
  Reviews --> DB
  Progress --> DB
  Assessments -. optional consented upload .-> Blob
```

### Boundaries

- **Mobile** owns interaction, rendering, local state, recording controls, and
  the provider adapter. It must not embed assessment policy in UI components.
- **API** owns accounts, authorization, durable sessions, review workflows,
  and progress. It remains stateless where practical.
- **AI** exposes an interface returning observations, not verdicts.
- **Rules and policy** convert observations into `correct`, `issue`,
  `uncertain`, or `needs_review` using thresholds and contextual Quran data.
- **Database** stores immutable source versions and append-only assessment
  evidence. Raw audio is optional and consent-controlled.

## 3. AI pipeline and state machine

### Pipeline

1. Capture PCM audio with sample-rate and device metadata.
2. Normalize only for inference; retain the original recording if consented.
3. Detect speech regions and stream frames to the selected provider.
4. Produce phoneme observations: symbol, start/end, duration, doubling/bounce
   features where supported, and provider confidence.
5. Align observations to the expected phonetic units for the current ayah.
6. Apply deterministic context rules for the expected Hafs recitation.
7. Compare pronunciation features with expert-reviewed thresholds.
8. Aggregate evidence at phoneme, word, ayah, and attempt levels.
9. Apply an abstention policy: low confidence becomes `uncertain`.
10. Render feedback and persist versioned evidence.

An LLM may explain an already-established issue in constrained language, but it
must not determine whether a recitation is correct.

### Recognition provider contract

```ts
interface RecognitionProvider {
  start(context: {
    passageId: string;
    expectedUnits: string[];
    locale: "ar-Hafs";
  }): Promise<void>;
  pushAudio(frame: Uint8Array, timestampMs: number): Promise<void>;
  finish(): Promise<RecognitionObservation[]>;
  stop(): Promise<void>;
}

interface RecognitionObservation {
  unit: string;
  startMs: number;
  endMs: number;
  confidence: number;
  features: Record<string, number | boolean>;
}
```

The contract intentionally does not contain `isCorrect`. A provider adapter can
be on-device, server-side, or a deterministic simulator without changing the
assessment policy.

### Recitation state machine

```text
idle
  -> ready
  -> recording
  -> evaluating
  -> revealed            (confident expected word)
  -> correction_required (confident mismatch or reviewed issue)
  -> uncertain           (insufficient evidence)
  -> recording           (retry without resetting passage)
  -> repetition_complete
  -> ready               (next configured repetition)
  -> stopped
```

The position advances only from `evaluating` to `revealed`. `correction_required`
and `uncertain` retain the expected position while audio capture continues.

## 4. Quran data acquisition and organization

### Source policy

**Verified and implemented:** The bundled Uthmani 1.1 text is reproduced
verbatim from Tanzil under CC BY 3.0, with its required notice and in-app
attribution link. Tanzil metadata 1.0 supplies the Surah, Juz, and 604-page
Madinah boundaries. Both source exports are checksum-pinned and the generated
catalog is validated for 114 Surahs, 6,236 ayahs, 30 Juz, and 604 pages. See
the [complete Mushaf report](./complete-mushaf-and-audio-experience.md) and
[Tanzil text license](https://tanzil.net/docs/Text_License).

**Verified:** The King Fahd Complex describes digital Mushaf editions,
Unicode-compatible Uthmani text, fonts, and digital services:
[King Fahd Complex](https://qurancomplex.gov.sa/).

**Open limitation:** the app uses official Tanzil page boundaries but does not
include King Fahd page images or line geometry. The reader reflows text using
the OFL-licensed Amiri Quran font, so it is page-number accurate but not a
line-by-line replica of a printed Mushaf.

### Versioned canonical dataset

Store a source manifest containing source URL, release/version, download date,
checksum, license/permission record, and reviewer sign-off. Import into
immutable tables:

- `surah`: number, Arabic name, ayah count.
- `ayah`: surah number, ayah number, canonical Uthmani text, source version.
- `word`: ayah, ordinal, canonical text, character span.
- `phonetic_unit`: word, ordinal, expected symbol, diacritic context.
- `tajweed_rule_application`: unit span, rule code, expected behavior, evidence.
- `mushaf_page`: page number, edition, line geometry, reading order.
- `layout_word`: page, word, bounding box, source glyph/identifier.
- `reference_audio_segment`: source, ayah/unit span, start/end, permission.

The import pipeline must reject changed source text, duplicate ordinals,
missing ayahs, invalid surah ranges, and layout words that cannot map back to
canonical words. A human reviewer must approve the imported Al-Fatiha slice
before it is used by the app.

## 5. Model and licensing assessment

| Candidate | Use in POC | Assessment |
|---|---|---|
| TajweedFormer V4 | Research evaluation only | **Publisher-reported:** the 65M streaming Hafs phoneme model emits timed/confidence-bearing sounds without a language model. NPL-1.3 prohibits paid model-powered features and model training on its outputs, restricts comparisons using outputs, requires approval for hosted use, and is revocable. The Flutter SDK requires Flutter 3.44+ and Android API 26+; telemetry/network behavior needs privacy review. It reports limited detection on some real learner errors; it is not ready to drive progression. See the [Step 6 feasibility report](step-6-speech-recognition-feasibility.md), [model card](https://huggingface.co/Quran-Lab/tajweedformer-v4), and [SDK terms](https://pub.dev/packages/quranlab_tajweedformer/versions/4.0.4). |
| QuranMB | Evaluation reference | **Verified:** the published work introduces a Quranic mispronunciation benchmark and a phoneme set. Verify dataset license, permitted commercial use, and coverage before training. [QuranMB research record](https://eprints.whiterose.ac.uk/id/eprint/234050/) |
| Iqra'Eval | Evaluation protocol | **Verified:** the 2025 shared task evaluates error localization and detailed diagnosis, providing a useful external benchmark shape. It does not validate our model or Tajweed policy. [ACL paper](https://aclanthology.org/2025.arabicnlp-sharedtasks.61/) |
| MFA forced alignment | Offline timing baseline | A Quran-Lab Hafs model and contextual phone dictionary are publicly listed under Apache-2.0, with publisher-reported phone timing results. Alignment requires supplied text and does not establish that the text was spoken or that recitation is correct. See the [Step 6 feasibility report](step-6-speech-recognition-feasibility.md). |

Before any commercial integration, record the exact artifact, version,
license, model weights, training-data provenance, and redistribution rights in a
decision log. Do not train or fine-tune using recordings without explicit
consent and documented rights.

## 6. Database proposal

Core relational entities:

```text
User(id, role, createdAt)
QuranSource(id, name, version, checksum, licenseUrl)
Surah(id, number, nameArabic, ayahCount)
Ayah(id, surahId, number, canonicalText, sourceId)
Word(id, ayahId, ordinal, canonicalText)
PhoneticUnit(id, wordId, ordinal, symbol, context)
MushafEdition(id, name, version, rightsRecordId)
MushafPage(id, editionId, pageNumber)
LayoutWord(id, pageId, wordId, x, y, width, height)
TajweedApplication(id, phoneticUnitId, ruleCode, expectedBehavior, sourceId)
Passage(id, surahId, startAyah, endAyah, editionId)
RecitationSession(id, userId, passageId, mode, consentToUpload, createdAt)
Repetition(id, sessionId, ordinal, status, startedAt, endedAt)
Attempt(id, repetitionId, expectedWordId, status, startedAt, endedAt)
RecognitionObservation(id, attemptId, provider, unit, startMs, endMs, confidence, features)
Assessment(id, attemptId, category, outcome, confidence, rulesetVersion, explanation)
ExpertReview(id, assessmentId, reviewerId, outcome, note, createdAt)
```

Use foreign keys and unique constraints for source/version identity, ayah
number, word ordinal, page/word mapping, repetition ordinal, and attempt
position. Assessment rows are append-only; corrections are new review rows.

## 7. Initial API

```text
GET  /v1/quran/surahs
GET  /v1/quran/passages?surah=&startAyah=&endAyah=
GET  /v1/quran/passages/:id/pages
POST /v1/recitation-sessions
POST /v1/recitation-sessions/:id/repetitions
POST /v1/recitation-sessions/:id/attempts
POST /v1/recitation-sessions/:id/events
POST /v1/recitation-sessions/:id/complete
GET  /v1/recitation-sessions/:id/report
GET  /v1/progress/mistakes
POST /v1/reviews/:assessmentId
```

The server validates all IDs, range ownership, session state transitions,
payload size, and authorization. Streaming transport may begin as a
WebSocket, but the POC can use local provider output and upload only a
versioned result fixture.

## 8. Mobile navigation and screens

```text
Home
  -> Quran / Passage selection
       -> Mushaf practice
            -> live correction state
            -> repetition summary
       -> Session report
  -> Memorization / Progress
  -> Settings / Privacy and audio consent
  -> Expert review (authorized role only)
```

The reader renders canonical text within the selected page boundaries. Hidden
words in Guided Recitation use stable geometry so the passage does not reflow.
RTL, font, diacritic shaping, and screen-reader labels need device testing with
the chosen font. The current Android prototype requests microphone permission
only after an explicit user action, keeps temporary WAV takes in app cache,
and does not send audio to a provider. See
[Step 5 audio capture and playback](./step-5-audio-capture-playback.md).

## 9. Expert-validation methodology

### Al-Fatiha POC

Create a consented, versioned test set containing:

- multiple valid Hafs reciters, including learners;
- quiet and realistic phone-recording conditions;
- clean recitations;
- expert-labeled substitutions, omissions, additions, vowel errors, and a
  small set of Tajweed categories;
- speaker-disjoint development, validation, and test splits.

Two qualified reviewers independently label each item. Resolve disagreements
with a documented adjudication rule. Keep the primary reference reciter as an
educational/acoustic reference, never as a voice imitation target.

### Release gates

Measure, per category and speaker group:

- word and phoneme alignment error;
- error localization precision, recall, and F1;
- false-positive rate on valid recitations;
- abstention/uncertainty rate;
- timestamp error;
- correction-state and repetition-state test pass rates;
- latency and battery impact on representative phones.

No category is enabled for learners until its false-positive behavior and
examples have been reviewed by the Ustaz. Report confidence intervals and
model/ruleset versions; do not report a single aggregate accuracy as proof of
Tajweed correctness.

## 10. Development roadmap

1. **Foundation:** repository documentation, source manifest, legal/permission
   checklist, Prisma schema, and Al-Fatiha verified fixture. Complete.
2. **Mobile foundation:** passage selection, canonical fixture loading, and
   Quran passage models. Complete.
3. **Provider boundary:** recognition adapter contract, deterministic
   simulator, confidence-bearing observations, and session state tests.
   Complete.
4. **Guided Recitation UI:** hidden-word display, simulated correct/incorrect/
   uncertain events, retries, controls, and completion. Complete.
5. **Local audio capture/playback:** explicit permission-gated recording,
   temporary local WAV takes, replay controls, and lifecycle cleanup. Complete
   as a prototype; no speech recognition is connected.
6. **Recognition feasibility:** candidate research and proposed architecture
   are documented in
   [Step 6 speech-recognition feasibility](step-6-speech-recognition-feasibility.md).
   Research is complete; model, dataset, and audio permissions remain
   unresolved.
7. **Recognition evaluation prototype:** a model-independent evaluation
   module, canonical word references, conservative alignment, metrics,
   reporting, and deterministic simulated provider are documented in
   [Step 7 recognition evaluation](step-7-recognition-evaluation-prototype.md).
   Complete as a software prototype only; no real recognition or accuracy
   evaluation has occurred.
8. **Real recitation capture:** passage-scoped local recording attempts with
    replay, deletion, and session metadata. See
    [Step 8](step-8-recording-session-integration.md).
9. **Real speech-recognition prototype:** local Whisper transcription and
    lexical comparison for user-selected Al-Fatiha recordings; experimental and
    not connected to progression. See
    [Step 9](step-9-real-speech-recognition.md).
10. **Real-world recognition evaluation:** local WER, edit breakdown, run
    history, and self-reported recording-condition metadata. Infrastructure is
    implemented, but no real-recitation dataset, device validation, or accuracy
    measurement exists. See
    [Step 10](step-10-recognition-evaluation.md).
11. **Quran-specific recognition:** Quran ASR Small through sherpa-onnx,
    checksum-verified local model caching, multi-engine evaluation, WER/CER,
    and engine provenance. Real audio and accuracy remain unverified.
    TajweedFormer is not integrated pending project-owner license/access
    review. See [Step 11](step-11-quran-specific-recognition-engine.md).
12. **Real recitation and Mushaf experience:** Guided Recitation defaults to
    local recording and Quran ASR Small batch analysis; simulation is debug
    only. This does not yet provide live or calibrated word-level progression,
    or Tajweed assessment. See
    [Step 12](step-12-real-recitation-and-mushaf-experience.md).
13. **Complete Mushaf reading and recording integration:** all 114 Surahs,
    6,236 ayahs, 30 Juz, and 604 page boundaries are bundled with source
    notices; page, Surah, and Juz navigation opens ayah-scoped local recording.
    Exact printed line geometry is not included, and Ayman Suwayd audio remains
    blocked pending documented rights. See
    [the complete Mushaf report](complete-mushaf-and-audio-experience.md).
14. **Backend persistence:** authentication, sessions, reports, progress, and
   consent-controlled storage, if required by the product.
15. **Expansion and production readiness:** Tajweed
   categories only after expert validation, rights clearance, security/privacy
   review, accessibility work, device testing, monitoring, and store compliance.
16. **Permissioned assessment integration:** only after written candidate and
   data rights, teacher-reviewed annotations, held-out results, and a separate
   false-positive review. Recognition must not control progression until this
   evidence and a new product-safety review support it.

The current app includes local recording and experimental Whisper and
Quran-ASR transcript providers for Al-Fatiha. They have not been
accuracy-validated for Quran recitation and must not be marketed as
pronunciation recognition or Level 3 Tajweed assessment. The Step 10 evaluator
can report transcript WER/CER, but no real-recitation evaluation has been
collected. A connected Android device was detected during Step 12 work but
disconnected before installation; physical-device behavior is therefore
unverified. ASR outputs remain transcript evidence only; they do not
automatically reveal words or advance the session. See
[Step 9](step-9-real-speech-recognition.md),
[Step 10](step-10-recognition-evaluation.md), and
[Step 11](step-11-quran-specific-recognition-engine.md) and
[Step 12](step-12-real-recitation-and-mushaf-experience.md).

## 11. Risk register

| Risk | Impact | Mitigation / exit criterion |
|---|---|---|
| Text, font, page-layout, or audio rights are unclear | Legal and Quranic integrity | Keep source manifests and permissions; do not ship until rights are reviewed |
| Model license conflicts with paid product | High | Use an adapter; run a permissively licensed baseline or obtain written permission |
| Valid variation is mislabeled | Religious/user harm | Speaker-diverse data, abstention, Ustaz review, strict false-positive gate |
| Synthetic/ASR correction hides errors | Assessment failure | Compare to expected units; never replace canonical text with ASR text |
| Sparse expert labels | Weak validation | Start with narrow categories and double annotation |
| On-device latency/battery is unacceptable | Poor UX | Profile early on low/mid-range devices; allow an explicit consented server path |
| iOS build unavailable from Ubuntu | Delivery delay | Use a Mac or managed remote build; Apple’s Xcode toolchain is Mac-based: [Xcode documentation](https://developer.apple.com/documentation/xcode) |
| Audio privacy or retention failure | User harm/compliance | Local default, explicit consent, deletion/export controls, encryption, least privilege |
| Scope expands to all Tajweed rules too early | Schedule and quality risk | Treat each rule as a separately validated capability |

## 12. Immediate acceptance checklist

The initial recitation prototype is ready for expert review when it can:

- reject invalid surah/ayah ranges;
- load all 114 Surahs and navigate the official 604-page boundaries;
- keep the complete Tanzil text and its provenance immutable;
- initially hide all words;
- reveal canonical words from simulator events;
- highlight a mismatch without advancing;
- accept a retry without restarting;
- execute finite and unlimited repetition with persisted counters;
- emit timestamped, confidence-bearing observations;
- distinguish `issue` from `uncertain`;
- export a report containing source, provider, ruleset, and fixture versions.

