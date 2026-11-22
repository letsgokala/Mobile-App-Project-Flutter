import 'package:flutter/foundation.dart';

import '../audio/recording_history_contract.dart';
import '../quran/quran_models.dart';
import 'arabic_transcript_comparison.dart';
import 'speech_recognition_provider.dart';

enum RecitationAnalysisStatus {
  idle,
  preparingModel,
  downloadingModel,
  loadingModel,
  transcribing,
  completed,
  noSpeech,
  failed,
}

class RecitationAnalysisController extends ChangeNotifier {
  RecitationAnalysisController({
    required QuranPassage passage,
    required SpeechRecognitionProvider provider,
  }) : _passage = passage,
       _provider = provider;

  final QuranPassage _passage;
  final SpeechRecognitionProvider _provider;

  RecitationAnalysisStatus _status = RecitationAnalysisStatus.idle;
  ArabicTranscriptComparison? _comparison;
  String? _errorMessage;
  String? _detectedLanguage;
  int? _progress;
  String? _recordingId;
  bool _disposed = false;

  RecitationAnalysisStatus get status => _status;
  ArabicTranscriptComparison? get comparison => _comparison;
  String? get errorMessage => _errorMessage;
  String? get detectedLanguage => _detectedLanguage;
  int? get progress => _progress;
  String? get recordingId => _recordingId;
  bool get isBusy =>
      _status == RecitationAnalysisStatus.preparingModel ||
      _status == RecitationAnalysisStatus.downloadingModel ||
      _status == RecitationAnalysisStatus.loadingModel ||
      _status == RecitationAnalysisStatus.transcribing;

  Future<void> analyze(SessionRecording recording) async {
    if (_disposed || isBusy) return;
    _comparison = null;
    _errorMessage = null;
    _detectedLanguage = null;
    _progress = null;
    _recordingId = recording.recordingId;
    if (_passage.surah.number != 1 || recording.surahNumber != 1) {
      _status = RecitationAnalysisStatus.failed;
      _errorMessage = 'Speech recognition is currently limited to Al-Fatiha.';
      notifyListeners();
      return;
    }
    if (recording.status != SavedRecordingStatus.available) {
      _status = RecitationAnalysisStatus.failed;
      _errorMessage = 'The selected recording is not available on this device.';
      notifyListeners();
      return;
    }

    _status = RecitationAnalysisStatus.preparingModel;
    notifyListeners();
    try {
      final transcript = await _provider.transcribeFile(
        recording.filePath,
        onProgress: (stage, progress) {
          if (_disposed) return;
          _status = switch (stage) {
            SpeechRecognitionStage.downloadingModel =>
              RecitationAnalysisStatus.downloadingModel,
            SpeechRecognitionStage.loadingModel =>
              RecitationAnalysisStatus.loadingModel,
            SpeechRecognitionStage.transcribing =>
              RecitationAnalysisStatus.transcribing,
          };
          _progress = progress;
          notifyListeners();
        },
      );
      if (_disposed) return;
      _detectedLanguage = transcript.language;
      if (transcript.text.trim().isEmpty) {
        _status = RecitationAnalysisStatus.noSpeech;
      } else {
        _comparison = ArabicTranscriptComparison.compare(
          passage: _passage,
          rawTranscript: transcript.text,
        );
        _status = RecitationAnalysisStatus.completed;
      }
    } catch (error) {
      if (_disposed) return;
      _errorMessage = 'Unable to analyze this recording: $error';
      _status = RecitationAnalysisStatus.failed;
    } finally {
      _progress = null;
      if (!_disposed) notifyListeners();
    }
  }

  void clear() {
    if (_disposed || isBusy) return;
    _status = RecitationAnalysisStatus.idle;
    _comparison = null;
    _errorMessage = null;
    _detectedLanguage = null;
    _progress = null;
    _recordingId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
