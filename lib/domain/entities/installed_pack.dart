class InstalledPack {
  final String id;
  final String name;
  final String directory;
  final Uri sourceUrl;
  final Map<String, String> tracks;

  const InstalledPack({
    required this.id,
    required this.name,
    required this.directory,
    required this.sourceUrl,
    this.tracks = const {},
  });
}
