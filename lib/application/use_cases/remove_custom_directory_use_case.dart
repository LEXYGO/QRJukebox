import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/custom_directory_repository.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';

class RemoveCustomDirectoryUseCase {
  final CustomDirectoryRepository customDirectoryRepository;
  final MediaSourceRepository mediaSourceRepository;

  RemoveCustomDirectoryUseCase({
    required this.customDirectoryRepository,
    required this.mediaSourceRepository,
  });

  Future<void> execute(String directory) async {
    final activeSources = await mediaSourceRepository.getActive();

    for (final source in activeSources) {
      if (source is CustomDirectoryMediaSource &&
          source.directory == directory) {
        await mediaSourceRepository.deactivate(source);
      }
    }

    await customDirectoryRepository.remove(directory);
  }
}
