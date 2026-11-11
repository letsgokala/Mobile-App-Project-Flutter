# Roadmap Step 3: Recognition provider boundary

## Scope completed

This milestone establishes the first recognition-independent recitation
session boundary:

- a replaceable recognition provider interface;
- timestamped and confidence-bearing observations;
- a deterministic simulated provider for tests;
- a recitation state machine;
- reveal, correction, uncertain, retry, stop, and repetition-position rules;
- tests proving that uncertain or incorrect recognition does not advance;
- tests proving that repetition resets the reading position.

## Explicitly deferred

- real audio capture;
- streaming provider transport;
- phoneme recognition;
- forced alignment;
- Tajweed rule evaluation;
- provider SDK integration;
- word-level UI revelation;
- backend persistence.

## Verification

```bash
cd apps/mobile
dart format lib test
dart analyze
flutter test
```

The provider boundary is a software contract only. It is not proof of Quran
recognition accuracy and must not be presented as Tajweed assessment.
