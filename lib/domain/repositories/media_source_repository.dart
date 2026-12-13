import 'package:qr_jukebox/domain/entities/media_source.dart';

abstract interface class MediaSourceRepository {
  Future<List<MediaSource>> getActive();

  Future<void> activate(MediaSource source);

  Future<void> deactivate(MediaSource source);
}
