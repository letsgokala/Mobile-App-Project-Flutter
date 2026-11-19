import 'recording_storage_contract.dart';
import 'recording_storage_stub.dart'
    if (dart.library.io) 'recording_storage_io.dart'
    as implementation;

export 'recording_storage_contract.dart';

RecordingStorage createRecordingStorage() =>
    implementation.createRecordingStorage();
