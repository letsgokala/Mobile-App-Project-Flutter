import 'evaluation_history_contract.dart';
import 'recitation_evaluation_record.dart';

EvaluationHistoryRepository createEvaluationHistoryRepository() =>
    _UnsupportedEvaluationHistoryRepository();

class _UnsupportedEvaluationHistoryRepository
    implements EvaluationHistoryRepository {
  @override
  Future<void> append(RecitationEvaluationRecord record) =>
      Future.error(UnsupportedError('Evaluation history is unavailable.'));

  @override
  Future<List<RecitationEvaluationRecord>> listForPassage({
    required int surahNumber,
    required List<int> ayahNumbers,
  }) => Future.error(UnsupportedError('Evaluation history is unavailable.'));
}
