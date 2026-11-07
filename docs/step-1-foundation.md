# Roadmap Step 1: Foundation

## Scope

This milestone is complete when the repository has a reviewable foundation for
the later Flutter application and AI experiments. It includes no Step 2
behavior.

### Included

- repository boundaries and contributor entry point;
- source/licensing manifest;
- legal and scholarly permission checklist;
- exact Al-Fatiha Uthmani fixture from Tanzil;
- proposed Prisma persistence schema;
- a repeatable foundation validation script;
- documentation of verified facts, assumptions, and unresolved decisions.

### Explicitly deferred

- Flutter project generation and screens;
- simulated word revelation;
- audio recording;
- speech or phoneme recognition;
- Tajweed assessment logic;
- authentication, API implementation, and database migrations.

## Source verification

The fixture was obtained from Tanzil's download endpoint using:

`quranType=uthmani&outType=txt-2&marks=true&sajdah=true&tatweel=true&agree=true`

The source page states that the text may be distributed verbatim, must not be
changed, and requires Tanzil attribution and a link:
[Tanzil download and terms](https://tanzil.net/download/).

The fixture records the source URL, release information, retrieval date, and
SHA-256 checksum. It contains the seven ayahs of Surah 1 only. Its text must
not be normalized, transliterated, or edited in application code.

## Review checklist

- [ ] Confirm the exact Mushaf edition and page-layout rights before adding
  layout assets.
- [ ] Confirm redistribution terms for all Quran text, fonts, audio, and
  datasets with legal and qualified scholarly reviewers.
- [ ] Confirm a qualified Ustaz has reviewed the fixture and intended Hafs
  `an Asim scope.
- [ ] Record any source correction as a new version; never silently mutate a
  released fixture.
- [ ] Keep provider/model licenses separate from Quran-source permissions.

## Verification command

```bash
python3 scripts/validate_foundation.py
```

Expected result:

```text
Foundation validation passed: 7 Al-Fatiha ayahs and schema metadata verified.
```
