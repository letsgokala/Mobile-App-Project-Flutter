import 'dart:io';
import 'dart:typed_data';

class QuranAsrWaveform {
  const QuranAsrWaveform({
    required this.samples,
    required this.sampleRate,
    required this.duration,
  });

  final Float32List samples;
  final int sampleRate;
  final Duration duration;
}

class QuranAsrWavMetadata {
  const QuranAsrWavMetadata({
    required this.dataOffset,
    required this.dataLength,
    required this.duration,
  });

  final int dataOffset;
  final int dataLength;
  final Duration duration;
}

abstract final class QuranAsrWavDecoder {
  static const sampleRate = 16000;
  static const maxDuration = Duration(seconds: 450);
  static const minDuration = Duration(milliseconds: 500);

  static Future<QuranAsrWavMetadata> inspectFile(String audioPath) async {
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
    final handle = await file.open(mode: FileMode.read);
    try {
      final fileLength = await handle.length();
      final header = await handle.read(12);
      if (header.length != 12 ||
          String.fromCharCodes(header.sublist(0, 4)) != 'RIFF' ||
          String.fromCharCodes(header.sublist(8, 12)) != 'WAVE') {
        throw const FormatException('The selected file is not a valid WAV.');
      }
      final riffSize = ByteData.sublistView(header).getUint32(4, Endian.little);
      final riffEnd = riffSize + 8;
      if (riffEnd > fileLength || riffEnd < 12) {
        throw const FormatException('The WAV RIFF length is invalid.');
      }

      int? format;
      int? channels;
      int? inputRate;
      int? blockAlign;
      int? bitsPerSample;
      int? dataOffset;
      int? dataLength;
      var offset = 12;
      while (offset + 8 <= riffEnd) {
        await handle.setPosition(offset);
        final chunkHeader = await handle.read(8);
        if (chunkHeader.length != 8) {
          throw const FormatException('The WAV file has a truncated chunk.');
        }
        final chunkName = String.fromCharCodes(chunkHeader.sublist(0, 4));
        final chunkLength = ByteData.sublistView(
          chunkHeader,
        ).getUint32(4, Endian.little);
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
          if (formatBytes.length != 16) {
            throw const FormatException('The WAV format chunk is truncated.');
          }
          final data = ByteData.sublistView(formatBytes);
          format = data.getUint16(0, Endian.little);
          channels = data.getUint16(2, Endian.little);
          inputRate = data.getUint32(4, Endian.little);
          blockAlign = data.getUint16(12, Endian.little);
          bitsPerSample = data.getUint16(14, Endian.little);
        } else if (chunkName == 'data' && dataOffset == null) {
          dataOffset = chunkStart;
          dataLength = chunkLength;
        }
        offset = chunkStart + chunkLength + (chunkLength.isOdd ? 1 : 0);
      }

      if (format != 1 ||
          channels != 1 ||
          inputRate != sampleRate ||
          bitsPerSample != 16 ||
          blockAlign != 2 ||
          dataOffset == null ||
          dataLength == null ||
          dataLength == 0 ||
          dataLength.isOdd) {
        throw const FormatException(
          'Unsupported WAV format. Quran ASR requires mono 16 kHz PCM16.',
        );
      }
      final durationMicros =
          dataLength * Duration.microsecondsPerSecond ~/ (sampleRate * 2);
      if (durationMicros < minDuration.inMicroseconds) {
        throw const FormatException(
          'The WAV recording is too short to evaluate (minimum 500 ms).',
        );
      }
      if (durationMicros > maxDuration.inMicroseconds) {
        throw const FormatException(
          'The WAV recording is longer than the 450-second evaluation limit.',
        );
      }
      if (dataOffset + dataLength > riffEnd) {
        throw const FormatException('The WAV audio data is truncated.');
      }
      return QuranAsrWavMetadata(
        dataOffset: dataOffset,
        dataLength: dataLength,
        duration: Duration(microseconds: durationMicros),
      );
    } finally {
      await handle.close();
    }
  }

  static Future<QuranAsrWaveform> decodeFile(String audioPath) async {
    final metadata = await inspectFile(audioPath);
    final handle = await File(audioPath).open(mode: FileMode.read);
    try {
      await handle.setPosition(metadata.dataOffset);
      final pcmBytes = await handle.read(metadata.dataLength);
      if (pcmBytes.length != metadata.dataLength) {
        throw const FormatException('The WAV audio data is truncated.');
      }
      final pcm = ByteData.sublistView(pcmBytes);
      final samples = Float32List(metadata.dataLength ~/ 2);
      for (var index = 0; index < samples.length; index++) {
        samples[index] = pcm.getInt16(index * 2, Endian.little) / 32768.0;
      }
      return QuranAsrWaveform(
        samples: samples,
        sampleRate: sampleRate,
        duration: metadata.duration,
      );
    } finally {
      await handle.close();
    }
  }
}
