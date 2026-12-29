import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/custom_directory_repository.dart';

class AddCustomDirectoryUseCase {
  final CustomDirectoryRepository customDirectoryRepository;

  AddCustomDirectoryUseCase({
    required this.customDirectoryRepository,
  });

  Future<void> execute(String directory) async {
    await customDirectoryRepository.add(
      CustomDirectoryMediaSource(directory: directory),
    );
  }
}
