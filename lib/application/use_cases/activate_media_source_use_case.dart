import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';

class ActivateMediaSourceUseCase {
  final MediaSourceRepository mediaSourceRepository;

  ActivateMediaSourceUseCase({
    required this.mediaSourceRepository,
  });

  Future<void> execute(MediaSource source) async {
    await mediaSourceRepository.activate(source);
  }
}
