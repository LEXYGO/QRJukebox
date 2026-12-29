import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/custom_directory_repository.dart';

class FakeCustomDirectoryRepository implements CustomDirectoryRepository {
  final List<CustomDirectoryMediaSource> directories = [];
  String? removedDirectory;

  @override
  Future<List<CustomDirectoryMediaSource>> getAll() async => directories;

  @override
  Future<void> add(CustomDirectoryMediaSource source) async {
    directories.add(source);
  }

  @override
  Future<void> remove(String directory) async {
    removedDirectory = directory;
    directories.removeWhere((source) => source.directory == directory);
  }
}
