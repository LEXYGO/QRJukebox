import 'package:qr_jukebox/domain/entities/media_source.dart';

abstract interface class CustomDirectoryRepository {
  Future<List<CustomDirectoryMediaSource>> getAll();

  Future<void> add(CustomDirectoryMediaSource source);

  Future<void> remove(String directory);
}
