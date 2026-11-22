# Step 8: Real recitation capture and session integration

## Scope and boundaries

Guided Recitation now provides a practical, local Al-Fatiha recording workflow.
The user explicitly starts and stops each take, can pause/resume, listen back,
and delete a selected attempt. Recording remains separate from the simulated
recognition controls and the recitation state machine.

- A recording never reveals words, marks an answer correct/incorrect, advances
  an ayah, or produces pronunciation or Tajweed feedback.
- Simulated controls are visibly labeled **DEMO / SIMULATION** and remain
  available in their separate mode.
- No recognition model, network request, audio upload, analytics, or server
  storage was added. The canonical Quran fixture is unchanged.

## User flow

1. Select the Al-Fatiha passage in the app.
2. Choose **Record audio** in Guided Recitation.
3. Press **Start recording**. Only then does the app request microphone access.
4. Recite, optionally pause/resume, and press **Stop recording**.
5. The accepted take is saved as a new local attempt and can be selected,
   replayed, paused, sought, or deleted. A subsequent take receives its own ID
   and does not overwrite prior attempts.

The interface shows a live recording indicator and elapsed time, stopped-take
duration, playback status/progress, permission and capture errors, and a
passage-specific attempt history. Tapping the history's play or delete controls
operates on that one attempt. Deletion requires confirmation and removes both
the local WAV and its metadata entry.

Recordings shorter than 500 ms or without audio payload are rejected. The
recorder continues to request the existing mono, 16 kHz WAV configuration.
That format is not represented as an ASR-validated or recognition-ready
format.

## Local history and metadata

The existing `path_provider` dependency supplies the app-private support
directory. The history repository stores files under
`mueen_recordings/`, with a `recordings.json` manifest and one uniquely named
WAV per attempt. It copies a completed temporary take into this directory and
atomically replaces the manifest; the temporary copy is removed after a
successful save.

Each entry records:

- unique recording and recitation-session IDs;
- Surah number/name and inclusive Ayah range;
- UTC creation time, duration, byte size, file availability, and whether the
  take was completed or interrupted.

The manifest stores references and metadata, not Quran text. History is
filtered by Surah and Ayah range, so attempts remain visible for that passage
across later visits; the session ID still identifies the session that created
each attempt. Missing audio files are marked unavailable rather than treated
as playable. File paths are derived from validated IDs when loading or
deleting, rather than trusted from manifest contents.

Saved takes remain in app-private storage until the user deletes them or app
data is cleared/uninstalled. There is no cloud copy. A take that has not been
stopped/saved is temporary and is discarded if the Guided Recitation screen is
closed. Users should stop a take before leaving if they want to keep it.

## Permissions and lifecycle

The existing Android `RECORD_AUDIO` permission is unchanged. The permission
request is initiated by the explicit Start action; denial, permanent denial,
restriction, and recorder initialization errors are distinct visible states.
Permanent denial offers a link to app settings. The app does not start capture
before permission is granted and does not run a background recording service.

Playback is stopped before capture starts; capture and playback cannot run
simultaneously. When the app leaves the foreground, the active capture is
stopped and retained as an interrupted attempt if a valid clip is available.
Unexpected recorder stop events follow the same interrupted-save path. Screen
closure cancels an active unsaved take and releases recorder/player resources;
already saved attempts are preserved. Save failures leave the take available
for an in-screen save retry, and history/file failures are reported in the UI.

## Architecture

```text
GuidedRecitationScreen
  ├─ existing GuidedRecitationController / RecitationSession
  │    └─ demo-only simulated events can reveal words
  └─ RecitationAudioController
       ├─ AudioCaptureService + permission gateway
       ├─ AudioPlaybackService
       └─ RecordingHistoryRepository
            └─ app-private WAV files + JSON manifest
```

`RecordingSessionReference` and `SessionRecording` are defined separately
from the canonical Quran models. The audio controller persists and selects
attempts but does not call either recognition provider or mutate the
recitation session. The history repository uses the existing local-storage
dependency; no database package or platform permission was added.

## Tests

The automated tests use fake microphone, playback, and history dependencies
where hardware is not available. They cover:

- permission denial and permanent denial without recorder start;
- start, pause, resume, stop, initialization/stop failure, cancellation, and
  empty/short recording rejection;
- unique attempt metadata, passage/session association, reload, missing files,
  deletion, and interrupted outcomes;
- playback state/completion/failure and recording/playback mutual exclusion;
- saving and retrying an unsaved take, lifecycle interruption, history
  selection/deletion, and resource cleanup on navigation;
- widget-level recording/replay with no word reveal or recitation progression,
  plus the still-working DEMO / SIMULATION path.

These are behavior tests with fakes, not evidence of physical microphone or
speaker operation. No Android device/emulator was available for this
implementation; physical recording and playback remain unverified.

## Verification commands

Run in `apps/mobile`:

```bash
dart format --output=none --set-exit-if-changed lib test
dart analyze
flutter test
flutter build apk --debug
```

Run from the repository root:

```bash
python3 scripts/validate_foundation.py
git diff --check
```

## Limitations and next work

- Recording and playback are enabled only for the existing Android target;
  other targets retain simulated practice.
- Local retention is intentionally explicit-delete based, with no quota,
  export, backup, or automatic age-based cleanup.
- A saved file can become unavailable if app data is removed or storage is
  damaged; the history reports missing files and permits deleting their stale
  entry.
- Audio duration/format behavior still needs physical-device verification.
- No Quran recognition, speech correctness judgment, Tajweed evaluation, or
  progression based on audio exists.

Step 9 adds a separate experimental Whisper transcript prototype; see
[Step 9 real speech-recognition](step-9-real-speech-recognition.md). Physical
Android verification of permission prompts, capture, app-background
interruption, local retention, replay, model download, and offline inference is
still required before making reliability or accuracy claims.
