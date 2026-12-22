import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import 'evaluation_history_contract.dart';
import 'recitation_evaluation_record.dart';

EvaluationHistoryRepository createEvaluationHistoryRepository() =>
    FileEvaluationHistoryRepository();

class FileEvaluationHistoryRepository implements EvaluationHistoryRepository {
  FileEvaluationHistoryRepository({Directory? rootDirectory})
    : _providedRootDirectory = rootDirectory;

  static const _manifestFileName = 'evaluations.json';
  static const _schemaVersion = 2;
  static final _random = Random.secure();

  final Directory? _providedRootDirectory;

  @override
  Future<List<RecitationEvaluationRecord>> listForPassage({
    required int surahNumber,
    required List<int> ayahNumbers,
  }) async {
    if (surahNumber < 1 || ayahNumbers.isEmpty) {
      throw ArgumentError('A valid passage reference is required.');
    }
    final records = await _readRecords(await _evaluationDirectory());
    final matches =
        records.where((record) {
          return record.canonicalReference.surahNumber == surahNumber &&
              _sameList(record.canonicalReference.ayahNumbers, ayahNumbers);
        }).toList()..sort(
          (left, right) => right.evaluatedAt.compareTo(left.evaluatedAt),
        );
    return List.unmodifiable(matches);
  }

  @override
  Future<void> append(RecitationEvaluationRecord record) async {
    final directory = await _evaluationDirectory();
    final records = await _readRecords(directory);
    if (records.any((existing) => existing.sampleId == record.sampleId)) {
      throw StateError('Evaluation ${record.sampleId} already exists.');
    }
    await _writeRecords(directory, [record, ...records]);
  }

  Future<Directory> _evaluationDirectory() async {
    final root =
        _providedRootDirectory ?? await getApplicationSupportDirectory();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}mueen_evaluations',
    );
    await directory.create(recursive: true);
    return directory;
  }

  Future<List<RecitationEvaluationRecord>> _readRecords(
    Directory directory,
  ) async {
    final manifest = File(_join(directory.path, _manifestFileName));
    if (!await manifest.exists()) return const [];
    final decoded = jsonDecode(await manifest.readAsString());
    if (decoded is! Map ||
        decoded['schemaVersion'] is! int ||
        (decoded['schemaVersion'] != 1 &&
            decoded['schemaVersion'] != _schemaVersion) ||
        decoded['evaluations'] is! List) {
      throw const FormatException('Evaluation history manifest is invalid.');
    }
    final seen = <String>{};
    final records = <RecitationEvaluationRecord>[];
    for (final raw in decoded['evaluations'] as List) {
      final record = RecitationEvaluationRecord.fromJson(raw);
      if (!seen.add(record.sampleId)) {
        throw const FormatException('Evaluation history has duplicate IDs.');
      }
      records.add(record);
    }
    return records;
  }

  Future<void> _writeRecords(
    Directory directory,
    List<RecitationEvaluationRecord> records,
  ) async {
    final manifest = File(_join(directory.path, _manifestFileName));
    final temporary = File(
      _join(
        directory.path,
        '$_manifestFileName.tmp-${_random.nextInt(1 << 32)}',
      ),
    );
    try {
      await temporary.writeAsString(
        jsonEncode({
          'schemaVersion': _schemaVersion,
          'evaluations': records.map((record) => record.toJson()).toList(),
        }),
        flush: true,
      );
      await temporary.rename(manifest.path);
    } catch (error, stackTrace) {
      if (await temporary.exists()) await temporary.delete();
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  bool _sameList(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }

  String _join(String directory, String file) =>
      '$directory${Platform.pathSeparator}$file';
}
