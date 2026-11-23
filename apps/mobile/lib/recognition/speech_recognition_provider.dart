import 'dart:io';

import 'package:flutter_whisper_ggml/flutter_whisper.dart';

enum SpeechRecognitionStage { downloadingModel, loadingModel, transcribing }

class SpeechRecognitionTranscript {
  const SpeechRecognitionTranscript({
    required this.text,
    required this.language,
    this.confidence,
  });

  final String text;
  final String language;

  /// Whisper token probabilities are not calibrated word confidence scores.
  final double? confidence;
}

abstract interface class SpeechRecognitionProvider {
  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  });
}

typedef WhisperSessionLoader =
    Future<FlutterWhisper> Function({
      required WhisperModelDownloadCallback onDownloadProgress,
      required void Function(int progress) onModelProgress,
    });

class OfflineWhisperSpeechRecognitionProvider
    implements SpeechRecognitionProvider {
  OfflineWhisperSpeechRecognitionProvider({WhisperSessionLoader? loadSession})
    : _loadSession = loadSession ?? _loadDefaultSession;

  final WhisperSessionLoader _loadSession;

  static Future<FlutterWhisper> _loadDefaultSession({
    required WhisperModelDownloadCallback onDownloadProgress,
    required void Function(int progress) onModelProgress,
  }) {
    return FlutterWhisper.loadModel(
      model: WhisperModels.baseQ5_1,
      config: const WhisperModelConfig(useGpu: false),
      onDownloadProgress: onDownloadProgress,
      onModelProgress: onModelProgress,
    );
  }

  @override
  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  }) async {
    final file = await _validateAudioFile(audioPath);
    final whisper = await _loadSession(
      onDownloadProgress: (progress) {
        onProgress?.call(
          SpeechRecognitionStage.downloadingModel,
          progress.percent,
        );
      },
      onModelProgress: (progress) {
        onProgress?.call(SpeechRecognitionStage.loadingModel, progress);
      },
    );
    try {
      onProgress?.call(SpeechRecognitionStage.transcribing, null);
      final result = await whisper.transcribeFile(
        file.path,
        config: const WhisperTranscribeConfig(language: 'ar', translate: false),
      );
      return SpeechRecognitionTranscript(
        text: result.text,
        language: result.language,
      );
    } finally {
      await whisper.dispose();
    }
  }

  Future<File> _validateAudioFile(String audioPath) async {
    if (audioPath.trim().isEmpty || !audioPath.toLowerCase().endsWith('.wav')) {
      throw const FormatException('Select a local WAV recording to analyze.');
    }
    final file = File(audioPath);
    if (!await file.exists()) {
      throw FileSystemException(
        'The selected recording file is missing.',
        audioPath,
      );
    }
    if (await file.length() <= 44) {
      throw const FormatException(
        'The selected WAV recording is empty or truncated.',
      );
    }
    final handle = await file.open();
    try {
      final header = await handle.read(12);
      if (header.length != 12 ||
          String.fromCharCodes(header.sublist(0, 4)) != 'RIFF' ||
          String.fromCharCodes(header.sublist(8, 12)) != 'WAVE') {
        throw const FormatException(
          'The selected file is not a valid WAV recording.',
        );
      }
    } finally {
      await handle.close();
    }
    return file;
  }
}
