import 'dart:io';

typedef DownloadProgressCallback = void Function(int downloadedBytes, int? totalBytes);

abstract interface class PackDownloadService {
  Future<File> download(Uri url, {DownloadProgressCallback? onProgress});
}
