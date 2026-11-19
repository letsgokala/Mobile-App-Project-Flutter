import 'audio_models.dart';
import 'recording_history_contract.dart';

RecordingHistoryRepository createRecordingHistoryRepository() =>
    const _UnsupportedRecordingHistoryRepository();

class _UnsupportedRecordingHistoryRepository
    implements RecordingHistoryRepository {
  const _UnsupportedRecordingHistoryRepository();

  @override
  Future<void> delete(SessionRecording recording) =>
      throw UnsupportedError('Local recording history is not supported here.');

  @override
  Future<bool> fileExists(SessionRecording recording) =>
      throw UnsupportedError('Local recording history is not supported here.');

  @override
  Future<List<SessionRecording>> listForPassage(
    RecordingSessionReference session,
  ) => throw UnsupportedError('Local recording history is not supported here.');

  @override
  Future<SessionRecording> save({
    required RecordingSessionReference session,
    required RecordedAudio clip,
    RecordingOutcome outcome = RecordingOutcome.completed,
  }) =>
      throw UnsupportedError('Local recording history is not supported here.');
}
