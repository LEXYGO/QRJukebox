import 'dart:io';
import 'dart:convert';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'package:qr_jukebox/domain/entities/installed_pack.dart';
import 'package:qr_jukebox/services/pack_download_service.dart';
import 'package:qr_jukebox/services/pack_install_service.dart';
import 'package:qr_jukebox/infrastructure/pack_metadata.dart';

class DefaultPackInstallService implements PackInstallService {
  final PackDownloadService downloadService;
  final Directory packsDirectory;

  static const defaultMaxArchiveSize = 2 << 30; // 2 GiB
  static const defaultMaxFileCount = 500;
  static const defaultMaxExtractedSize = 3 << 30; // 3 GiB
  static const defaultMaxFileSize = 100 << 20; // 100 MiB

  final int maxArchiveSize;
  final int maxFileCount;
  final int maxExtractedSize;
  final int maxFileSize;

  DefaultPackInstallService({
    required this.downloadService,
    required this.packsDirectory,
    this.maxArchiveSize = defaultMaxArchiveSize,
    this.maxFileCount = defaultMaxFileCount,
    this.maxExtractedSize = defaultMaxExtractedSize,
    this.maxFileSize = defaultMaxFileSize,
  });

  @override
  Future<InstalledPack> install({
    required Uri url,
    required String expectedChecksum,
    required String password,
    InstallProgressCallback? onProgress,
  }) async {
    final id = _getPackId(url);

    final stagingDirectory = await _createStagingDirectory(id);

    onProgress?.call('Downloading pack...');

    final archiveFile = await downloadService.download(
      url,
      onProgress: (downloaded, total) {
        final downloadedMb = (downloaded / (1024 * 1024)).toStringAsFixed(1);
        if (total != null && total > 0) {
          final totalMb = (total / (1024 * 1024)).toStringAsFixed(1);
          final percent = ((downloaded / total) * 100).clamp(0, 100).toInt();
          onProgress?.call('Downloading pack ($percent% · $downloadedMb / $totalMb MB)...');
        } else {
          onProgress?.call('Downloading pack ($downloadedMb MB)...');
        }
      },
    );

    final archiveSize = await archiveFile.length();

    try {
      if (archiveSize > maxArchiveSize) {
        throw FormatException('Pack archive exceeds maximum size');
      }

      onProgress?.call('Verifying SHA-256 checksum...');
      await _verifyChecksum(archiveFile, expectedChecksum);

      onProgress?.call('Extracting audio files...');
      await _extractArchive(
        archiveFile,
        stagingDirectory,
        password,
        onProgress: (extracted, total) {
          if (total != null && total > 0) {
            final percent = ((extracted / total) * 100).clamp(0, 100).toInt();
            onProgress?.call('Extracting files ($percent% · $extracted / $total)...');
          } else {
            onProgress?.call('Extracting files ($extracted)...');
          }
        },
      );

      await _writePackMetadata(
        directory: stagingDirectory,
        id: id,
        sourceUrl: url,
      );

      final destination = Directory(
        p.join(packsDirectory.path, id),
      );

      if (await destination.exists()) {
        throw FileSystemException(
          'Pack is already installed',
          destination.path,
        );
      }
      await stagingDirectory.rename(destination.path);

      final packName = await _readPackName(destination) ?? id;

      return InstalledPack(
        id: id,
        name: packName,
        directory: destination.path,
        sourceUrl: url,
      );
    } catch (_) {
      if (await stagingDirectory.exists()) {
        await stagingDirectory.delete(recursive: true);
      }
      rethrow;
    } finally {
      if (await archiveFile.exists()) {
        await archiveFile.delete();
      }
    }
  }

  String _getPackId(Uri url) {
    final filename = p.basename(url.path);

    if (!filename.endsWith('.qrj')) {
      throw FormatException('Invalid pack URL: $url');
    }

    return filename.substring(0, filename.length - 4);
  }

  Future<Directory> _createStagingDirectory(String id) async {
    await packsDirectory.create(recursive: true);

    final stagingDirectory = await packsDirectory.createTemp(
      '.$id-install-',
    );

    return stagingDirectory;
  }

  Future<void> _verifyChecksum(
    File archiveFile,
    String expectedChecksum,
  ) async {
    //TODO: Remove print for final build
    print('[PackInstall] Verifying SHA-256 checksum (streaming)...');
    final digest = await sha256.bind(archiveFile.openRead()).first;

    final checksum =
        base64Url.encode(digest.bytes.sublist(0, 16)).replaceAll('=', '');

    if (checksum != expectedChecksum) {
      throw FormatException('Pack checksum mismatch');
    }
  }

  Future<void> _extractArchive(
    File archiveFile,
    Directory destination,
    String password, {
    void Function(int extracted, int? total)? onProgress,
  }) async {
    final filePath = archiveFile.path;
    final destinationPath = p.normalize(p.absolute(destination.path));
    final limitMaxFileCount = maxFileCount;
    final limitMaxFileSize = maxFileSize;
    final limitMaxExtractedSize = maxExtractedSize;

    final receivePort = ReceivePort();

    await Isolate.spawn(_extractionWorker, [
      receivePort.sendPort,
      filePath,
      destinationPath,
      password,
      limitMaxFileCount,
      limitMaxFileSize,
      limitMaxExtractedSize,
    ]);

    await for (final message in receivePort) {
      if (message is Map<String, dynamic>) {
        final type = message['type'];
        if (type == 'progress') {
          onProgress?.call(message['extracted'] as int, message['total'] as int);
        } else if (type == 'done') {
          receivePort.close();
          break;
        } else if (type == 'password_error') {
          receivePort.close();
          throw ArchivePasswordException('Password error');
        } else if (type == 'error') {
          receivePort.close();
          final err = message['error'];
          throw err is String ? FormatException(err) : Exception(err.toString());
        }
      }
    }
  }

  static void _extractionWorker(List<dynamic> args) {
    final sendPort = args[0] as SendPort;
    final filePath = args[1] as String;
    final destinationPath = args[2] as String;
    final password = args[3] as String;
    final maxFileCount = args[4] as int;
    final maxFileSize = args[5] as int;
    final maxExtractedSize = args[6] as int;

    try {
      final input = InputFileStream(filePath);
      try {
        final archive = ZipDecoder().decodeStream(
          input,
          password: password,
          verify: true,
        );

        var fileCount = 0;
        var extractedSize = 0;
        final totalEntries = archive.where((e) => e.isFile).length;

        for (final entry in archive) {
          if (entry.isSymbolicLink) {
            throw 'Symbolic links are not allowed: ${entry.name}';
          }

          if (entry.name.contains('\\') || entry.name.contains('\u0000')) {
            throw 'Invalid path in pack archive: ${entry.name}';
          }

          final outputPath = p.normalize(
            p.join(destinationPath, entry.name),
          );

          if (p.isAbsolute(entry.name) ||
              (outputPath != destinationPath &&
                  !p.isWithin(destinationPath, outputPath))) {
            throw 'Invalid path in pack archive: ${entry.name}';
          }

          if (entry.isFile) {
            fileCount++;

            if (fileCount > maxFileCount) {
              throw 'Pack contains too many files';
            }

            if (entry.size > maxFileSize) {
              throw 'Pack contains an oversized file: ${entry.name}';
            }

            extractedSize += entry.size;

            if (extractedSize > maxExtractedSize) {
              throw 'Pack exceeds maximum extracted size';
            }

            final outputFile = File(outputPath);
            outputFile.parent.createSync(recursive: true);

            final output = OutputFileStream(outputFile.path);
            try {
              entry.writeContent(output);
            } finally {
              output.closeSync();
            }

            sendPort.send({
              'type': 'progress',
              'extracted': fileCount,
              'total': totalEntries > 0 ? totalEntries : fileCount,
            });
          } else {
            Directory(outputPath).createSync(recursive: true);
          }
        }
        sendPort.send({'type': 'done'});
      } finally {
        input.closeSync();
      }
    } catch (e) {
      if (e is ArchivePasswordException) {
        sendPort.send({'type': 'password_error'});
      } else {
        sendPort.send({'type': 'error', 'error': e.toString()});
      }
    }
  }

  Future<void> _writePackMetadata({
    required Directory directory,
    required String id,
    required Uri sourceUrl,
  }) async {
    final metadataFile = File(
      p.join(directory.path, packMetadataFileName),
    );

    Map<String, dynamic> metadata = {};
    if (await metadataFile.exists()) {
      try {
        metadata =
            jsonDecode(await metadataFile.readAsString()) as Map<String, dynamic>;

        final extractedUrlStr = metadata['sourceUrl'] as String?;
        if (extractedUrlStr != null && extractedUrlStr.isNotEmpty) {
          final extractedUri = Uri.parse(extractedUrlStr);
          if (extractedUri != sourceUrl) {
            throw FormatException(
              'Pack source URL mismatch: expected $sourceUrl but found $extractedUri',
            );
          }
        }
      } catch (e) {
        if (e is FormatException) rethrow;
      }
    }

    metadata['id'] = id;
    metadata['name'] = metadata['name'] ?? id;
    metadata['sourceUrl'] = sourceUrl.toString();
    metadata['tracks'] = metadata['tracks'] ?? {};

    await metadataFile.writeAsString(jsonEncode(metadata));
  }

  Future<String?> _readPackName(Directory directory) async {
    final metadataFile = File(
      p.join(directory.path, packMetadataFileName),
    );
    if (await metadataFile.exists()) {
      try {
        final json =
            jsonDecode(await metadataFile.readAsString()) as Map<String, dynamic>;
        return json['name'] as String?;
      } catch (_) {}
    }
    return null;
  }
}
