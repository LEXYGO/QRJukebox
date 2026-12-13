import 'dart:io';

import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/installed_pack_repository.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';
import 'package:qr_jukebox/services/track_finder.dart';
import 'package:qr_jukebox/utils/url_parser.dart';

class ResolveTrackUseCase {
  final MediaSourceRepository mediaSourceRepository;
  final InstalledPackRepository installedPackRepository;
  final TrackFileFinder trackFileFinder;

  ResolveTrackUseCase({
    required this.mediaSourceRepository,
    required this.installedPackRepository,
    required this.trackFileFinder,
  });

  Future<File?> execute(ParsedTrackUrl track) async {
    final activeSources = await mediaSourceRepository.getActive();

    for (final source in activeSources) {
      final mediaRoot = await _resolveMediaRoot(source);

      if (mediaRoot == null) {
        continue;
      }

      final file = await trackFileFinder(
        mediaRoot: mediaRoot,
        host: track.host,
        folders: track.folders,
        trackId: track.trackId,
      );

      if (file != null) {
        return file;
      }
    }

    return null;
  }

  Future<String?> _resolveMediaRoot(MediaSource source) async {
    switch (source) {
      case CustomDirectoryMediaSource(:final directory):
        return directory;

      case InstalledPackMediaSource(:final packId):
        final pack = await installedPackRepository.getById(packId);
        return pack?.directory;
    }
  }
}
