# Step 7: Recognition evaluation prototype

## Status and scope

Step 7 implements a model-independent evaluation harness for Al-Fatiha. It
provides structured sample metadata, recognition-result import, deterministic
mock results, word alignment, metrics, and Markdown reports.

This is evaluation infrastructure only:

- No recognition model or model SDK was downloaded or integrated.
- No recording was opened, captured, uploaded, or retained by this module.
- Simulated results are not recognition-accuracy evidence.
- Results do not connect to Guided Recitation progression.
- The canonical Quran fixture is read as the reference and is not modified.

The sample and report objects are in-memory Dart data structures. The
evaluation library has no dependency on the Quran repository, audio capture or
playback, Guided Recitation, network clients, or Tajweed assessment.

## Permission gate and candidate status

No candidate has cleared the Step 6 permission review. The source manifest
continues to mark both Quran-specific candidates as research-only:

- **TajweedFormer V4:** NPL-1.3 includes restrictions on model-powered paid
  features, use and retention of outputs, hosted use, revocation, and
  benchmarking a MueenApp-controlled model. Its exact SDK, telemetry, network,
  model-download, and Android distribution behavior still require review.
- **Quran Muaalem v3.2:** QML-1.0 and product conditions require review; rights
  for the exact weights, training data, and annotated audio are unresolved.
- **General Arabic ASR:** it may be a future text-recognition baseline, but
  must not be treated as a Hafs pronunciation or Tajweed judge.

The evaluation runner fails closed for model providers unless model-use,
benchmarking, Android-distribution, network/telemetry, and retention
permissions are current for both the provider and sample. Audio-backed samples
also require current recording consent, dataset rights, processing permission,
and retention permission. Imported model results are subject to sample-level
permission checks before they can be scored. These checks are implementation
safeguards, not legal advice or proof that a candidate's terms permit a
proposed use. The simulated provider does not read the sample's audio location.

See the [source manifest](source-manifest.yml), [permission checklist](legal-permission-checklist.md),
and [Step 6 feasibility report](step-6-speech-recognition-feasibility.md).

## Evaluation data model

`EvaluationDataset` groups uniquely identified samples under a dataset ID and
version. An `EvaluationSample` records:

- Surah and Ayah numbers, canonical source ID/version, and ordered canonical
  word IDs;
- anonymous speaker ID, recording ID, optional local audio location, and
  recording conditions;
- separate annotations with dimension, category, annotator/reviewer IDs,
  verification and uncertainty flags, and optional confidence;
- permission status for consent, dataset rights, processing, retention, model
  use, benchmarking, Android distribution, and network/telemetry review.

The dataset structure stores references and word IDs, not copied canonical
passage text. An evaluation caller resolves those IDs against its approved
canonical source and supplies ordered `ExpectedWord` values to an
`EvaluationCase`. The case checks that the resolved IDs and Ayah references
match the sample and that words remain in reading order. Tests read the
existing [Al-Fatiha fixture](../apps/mobile/assets/quran/al-fatiha.json);
there is no second Quran-text fixture.

The metadata supports real recordings, but this prototype contains no actual
recordings or participant data. Sample identifiers in tests are synthetic and
anonymous.

## Recognition result contract

The importable result has schema version 1 and includes:

- `status`: `complete`, `partial`, `abstained`, `unavailable`, or `invalid`;
- an ordered list of single-token recognized words, each with optional
  confidence in the closed interval `[0, 1]`;
- provider/model provenance and, for non-recognition outcomes, an explicit
  reason.

Malformed JSON, unknown statuses, invalid confidence values, contradictory
status/token combinations, or missing provenance become an explicit `invalid`
result; words are not silently dropped. The runner also rejects a result whose
provenance mode does not match the provider's declared mode. `unknown`
provenance cannot invoke a provider.

`MockRecognitionProvider` accepts only results marked `simulated`; an
unconfigured sample returns `unavailable`. The only provider implemented in
this step is that deterministic mock.

## Alignment, normalization, and metrics

The aligner uses word-level Levenshtein edit distance and reports ordered
exact-match, orthographic-match, substitution, deletion, and insertion
operations. It prefers a match first, then a substitution, deletion, or
insertion when backtracking ties. Partial results are treated as the beginning
of an ordered transcript; unrecognized reference words, including a missing
tail, are deletions.

Normalization is conservative:

- **Strict (default):** compares token strings exactly. It does not strip
  diacritics, unify letter forms, remove Quranic marks, normalize punctuation,
  or otherwise rewrite text.
- **Optional tatweel policy:** ignores only U+0640 during comparison. The
  original canonical and recognized tokens remain unchanged, and the outcome
  is labeled an orthographic match rather than an exact match.

Reported Word Error Rate is:

`(substitutions + deletions + insertions) / reference word count`

Only complete and partial outputs contribute to WER. Abstained, unavailable,
and invalid samples are excluded from that denominator and counted
separately. Abstention rate uses all samples in the run as its denominator.
Reports also include aggregate edit counts, per-word correctness/error rates,
the detailed alignment for each sample, partial/abstention/unavailable/invalid
counts, and supplied-confidence mean, Brier score, and 10-bin expected
calibration error when confidence values exist.

Confidence metrics describe supplied scores; they do not prove that the scores
are calibrated. Inserted words contribute to recognition confidence metrics
and edit counts, but cannot be attributed to an expected canonical word in
per-word statistics. Per-word rates use only evaluated complete/partial
occurrences.

### Do not conflate these labels

- **Orthographic difference:** a text-level difference under the selected
  normalization policy.
- **Recognition error:** an aligned token substitution, omission, or
  insertion.
- **Pronunciation error:** an acoustic/articulatory judgment requiring
  suitable audio evidence and qualified labels; this text evaluator cannot
  make it.
- **Tajweed error:** a separate expert-defined assessment; this evaluator
  cannot make it.

An ASR text mismatch alone does not establish a pronunciation or Tajweed
mistake. Conversely, an exact token match does not establish correct
pronunciation.

## Report generation

`EvaluationReport.renderMarkdown()` returns a human-readable report containing
run/dataset identity, result provenance, evaluated word-output source,
normalization policy, summary metrics, per-word statistics, per-sample
alignment, confidence statistics, and limitations. Simulated-only reports are
prominently labeled **SIMULATED — no real model output** and state that
simulated results are not evidence of real recognition accuracy. Mixed or
unknown provenance is labeled explicitly; a report with no complete or
partial output says so rather than implying a model produced scored words.

The library returns report text to its caller; it does not persist reports,
recordings, or model output.

## Architecture

```text
Approved canonical source
        │ resolve word IDs (outside evaluation library)
        ▼
EvaluationCase ── sample metadata + expected canonical words
        │
        ├── RecognitionProvider interface
        │        └── deterministic MockRecognitionProvider (only provider now)
        ▼
RecognitionResult import / validation
        ▼
WordAligner ── exact / orthographic / substitution / deletion / insertion
        ▼
EvaluationMetrics + EvaluationReport

Audio capture/playback ── not connected
Guided Recitation state ── not connected
Tajweed analysis ───────── not implemented
```

This boundary allows a future authorized provider to be added without making
the evaluation library depend on Flutter widgets, local audio services,
recitation progression, or Tajweed policy. An authorized result provider must
declare provenance and permissions; it must not replace the canonical
reference.

## Deterministic examples

Tests use the canonical fixture for expected word order, then deterministic
recognition outputs:

| Case | Expected evaluator outcome |
|---|---|
| Exact Al-Fatiha token sequence | All exact matches; WER 0 |
| One token replaced | One substitution |
| One token omitted | One deletion |
| One extra token | One insertion |
| Combined replacement, omission, and insertion | Each edit counted separately |
| Prefix-only partial result | Matched prefix plus deletions for the missing reference tail |
| Empty complete result | All reference words deleted; WER 1 |
| Low-confidence token | Confidence is reported; it is not automatically converted to an abstention |
| Abstained, unavailable, or invalid result | Status counted separately and excluded from WER |

For example, the synthetic token sequences `A B C` and `A X C` produce one
substitution and WER `1/3`. This is an algorithm example, not a Quran sample
or a model result.

## Risks and limitations

- No real ASR result, audio sample, or recognition accuracy was evaluated.
- Word-level alignment cannot assess phonemes, timestamps, vowel quality,
  pronunciation, or Tajweed.
- Partial results are assumed to start at the beginning of the expected
  passage; there is no speech segmentation or temporal alignment.
- Strict token comparison intentionally counts diacritic and orthographic
  differences as substitutions unless the optional tatweel-only policy
  applies. This is not a scholarly judgment about accepted recitation.
- Confidence metrics need sufficient real, independently annotated output to
  be meaningful; deterministic fixtures cannot validate calibration.
- Permission status values must be maintained from actual legal/consent
  records by a future data-collection workflow. The prototype does not verify
  external documents.
- Candidate licensing, dataset/audio rights, Android terms, telemetry,
  resource use, and teacher-reviewed acceptance criteria remain blockers.

## Difficulty and next work

The model-independent alignment and report harness is **moderate** engineering
work and is implemented. Producing a defensible evaluation set is **high**
difficulty because it requires informed consent, rights clearance, diverse
Hafs speakers, secure handling, double annotation, qualified adjudication, and
speaker-disjoint evaluation. A production on-device recognition integration
is also **high** difficulty until candidate permissions, Android compatibility,
device resources, confidence behavior, and false-positive performance are
verified.

Recommended sequence:

1. Keep recognition disconnected from Guided Recitation progression.
2. Resolve candidate-model and dataset/audio rights in writing; update the
   manifest and checklist only with verified terms.
3. Have qualified Hafs teachers approve the annotation guide and accepted
   variation policy.
4. Collect a consented, speaker-diverse Al-Fatiha set with correct recitations
   and controlled omission/substitution/insertion examples. Independently
   annotate expected sequence, error category, uncertainty, and reviewer
   decision. These controlled examples supplement, not replace, naturally
   occurring learner recordings and teacher review.
5. Split by speaker into development, validation, and held-out test sets.
   Measure WER and substitution/deletion/insertion counts, per-word error
   rates, abstention, confidence calibration, alignment error where
   timestamps exist, and false-positive error detection on valid recitations.
6. Require qualified teachers to review false positives, disputed examples,
   annotation agreement, and feedback language before making any learner-facing
   claim.
7. Make a separate go/no-go decision before implementing or connecting an
   authorized model provider.

## Go / no-go

- **Go:** use and extend this model-independent, simulated evaluation
  infrastructure; prepare the rights and annotation process.
- **No-go:** download, run, bundle, benchmark, or integrate TajweedFormer or
  Quran Muaalem until their exact model, dataset, output-retention,
  benchmarking, Android, network/telemetry, and product permissions are
  resolved.
- **No-go:** connect recognition to word progression or present recognition as
  pronunciation/Tajweed assessment based on this prototype.

The next stage is permissioned evaluation-data preparation and legal review,
not model integration.
