import 'recording_storage_contract.dart';

RecordingStorage createRecordingStorage() => _UnsupportedRecordingStorage();

class _UnsupportedRecordingStorage implements RecordingStorage {
  @override
  Future<int> byteLength(String path) =>
      throw UnsupportedError('Local audio files are not supported here.');

  @override
  Future<String> createRecordingPath() =>
      throw UnsupportedError('Local audio files are not supported here.');

  @override
  Future<void> delete(String path) =>
      throw UnsupportedError('Local audio files are not supported here.');
}
