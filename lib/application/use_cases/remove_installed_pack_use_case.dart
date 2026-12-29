import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/installed_pack_repository.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';

class RemoveInstalledPackUseCase {
  final InstalledPackRepository installedPackRepository;
  final MediaSourceRepository mediaSourceRepository;

  RemoveInstalledPackUseCase({
    required this.installedPackRepository,
    required this.mediaSourceRepository,
  });

  Future<void> execute(String packId) async {
    final activeSources = await mediaSourceRepository.getActive();

    for (final source in activeSources) {
      if (source is InstalledPackMediaSource &&
          source.packId == packId) {
        await mediaSourceRepository.deactivate(source);
      }
    }

    await installedPackRepository.delete(packId);
  }
}
