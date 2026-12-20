import 'package:qr_jukebox/domain/entities/installed_pack.dart';
import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/installed_pack_repository.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';
import 'package:qr_jukebox/services/pack_install_service.dart';
import 'package:qr_jukebox/utils/url_parser.dart';

class ActivatePackUseCase {
  final InstalledPackRepository installedPackRepository;
  final PackInstallService packInstallService;
  final MediaSourceRepository mediaSourceRepository;

  ActivatePackUseCase({
    required this.installedPackRepository,
    required this.packInstallService,
    required this.mediaSourceRepository,
  });

  Future<InstalledPack> execute(
    ParsedPackUrl pack, {
    InstallProgressCallback? onProgress,
  }) async {
    final installedPack = await installedPackRepository.getById(pack.id) ??
        await packInstallService.install(
          url: pack.url,
          expectedChecksum: pack.expectedChecksum,
          password: pack.password,
          onProgress: onProgress,
        );

    await mediaSourceRepository.activate(
      InstalledPackMediaSource(packId: installedPack.id),
    );

    return installedPack;
  }
}
