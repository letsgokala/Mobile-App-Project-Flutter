abstract interface class RecordingStorage {
  Future<String> createRecordingPath();

  Future<int> byteLength(String path);

  Future<void> delete(String path);
}
