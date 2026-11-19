import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quran_recitation_mobile/audio/audio_models.dart';
import 'package:quran_recitation_mobile/audio/recording_history.dart';
import 'package:quran_recitation_mobile/audio/recording_history_io.dart';

void main() {
  late Directory rootDirectory;
  late File sourceFile;
  late RecordingHistoryRepository repository;

  setUp(() async {
    rootDirectory = await Directory.systemTemp.createTemp(
      'mueen-recording-history-test-',
    );
    sourceFile = File('${rootDirectory.path}/take.wav');
    await sourceFile.writeAsBytes(List<int>.generate(128, (index) => index));
    repository = FileRecordingHistoryRepository(rootDirectory: rootDirectory);
  });

  tearDown(() async {
    if (await rootDirectory.exists()) {
      await rootDirectory.delete(recursive: true);
    }
  });

  RecordingSessionReference session({
    String sessionId = 'session-alpha',
    int startAyah = 1,
    int endAyah = 7,
  }) {
    return RecordingSessionReference(
      sessionId: sessionId,
      surahNumber: 1,
      surahNameArabic: 'الفاتحة',
      startAyah: startAyah,
      endAyah: endAyah,
    );
  }

  RecordedAudio clip({Duration duration = const Duration(seconds: 4)}) {
    return RecordedAudio(
      path: sourceFile.path,
      duration: duration,
      sizeInBytes: 128,
    );
  }

  test(
    'saving creates unique metadata and associates passage and session',
    () async {
      final first = await repository.save(session: session(), clip: clip());
      final second = await repository.save(session: session(), clip: clip());
      final samePassage = await repository.listForPassage(
        session(sessionId: 'new-session'),
      );
      final otherPassage = await repository.listForPassage(
        session(sessionId: 'other', startAyah: 2, endAyah: 3),
      );

      expect(first.recordingId, isNot(second.recordingId));
      expect(first.sessionId, 'session-alpha');
      expect(first.surahNumber, 1);
      expect(first.startAyah, 1);
      expect(first.endAyah, 7);
      expect(first.duration, const Duration(seconds: 4));
      expect(first.createdAt.isUtc, isTrue);
      expect(first.status, SavedRecordingStatus.available);
      expect(await File(first.filePath).exists(), isTrue);
      expect(samePassage.map((recording) => recording.recordingId).toSet(), {
        first.recordingId,
        second.recordingId,
      });
      expect(otherPassage, isEmpty);
    },
  );

  test(
    'new history remains intact until its specific audio is deleted',
    () async {
      final first = await repository.save(session: session(), clip: clip());
      final second = await repository.save(session: session(), clip: clip());

      await repository.delete(first);

      expect(await File(first.filePath).exists(), isFalse);
      expect(await File(second.filePath).exists(), isTrue);
      expect(
        (await repository.listForPassage(
          session(),
        )).map((recording) => recording.recordingId),
        [second.recordingId],
      );
    },
  );

  test('history marks a missing local file instead of crashing', () async {
    final saved = await repository.save(session: session(), clip: clip());
    await File(saved.filePath).delete();

    final history = await repository.listForPassage(session());

    expect(history.single.recordingId, saved.recordingId);
    expect(history.single.status, SavedRecordingStatus.missing);
    expect(await repository.fileExists(history.single), isFalse);
  });

  test('empty and extremely short recordings are rejected', () async {
    await expectLater(
      repository.save(
        session: session(),
        clip: clip(duration: const Duration(milliseconds: 400)),
      ),
      throwsArgumentError,
    );
    await expectLater(
      repository.save(
        session: session(),
        clip: RecordedAudio(
          path: sourceFile.path,
          duration: const Duration(seconds: 1),
          sizeInBytes: 44,
        ),
      ),
      throwsArgumentError,
    );
    expect(await repository.listForPassage(session()), isEmpty);
  });

  test('interrupted outcome survives loading the local manifest', () async {
    final saved = await repository.save(
      session: session(),
      clip: clip(),
      outcome: RecordingOutcome.interrupted,
    );

    final loaded = await repository.listForPassage(session());

    expect(saved.outcome, RecordingOutcome.interrupted);
    expect(loaded.single.outcome, RecordingOutcome.interrupted);
  });
}
