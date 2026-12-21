import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/installed_pack_repository.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';
import 'package:qr_jukebox/services/track_finder.dart';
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

    // Packs first (fast map lookup), then custom directories (folder scan).
    final orderedSources = [
      ...activeSources.whereType<InstalledPackMediaSource>(),
      ...activeSources.whereType<CustomDirectoryMediaSource>(),
    ];

    for (final source in orderedSources) {
      switch (source) {
        case CustomDirectoryMediaSource(:final directory):
          final file = await trackFileFinder(
            mediaRoot: directory,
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

        case InstalledPackMediaSource(:final packId):
          final pack = await installedPackRepository.getById(packId);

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
    }

    return null;
  }
}
