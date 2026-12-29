import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';

class DeactivateMediaSourceUseCase {
  final MediaSourceRepository mediaSourceRepository;

  DeactivateMediaSourceUseCase({
    required this.mediaSourceRepository,
  });

  Future<void> execute(MediaSource source) async {
    await mediaSourceRepository.deactivate(source);
  }
}
