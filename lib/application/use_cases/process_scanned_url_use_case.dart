import 'dart:io';

import 'package:qr_jukebox/application/use_cases/activate_pack_use_case.dart';
import 'package:qr_jukebox/application/use_cases/resolve_track_use_case.dart';
import 'package:qr_jukebox/domain/entities/installed_pack.dart';
import 'package:qr_jukebox/domain/repositories/installed_pack_repository.dart';
import 'package:qr_jukebox/services/local_network_access.dart';
import 'package:qr_jukebox/utils/url_parser.dart';

sealed class ScanOutcome {}

class TrackResolved extends ScanOutcome {
  final File file;
  final ParsedTrackUrl parsed;
  final String gameName;
  final File? packCoverFile;

  TrackResolved({
    required this.file,
    required this.parsed,
    required this.gameName,
    this.packCoverFile,
  });
}

class PackActivated extends ScanOutcome {
  final InstalledPack pack;

  PackActivated(this.pack);
}

class InvalidUrl extends ScanOutcome {}

class TrackNotFound extends ScanOutcome {}

class StoragePermissionDenied extends ScanOutcome {
  final bool permanentlyDenied;
  StoragePermissionDenied({this.permanentlyDenied = false});
}

class ProcessScannedUrlUseCase {
  final ResolveTrackUseCase resolveTrackUseCase;
  final ActivatePackUseCase activatePackUseCase;
  final InstalledPackRepository installedPackRepository;
  final LocalNetworkAccess localNetworkAccess;

  ProcessScannedUrlUseCase({
    required this.resolveTrackUseCase,
    required this.activatePackUseCase,
    required this.installedPackRepository,
    required this.localNetworkAccess,
  });

  Future<bool> isPackInstalled(String packId) async {
    return await installedPackRepository.getById(packId) != null;
  }

  Future<ScanOutcome> execute(
    String url, {
    void Function(bool isInstallingPack)? onPackInstallationChanged,
    void Function(String progressMessage)? onProgress,
  }) async {
    final parsed = parseUrl(url);

    if (parsed == null) {
      return InvalidUrl();
    }

    switch (parsed) {
      case ParsedTrack(:final data):
        try {
          final resolved = await resolveTrackUseCase.execute(data);

          if (resolved == null) {
            return TrackNotFound();
          }

          return TrackResolved(
            file: resolved.file,
            parsed: data,
            gameName: resolved.gameName,
            packCoverFile: resolved.packCoverFile,
          );
        } on StoragePermissionException catch (e) {
          return StoragePermissionDenied(permanentlyDenied: e.permanentlyDenied);
        }

      case ParsedPack(:final data):
        final isAlreadyInstalled = await isPackInstalled(data.id);
        if (!isAlreadyInstalled) {
          final access = await localNetworkAccess.ensureFor(data.url);
          if (access != LocalNetworkResult.ok) {
            return LocalNetworkPermissionDenied(
              permanentlyDenied: access == LocalNetworkResult.permanentlyDenied,
            );
          }
          onPackInstallationChanged?.call(true);
        }

        try {
          final pack = await activatePackUseCase.execute(
            data,
            onProgress: onProgress,
          );
          return PackActivated(pack);
        } finally {
          if (!isAlreadyInstalled) {
            onPackInstallationChanged?.call(false);
          }
        }
    }
  }
}

class LocalNetworkPermissionDenied extends ScanOutcome {
  final bool permanentlyDenied;
  LocalNetworkPermissionDenied({this.permanentlyDenied = false});
}