import 'evaluation_history_contract.dart';
import 'evaluation_history_stub.dart'
    if (dart.library.io) 'evaluation_history_io.dart'
    as implementation;

export 'evaluation_history_contract.dart';

EvaluationHistoryRepository createEvaluationHistoryRepository() =>
    implementation.createEvaluationHistoryRepository();
