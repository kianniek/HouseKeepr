import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'on_device_llm_storage_stub.dart';

OnDeviceLlmStorageBackend createOnDeviceLlmStorageBackend() {
  return _IoOnDeviceLlmStorageBackend();
}

class _IoOnDeviceLlmStorageBackend implements OnDeviceLlmStorageBackend {
  static final RegExp _safeFileNameRegex = RegExp(r'^[A-Za-z0-9._-]+$');
  static const int _maxDownloadBytes = 1024 * 1024 * 1024; // 1 GiB cap

  Future<Directory> _modelDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}food_llm');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _resolveFile(String fileName) async {
    if (!_safeFileNameRegex.hasMatch(fileName) || fileName.contains('..')) {
      throw ArgumentError.value(fileName, 'fileName', 'Invalid model filename');
    }
    final dir = await _modelDir();
    final dirPath = dir.resolveSymbolicLinksSync();
    final target = File('${dir.path}${Platform.pathSeparator}$fileName');
    final parentPath = target.parent.resolveSymbolicLinksSync();
    if (parentPath != dirPath) {
      throw ArgumentError.value(
        fileName,
        'fileName',
        'Resolved path escapes model directory',
      );
    }
    return target;
  }

  @override
  Future<bool> exists(String fileName) async {
    final file = await _resolveFile(fileName);
    return file.exists();
  }

  @override
  Future<int> fileSizeBytes(String fileName) async {
    final file = await _resolveFile(fileName);
    if (!await file.exists()) return 0;
    return file.length();
  }

  @override
  Future<bool> isBundledDeleted(String fileName) async {
    final marker = await _resolveFile('$fileName.deleted');
    return marker.exists();
  }

  @override
  Future<void> setBundledDeleted(String fileName, bool deleted) async {
    final marker = await _resolveFile('$fileName.deleted');
    if (deleted) {
      await marker.writeAsString('1');
    } else if (await marker.exists()) {
      await marker.delete();
    }
  }

  @override
  Future<void> downloadToFile({
    required String url,
    required String fileName,
    required void Function(int receivedBytes, int totalBytes) onProgress,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme.toLowerCase() != 'https') {
      throw ArgumentError.value(
        url,
        'url',
        'Only HTTPS model URLs are allowed',
      );
    }
    final target = await _resolveFile(fileName);
    final partFile = File('${target.path}.part');
    if (await partFile.exists()) {
      await partFile.delete();
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..idleTimeout = const Duration(seconds: 30);
    try {
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Model download failed with HTTP ${response.statusCode}.',
          uri: uri,
        );
      }

      final totalBytes = response.contentLength;
      if (totalBytes > _maxDownloadBytes) {
        throw HttpException(
          'Model file exceeds maximum allowed size.',
          uri: uri,
        );
      }
      var receivedBytes = 0;
      final sink = partFile.openWrite();
      try {
        await for (final chunk in response) {
          receivedBytes += chunk.length;
          if (receivedBytes > _maxDownloadBytes) {
            throw HttpException(
              'Model download exceeded maximum allowed size.',
              uri: uri,
            );
          }
          sink.add(chunk);
          onProgress(receivedBytes, totalBytes);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (await target.exists()) {
        await target.delete();
      }
      await partFile.rename(target.path);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> deleteFile(String fileName) async {
    final file = await _resolveFile(fileName);
    if (await file.exists()) {
      await file.delete();
    }
    final partFile = File('${file.path}.part');
    if (await partFile.exists()) {
      await partFile.delete();
    }
  }
}
