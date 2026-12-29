import 'dart:async';
import 'dart:io';

import '../services/pack_download_service.dart';

typedef HttpClientFactory = HttpClient Function();

class HttpClientPackDownloadService implements PackDownloadService {
  final Directory downloadDirectory;
  final HttpClientFactory httpClientFactory;

  HttpClientPackDownloadService({
    required this.downloadDirectory,
    HttpClientFactory? httpClientFactory,
  }) : httpClientFactory = httpClientFactory ?? HttpClient.new;

  @override
  Future<File> download(Uri url, {DownloadProgressCallback? onProgress}) async {
    _validateUrl(url);

    final filename = url.pathSegments.last;
    final packId = filename.substring(0, filename.length - 4);

    if (!_isValidPackId(packId)) {
      throw FormatException('Invalid pack ID: $packId');
    }

    await downloadDirectory.create(recursive: true);

    final separator = Platform.pathSeparator;
    final targetFile = File(
      '${downloadDirectory.path}$separator$filename',
    );

    final temporaryFilePath =
        '${downloadDirectory.path}$separator.$packId-$filename.part';

    const maxRetries = 5;
    int attempt = 0;

    while (true) {
      attempt++;
      final temporaryFile = File(temporaryFilePath);

      final client = httpClientFactory()
        ..connectionTimeout = const Duration(seconds: 30);

      try {
        final request = await client.getUrl(url);

        var existingBytes = 0;
        if (await temporaryFile.exists()) {
          existingBytes = await temporaryFile.length();
          if (existingBytes > 0) {
            request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingBytes-');
          }
        }

        final response = await request.close();

        if (response.statusCode != HttpStatus.ok &&
            response.statusCode != HttpStatus.partialContent) {
          throw HttpException(
            'Pack download failed with HTTP ${response.statusCode}',
            uri: url,
          );
        }

        final isPartial = response.statusCode == HttpStatus.partialContent;
        if (!isPartial) {
          existingBytes = 0;
        }

        var downloadedBytes = existingBytes;
        int? totalContentLength;
        final contentLengthHeader =
            response.headers.value(HttpHeaders.contentLengthHeader);
        if (contentLengthHeader != null) {
          final len = int.tryParse(contentLengthHeader);
          if (len != null) {
            totalContentLength = isPartial ? existingBytes + len : len;
          }
        }

        final mode = isPartial ? FileMode.writeOnlyAppend : FileMode.writeOnly;
        final sink = temporaryFile.openWrite(mode: mode);

        await response.forEach((chunk) {
          downloadedBytes += chunk.length;
          sink.add(chunk);
          onProgress?.call(downloadedBytes, totalContentLength);
        });

        await sink.close();
        client.close(force: true);

        final totalSize = await temporaryFile.length();

        if (totalSize == 0) {
          throw HttpException(
            'Downloaded pack is empty',
            uri: url,
          );
        }

        if (await targetFile.exists()) {
          await targetFile.delete();
        }

        return await temporaryFile.rename(targetFile.path);
      } catch (e) {
        client.close(force: true);

        if (attempt < maxRetries &&
            (e is SocketException ||
                e is HttpException ||
                e is TimeoutException)) {
          await Future.delayed(Duration(seconds: attempt * 2));
          continue;
        }

        if (await temporaryFile.exists()) {
          await temporaryFile.delete();
        }
        rethrow;
      }
    }
  }

  void _validateUrl(Uri url) {
    if (url.scheme != 'https' && url.scheme != 'http') {
      throw FormatException(
        'Unsupported pack URL scheme: ${url.scheme}',
      );
    }

    if (url.host.isEmpty || url.pathSegments.isEmpty) {
      throw FormatException('Invalid pack URL: $url');
    }

    final filename = url.pathSegments.last;

    if (!filename.toLowerCase().endsWith('.qrj')) {
      throw FormatException(
        'Pack URL must point to a .qrj file',
      );
    }
  }

  bool _isValidPackId(String id) {
    return id.isNotEmpty &&
        id != '.' &&
        id != '..' &&
        RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]*$').hasMatch(id);
  }
}
