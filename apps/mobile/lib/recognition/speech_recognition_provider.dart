import 'dart:typed_data';
import 'dart:io';

import 'package:flutter_whisper_ggml/flutter_whisper.dart';

enum SpeechRecognitionStage { downloadingModel, loadingModel, transcribing }

class RecognitionEngineDescriptor {
  const RecognitionEngineDescriptor({
    required this.id,
    required this.name,
    required this.version,
    this.modelDownloadSizeInBytes,
  });

  final String id;
  final String name;
  final String version;
  final int? modelDownloadSizeInBytes;
}

class SpeechRecognitionTranscript {
  const SpeechRecognitionTranscript({
    required this.text,
    required this.language,
    this.confidence,
    this.processingDuration,
    this.modelPreparationDuration,
    this.rawModelOutput,
    this.rawTokens = const [],
    this.tokenTimestamps = const [],
  });

  final String text;
  final String language;

  /// Null when the engine does not provide calibrated transcript confidence.
  final double? confidence;
  final Duration? processingDuration;
  final Duration? modelPreparationDuration;
  final String? rawModelOutput;
  final List<String> rawTokens;
  final List<double> tokenTimestamps;
}

abstract interface class SpeechRecognitionProvider {
  RecognitionEngineDescriptor get descriptor;

  Future<SpeechRecognitionTranscript> transcribeFile(
    String audioPath, {
    void Function(SpeechRecognitionStage stage, int? progress)? onProgress,
  });

  Future<void> cancel();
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
  FlutterWhisper? _activeWhisper;
  bool _running = false;
  bool _cancelRequested = false;

  @override
  RecognitionEngineDescriptor get descriptor =>
      const RecognitionEngineDescriptor(
        id: 'whisper-base-q5_1',
        name: 'Whisper Base Q5_1',
        version: 'ggml-base-q5_1',
        modelDownloadSizeInBytes: 59707625,
      );

  @override
  Future<void> cancel() async {
    _cancelRequested = true;
    _activeWhisper?.cancel();
  }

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
    if (_running) throw StateError('Speech recognition is already running.');
    _running = true;
    _cancelRequested = false;
    FlutterWhisper? whisper;
    final preparationStopwatch = Stopwatch()..start();
    try {
      final file = await _validateAudioFile(audioPath);
      whisper = await _loadSession(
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
      preparationStopwatch.stop();
      if (_cancelRequested) {
        throw StateError('Speech recognition was interrupted.');
      }
      _activeWhisper = whisper;
      onProgress?.call(SpeechRecognitionStage.transcribing, null);
      final stopwatch = Stopwatch()..start();
      final result = await whisper.transcribeFile(
        file.path,
        config: const WhisperTranscribeConfig(language: 'ar', translate: false),
      );
      stopwatch.stop();
      if (_cancelRequested) {
        throw StateError('Speech recognition was interrupted.');
      }
      return SpeechRecognitionTranscript(
        text: result.text,
        language: result.language,
        processingDuration: stopwatch.elapsed,
        modelPreparationDuration: preparationStopwatch.elapsed,
        rawModelOutput: result.text,
      );
    } finally {
      preparationStopwatch.stop();
      _activeWhisper = null;
      _running = false;
      if (whisper != null) await whisper.dispose();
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
    final fileLength = await file.length();
    if (fileLength <= 44) {
      throw const FormatException(
        'The selected WAV recording is empty or truncated.',
      );
    }
    final handle = await file.open(mode: FileMode.read);
    try {
      final header = await handle.read(12);
      if (header.length != 12 ||
          String.fromCharCodes(header.sublist(0, 4)) != 'RIFF' ||
          String.fromCharCodes(header.sublist(8, 12)) != 'WAVE') {
        throw const FormatException(
          'The selected file is not a valid WAV recording.',
        );
      }
      final headerData = ByteData.sublistView(header);
      final riffEnd = headerData.getUint32(4, Endian.little) + 8;
      if (riffEnd > fileLength || riffEnd < 12) {
        throw const FormatException('The WAV RIFF length is invalid.');
      }

      int? format;
      int? channels;
      int? sampleRate;
      int? blockAlign;
      int? bitsPerSample;
      int? dataLength;
      var offset = 12;
      while (offset + 8 <= riffEnd) {
        await handle.setPosition(offset);
        final chunkHeader = await handle.read(8);
        if (chunkHeader.length != 8) {
          throw const FormatException('The WAV file has a truncated chunk.');
        }
        final chunkData = ByteData.sublistView(chunkHeader);
        final chunkName = String.fromCharCodes(chunkHeader.sublist(0, 4));
        final chunkLength = chunkData.getUint32(4, Endian.little);
        final chunkStart = offset + 8;
        if (chunkLength > riffEnd - chunkStart) {
          throw const FormatException('The WAV file has a truncated chunk.');
        }
        if (chunkName == 'fmt ') {
          if (chunkLength < 16) {
            throw const FormatException('The WAV format chunk is invalid.');
          }
          await handle.setPosition(chunkStart);
          final formatBytes = await handle.read(16);
          final formatData = ByteData.sublistView(formatBytes);
          format = formatData.getUint16(0, Endian.little);
          channels = formatData.getUint16(2, Endian.little);
          sampleRate = formatData.getUint32(4, Endian.little);
          blockAlign = formatData.getUint16(12, Endian.little);
          bitsPerSample = formatData.getUint16(14, Endian.little);
        } else if (chunkName == 'data') {
          dataLength = chunkLength;
        }
        offset = chunkStart + chunkLength + (chunkLength.isOdd ? 1 : 0);
      }

      if (format == null ||
          channels == null ||
          sampleRate == null ||
          blockAlign == null ||
          bitsPerSample == null ||
          dataLength == null ||
          channels < 1 ||
          channels > 32 ||
          sampleRate < 1000 ||
          sampleRate > 384000 ||
          dataLength == 0) {
        throw const FormatException(
          'The WAV file is missing supported format or audio data.',
        );
      }
      final bytesPerSample = bitsPerSample ~/ 8;
      final isPcm = format == 1 && (bitsPerSample == 16 || bitsPerSample == 32);
      final isFloat = format == 3 && bitsPerSample == 32;
      final frameSize = bytesPerSample * channels;
      if ((!isPcm && !isFloat) ||
          blockAlign != frameSize ||
          dataLength % frameSize != 0) {
        throw const FormatException(
          'Unsupported WAV encoding. Use PCM16 WAV audio.',
        );
      }
      final durationMicros =
          (dataLength ~/ blockAlign) *
          Duration.microsecondsPerSecond ~/
          sampleRate;
      if (durationMicros < const Duration(milliseconds: 500).inMicroseconds) {
        throw const FormatException(
          'The WAV recording is too short to evaluate (minimum 500 ms).',
        );
      }
    } finally {
      await handle.close();
    }
    return file;
  }
}
