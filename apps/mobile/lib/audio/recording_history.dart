import 'recording_history_contract.dart';
import 'recording_history_stub.dart'
    if (dart.library.io) 'recording_history_io.dart'
    as implementation;

export 'recording_history_contract.dart';

RecordingHistoryRepository createRecordingHistoryRepository() =>
    implementation.createRecordingHistoryRepository();
