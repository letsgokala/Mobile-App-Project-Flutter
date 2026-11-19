import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'recording_storage_contract.dart';

RecordingStorage createRecordingStorage() => _IoRecordingStorage();

class _IoRecordingStorage implements RecordingStorage {
  static var _nextId = 0;

  @override
  Future<int> byteLength(String path) async {
    final file = File(path);
    if (!await file.exists()) return 0;
    return file.length();
  }

  @override
  Future<String> createRecordingPath() async {
    final directory = await getTemporaryDirectory();
    final id = DateTime.now().microsecondsSinceEpoch;
    return '${directory.path}/mueen_recitation_${id}_${_nextId++}.wav';
  }

  @override
  Future<void> delete(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }
}
