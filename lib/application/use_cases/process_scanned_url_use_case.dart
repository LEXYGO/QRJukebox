import 'dart:io';

import 'package:qr_jukebox/application/use_cases/activate_pack_use_case.dart';
import 'package:qr_jukebox/application/use_cases/resolve_track_use_case.dart';
import 'package:qr_jukebox/domain/entities/installed_pack.dart';
import 'package:qr_jukebox/utils/url_parser.dart';

sealed class ScanOutcome {}

class TrackResolved extends ScanOutcome {
  final File file;
  final ParsedTrackUrl parsed;

  TrackResolved({
    required this.file,
    required this.parsed,
  });
}

class PackActivated extends ScanOutcome {
  final InstalledPack pack;

  PackActivated(this.pack);
}

class InvalidUrl extends ScanOutcome {}

class TrackNotFound extends ScanOutcome {}

class ProcessScannedUrlUseCase {
  final ResolveTrackUseCase resolveTrackUseCase;
  final ActivatePackUseCase activatePackUseCase;

  ProcessScannedUrlUseCase({
    required this.resolveTrackUseCase,
    required this.activatePackUseCase,
  });

  Future<ScanOutcome> execute(
    String url, {
    void Function(bool isInstallingPack)? onPackInstallationChanged,
  }) async {
    final parsed = parseUrl(url);

    if (parsed == null) {
      return InvalidUrl();
    }

    switch (parsed) {
      case ParsedTrack(:final data):
        final file = await resolveTrackUseCase.execute(data);

        if (file == null) {
          return TrackNotFound();
        }

        return TrackResolved(
          file: file,
          parsed: data,
        );

      case ParsedPack(:final data):
        onPackInstallationChanged?.call(true);

        try {
          final pack = await activatePackUseCase.execute(data);
          return PackActivated(pack);
        } finally {
          onPackInstallationChanged?.call(false);
        }
    }
  }
}
