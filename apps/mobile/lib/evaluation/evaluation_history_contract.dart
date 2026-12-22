import 'recitation_evaluation_record.dart';

abstract interface class EvaluationHistoryRepository {
  Future<List<RecitationEvaluationRecord>> listForPassage({
    required int surahNumber,
    required List<int> ayahNumbers,
  });

  Future<void> append(RecitationEvaluationRecord record);
}
