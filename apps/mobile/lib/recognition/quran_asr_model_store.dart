import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

const quranAsrSmallRevision = '89fa27a5f643fe6c565725f7869a7312337d9e3c';

const quranAsrSmallModel = QuranAsrModelAsset(
  fileName: 'model.int8.onnx',
  uri:
      'https://huggingface.co/Abdou/quran-asr-small/resolve/'
      '$quranAsrSmallRevision/model.int8.onnx',
  sizeInBytes: 36081762,
  sha256: '88f9df290d57b8890275d79187b77515aeeb12626a42bc76cbd0f8bfcaff00f0',
);

const quranAsrSmallTokens = QuranAsrModelAsset(
  fileName: 'tokens.txt',
  uri:
      'https://huggingface.co/Abdou/quran-asr-small/resolve/'
      '$quranAsrSmallRevision/tokens.txt',
  sizeInBytes: 180,
  sha256: '75b53814499cee84a07c7b7a318524d30bcaf84273c0f8b28a04176023e8c74f',
);

class QuranAsrModelAsset {
  const QuranAsrModelAsset({
    required this.fileName,
    required this.uri,
    required this.sizeInBytes,
    required this.sha256,
  });

  final String fileName;
  final String uri;
  final int sizeInBytes;
  final String sha256;
}

class QuranAsrModelFiles {
  const QuranAsrModelFiles({
    required this.modelPath,
    required this.tokensPath,
    required this.revision,
  });

  final String modelPath;
  final String tokensPath;
  final String revision;
}

abstract interface class QuranAsrModelStore {
  Future<QuranAsrModelFiles> ensureAvailable({
    void Function(int downloadedBytes, int totalBytes)? onProgress,
  });

  Future<void> cancel();
}

abstract interface class ModelAssetDownloader {
  Future<void> download({
    required Uri source,
    required File partialFile,
    required int expectedSize,
    required void Function(int downloadedBytes) onProgress,
  });

  Future<void> cancel();
}

class FileQuranAsrModelStore implements QuranAsrModelStore {
  FileQuranAsrModelStore({
    Directory? rootDirectory,
    ModelAssetDownloader? downloader,
    this.modelAsset = quranAsrSmallModel,
    this.tokensAsset = quranAsrSmallTokens,
    this.revision = quranAsrSmallRevision,
  }) : _rootDirectory = rootDirectory,
       _downloader = downloader ?? HttpModelAssetDownloader();

  final Directory? _rootDirectory;
  final ModelAssetDownloader _downloader;
  final QuranAsrModelAsset modelAsset;
  final QuranAsrModelAsset tokensAsset;
  final String revision;
  bool _isPreparing = false;

  @override
  Future<QuranAsrModelFiles> ensureAvailable({
    void Function(int downloadedBytes, int totalBytes)? onProgress,
  }) async {
    if (_isPreparing) {
      throw StateError('Quran ASR model preparation is already running.');
    }
    _isPreparing = true;
    try {
      final directory = await _modelDirectory();
      await directory.create(recursive: true);
      final totalBytes = modelAsset.sizeInBytes + tokensAsset.sizeInBytes;
      var completedBytes = 0;
      for (final asset in [tokensAsset, modelAsset]) {
        await _ensureAsset(
          directory,
          asset,
          onProgress: (receivedBytes) {
            onProgress?.call(completedBytes + receivedBytes, totalBytes);
          },
        );
        completedBytes += asset.sizeInBytes;
        onProgress?.call(completedBytes, totalBytes);
      }
      return QuranAsrModelFiles(
        modelPath: _join(directory.path, modelAsset.fileName),
        tokensPath: _join(directory.path, tokensAsset.fileName),
        revision: revision,
      );
    } finally {
      _isPreparing = false;
    }
  }

  @override
  Future<void> cancel() => _downloader.cancel();

  Future<Directory> _modelDirectory() async {
    final root = _rootDirectory ?? await getApplicationSupportDirectory();
    return Directory(
      _join(
        _join(root.path, 'mueen_models'),
        _join('quran_asr_small', revision),
      ),
    );
  }

  Future<void> _ensureAsset(
    Directory directory,
    QuranAsrModelAsset asset, {
    required void Function(int downloadedBytes) onProgress,
  }) async {
    final file = File(_join(directory.path, asset.fileName));
    if (await _isValid(file, asset)) return;
    if (await file.exists()) await file.delete();

    final partialFile = File('${file.path}.part');
    if (await _isValid(partialFile, asset)) {
      await partialFile.rename(file.path);
      return;
    }
    if (await partialFile.exists() &&
        await partialFile.length() >= asset.sizeInBytes) {
      await partialFile.delete();
    }

    await _downloader.download(
      source: Uri.parse(asset.uri),
      partialFile: partialFile,
      expectedSize: asset.sizeInBytes,
      onProgress: onProgress,
    );
    if (!await _isValid(partialFile, asset)) {
      if (await partialFile.exists()) await partialFile.delete();
      throw FormatException(
        'Downloaded ${asset.fileName} failed size or SHA-256 validation.',
      );
    }
    await partialFile.rename(file.path);
  }

  Future<bool> _isValid(File file, QuranAsrModelAsset asset) async {
    if (!await file.exists() || await file.length() != asset.sizeInBytes) {
      return false;
    }
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString() == asset.sha256;
  }

  String _join(String left, String right) =>
      '$left${Platform.pathSeparator}$right';
}

class HttpModelAssetDownloader implements ModelAssetDownloader {
  HttpClient? _activeClient;

  @override
  Future<void> download({
    required Uri source,
    required File partialFile,
    required int expectedSize,
    required void Function(int downloadedBytes) onProgress,
  }) async {
    if (_activeClient != null) {
      throw StateError('A model asset download is already running.');
    }
    if (source.scheme != 'https') {
      throw ArgumentError.value(source, 'source', 'HTTPS is required.');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    _activeClient = client;
    try {
      final existingBytes = await partialFile.exists()
          ? await partialFile.length()
          : 0;
      final request = await client.getUrl(source);
      if (existingBytes > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingBytes-');
      }
      final response = await request.close();
      if (response.redirects.any(
        (redirect) => redirect.location.scheme != 'https',
      )) {
        throw const FormatException(
          'Model download redirected away from HTTPS.',
        );
      }

      var append = false;
      if (response.statusCode == HttpStatus.partialContent) {
        final range = response.headers.value(HttpHeaders.contentRangeHeader);
        final match = range == null
            ? null
            : RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(range);
        if (existingBytes == 0 ||
            match == null ||
            int.parse(match.group(1)!) != existingBytes ||
            int.parse(match.group(3)!) != expectedSize) {
          throw const FormatException(
            'Model server returned an invalid resumed-download range.',
          );
        }
        append = true;
      } else if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Model download failed with HTTP ${response.statusCode}.',
          uri: source,
        );
      }

      final sink = partialFile.openWrite(
        mode: append ? FileMode.append : FileMode.write,
      );
      var downloadedBytes = append ? existingBytes : 0;
      try {
        await for (final chunk in response) {
          if (downloadedBytes + chunk.length > expectedSize) {
            throw const FormatException(
              'Model download exceeded the expected file size.',
            );
          }
          sink.add(chunk);
          downloadedBytes += chunk.length;
          onProgress(downloadedBytes);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
    } finally {
      client.close(force: false);
      _activeClient = null;
    }
  }

  @override
  Future<void> cancel() async {
    _activeClient?.close(force: true);
    _activeClient = null;
  }
}
