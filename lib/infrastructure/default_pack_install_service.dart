import 'dart:io';
import 'dart:convert';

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
    final input = InputFileStream(archiveFile.path);

    try {
      final archive = ZipDecoder().decodeStream(
        input,
        password: password,
        verify: true,
      );

      final destinationPath = p.normalize(
        p.absolute(destination.path),
      );

      var fileCount = 0;
      var extractedSize = 0;
      final totalEntries = archive.length;

      for (final entry in archive) {
        if (entry.isSymbolicLink) {
          throw FormatException(
            'Symbolic links are not allowed: ${entry.name}',
          );
        }

        if (entry.name.contains('\\') || entry.name.contains('\u0000')) {
          throw FormatException(
            'Invalid path in pack archive: ${entry.name}',
          );
        }

        final outputPath = p.normalize(
          p.join(destinationPath, entry.name),
        );

        if (p.isAbsolute(entry.name) ||
            (outputPath != destinationPath &&
                !p.isWithin(destinationPath, outputPath))) {
          throw FormatException(
            'Invalid path in pack archive: ${entry.name}',
          );
        }

        if (entry.isFile) {
          fileCount++;

          if (fileCount % 5 == 0 || fileCount == totalEntries) {
            onProgress?.call(fileCount, totalEntries);
          }

          if (fileCount > maxFileCount) {
            throw FormatException(
              'Pack contains too many files',
            );
          }

          if (entry.size > maxFileSize) {
            throw FormatException(
              'Pack contains an oversized file: ${entry.name}',
            );
          }

          extractedSize += entry.size;

          if (extractedSize > maxExtractedSize) {
            throw FormatException(
              'Pack exceeds maximum extracted size',
            );
          }

          final outputFile = File(outputPath);
          await outputFile.parent.create(recursive: true);

          final output = OutputFileStream(outputFile.path);

          try {
            entry.writeContent(output);
          } finally {
            output.closeSync();
          }
        } else {
          await Directory(outputPath).create(recursive: true);
        }
      }
    } finally {
      input.closeSync();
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
