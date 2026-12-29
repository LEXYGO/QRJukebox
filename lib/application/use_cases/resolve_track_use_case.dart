import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/installed_pack_repository.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';
import 'package:qr_jukebox/services/track_finder.dart';
import 'package:qr_jukebox/utils/permissions.dart';
import 'package:qr_jukebox/utils/url_parser.dart';

class ResolvedTrack {
  final File file;
  final String gameName;
  final File? packCoverFile;

  const ResolvedTrack({
    required this.file,
    required this.gameName,
    this.packCoverFile,
  });
}

class StoragePermissionException implements Exception {
  final bool permanentlyDenied;
  const StoragePermissionException({required this.permanentlyDenied});
}

class ResolveTrackUseCase {
  final MediaSourceRepository mediaSourceRepository;
  final InstalledPackRepository installedPackRepository;
  final TrackFileFinder trackFileFinder;

  ResolveTrackUseCase({
    required this.mediaSourceRepository,
    required this.installedPackRepository,
    required this.trackFileFinder,
  });

  Future<ResolvedTrack?> execute(ParsedTrackUrl track) async {
    final activeSources = await mediaSourceRepository.getActive();

    // 1. Search installed packs first (internal storage, zero permissions required).
    for (final source in activeSources.whereType<InstalledPackMediaSource>()) {
      final pack = await installedPackRepository.getById(source.packId);

      if (pack == null) {
        continue;
      }

      final trackKey = [
        track.host,
        ...track.folders,
        track.trackId,
      ].join('/');

      final relativePath = pack.tracks[trackKey];

      if (relativePath != null) {
        final file = File(p.join(pack.directory, relativePath));
        if (await file.exists()) {
          return ResolvedTrack(
            file: file,
            gameName: pack.name,
            packCoverFile: pack.packCoverFile,
          );
        }
      }
    }

    // 2. If not found in installed packs, fall back to custom directories.
    // Storage permission is requested ONLY when we actually need to scan custom directories.
    final customSources =
        activeSources.whereType<CustomDirectoryMediaSource>().toList();

    if (customSources.isNotEmpty) {
      if (Platform.isAndroid) {
        final permResult = await checkAndRequestStoragePermission();
        if (!permResult.granted) {
          throw StoragePermissionException(
            permanentlyDenied: permResult.permanentlyDenied,
          );
        }
      }

      for (final source in customSources) {
        final file = await trackFileFinder(
          mediaRoot: source.directory,
          host: track.host,
          folders: track.folders,
          trackId: track.trackId,
        );

        if (file != null) {
          final folderName = p.basename(file.parent.path);
          final underscoreIdx = folderName.indexOf('_');
          final gameName = underscoreIdx != -1
              ? folderName.substring(underscoreIdx + 1)
              : folderName;
          return ResolvedTrack(file: file, gameName: gameName);
        }
      }
    }

    return null;
  }
}
