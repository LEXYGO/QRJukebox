sealed class MediaSource {
  const MediaSource();
}

class CustomDirectoryMediaSource extends MediaSource {
  final String directory;

  const CustomDirectoryMediaSource({
    required this.directory,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is CustomDirectoryMediaSource &&
            other.directory == directory;
  }

  @override
  int get hashCode => Object.hash(
        runtimeType,
        directory,
      );
}

class InstalledPackMediaSource extends MediaSource {
  final String packId;

  const InstalledPackMediaSource({
    required this.packId,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is InstalledPackMediaSource &&
            other.packId == packId;
  }

  @override
  int get hashCode => Object.hash(
        runtimeType,
        packId,
      );
}
