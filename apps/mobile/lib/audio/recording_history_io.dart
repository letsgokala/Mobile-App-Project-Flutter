import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import 'audio_models.dart';
import 'recording_history_contract.dart';

RecordingHistoryRepository createRecordingHistoryRepository() =>
    FileRecordingHistoryRepository();

class FileRecordingHistoryRepository implements RecordingHistoryRepository {
  FileRecordingHistoryRepository({Directory? rootDirectory})
    : _providedRootDirectory = rootDirectory;

  static const _manifestFileName = 'recordings.json';
  static const _schemaVersion = 1;
  static const _minimumWavSize = 44;
  static const _minimumDuration = Duration(milliseconds: 500);
  static final _recordingIdPattern = RegExp(r'^[a-zA-Z0-9_-]+$');
  static final _random = Random.secure();

  final Directory? _providedRootDirectory;

  @override
  Future<List<SessionRecording>> listForPassage(
    RecordingSessionReference session,
  ) async {
    final directory = await _libraryDirectory();
    final records = await _readRecords(directory);
    final matches = records.where(
      (record) =>
          record.surahNumber == session.surahNumber &&
          record.startAyah == session.startAyah &&
          record.endAyah == session.endAyah,
    );
    return List.unmodifiable(
      matches.toList()
        ..sort((left, right) => right.createdAt.compareTo(left.createdAt)),
    );
  }

  @override
  Future<SessionRecording> save({
    required RecordingSessionReference session,
    required RecordedAudio clip,
    RecordingOutcome outcome = RecordingOutcome.completed,
  }) async {
    if (clip.duration < _minimumDuration ||
        clip.sizeInBytes <= _minimumWavSize) {
      throw ArgumentError(
        'Recording must be at least 500 ms and contain audio data.',
      );
    }
    final source = File(clip.path);
    if (!await source.exists()) {
      throw FileSystemException('Recording file is missing.', clip.path);
    }
    final sourceSize = await source.length();
    if (sourceSize <= _minimumWavSize) {
      throw ArgumentError('Recording file contains no audio data.');
    }

    final directory = await _libraryDirectory();
    final records = await _readRecords(directory);
    final recordingId = await _newRecordingId(directory);
    final destination = File(_join(directory.path, '$recordingId.wav'));
    await source.copy(destination.path);
    final record = SessionRecording(
      recordingId: recordingId,
      sessionId: session.sessionId,
      surahNumber: session.surahNumber,
      surahNameArabic: session.surahNameArabic,
      startAyah: session.startAyah,
      endAyah: session.endAyah,
      filePath: destination.path,
      createdAt: DateTime.now().toUtc(),
      duration: clip.duration,
      sizeInBytes: sourceSize,
      status: SavedRecordingStatus.available,
      outcome: outcome,
    );

    try {
      await _writeRecords(directory, [record, ...records]);
    } catch (error, stackTrace) {
      try {
        await destination.delete();
      } catch (cleanupError) {
        Error.throwWithStackTrace(
          StateError(
            'Saving metadata failed ($error); audio cleanup failed ($cleanupError).',
          ),
          stackTrace,
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
    return record;
  }

  @override
  Future<bool> fileExists(SessionRecording recording) async {
    _validateRecordingId(recording.recordingId);
    final directory = await _libraryDirectory();
    return File(_recordingPath(directory, recording.recordingId)).exists();
  }

  @override
  Future<void> delete(SessionRecording recording) async {
    _validateRecordingId(recording.recordingId);
    final directory = await _libraryDirectory();
    final records = await _readRecords(directory);
    if (!records.any((record) => record.recordingId == recording.recordingId)) {
      throw StateError('Recording ${recording.recordingId} was not found.');
    }

    final audioFile = File(_recordingPath(directory, recording.recordingId));
    if (await audioFile.exists()) await audioFile.delete();
    await _writeRecords(
      directory,
      records
          .where((record) => record.recordingId != recording.recordingId)
          .toList(),
    );
  }

  Future<Directory> _libraryDirectory() async {
    final root =
        _providedRootDirectory ?? await getApplicationSupportDirectory();
    final directory = Directory(_join(root.path, 'mueen_recordings'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<List<SessionRecording>> _readRecords(Directory directory) async {
    final manifest = File(_join(directory.path, _manifestFileName));
    if (!await manifest.exists()) return const [];

    final decoded = jsonDecode(await manifest.readAsString());
    if (decoded is! Map ||
        decoded['schemaVersion'] != _schemaVersion ||
        decoded['recordings'] is! List) {
      throw const FormatException('Recording history manifest is invalid.');
    }
    final rawRecords = decoded['recordings'] as List;
    final records = <SessionRecording>[];
    final seenIds = <String>{};
    for (final rawRecord in rawRecords) {
      if (rawRecord is! Map) {
        throw const FormatException('Recording history entry is invalid.');
      }
      final record = await _decodeRecord(rawRecord, directory);
      if (!seenIds.add(record.recordingId)) {
        throw const FormatException(
          'Recording history contains duplicate IDs.',
        );
      }
      records.add(record);
    }
    return records;
  }

  Future<SessionRecording> _decodeRecord(Map raw, Directory directory) async {
    final id = raw['recordingId'];
    final sessionId = raw['sessionId'];
    final surahNumber = raw['surahNumber'];
    final surahNameArabic = raw['surahNameArabic'];
    final startAyah = raw['startAyah'];
    final endAyah = raw['endAyah'];
    final createdAtValue = raw['createdAt'];
    final durationMs = raw['durationMs'];
    final sizeInBytes = raw['sizeInBytes'];
    final outcomeValue = raw['outcome'];
    if (id is! String ||
        sessionId is! String ||
        surahNumber is! int ||
        surahNameArabic is! String ||
        startAyah is! int ||
        endAyah is! int ||
        createdAtValue is! String ||
        durationMs is! int ||
        sizeInBytes is! int ||
        outcomeValue is! String) {
      throw const FormatException(
        'Recording history entry has invalid fields.',
      );
    }
    final outcome = RecordingOutcome.values.where(
      (value) => value.name == outcomeValue,
    );
    if (outcome.isEmpty) {
      throw const FormatException('Recording outcome is invalid.');
    }
    _validateRecordingId(id);
    final createdAt = DateTime.tryParse(createdAtValue);
    if (createdAt == null || !createdAt.isUtc) {
      throw const FormatException('Recording timestamp is invalid.');
    }
    final path = _recordingPath(directory, id);
    return SessionRecording(
      recordingId: id,
      sessionId: sessionId,
      surahNumber: surahNumber,
      surahNameArabic: surahNameArabic,
      startAyah: startAyah,
      endAyah: endAyah,
      filePath: path,
      createdAt: createdAt,
      duration: Duration(milliseconds: durationMs),
      sizeInBytes: sizeInBytes,
      status: await File(path).exists()
          ? SavedRecordingStatus.available
          : SavedRecordingStatus.missing,
      outcome: outcome.single,
    );
  }

  Future<void> _writeRecords(
    Directory directory,
    List<SessionRecording> records,
  ) async {
    final manifest = File(_join(directory.path, _manifestFileName));
    final temporary = File(
      _join(
        directory.path,
        '$_manifestFileName.tmp-${_random.nextInt(1 << 32)}',
      ),
    );
    final json = {
      'schemaVersion': _schemaVersion,
      'recordings': records.map(_encodeRecord).toList(),
    };
    try {
      await temporary.writeAsString(jsonEncode(json), flush: true);
      await temporary.rename(manifest.path);
    } catch (error, stackTrace) {
      if (await temporary.exists()) await temporary.delete();
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Map<String, Object> _encodeRecord(SessionRecording record) => {
    'recordingId': record.recordingId,
    'sessionId': record.sessionId,
    'surahNumber': record.surahNumber,
    'surahNameArabic': record.surahNameArabic,
    'startAyah': record.startAyah,
    'endAyah': record.endAyah,
    'createdAt': record.createdAt.toIso8601String(),
    'durationMs': record.duration.inMilliseconds,
    'sizeInBytes': record.sizeInBytes,
    'outcome': record.outcome.name,
  };

  Future<String> _newRecordingId(Directory directory) async {
    while (true) {
      final timestamp = DateTime.now().toUtc().microsecondsSinceEpoch;
      final random = _random.nextInt(1 << 32).toRadixString(16);
      final id = '$timestamp-$random';
      if (!await File(_recordingPath(directory, id)).exists()) return id;
    }
  }

  void _validateRecordingId(String id) {
    if (!_recordingIdPattern.hasMatch(id)) {
      throw ArgumentError.value(id, 'recordingId', 'Invalid recording ID.');
    }
  }

  String _recordingPath(Directory directory, String id) {
    return _join(directory.path, '$id.wav');
  }

  String _join(String directory, String file) {
    return '$directory${Platform.pathSeparator}$file';
  }
}
