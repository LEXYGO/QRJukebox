import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';

class FakeMediaSourceRepository implements MediaSourceRepository {
  final List<MediaSource> activeSources = [];

  int deactivateCalls = 0;

  @override
  Future<List<MediaSource>> getActive() async {
    return List.unmodifiable(activeSources);
  }

  @override
  Future<void> activate(MediaSource source) async {
    if (!activeSources.contains(source)) {
      activeSources.add(source);
    }
  }

  @override
  Future<void> deactivate(MediaSource source) async {
    deactivateCalls++;
    activeSources.remove(source);
  }
}
