import 'audio_models.dart';

enum SavedRecordingStatus { available, missing }

enum RecordingOutcome { completed, interrupted }

class RecordingSessionReference {
  RecordingSessionReference({
    required this.sessionId,
    required this.surahNumber,
    required this.surahNameArabic,
    required this.startAyah,
    required this.endAyah,
  }) {
    if (sessionId.trim().isEmpty ||
        surahNumber < 1 ||
        surahNumber > 114 ||
        surahNameArabic.trim().isEmpty ||
        startAyah < 1 ||
        endAyah < startAyah) {
      throw ArgumentError('Recording session reference is invalid.');
    }
  }

  final String sessionId;
  final int surahNumber;
  final String surahNameArabic;
  final int startAyah;
  final int endAyah;
}

class SessionRecording {
  SessionRecording({
    required this.recordingId,
    required this.sessionId,
    required this.surahNumber,
    required this.surahNameArabic,
    required this.startAyah,
    required this.endAyah,
    required this.filePath,
    required this.createdAt,
    required this.duration,
    required this.sizeInBytes,
    required this.status,
    required this.outcome,
  }) {
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(recordingId) ||
        sessionId.trim().isEmpty ||
        surahNumber < 1 ||
        surahNumber > 114 ||
        surahNameArabic.trim().isEmpty ||
        startAyah < 1 ||
        endAyah < startAyah ||
        filePath.trim().isEmpty ||
        !createdAt.isUtc ||
        duration <= Duration.zero ||
        sizeInBytes <= 44) {
      throw ArgumentError('Saved recording metadata is invalid.');
    }
  }

  final String recordingId;
  final String sessionId;
  final int surahNumber;
  final String surahNameArabic;
  final int startAyah;
  final int endAyah;
  final String filePath;
  final DateTime createdAt;
  final Duration duration;
  final int sizeInBytes;
  final SavedRecordingStatus status;
  final RecordingOutcome outcome;

  SessionRecording withStatus(SavedRecordingStatus value) {
    return SessionRecording(
      recordingId: recordingId,
      sessionId: sessionId,
      surahNumber: surahNumber,
      surahNameArabic: surahNameArabic,
      startAyah: startAyah,
      endAyah: endAyah,
      filePath: filePath,
      createdAt: createdAt,
      duration: duration,
      sizeInBytes: sizeInBytes,
      status: value,
      outcome: outcome,
    );
  }
}

abstract interface class RecordingHistoryRepository {
  Future<List<SessionRecording>> listForPassage(
    RecordingSessionReference session,
  );

  Future<SessionRecording> save({
    required RecordingSessionReference session,
    required RecordedAudio clip,
    RecordingOutcome outcome = RecordingOutcome.completed,
  });

  Future<bool> fileExists(SessionRecording recording);

  Future<void> delete(SessionRecording recording);
}
