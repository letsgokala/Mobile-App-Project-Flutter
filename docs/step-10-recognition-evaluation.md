# Step 10: Real-world speech-recognition evaluation

## Status and objective

Step 10 adds a local evaluation workflow for real, saved Al-Fatiha recordings.
It measures lexical agreement between Whisper's transcript and the immutable
canonical Quran reference. It does not measure pronunciation or Tajweed and
does not influence Guided Recitation progression.

The evaluation infrastructure is implemented and automated tests pass. No
real-recitation results have been collected or evaluated yet. Android-device
inference and actual recording quality remain unverified, so there are no
accuracy claims.

## Audit: existing capabilities and gaps

Before Step 10, the application already provided:

- a versioned canonical Al-Fatiha fixture, selected through the Quran models
  and repository;
- Guided Recitation with a separate DEMO / SIMULATION path;
- local recording history and WAV playback, with recording metadata and
  passage/session association;
- an offline Whisper `base-q5_1` adapter for a user-selected recording,
  including first-use model preparation, transcript output, and input checks;
- a word-level comparison and a model-independent evaluation prototype with
  alignment and simulated test cases.

The missing pieces were a reusable WER result for actual saved recordings,
inference-duration tracking, durable evaluation history, condition metadata,
and a dedicated interface for inspecting repeated evaluation runs. There were
also gaps in explicit empty-reference behavior and preserving raw words while
displaying normalization-only matches.

## Architecture and data flow

```text
Selected local SessionRecording (WAV)
  -> WAV validation and local Whisper provider
  -> raw Arabic transcript + inference duration
  -> conservative Arabic tokenization and edit alignment
  -> WER and substitution/deletion/insertion counts
  -> app-private JSON evaluation history
  -> dedicated RTL-friendly evaluation screen
```

`RecitationEvaluationService` coordinates one evaluation without depending on
the Guided Recitation state machine. `SpeechRecognitionProvider` remains the
replaceable model boundary. `ArabicTextEvaluator` and `WordAligner` do not
depend on Flutter, recording storage, model loading, or progression. The
screen receives the selected passage, recordings, provider, and history
repository; it does not own model inference or comparison policy.

Each persisted sample records a unique evaluation ID, canonical source and
passage reference, pseudonymous local session/speaker identifier, recording
ID and its creation time, duration and byte size, self-reported recording
conditions, evaluation timestamp, raw transcript, measured inference duration,
word counts, edit counts, WER status, and explicit recognition failure when
applicable. Canonical Quran text is resolved from the
existing fixture at display/evaluation time; it is not copied into history.
Audio paths and audio bytes are not copied into evaluation history. The JSON
history is stored under app-private support storage and contains no seeded
samples.

Evaluation runs are appended independently, including repeated runs of the
same recording. A missing recording, unsupported passage, model initialization
failure, or inference failure is stored as a failed run and never rendered as
a successful transcript. An empty transcript is stored as `noSpeech`, with
all reference words counted as deletions. Processing duration measures the
provider's transcription interval; it excludes model download and setup when
the provider can report that duration.

## WER and Arabic normalization

The engine calculates:

`WER = (substitutions + deletions + insertions) / reference word count`

It also reports exact matches, normalization-only (orthographic) matches,
reference and recognized word counts, and each edit count. An empty transcript
against a non-empty reference has WER 1.0. If the reference has no words, WER
is undefined (`null`) rather than dividing by zero.

Raw canonical reference text and the unmodified Whisper transcript remain
available. Tokenization separates on whitespace and treats the supported
Arabic/Latin punctuation marks as separators. For comparison only, the
normalization removes Arabic vowel marks U+064B–U+0652 and dagger alif U+0670,
tatweel U+0640, and maps alif wasla U+0671 to plain alif U+0627. Other
letter-form differences—including hamza and maddah variants, yaa/alif
maqsurah, and unlisted Quranic marks—are retained and may count as errors.
This intentionally conservative policy is not a scholarly equivalence rule.
Any normalization-only match is reported separately from an exact match; the
original words and canonical text are not rewritten.

Interpretation boundaries:

- WER is a measure of transcript-to-text lexical edits, not acoustic
  correctness or a pronunciation score.
- A substitution/deletion/insertion describes recognition output only.
- An orthographic match describes tokens equal under the comparison policy.
- Neither an exact match nor a mismatch proves that recitation was correct or
  incorrect.
- Confidence remains unavailable: this Whisper integration does not provide
  calibrated word-confidence values.

## Dataset and recording conditions

The service and persisted record model support multiple runs of the same
passage and future passage references without copying canonical text. The
screen captures self-reported labels for environment (quiet/moderate noise),
speaking speed, recording distance, and recitation style. These values are
metadata for later grouping only; the app does not measure them or synthesize
samples.

Real evaluation samples are created only when a user explicitly evaluates a
saved recording. Existing unit-test fixtures use synthetic transcripts and
fake providers, are explicitly test-only, and are never inserted into user
history or described as real model output. At this stage no participant
recording, annotation, held-out split, or real-world measurement exists.

## Reliability and privacy

- The Whisper adapter validates the local file, WAV header/chunks, supported
  PCM/float encoding, audio payload, and a 500 ms minimum before model loading.
- In-progress inference can be cancelled when the evaluation screen is left
  or the app becomes inactive. Failures are retained as failed history records.
- Recognition uses the existing local Whisper runtime. First use may download
  the model as documented in [Step 9](step-9-real-speech-recognition.md);
  recordings are not uploaded.
- The evaluation store retains transcripts and evaluation metadata locally.
  It does not copy or retain audio. Clearing app data removes this history.
- No model weights, new dependencies, cloud APIs, telemetry, or external
  evaluation data were added for Step 10.

## Verification and current evidence

Automated coverage includes WER and empty-input behavior, conservative Arabic
normalization, correct/substitution/deletion/insertion alignment, raw
transcript preservation, provider input and inference failures, missing or
mismatched recording references, repeated evaluation, persisted history
round-trips, and aggregate metrics. Tests use fake providers; they do not
download Whisper weights or assert model accuracy.

To run a real local evaluation, open Guided Recitation for Al-Fatiha, select
**Open recognition evaluation**, choose one of the passage's available saved
recordings, then press **Evaluate selected recording**. The first run explains
that model preparation may download the model. Review the displayed raw
transcript and WER as recognition-output comparison only.

The application has not been verified on physical Android hardware. No
real-world WER, per-condition comparison, model latency benchmark, or accuracy
claim is available until actual local recognition runs are collected and
reviewed.

## Recommended next stage and acceptance criteria

The next stage is a controlled, consented, teacher-reviewed Al-Fatiha
evaluation, not Tajweed scoring or automatic progression. Before drawing
conclusions:

1. Verify model download, local inference, cancellation, and repeat evaluation
   on representative Android devices.
2. Obtain consent and rights for a speaker-diverse set of real recordings;
   retain audio locally and document permitted use and retention.
3. Have qualified reviewers establish canonical transcript expectations and
   independently review uncertain cases; split results by speaker.
4. Record actual sample counts and report aggregate and per-recording WER,
   substitution/deletion/insertion counts, processing duration, and condition
   labels without inventing missing metadata.
5. Review false mismatches on valid recitations and normalization effects
   before making any user-facing accuracy statement.

Step 10 is ready as evaluation infrastructure when the app can evaluate a
selected local recording, retain a transparent run record, show raw transcript
and aligned metrics, and keep errors separate from pronunciation/Tajweed and
progression. These software acceptance criteria are implemented; real-world
and device evidence remains pending.
